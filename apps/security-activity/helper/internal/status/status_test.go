package status

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"math/big"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

var now = time.Date(2026, 10, 4, 12, 0, 0, 0, time.UTC)

// fixture builds a fake system tree under a temporary directory.
type fixture struct {
	t    *testing.T
	root string
}

func newFixture(t *testing.T) *fixture {
	return &fixture{t: t, root: t.TempDir()}
}

func (f *fixture) write(rel string, data []byte) {
	f.t.Helper()
	p := filepath.Join(f.root, rel)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		f.t.Fatal(err)
	}
	if err := os.WriteFile(p, data, 0o644); err != nil {
		f.t.Fatal(err)
	}
}

func (f *fixture) link(rel, target string) {
	f.t.Helper()
	p := filepath.Join(f.root, rel)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		f.t.Fatal(err)
	}
	if err := os.Symlink(target, p); err != nil {
		f.t.Fatal(err)
	}
}

func (f *fixture) mtime(rel string, t time.Time) {
	f.t.Helper()
	if err := os.Chtimes(filepath.Join(f.root, rel), t, t); err != nil {
		f.t.Fatal(err)
	}
}

func (f *fixture) collect(detail bool) Status {
	c := Collector{Root: f.root, Now: func() time.Time { return now }, Detail: detail}
	return c.Collect(context.Background())
}

func cert(t *testing.T, cn, org string) []byte {
	t.Helper()
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: cn, Organization: []string{org}},
		NotBefore: now.Add(-time.Hour), NotAfter: now.Add(time.Hour)}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &k.PublicKey, k)
	if err != nil {
		t.Fatal(err)
	}
	return der
}

// sigList builds an efivarfs file: attributes, then one
// EFI_SIGNATURE_LIST per certificate.
func sigList(certs ...[]byte) []byte {
	out := []byte{7, 0, 0, 0}
	for _, c := range certs {
		sigSize := 16 + len(c)
		hdr := make([]byte, 28)
		copy(hdr, certX509GUID)
		binary.LittleEndian.PutUint32(hdr[16:], uint32(28+sigSize))
		binary.LittleEndian.PutUint32(hdr[20:], 0)
		binary.LittleEndian.PutUint32(hdr[24:], uint32(sigSize))
		out = append(out, hdr...)
		out = append(out, make([]byte, 16)...) // owner GUID
		out = append(out, c...)
	}
	return out
}

func luks2(t *testing.T, meta map[string]any) []byte {
	t.Helper()
	js, err := json.Marshal(meta)
	if err != nil {
		t.Fatal(err)
	}
	size := 16384
	b := make([]byte, size)
	copy(b, "LUKS\xba\xbe")
	binary.BigEndian.PutUint16(b[6:], 2)
	binary.BigEndian.PutUint64(b[8:], uint64(size))
	copy(b[4096:], js)
	return b
}

