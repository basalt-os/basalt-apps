package status

import (
	"bufio"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// Updates are the package updates waiting to be installed.
type Updates struct {
	Level string `json:"level"`
	// State: current (nothing waiting), available, not_known (no package
	// metadata was downloaded yet, so nothing could be checked: a new
	// installation before its first check, or a computer that never got
	// online), unknown (never listed, or the list could not be made).
	// With the assistant's per
	// repository check also: stale (its last full check is older than
	// CheckFreshFor), checking, incomplete, offline (some sources did not
	// answer, for a passing reason), not_checked (some could not be
	// checked), never.
	State string `json:"state"`
	Count int    `json:"count"`
	// Checked: when the list was last made (from the local package
	// metadata; the check itself uses no network).
	Checked string `json:"checked,omitempty"`
	// Metadata: when the package metadata was last downloaded.
	Metadata string `json:"metadata,omitempty"`
	// LastUpdate: the last time packages were installed or updated.
	LastUpdate string `json:"last_update,omitempty"`
	// Packages (administrators only): name, new version, repository.
	Packages []Package `json:"packages,omitempty"`
	Error    string    `json:"error,omitempty"`
	// AsOf: how old the answer is: the older of the list and the package
	// metadata it was made from (the list is made from the cache, so a
	// new list from old metadata is still old news).
	AsOf string `json:"as_of,omitempty"`
	// Check: the system assistant's last check for updates, repository by
	// repository (basalt-assistant with the per repository check); nil
	// with an assistant that does not write it.
	Check *UpdateCheck `json:"check,omitempty"`
}

// UpdateCheck is the assistant's last check for updates as the app shows
// it: the outcome, when every repository last worked, and which of the
// system's own repositories (Basalt's and Fedora's) could not be checked.
// Sources the person added are counted, never named.
type UpdateCheck struct {
	// State: ok, offline (some could not be checked for a passing
	// reason), failed (a lasting reason), running, incomplete (a check
	// did not finish), never. An outcome this app does not know reads as
	// failed: never as checked.
	State string `json:"state"`
	At    string `json:"at,omitempty"`
	// LastOK: the last check in which every repository worked.
	LastOK string `json:"last_ok,omitempty"`
	// Stale: LastOK is older than CheckFreshFor (or there is none).
	Stale   bool `json:"stale"`
	AgeDays int  `json:"age_days"`
	Notice  bool `json:"notice,omitempty"`
	// Clock: "behind" or "ahead" when the repositories' dates say so.
	Clock string `json:"clock,omitempty"`
	// Failed: the system's own repositories that could not be checked.
	Failed []RepoFailure `json:"failed,omitempty"`
	// FailedOther: other sources that could not be checked.
	FailedOther int `json:"failed_other,omitempty"`
	// Skipped: repositories the check could not run (their names).
	Skipped int `json:"skipped,omitempty"`
}

// RepoFailure is one of the system's repositories that could not be
// checked, and the assistant's cause.
type RepoFailure struct {
	ID    string `json:"id"`
	Cause string `json:"cause,omitempty"`
}

// CheckFreshFor: a check older than this no longer counts as "up to date"
// (the rule of Settings, Updates: the daily check plus one missed day).
const CheckFreshFor = 48 * time.Hour

// checkRunningStale: a "running" check older than this did not finish
// (the assistant's own rule; its unit stops at 15 minutes).
const checkRunningStale = 20 * time.Minute

// pathAssistantUpdates is the outcome of the system assistant's last check
// for updates, as it publishes it for readers without access to its state
// (basalt-assistant: /var/lib/basalt-assistant-published, SELinux type
// basalt_assistant_published_t): the fields "checked" and "check" of its
// updates report, without anything sensitive.
const pathAssistantUpdates = "var/lib/basalt-assistant-published/update-check.json"

// assistantCheck reads the assistant's last check. ok is false when there
// is none to read (an assistant that does not publish it, or none
// installed): the item then says only what the package list says.
func (c *Collector) assistantCheck() (*UpdateCheck, bool) {
	f, err := os.Open(c.p(pathAssistantUpdates))
	if err != nil {
		return nil, false
	}
	defer f.Close()
	var doc struct {
		Checked string `json:"checked"`
		Check   *struct {
			At     string `json:"at"`
			State  string `json:"state"`
			Notice bool   `json:"notice"`
			LastOK string `json:"last_ok"`
			Clock  struct {
				Suspect string `json:"suspect"`
			} `json:"clock"`
			Repos []struct {
				ID     string `json:"id"`
				Basalt bool   `json:"basalt"`
				Fedora bool   `json:"fedora"`
				OK     bool   `json:"ok"`
				Cause  string `json:"cause"`
			} `json:"repos"`
			Skipped int `json:"skipped"`
		} `json:"check"`
	}
	if json.NewDecoder(io.LimitReader(f, 16<<20)).Decode(&doc) != nil || doc.Check == nil {
		return nil, false
	}
	k := doc.Check
	u := &UpdateCheck{State: k.State, At: k.At, Notice: k.Notice, Skipped: k.Skipped}
	switch k.State {
	case "ok", "offline", "failed", "never", "incomplete":
	case "running":
		if t, err := time.Parse(time.RFC3339, k.At); err != nil || c.now().Sub(t) > checkRunningStale {
			u.State = "incomplete"
		}
	default:
		u.State = "failed"
	}
	if k.Clock.Suspect == "behind" || k.Clock.Suspect == "ahead" {
		u.Clock = k.Clock.Suspect
	}
	u.LastOK = k.LastOK
	if u.LastOK == "" {
		u.LastOK = doc.Checked
	}
	u.Stale = true
	if t, err := time.Parse(time.RFC3339, u.LastOK); err == nil {
		age := c.now().Sub(t)
		u.Stale = age > CheckFreshFor
		u.AgeDays = max(0, int(age/(24*time.Hour)))
	}
	for _, r := range k.Repos {
		switch {
		case r.OK:
		case r.Basalt || r.Fedora || r.ID == "*":
			u.Failed = append(u.Failed, RepoFailure{ID: r.ID, Cause: r.Cause})
		default:
			u.FailedOther++
		}
	}
	return u, true
}

// Package is one pending update.
type Package struct {
	Name    string `json:"name"`
	Version string `json:"version"`
	Repo    string `json:"repo"`
}

// staleAfter: a list older than this is not trusted to be current.
const staleAfter = 7 * 24 * time.Hour

var arches = map[string]bool{"noarch": true, "x86_64": true, "aarch64": true, "i686": true, "ppc64le": true, "s390x": true, "riscv64": true}

// The list comes from basalt-security-status-updates.service, which runs
// "dnf5 --cacheonly -q check-upgrade" in dnf's own domain and writes its
// output next to an error file: this helper never runs the package
// manager itself.
func (c *Collector) updates(fail func(string, error)) Updates {
	u := Updates{}
	// The database changes with every transaction (its write-ahead log
	// first): the newest of the two files is the last install or update.
	var last time.Time
	for _, db := range []string{pathRPMDB, pathRPMDBOld} {
		for _, f := range []string{"/rpmdb.sqlite", "/rpmdb.sqlite-wal"} {
			if st, err := os.Stat(c.p(db + f)); err == nil && st.ModTime().After(last) {
				last = st.ModTime()
			}
		}
	}
	if !last.IsZero() {
		u.LastUpdate = last.UTC().Format(time.RFC3339)
	}
	u.Metadata = c.newestMetadata()
	st, err := os.Stat(c.p(pathUpdates))
	if err != nil {
		u.State, u.Level = "unknown", LevelUnknown
		return u
	}
	checked := st.ModTime().UTC()
	u.Checked = checked.Format(time.RFC3339)
	pkgs, err := parseCheckUpgrade(c.p(pathUpdates))
	if err != nil {
		fail("updates", err)
		u.State, u.Level = "unknown", LevelUnknown
		return u
	}
	if len(pkgs) == 0 {
		if msg, _ := readTrim(strings.TrimSuffix(c.p(pathUpdates), ".txt") + ".err"); msg != "" {
			// dnf could not answer (no metadata yet, a broken repository).
			if len(msg) > 300 {
				msg = msg[:300]
			}
			u.State, u.Level, u.Error = "unknown", LevelUnknown, msg
			if u.Metadata == "" || strings.HasPrefix(msg, noMetadataYet) {
				// Nothing was checked: the list file is only the time
				// the unit looked for the metadata, not a check.
				u.State, u.Checked = "not_known", ""
			}
			return u
		}
	}
	u.Count = len(pkgs)
	if c.Detail {
		u.Packages = pkgs
	}
	// The list is made from the package metadata already downloaded: it
	// is as old as that metadata (unknown metadata: not known to be new).
	asOf := checked
	if m, err := time.Parse(time.RFC3339, u.Metadata); err != nil {
		asOf = time.Time{}
	} else if m.Before(asOf) {
		asOf = m
	}
	if !asOf.IsZero() {
		u.AsOf = asOf.Format(time.RFC3339)
	}
	chk, haveCheck := c.assistantCheck()
	u.Check = chk
	switch {
	case u.Count > 0:
		u.State, u.Level = "available", LevelAttention
	case haveCheck:
		// The assistant checked each repository: "current" only when
		// every one of them was checked, recently.
		u.State, u.Level = checkState(chk)
	case asOf.IsZero() || c.now().Sub(asOf) > staleAfter:
		u.State, u.Level = "current", LevelAttention
	default:
		u.State, u.Level = "current", LevelGood
	}
	return u
}

// checkState is the item's state and level, with nothing waiting, from
// the assistant's check: never "current" unless the check worked for
// every repository within CheckFreshFor.
func checkState(k *UpdateCheck) (string, string) {
	switch k.State {
	case "ok":
		if k.Stale {
			return "stale", LevelAttention
		}
		return "current", LevelGood
	case "running":
		return "checking", LevelInfo
	case "incomplete":
		return "incomplete", LevelAttention
	case "offline":
		return "offline", LevelInfo
	case "never":
		return "never", LevelUnknown
	}
	return "not_checked", LevelAttention
}

// noMetadataYet starts the message basalt-security-status-updates.service
// writes when no package metadata was downloaded yet (its ExecCondition).
const noMetadataYet = "Not known yet"

// parseCheckUpgrade reads "name.arch  version-release  repo" lines and
// ignores everything else dnf prints. It stops at the "Obsoleting
// packages" block: those lines pair a package that replaces another under
// a different name with the package it replaces, and neither is a newer
// version of an installed package. The count then follows the same rule
// as the system assistant and the shell (dnf repoquery --upgrades: newer
// versions of installed packages only), so the app never reports updates
// that Settings, Updates does not show.
func parseCheckUpgrade(path string) ([]Package, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var out []Package
	seen := map[string]bool{}
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		if strings.HasPrefix(strings.ToLower(strings.TrimSpace(sc.Text())), "obsoleting packages") {
			break
		}
		fields := strings.Fields(sc.Text())
		if len(fields) != 3 {
			continue
		}
		i := strings.LastIndex(fields[0], ".")
		if i <= 0 || !arches[fields[0][i+1:]] || !strings.ContainsAny(fields[1], "0123456789") {
			continue
		}
		if seen[fields[0]] {
			continue
		}
		seen[fields[0]] = true
		out = append(out, Package{Name: fields[0][:i], Version: fields[1], Repo: fields[2]})
	}
	return out, sc.Err()
}

