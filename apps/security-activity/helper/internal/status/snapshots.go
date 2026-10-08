package status

import (
	"encoding/xml"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

// Snapshots are the copies of the system kept by snapper (ADR 0006): one
// before and after every package change, and at boot.
type Snapshots struct {
	Level string `json:"level"`
	// State: available, none (configured, no snapshot yet), not_configured.
	State  string    `json:"state"`
	Count  int       `json:"count"`
	Latest *Snapshot `json:"latest,omitempty"`
	// Recent: the newest few, newest first.
	Recent []Snapshot `json:"recent,omitempty"`
}

// Snapshot is one entry. A package change takes two snapshots (pre and
// post) with the same description; Recent shows them as one entry (Number
// the pre snapshot, Post the post one).
type Snapshot struct {
	Number      int    `json:"number"`
	Post        int    `json:"post,omitempty"`
	Type        string `json:"type"`
	Date        string `json:"date"`
	Description string `json:"description,omitempty"`
	// Change is what the snapshot was taken around, read from the
	// description (the dnf command line, a Basalt apply), for a sentence
	// in the person's language; nil when the description is free text.
	Change *Change `json:"change,omitempty"`
}

// Change is a package transaction or an assistant change.
type Change struct {
	// Action: install, remove, upgrade, downgrade, reinstall, mark,
	// distro-sync, offline, apply (a Basalt assistant proposal), other dnf.
	Action string `json:"action"`
	// Packages: the first few names given (not the dependencies).
	Packages []string `json:"packages,omitempty"`
	// Count: how many names were given (Packages holds at most 3).
	Count int `json:"count"`
	// Proposal: the assistant proposal of an apply.
	Proposal string `json:"proposal,omitempty"`
}

type snapperInfo struct {
	Type        string `xml:"type"`
	Num         int    `xml:"num"`
	PreNum      int    `xml:"pre_num"`
	Date        string `xml:"date"`
	Description string `xml:"description"`
}

var (
	reApplyDesc = regexp.MustCompile(`^basalt apply (p-[0-9a-f]{6})\b`)
	reDnfExe    = regexp.MustCompile(`^(/usr/bin/)?(dnf|dnf5|dnf-3|yum)$`)
	rePkgName   = regexp.MustCompile(`^[A-Za-z0-9@][A-Za-z0-9_.+:@/*-]{0,200}$`)
	dnfVerbs    = map[string]string{"install": "install", "in": "install", "remove": "remove", "rm": "remove", "erase": "remove",
		"upgrade": "upgrade", "update": "upgrade", "up": "upgrade", "downgrade": "downgrade", "reinstall": "reinstall",
		"mark": "mark", "distro-sync": "distro-sync", "dsync": "distro-sync", "offline": "offline", "swap": "swap"}
)

// parseChange reads a snapshot description: the command line of the dnf
// transaction (basalt-snapshot-dnf, cut at 200 characters) or the
// assistant's "basalt apply ID".
func parseChange(desc string) *Change {
	if m := reApplyDesc.FindStringSubmatch(desc); m != nil {
		return &Change{Action: "apply", Proposal: m[1]}
	}
	f := strings.Fields(desc)
	// "python3 /usr/bin/dnf ..." (dnf 4) reads like "dnf ...".
	if len(f) > 1 && strings.HasPrefix(filepath.Base(f[0]), "python") {
		f = f[1:]
	}
	if len(f) == 0 || !reDnfExe.MatchString(f[0]) {
		return nil
	}
	c := &Change{}
	for _, w := range f[1:] {
		if strings.HasPrefix(w, "-") {
			continue
		}
		if c.Action == "" {
			v, ok := dnfVerbs[w]
			if !ok {
				return &Change{Action: "other"}
			}
			c.Action = v
			continue
		}
		// "mark user|dependency|group NAMES": the kind is not a package.
		if c.Action == "mark" && c.Count == 0 && len(c.Packages) == 0 && (w == "user" || w == "dependency" || w == "group" || w == "install" || w == "remove") {
			continue
		}
		if !rePkgName.MatchString(w) {
			continue
		}
		c.Count++
		if len(c.Packages) < 3 {
			c.Packages = append(c.Packages, w)
		}
	}
	if c.Action == "" {
		c.Action = "other"
	}
	return c
}

// pairChanges merges each post snapshot into its pre snapshot (newest
// first in, newest first out).
func pairChanges(all []Snapshot, pre map[int]int) []Snapshot {
	posts := map[int]Snapshot{} // pre number -> its post
	for _, s := range all {
		if s.Type == "post" && pre[s.Number] > 0 {
			posts[pre[s.Number]] = s
		}
	}
	have := map[int]bool{}
	for _, s := range all {
		have[s.Number] = true
	}
	var out []Snapshot
	for _, s := range all {
		if s.Type == "post" && have[pre[s.Number]] {
			continue // shown with its pre snapshot
		}
		if p, ok := posts[s.Number]; ok && s.Type == "pre" {
			s.Post = p.Number
		}
		out = append(out, s)
	}
	return out
}

func (c *Collector) snapshots(fail func(string, error)) Snapshots {
	s := Snapshots{}
	if _, err := os.Stat(c.p(pathSnapperConfig)); err != nil {
		s.State, s.Level = "not_configured", LevelProblem
		return s
	}
	ents, err := os.ReadDir(c.p(pathSnapshots))
	if err != nil {
		fail("snapshots", err)
		s.State, s.Level = "unknown", LevelUnknown
		return s
	}
	var all []Snapshot
	preOf := map[int]int{}
	for _, e := range ents {
		n, err := strconv.Atoi(e.Name())
		if err != nil || n == 0 {
			continue
		}
		b, err := os.ReadFile(c.p(pathSnapshots + "/" + e.Name() + "/info.xml"))
		if err != nil || len(b) > 1<<20 {
			continue
		}
		var info snapperInfo
		if xml.Unmarshal(b, &info) != nil {
			continue
		}
		d := info.Date
		if t, err := time.Parse("2006-01-02 15:04:05", info.Date); err == nil {
			d = t.UTC().Format(time.RFC3339)
		}
		all = append(all, Snapshot{Number: info.Num, Type: info.Type, Date: d, Description: info.Description, Change: parseChange(info.Description)})
		if info.Type == "post" && info.PreNum > 0 {
			preOf[info.Num] = info.PreNum
		}
	}
	sort.Slice(all, func(i, j int) bool { return all[i].Number > all[j].Number })
	s.Count = len(all)
	if s.Count == 0 {
		s.State, s.Level = "none", LevelAttention
		return s
	}
	latest := all[0]
	s.Latest = &latest
	recent := pairChanges(all, preOf)
	if len(recent) > 5 {
		recent = recent[:5]
	}
	s.Recent = recent
	s.State, s.Level = "available", LevelGood
	return s
}