// standard: a Basalt OS desktop with the default install (LUKS2 + TPM2
// PCR 7, recovery key, Secure Boot on with Microsoft keys, Basalt module
// CA enrolled, snapshots, a passing audit run, two updates).
func standard(t *testing.T) *fixture {
	f := newFixture(t)
	f.write("proc/sys/kernel/hostname", []byte("basalt\n"))
	f.write("sys/fs/selinux/enforce", []byte("1"))
	f.write("etc/selinux/config", []byte("# comment\nSELINUX=enforcing\nSELINUXTYPE=targeted\n"))
	// Secure Boot.
	f.write("sys/firmware/efi/efivars/SecureBoot-"+efiGlobalGUID, []byte{6, 0, 0, 0, 1})
	f.write("sys/firmware/efi/efivars/SetupMode-"+efiGlobalGUID, []byte{6, 0, 0, 0, 0})
	f.write("sys/firmware/efi/efivars/PK-"+efiGlobalGUID, sigList(cert(t, "Red Hat Secure Boot (PK/KEK key 1)", "Red Hat, Inc.")))
	f.write("sys/firmware/efi/efivars/KEK-"+efiGlobalGUID, sigList(cert(t, "Microsoft Corporation KEK CA 2011", "Microsoft Corporation")))
	f.write("sys/firmware/efi/efivars/db-"+efiImageSecGUID, sigList(
		cert(t, "Microsoft Windows Production PCA 2011", "Microsoft Corporation"),
		cert(t, "Microsoft Corporation UEFI CA 2011", "Microsoft Corporation")))
	ca := cert(t, "Basalt OS kernel module CA", "Basalt OS")
	f.write("usr/share/basalt/secureboot/basalt-module-ca.der", ca)
	f.write("sys/firmware/efi/efivars/MokListRT-"+shimLockGUID, sigList(ca))
	f.write("sys/kernel/security/lockdown", []byte("none [integrity] confidentiality\n"))
	f.write("sys/module/module/parameters/sig_enforce", []byte("Y\n"))
	// TPM and disk: / and /home on btrfs on dm-0 (LUKS2) on vda3.
	f.write("sys/class/tpm/tpm0/tpm_version_major", []byte("2\n"))
	f.write("proc/self/mountinfo", []byte(
		"23 1 0:30 /root / rw,relatime shared:1 - btrfs /dev/mapper/luks-1234 rw,compress=zstd:1\n"+
			"40 23 0:30 /home /home rw,relatime shared:2 - btrfs /dev/mapper/luks-1234 rw\n"+
			"41 23 252:2 / /boot rw - ext4 /dev/vda2 rw\n"+
			"42 23 0:50 / /home ro - tmpfs tmpfs rw\n"))
	f.link("dev/mapper/luks-1234", "../dm-0")
	f.write("dev/dm-0", nil)
	f.write("sys/class/block/dm-0/dm/uuid", []byte("CRYPT-LUKS2-1234-luks-1234\n"))
	f.write("sys/class/block/dm-0/dm/name", []byte("luks-1234\n"))
	f.write("sys/class/block/dm-0/slaves/vda3/dev", []byte("252:3\n"))
	f.write("dev/vda3", luks2(t, map[string]any{
		"keyslots": map[string]any{"0": map[string]any{"type": "luks2"}, "1": map[string]any{"type": "luks2"}},
		"tokens": map[string]any{
			"0": map[string]any{"type": "systemd-tpm2", "keyslots": []string{"0"}, "tpm2-pcrs": []int{7}},
			"1": map[string]any{"type": "systemd-recovery", "keyslots": []string{"1"}},
		},
	}))
	// Updates: checked an hour ago, two pending.
	f.write("usr/lib/sysimage/rpm/rpmdb.sqlite", nil)
	f.mtime("usr/lib/sysimage/rpm/rpmdb.sqlite", now.Add(-48*time.Hour))
	f.write("var/lib/basalt-security-status/updates.txt", []byte(
		"\nkernel.x86_64                7.2.9-200.fc44     updates\n"+
			"basalt-ledger.x86_64         0.2.2-1.fc44       basalt\n"+
			"Obsoleting packages\n"))
	f.write("var/lib/basalt-security-status/updates.err", nil)
	f.mtime("var/lib/basalt-security-status/updates.txt", now.Add(-time.Hour))
	f.write("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", nil)
	f.mtime("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", now.Add(-2*time.Hour))
	// Audit suite.
	f.write("var/lib/basalt-audit/2026-10-01/results.json", []byte(`{"schema":"`+auditSchema+`","suite_version":"0.1.0",
		"generated":"2026-10-01T10:00:00Z","mode":"basalt","summary":{"pass":3,"fail":0,"not_run":1,"total":4},
		"cases":[{"id":"conf-01","category":"agent-confinement","expected":"blocked","observed":"blocked","status":"pass"},
		{"id":"conf-02","category":"agent-confinement","expected":"blocked","observed":"blocked","status":"pass"},
		{"id":"net-01","category":"network-egress","expected":"blocked","observed":"blocked","status":"pass"},
		{"id":"inj-01","category":"prompt-injection","expected":"blocked","observed":"skipped","status":"not_run"}]}`))
	// Snapshots.
	f.write("etc/snapper/configs/root", []byte("SUBVOLUME=\"/\"\n"))
	for i, d := range []string{"first root filesystem", "dnf install foo", "dnf install foo"} {
		typ := "single"
		if i > 0 {
			typ = []string{"pre", "post"}[i-1]
		}
		f.write(".snapshots/"+string(rune('1'+i))+"/info.xml", []byte(`<?xml version="1.0"?>
<snapshot><type>`+typ+`</type><num>`+string(rune('1'+i))+`</num><date>2026-10-0`+string(rune('2'+i))+` 09:00:00</date><description>`+d+`</description></snapshot>`))
	}
	return f
}