// newestMetadata is the time of the last successful metadata refresh: the
// newest refresh time over the repositories in dnf's cache.
func (c *Collector) newestMetadata() string {
	var newest time.Time
	for _, dir := range []string{"var/cache/libdnf5", "var/cache/dnf"} {
		repos, _ := filepath.Glob(c.p(dir + "/*/repodata"))
		for _, repodata := range repos {
			if t := repoRefreshed(repodata); t.After(newest) {
				newest = t
			}
		}
	}
	if newest.IsZero() {
		return ""
	}
	return newest.UTC().Format(time.RFC3339)
}

// repoRefreshed is when one repository's metadata was last confirmed
// current. repomd.xml only changes when the repository publishes new
// metadata; when a refresh finds it unchanged, libdnf5 (like libdnf
// before it) touches the cached primary file instead, and that file's
// time is what dnf itself uses as the metadata age. The newest of the two
// is the last successful refresh. Only file times are used: the
// directory is listed, no file is opened.
func repoRefreshed(repodata string) time.Time {
	var newest time.Time
	entries, err := os.ReadDir(repodata)
	if err != nil {
		return newest
	}
	for _, e := range entries {
		name := e.Name()
		if e.IsDir() || !(name == "repomd.xml" || isPrimary(name)) {
			continue
		}
		if info, err := e.Info(); err == nil && info.ModTime().After(newest) {
			newest = info.ModTime()
		}
	}
	return newest
}

// isPrimary matches the cached primary metadata, with or without the
// checksum prefix and in any compression: "<sum>-primary.xml.zst",
// "primary.xml.gz", "<sum>-primary.xml.zck".
func isPrimary(name string) bool {
	if i := strings.LastIndex(name, "-"); i >= 0 {
		name = name[i+1:]
	}
	return strings.HasPrefix(name, "primary.xml")
}
