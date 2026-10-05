package status

import (
	"encoding/xml"
	"os"
	"sort"
	"strconv"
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

// Snapshot is one entry.
type Snapshot struct {
	Number      int    `json:"number"`
	Type        string `json:"type"`
	Date        string `json:"date"`
	Description string `json:"description,omitempty"`
}

type snapperInfo struct {
	Type        string `xml:"type"`
	Num         int    `xml:"num"`
	Date        string `xml:"date"`
	Description string `xml:"description"`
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
		all = append(all, Snapshot{Number: info.Num, Type: info.Type, Date: d, Description: info.Description})
	}
	sort.Slice(all, func(i, j int) bool { return all[i].Number > all[j].Number })
	s.Count = len(all)
	if s.Count == 0 {
		s.State, s.Level = "none", LevelAttention
		return s
	}
	latest := all[0]
	s.Latest = &latest
	if len(all) > 5 {
		all = all[:5]
	}
	s.Recent = all
	s.State, s.Level = "available", LevelGood
	return s
}