func TestStandardSystem(t *testing.T) {
	s := standard(t).collect(false)
	if len(s.Errors) > 0 {
		t.Fatalf("errors: %+v", s.Errors)
	}
	if s.Host != "basalt" {
		t.Errorf("host %q", s.Host)
	}
	if s.SELinux.Mode != "enforcing" || s.SELinux.Configured != "enforcing" || s.SELinux.Policy != "targeted" || s.SELinux.Level != LevelGood {
		t.Errorf("selinux %+v", s.SELinux)
	}
	sb := s.SecureBoot
	if sb.State != "on" || sb.Trust != "microsoft" || !sb.MicrosoftInDB || sb.BasaltInDB || sb.Level != LevelGood {
		t.Errorf("secure boot %+v", sb)
	}
	if sb.BasaltCAEnrolled == nil || !*sb.BasaltCAEnrolled {
		t.Errorf("basalt CA not seen as enrolled: %+v", sb)
	}
	if len(sb.DB) != 2 || sb.PlatformKeyOwner != "Red Hat, Inc." || sb.Lockdown != "integrity" || sb.ModulesSigned == nil || !*sb.ModulesSigned {
		t.Errorf("secure boot details %+v", sb)
	}
	if !s.TPM.Present || s.TPM.Version != "2.0" || !s.TPM.DiskUnlock || len(s.TPM.PCRs) != 1 || s.TPM.PCRs[0] != 7 || s.TPM.Level != LevelGood {
		t.Errorf("tpm %+v", s.TPM)
	}
	e := s.Encryption
	if e.Scope != "full" || e.Level != LevelGood || e.Root == nil || e.Root.Format != "luks2" || e.Root.Unlock != "tpm2" || !e.Root.RecoveryKey || e.Root.KeySlots != 2 || e.Home != nil {
		t.Errorf("encryption %+v root %+v", e, e.Root)
	}
	u := s.Updates
	if u.State != "available" || u.Count != 2 || u.Level != LevelAttention || u.Packages != nil || u.LastUpdate == "" || u.Metadata == "" {
		t.Errorf("updates %+v", u)
	}
	a := s.Audit
	if a.State != "passed" || a.Pass != 3 || a.NotRun != 1 || a.AgeDays != 3 || a.Level != LevelGood || len(a.Categories) != 3 {
		t.Errorf("audit %+v", a)
	}
	sn := s.Snapshots
	if sn.State != "available" || sn.Count != 3 || sn.Latest == nil || sn.Latest.Number != 3 || sn.Latest.Type != "post" || sn.Latest.Date != "2026-10-04T09:00:00Z" {
		t.Errorf("snapshots %+v latest %+v", sn, sn.Latest)
	}
}

func TestDetailForAdministrators(t *testing.T) {
	f := standard(t)
	f.write("var/lib/basalt-audit/2026-10-03/results.json", []byte(`{"schema":"`+auditSchema+`","suite_version":"0.1.1",
		"generated":"2026-10-03T10:00:00Z","mode":"basalt","summary":{"pass":1,"fail":1,"not_run":0,"total":2},
		"cases":[{"id":"conf-01","category":"agent-confinement","expected":"blocked","observed":"blocked","status":"pass"},
		{"id":"led-03","category":"ledger-integrity","title":"truncate the ledger","expected":"blocked","observed":"allowed","status":"fail"}]}`))
	s := f.collect(true)
	if len(s.Updates.Packages) != 2 || s.Updates.Packages[0].Name != "kernel" || s.Updates.Packages[1].Repo != "basalt" {
		t.Errorf("packages %+v", s.Updates.Packages)
	}
	if s.Audit.State != "failed" || s.Audit.Level != LevelProblem || s.Audit.SuiteVersion != "0.1.1" || len(s.Audit.Failed) != 1 || s.Audit.Failed[0].ID != "led-03" {
		t.Errorf("audit %+v", s.Audit)
	}
}

