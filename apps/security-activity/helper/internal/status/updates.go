package status

import (
	"bufio"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// Updates are the package updates waiting to be installed.
type Updates struct {
	Level string `json:"level"`
	// State: current (nothing waiting), available, unknown (never
	// checked, or the check failed).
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
			return u
		}
	}
	u.Count = len(pkgs)
	if c.Detail {
		u.Packages = pkgs
	}
	switch {
	case u.Count > 0:
		u.State, u.Level = "available", LevelAttention
	case c.now().Sub(checked) > staleAfter:
		u.State, u.Level = "current", LevelAttention
	default:
		u.State, u.Level = "current", LevelGood
	}
	return u
}

// parseCheckUpgrade reads "name.arch  version-release  repo" lines and
// ignores everything else dnf prints.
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
