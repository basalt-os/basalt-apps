// Package status collects the security state of a Basalt OS machine for
// the Security and Activity app: SELinux, Secure Boot and its keys, the
// TPM and disk unlock, disk encryption, updates, the latest audit suite
// run and snapshots.
//
// Everything is read, nothing is changed. Values are machine-readable
// (English identifiers); the app turns them into sentences in the
// person's language. Each item carries a level computed here, so the
// rules that decide "good" or "needs attention" are tested in one place.
package status

import (
	"context"
	"path/filepath"
	"sync"
	"time"
)

// Version of the status document.
const Version = 1

// Levels of an item, from best to worst. Unknown means the helper could
// not tell (missing tool, unreadable source); it is never shown as good.
const (
	LevelGood      = "good"
	LevelInfo      = "info"
	LevelAttention = "attention"
	LevelProblem   = "problem"
	LevelUnknown   = "unknown"
)

// Status is the whole document.
type Status struct {
	V          int        `json:"v"`
	Generated  string     `json:"generated"`
	Host       string     `json:"host,omitempty"`
	SELinux    SELinux    `json:"selinux"`
	SecureBoot SecureBoot `json:"secure_boot"`
	TPM        TPM        `json:"tpm"`
	Encryption Encryption `json:"encryption"`
	Updates    Updates    `json:"updates"`
	Audit      Audit      `json:"audit"`
	Snapshots  Snapshots  `json:"snapshots"`
	// Accepted are the warnings an administrator accepted, by item id.
	Accepted map[string]AcceptedRisk `json:"accepted,omitempty"`
	Errors   []ItemError             `json:"errors,omitempty"`
}

// ItemError says why an item is unknown (English, for logs and bug reports).
type ItemError struct {
	Item  string `json:"item"`
	Error string `json:"error"`
}

// Collector reads the machine. Root is a path prefix for every file it
// reads (tests point it at a fixture tree; "/" on a real system).
type Collector struct {
	Root string
	// Now is the clock (tests set it).
	Now func() time.Time
	// Detail adds the lists a non-administrator does not get (failed
	// audit cases, package names).
	Detail bool
}

// Paths read by the collector, relative to Root.
const (
	pathSELinuxFS     = "sys/fs/selinux"
	pathSELinuxConfig = "etc/selinux/config"
	pathEFIVars       = "sys/firmware/efi/efivars"
	pathEFI           = "sys/firmware/efi"
	pathMokVars       = "sys/firmware/efi/mok-variables"
	pathLockdown      = "sys/kernel/security/lockdown"
	pathSigEnforce    = "sys/module/module/parameters/sig_enforce"
	pathBasaltCA      = "usr/share/basalt/secureboot/basalt-module-ca.der"
	pathTPMClass      = "sys/class/tpm"
	pathMountInfo     = "proc/self/mountinfo"
	pathSysBlock      = "sys/class/block"
	pathDev           = "dev"
	// The rpm database: /usr/lib/sysimage/rpm since Fedora 36, /var/lib/rpm before.
	pathRPMDB         = "usr/lib/sysimage/rpm"
	pathRPMDBOld      = "var/lib/rpm"
	pathUpdates       = "var/lib/basalt-security-status/updates.txt"
	pathAudit         = "var/lib/basalt-audit"
	pathSnapshots     = ".snapshots"
	pathSnapperConfig = "etc/snapper/configs/root"
	pathHostname      = "proc/sys/kernel/hostname"
)

func (c *Collector) p(rel string) string { return filepath.Join(c.Root, rel) }

func (c *Collector) now() time.Time {
	if c.Now != nil {
		return c.Now().UTC()
	}
	return time.Now().UTC()
}

// Collect reads every item. Items are independent: one that fails is
// reported as unknown with its error, the others still come back.
func (c *Collector) Collect(ctx context.Context) Status {
	s := Status{V: Version, Generated: c.now().Format(time.RFC3339)}
	if h, err := readTrim(c.p(pathHostname)); err == nil {
		s.Host = h
	}
	var mu sync.Mutex
	fail := func(item string, err error) {
		mu.Lock()
		s.Errors = append(s.Errors, ItemError{Item: item, Error: err.Error()})
		mu.Unlock()
	}
	var wg sync.WaitGroup
	run := func(f func()) {
		wg.Add(1)
		go func() { defer wg.Done(); f() }()
	}
	run(func() { s.SELinux = c.selinux(fail) })
	run(func() { s.SecureBoot = c.secureBoot(fail) })
	run(func() {
		s.Encryption, s.TPM = c.diskAndTPM(fail)
	})
	run(func() { s.Updates = c.updates(fail) })
	run(func() { s.Audit = c.audit(fail) })
	run(func() { s.Snapshots = c.snapshots(fail) })
	run(func() { s.Accepted = c.accepted(fail) })
	done := make(chan struct{})
	go func() { wg.Wait(); close(done) }()
	select {
	case <-done:
	case <-ctx.Done():
		// A slow source (a hung block device) must not hang the app; the
		// items still missing stay at their zero value, marked unknown.
		mu.Lock()
		s.Errors = append(s.Errors, ItemError{Item: "collect", Error: "timed out"})
		mu.Unlock()
		<-done
	}
	return s
}