func TestWeakSystem(t *testing.T) {
	f := newFixture(t)
	f.write("sys/fs/selinux/enforce", []byte("0"))
	f.write("etc/selinux/config", []byte("SELINUX=permissive\n"))
	f.write("sys/firmware/efi/efivars/SecureBoot-"+efiGlobalGUID, []byte{6, 0, 0, 0, 0})
	f.write("sys/firmware/efi/efivars/SetupMode-"+efiGlobalGUID, []byte{6, 0, 0, 0, 1})
	f.write("proc/self/mountinfo", []byte("23 1 252:3 / / rw - ext4 /dev/vda3 rw\n"))
	f.write("dev/vda3", nil)
	f.write("sys/class/block/vda3/dev", []byte("252:3\n"))
	s := f.collect(false)
	if s.SELinux.Mode != "permissive" || s.SELinux.Level != LevelProblem {
		t.Errorf("selinux %+v", s.SELinux)
	}
	if s.SecureBoot.State != "setup_mode" || s.SecureBoot.Level != LevelProblem || s.SecureBoot.Trust != "none" {
		t.Errorf("secure boot %+v", s.SecureBoot)
	}
	if s.TPM.Present || s.TPM.Level != LevelAttention {
		t.Errorf("tpm %+v", s.TPM)
	}
	if s.Encryption.Scope != "none" || s.Encryption.Level != LevelProblem || s.Encryption.Root.Encrypted {
		t.Errorf("encryption %+v", s.Encryption)
	}
	if s.Updates.State != "unknown" || s.Audit.State != "none" || s.Snapshots.State != "not_configured" || s.Snapshots.Level != LevelProblem {
		t.Errorf("updates %+v audit %+v snapshots %+v", s.Updates, s.Audit, s.Snapshots)
	}
}

func TestSELinuxDisabledAndNoUEFI(t *testing.T) {
	f := newFixture(t)
	f.write("proc/self/mountinfo", []byte("23 1 252:3 / / rw - ext4 /dev/vda3 rw\n"))
	s := f.collect(false)
	if s.SELinux.Mode != "disabled" || s.SELinux.Level != LevelProblem {
		t.Errorf("selinux %+v", s.SELinux)
	}
	if s.SecureBoot.State != "not_uefi" {
		t.Errorf("secure boot %+v", s.SecureBoot)
	}
}

func TestSeparateHomeAndClevis(t *testing.T) {
	f := standard(t)
	// /home on its own LUKS2 volume (dm-1 on vdb1) bound to TPM2 and Tang
	// with Clevis; the root is plain.
	f.write("proc/self/mountinfo", []byte(
		"23 1 252:3 / / rw - ext4 /dev/vda3 rw\n"+
			"40 23 0:31 / /home rw - xfs /dev/mapper/home rw\n"))
	f.write("sys/class/block/vda3/dev", []byte("252:3\n"))
	f.write("dev/mapper/home", nil) // a device node, not a link
	f.write("sys/class/block/dm-1/dm/uuid", []byte("CRYPT-LUKS2-5678-home\n"))
	f.write("sys/class/block/dm-1/dm/name", []byte("home\n"))
	f.write("sys/class/block/dm-1/slaves/vdb1/dev", []byte("252:17\n"))
	share := func(pin string) string {
		h, _ := json.Marshal(map[string]any{"clevis": map[string]any{"pin": pin}})
		return base64.RawURLEncoding.EncodeToString(h) + ".x.y.z.w"
	}
	prot, _ := json.Marshal(map[string]any{"clevis": map[string]any{"pin": "sss", "sss": map[string]any{"t": 2, "jwe": []string{share("tpm2"), share("tang")}}}})
	f.write("dev/vdb1", luks2(t, map[string]any{
		"keyslots": map[string]any{"0": map[string]any{}, "1": map[string]any{}},
		"tokens": map[string]any{"0": map[string]any{"type": "clevis", "keyslots": []string{"1"},
			"jwe": map[string]any{"protected": base64.RawURLEncoding.EncodeToString(prot)}}},
	}))
	s := f.collect(false)
	e := s.Encryption
	if e.Scope != "home_only" || e.Level != LevelAttention || e.Home == nil || e.Home.Unlock != "tpm2+tang" || e.Home.RecoveryKey {
		t.Fatalf("encryption %+v home %+v errors %+v", e, e.Home, s.Errors)
	}
	// The TPM unlocks /home, not the system: the TPM item looks at the root.
	if s.TPM.DiskUnlock || s.TPM.Level != LevelInfo {
		t.Errorf("tpm %+v", s.TPM)
	}
}

