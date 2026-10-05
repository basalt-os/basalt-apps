package status

import (
	"bufio"
	"bytes"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

// Encryption says what part of the system is on an encrypted volume.
type Encryption struct {
	Level string `json:"level"`
	// Scope: full (the system and home), home_only, none, unknown.
	Scope string  `json:"scope"`
	Root  *Volume `json:"root,omitempty"`
	// Home is set when /home is a separate file system.
	Home *Volume `json:"home,omitempty"`
}

// Volume is one mounted file system and the encryption under it.
type Volume struct {
	Mount     string `json:"mount"`
	Encrypted bool   `json:"encrypted"`
	// Format of the encrypted volume: luks2, luks1, plain.
	Format string `json:"format,omitempty"`
	// Unlock: tpm2, tang, tpm2+tang, passphrase (a key typed at boot,
	// the recovery key included), unknown.
	Unlock string `json:"unlock,omitempty"`
	// PCRs the TPM key is bound to.
	PCRs []int `json:"pcrs,omitempty"`
	// RecoveryKey: a systemd recovery key slot exists.
	RecoveryKey bool `json:"recovery_key"`
	KeySlots    int  `json:"key_slots,omitempty"`
}

// TPM is the security chip and whether the disk uses it.
type TPM struct {
	Level   string `json:"level"`
	Present bool   `json:"present"`
	Version string `json:"version,omitempty"`
	// DiskUnlock: the root volume unlocks with the TPM at boot (tpm2 or
	// tpm2+tang).
	DiskUnlock bool  `json:"disk_unlock"`
	PCRs       []int `json:"pcrs,omitempty"`
}

type mount struct{ point, source, fstype string }

func (c *Collector) diskAndTPM(fail func(string, error)) (Encryption, TPM) {
	t := c.tpm()
	var e Encryption
	mounts, err := c.mounts()
	if err != nil {
		fail("encryption", err)
		e.Scope, e.Level = "unknown", LevelUnknown
		t.Level = LevelUnknown
		return e, t
	}
	root, ok := mounts["/"]
	if !ok {
		fail("encryption", errors.New("no root file system in mountinfo"))
		e.Scope, e.Level = "unknown", LevelUnknown
		return e, t
	}
	e.Root = c.volume(root, fail)
	// A separate /home: another device. A tmpfs there is not where
	// people's files live (a sandboxed view, as systemd's ProtectHome
	// gives a service), so it does not count.
	if home, ok := mounts["/home"]; ok && home.source != root.source && home.fstype != "tmpfs" && home.fstype != "ramfs" {
		e.Home = c.volume(home, fail)
	}
	homeEnc := e.Root.Encrypted
	if e.Home != nil {
		homeEnc = e.Home.Encrypted
	}
	switch {
	case e.Root.Encrypted && homeEnc:
		e.Scope, e.Level = "full", LevelGood
	case homeEnc:
		e.Scope, e.Level = "home_only", LevelAttention
	case e.Root.Encrypted:
		// The system is encrypted but a separate /home is not: people's
		// files are what matters most.
		e.Scope, e.Level = "system_only", LevelProblem
	default:
		e.Scope, e.Level = "none", LevelProblem
	}
	if e.Root.Unlock == "tpm2" || e.Root.Unlock == "tpm2+tang" {
		t.DiskUnlock, t.PCRs = true, e.Root.PCRs
	}
	switch {
	case !t.Present:
		t.Level = LevelAttention
	case t.DiskUnlock:
		t.Level = LevelGood
	default:
		t.Level = LevelInfo
	}
	return e, t
}

func (c *Collector) tpm() TPM {
	var t TPM
	ents, err := os.ReadDir(c.p(pathTPMClass))
	if err != nil {
		return t
	}
	for _, ent := range ents {
		if !strings.HasPrefix(ent.Name(), "tpm") || strings.HasPrefix(ent.Name(), "tpmrm") {
			continue
		}
		t.Present = true
		if v, err := readTrim(c.p(pathTPMClass + "/" + ent.Name() + "/tpm_version_major")); err == nil {
			t.Version = v + ".0"
		}
		break
	}
	return t
}

// mounts reads /proc/self/mountinfo: mount point to source and type.
func (c *Collector) mounts() (map[string]mount, error) {
	f, err := os.Open(c.p(pathMountInfo))
	if err != nil {
		return nil, err
	}
	defer f.Close()
	out := map[string]mount{}
	sc := bufio.NewScanner(f)
	sc.Buffer(make([]byte, 64<<10), 1<<20)
	for sc.Scan() {
		// ID PARENT MAJ:MIN ROOT POINT OPTIONS [OPTIONAL...] - TYPE SOURCE SUPER
		fields := strings.Fields(sc.Text())
		sep := -1
		for i, f := range fields {
			if f == "-" {
				sep = i
				break
			}
		}
		if sep < 5 || len(fields) < sep+3 {
			continue
		}
		point := unescapeMount(fields[4])
		out[point] = mount{point: point, fstype: fields[sep+1], source: unescapeMount(fields[sep+2])}
	}
	return out, sc.Err()
}

func unescapeMount(s string) string {
	return strings.NewReplacer(`\040`, " ", `\011`, "\t", `\012`, "\n", `\134`, `\`).Replace(s)
}

// volume finds the encryption under a mount's source device by walking
// the block device stack in sysfs (dm-crypt mappings and their slaves).
func (c *Collector) volume(m mount, fail func(string, error)) *Volume {
	v := &Volume{Mount: m.point}
	dev := m.source
	if !strings.HasPrefix(dev, "/dev/") {
		return v
	}
	name := c.blockName(dev)
	if name == "" {
		return v
	}
	crypt, slave := c.findCrypt(name, 0)
	if crypt == "" {
		return v
	}
	v.Encrypted = true
	uuid, _ := readTrim(c.p(pathSysBlock + "/" + crypt + "/dm/uuid"))
	switch {
	case strings.HasPrefix(uuid, "CRYPT-LUKS2"):
		v.Format = "luks2"
	case strings.HasPrefix(uuid, "CRYPT-LUKS1"):
		v.Format = "luks1"
	default:
		v.Format = "plain"
	}
	if slave == "" || v.Format == "plain" {
		v.Unlock = "passphrase"
		return v
	}
	hdr, err := readLUKSHeader(c.p(pathDev + "/" + slave))
	if err != nil {
		fail("encryption", fmt.Errorf("LUKS header of %s: %w", slave, err))
		v.Unlock = "unknown"
		return v
	}
	hdr.apply(v)
	return v
}

// blockName resolves /dev/mapper/NAME or /dev/NAME to the kernel's name
// (dm-0, vda3).
func (c *Collector) blockName(dev string) string {
	p := c.p(dev[1:])
	if target, err := filepath.EvalSymlinks(p); err == nil {
		p = target
	}
	name := filepath.Base(p)
	if _, err := os.Stat(c.p(pathSysBlock + "/" + name)); err != nil {
		// /dev/mapper/NAME files may be device nodes, not links: match
		// the device-mapper name in sysfs.
		ents, _ := os.ReadDir(c.p(pathSysBlock))
		for _, e := range ents {
			if n, err := readTrim(c.p(pathSysBlock + "/" + e.Name() + "/dm/name")); err == nil && n == filepath.Base(dev) {
				return e.Name()
			}
		}
		return ""
	}
	return name
}

// findCrypt returns the dm-crypt device in the stack under name and the
// device it maps (the LUKS container).
func (c *Collector) findCrypt(name string, depth int) (crypt, slave string) {
	if depth > 8 {
		return "", ""
	}
	uuid, _ := readTrim(c.p(pathSysBlock + "/" + name + "/dm/uuid"))
	slaves, _ := os.ReadDir(c.p(pathSysBlock + "/" + name + "/slaves"))
	if strings.HasPrefix(uuid, "CRYPT-") {
		if len(slaves) > 0 {
			return name, slaves[0].Name()
		}
		return name, ""
	}
	for _, s := range slaves {
		if cr, sl := c.findCrypt(s.Name(), depth+1); cr != "" {
			return cr, sl
		}
	}
	return "", ""
}

// luksHeader is what the helper reads from a LUKS2 header's JSON area.
type luksHeader struct {
	Version  int
	KeySlots map[string]json.RawMessage `json:"keyslots"`
	Tokens   map[string]luksToken       `json:"tokens"`
}

type luksToken struct {
	Type     string   `json:"type"`
	Keyslots []string `json:"keyslots"`
	PCRs     []int    `json:"tpm2-pcrs"`
	JWE      *struct {
		Protected string `json:"protected"`
	} `json:"jwe"`
}

// readLUKSHeader reads the binary header and, for LUKS2, the JSON
// metadata area that follows it (nothing beyond the header is read).
func readLUKSHeader(path string) (*luksHeader, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	bin := make([]byte, 4096)
	if _, err := io.ReadFull(f, bin); err != nil {
		return nil, err
	}
	if !bytes.Equal(bin[:6], []byte("LUKS\xba\xbe")) {
		return nil, errors.New("not a LUKS header")
	}
	h := &luksHeader{Version: int(binary.BigEndian.Uint16(bin[6:8]))}
	if h.Version != 2 {
		return h, nil
	}
	size := binary.BigEndian.Uint64(bin[8:16])
	if size <= 4096 || size > 4<<20 {
		return nil, fmt.Errorf("bad LUKS2 header size %d", size)
	}
	area := make([]byte, size-4096)
	if _, err := io.ReadFull(f, area); err != nil {
		return nil, err
	}
	if i := bytes.IndexByte(area, 0); i >= 0 {
		area = area[:i]
	}
	if err := json.Unmarshal(area, h); err != nil {
		return nil, fmt.Errorf("LUKS2 metadata: %w", err)
	}
	return h, nil
}

func (h *luksHeader) apply(v *Volume) {
	if h.Version != 2 {
		v.Format = "luks1"
		v.Unlock = "passphrase"
		return
	}
	v.KeySlots = len(h.KeySlots)
	tpm, tang := false, false
	ids := make([]string, 0, len(h.Tokens))
	for id := range h.Tokens {
		ids = append(ids, id)
	}
	sort.Strings(ids)
	for _, id := range ids {
		t := h.Tokens[id]
		switch t.Type {
		case "systemd-tpm2":
			tpm = true
			v.PCRs = t.PCRs
		case "systemd-recovery":
			v.RecoveryKey = true
		case "clevis":
			pins := clevisPins(t)
			tpm = tpm || pins["tpm2"]
			tang = tang || pins["tang"]
		}
	}
	switch {
	case tpm && tang:
		v.Unlock = "tpm2+tang"
	case tpm:
		v.Unlock = "tpm2"
	case tang:
		v.Unlock = "tang"
	default:
		v.Unlock = "passphrase"
	}
}

// clevisPins decodes the protected header of a Clevis token (base64url
// JSON) and returns the pins it uses, looking inside Shamir (sss) groups.
func clevisPins(t luksToken) map[string]bool {
	out := map[string]bool{}
	if t.JWE == nil {
		return out
	}
	raw, err := base64.RawURLEncoding.DecodeString(strings.TrimRight(t.JWE.Protected, "="))
	if err != nil {
		return out
	}
	var hdr struct {
		Clevis struct {
			Pin string `json:"pin"`
			SSS struct {
				Jwe []string `json:"jwe"`
			} `json:"sss"`
		} `json:"clevis"`
	}
	if json.Unmarshal(raw, &hdr) != nil {
		return out
	}
	out[hdr.Clevis.Pin] = true
	// Shamir groups: each share is a compact JWE whose first part is its
	// own protected header.
	for _, jwe := range hdr.Clevis.SSS.Jwe {
		first, _, _ := strings.Cut(jwe, ".")
		for k := range clevisPins(luksToken{JWE: &struct {
			Protected string `json:"protected"`
		}{first}}) {
			out[k] = true
		}
	}
	return out
}