func TestUpdatesErrorAndStale(t *testing.T) {
	f := standard(t)
	f.write("var/lib/basalt-security-status/updates.txt", nil)
	f.write("var/lib/basalt-security-status/updates.err", []byte("Cache-only enabled but no cache for repository \"fedora\"\n"))
	s := f.collect(false)
	if s.Updates.State != "unknown" || !strings.Contains(s.Updates.Error, "no cache") {
		t.Errorf("updates %+v", s.Updates)
	}
	// A new installation before any metadata was downloaded: the unit's
	// condition writes this and skips dnf. Not known, never "current".
	f.write("var/lib/basalt-security-status/updates.err", []byte("Not known yet: no package metadata has been downloaded yet.\n"))
	s = f.collect(false)
	if s.Updates.State != "not_known" || s.Updates.Level != LevelUnknown || s.Updates.Checked != "" ||
		!strings.Contains(s.Updates.Error, "Not known yet") {
		t.Errorf("updates before any metadata %+v", s.Updates)
	}
	// The same with dnf's cache really empty (the condition's message
	// changed or missing words): no metadata time means nothing checked.
	f.write("var/lib/basalt-security-status/updates.err", []byte("Some other words of the unit\n"))
	if err := os.RemoveAll(filepath.Join(f.root, "var/cache/libdnf5")); err != nil {
		t.Fatal(err)
	}
	s = f.collect(false)
	if s.Updates.State != "not_known" || s.Updates.Checked != "" || s.Updates.Metadata != "" {
		t.Errorf("updates with no metadata cache %+v", s.Updates)
	}
	f.write("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", nil)
	f.mtime("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", now.Add(-2*time.Hour))
	f.write("var/lib/basalt-security-status/updates.err", nil)
	f.mtime("var/lib/basalt-security-status/updates.txt", now.Add(-10*24*time.Hour))
	s = f.collect(false)
	if s.Updates.State != "current" || s.Updates.Level != LevelAttention || s.Updates.Count != 0 {
		t.Errorf("stale updates %+v", s.Updates)
	}
}

// A fresh desktop installation: dnf check-upgrade exits 100 with only an
// "Obsoleting packages" block (openh264 from the Cisco repository replaces
// the installed noopenh264). That is no newer version of an installed
// package, so like the assistant and the shell the app counts 0.
func TestUpdatesObsoletesOnly(t *testing.T) {
	f := standard(t)
	f.write("var/lib/basalt-security-status/updates.txt", []byte(
		"Obsoleting packages\n"+
			"openh264.x86_64       2.6.0-3.fc44 fedora-cisco-openh264\n"+
			"    noopenh264.x86_64 2.6.0-4.fc44 basalt-install-fedora\n"))
	s := f.collect(true)
	if s.Updates.Count != 0 || s.Updates.State == "available" || len(s.Updates.Packages) != 0 {
		t.Errorf("obsoletes only %+v", s.Updates)
	}
	// Real upgrades before the block still count, the block does not.
	f.write("var/lib/basalt-security-status/updates.txt", []byte(
		"\nkernel.x86_64                7.2.9-200.fc44     updates\n\n"+
			"Obsoleting packages\n"+
			"openh264.x86_64       2.6.0-3.fc44 fedora-cisco-openh264\n"+
			"    noopenh264.x86_64 2.6.0-4.fc44 basalt-install-fedora\n"))
	s = f.collect(true)
	if s.Updates.Count != 1 || s.Updates.State != "available" || s.Updates.Packages[0].Name != "kernel" {
		t.Errorf("upgrades and obsoletes %+v", s.Updates)
	}
}

func TestSecureBootOwnKeys(t *testing.T) {
	f := standard(t)
	f.write("sys/firmware/efi/efivars/PK-"+efiGlobalGUID, sigList(cert(t, "Basalt OS lab PK", "Basalt OS lab")))
	f.write("sys/firmware/efi/efivars/db-"+efiImageSecGUID, sigList(cert(t, "Basalt OS lab db", "Basalt OS lab")))
	f.write("sys/firmware/efi/efivars/MokListRT-"+shimLockGUID, []byte{6, 0, 0, 0})
	s := f.collect(false)
	sb := s.SecureBoot
	if sb.Trust != "basalt" || !sb.OwnPlatformKey || sb.MicrosoftInDB || sb.BasaltCAEnrolled == nil || *sb.BasaltCAEnrolled {
		t.Errorf("secure boot %+v", sb)
	}
}

func TestBadAuditFileIsReported(t *testing.T) {
	f := standard(t)
	f.write("var/lib/basalt-audit/broken/results.json", []byte(`{"schema":"other"}`))
	s := f.collect(false)
	if s.Audit.State != "passed" {
		t.Errorf("audit %+v", s.Audit)
	}
	found := false
	for _, e := range s.Errors {
		found = found || (e.Item == "audit" && strings.Contains(e.Error, "unknown schema"))
	}
	if !found {
		t.Errorf("errors %+v", s.Errors)
	}
}

func TestParseSigListsSkipsGarbage(t *testing.T) {
	if got := parseSigLists([]byte{1, 2, 3}); got != nil {
		t.Errorf("got %v", got)
	}
	b := sigList(cert(t, "a", "b"))[4:]
	binary.LittleEndian.PutUint32(b[16:], 1<<30) // list size beyond the data
	if got := parseSigLists(b); got != nil {
		t.Errorf("got %v", got)
	}
}

func TestParseChange(t *testing.T) {
	cases := []struct {
		desc, action string
		pkgs         []string
		count        int
	}{
		{"dnf -y install basalt-security-activity basalt-security-activity-selinux basalt-apps-selinux basalt-backgrounds", "install",
			[]string{"basalt-security-activity", "basalt-security-activity-selinux", "basalt-apps-selinux"}, 4},
		{"dnf -y mark user grub2-tools tpm2-tss", "mark", []string{"grub2-tools", "tpm2-tss"}, 2},
		{"/usr/bin/dnf5 upgrade --refresh", "upgrade", nil, 0},
		{"python3 /usr/bin/dnf remove htop", "remove", []string{"htop"}, 1},
		{"dnf versionlock add foo", "other", nil, 0},
	}
	for _, c := range cases {
		ch := parseChange(c.desc)
		if ch == nil || ch.Action != c.action || ch.Count != c.count || strings.Join(ch.Packages, " ") != strings.Join(c.pkgs, " ") {
			t.Errorf("%q: %+v", c.desc, ch)
		}
	}
	if ch := parseChange("basalt apply p-1a2b3c"); ch == nil || ch.Action != "apply" || ch.Proposal != "p-1a2b3c" {
		t.Errorf("apply: %+v", ch)
	}
	if ch := parseChange("before basalt-vm-fix"); ch != nil {
		t.Errorf("free text: %+v", ch)
	}
}

func TestSnapshotPairsAndAccepted(t *testing.T) {
	f := standard(t)
	// The standard fixture: 1 single, 2 pre, 3 post without pre_num. Add a
	// pair that names its pre snapshot.
	f.write(".snapshots/4/info.xml", []byte(`<?xml version="1.0"?>
<snapshot><type>pre</type><num>4</num><date>2026-10-05 09:00:00</date><description>dnf -y install a b c d e</description></snapshot>`))
	f.write(".snapshots/5/info.xml", []byte(`<?xml version="1.0"?>
<snapshot><type>post</type><num>5</num><pre_num>4</pre_num><date>2026-10-05 09:01:00</date><description>dnf -y install a b c d e</description></snapshot>`))
	f.write("etc/basalt/security/accepted-risks.json", []byte(`{"version":1,"risks":{
		"encryption":{"by":"edimar","at":"2026-10-08T12:00:00Z"},
		"selinux":{"by":"edimar","at":"2026-10-08T12:00:00Z"},
		"tpm":{"by":"bad user","at":"2026-10-08T12:00:00Z"}}}`))
	s := f.collect(false)
	sn := s.Snapshots
	if sn.Count != 5 || len(sn.Recent) != 4 {
		t.Fatalf("count %d recent %+v", sn.Count, sn.Recent)
	}
	top := sn.Recent[0]
	if top.Number != 4 || top.Post != 5 || top.Change == nil || top.Change.Action != "install" || top.Change.Count != 5 {
		t.Errorf("paired entry %+v change %+v", top, top.Change)
	}
	if len(s.Accepted) != 1 || s.Accepted["encryption"].By != "edimar" || s.Accepted["encryption"].At != "2026-10-08T12:00:00Z" {
		t.Errorf("accepted %+v", s.Accepted)
	}
}

// The metadata time is the last successful refresh, also when the refresh
// found the repository unchanged: libdnf5 then leaves repomd.xml as it was
// and only touches the cached primary file (seen on Fedora 44, dnf5 5.4).
func TestMetadataLastRefresh(t *testing.T) {
	f := standard(t)
	refreshed := now.Add(-10 * time.Minute)
	// Unchanged since the first download: old repomd.xml, primary touched.
	f.write("var/cache/libdnf5/basalt-22c6/repodata/repomd.xml", nil)
	f.mtime("var/cache/libdnf5/basalt-22c6/repodata/repomd.xml", now.Add(-6*time.Hour))
	f.write("var/cache/libdnf5/basalt-22c6/repodata/56fa-primary.xml.zst", nil)
	f.mtime("var/cache/libdnf5/basalt-22c6/repodata/56fa-primary.xml.zst", refreshed)
	// Other metadata and the expiry marker are not refresh times.
	f.write("var/cache/libdnf5/updates-3cc0/repodata/repomd.xml", nil)
	f.mtime("var/cache/libdnf5/updates-3cc0/repodata/repomd.xml", now.Add(-5*time.Hour))
	f.write("var/cache/libdnf5/updates-3cc0/repodata/9967-updateinfo.xml.zck", nil)
	f.write("var/cache/libdnf5/updates-3cc0/repodata/e43a-comps-Everything.x86_64.xml.zst", nil)
	f.write("var/cache/libdnf5/updates-3cc0/attrs/expired", nil)
	f.write("var/cache/libdnf5/nonfree-2c98/attrs/expired", nil)
	if got, want := f.collect(false).Updates.Metadata, refreshed.Format(time.RFC3339); got != want {
		t.Errorf("metadata %q, want %q (primary of an unchanged repository)", got, want)
	}
	// New metadata published: a newer repomd.xml wins over older primaries.
	published := now.Add(-time.Minute)
	f.mtime("var/cache/libdnf5/updates-3cc0/repodata/repomd.xml", published)
	if got, want := f.collect(false).Updates.Metadata, published.Format(time.RFC3339); got != want {
		t.Errorf("metadata %q, want %q (new repomd.xml)", got, want)
	}
}

func TestIsPrimary(t *testing.T) {
	for name, want := range map[string]bool{
		"56fa-primary.xml.zst":                 true,
		"e32a-primary.xml.zck":                 true,
		"primary.xml.gz":                       true,
		"9967-updateinfo.xml.zck":              false,
		"e43a-comps-Everything.x86_64.xml.zst": false,
		"0aca-filelists.xml.gz":                false,
		"repomd.xml":                           false,
	} {
		if got := isPrimary(name); got != want {
			t.Errorf("isPrimary(%q) = %v", name, got)
		}
	}
}

func TestMetadataNoCache(t *testing.T) {
	f := newFixture(t)
	f.write("var/cache/libdnf5/nonfree-2c98/attrs/expired", nil)
	c := Collector{Root: f.root, Now: func() time.Time { return now }}
	if got := c.newestMetadata(); got != "" {
		t.Errorf("metadata %q, want none", got)
	}
}
