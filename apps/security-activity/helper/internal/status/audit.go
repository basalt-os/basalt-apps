package status

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"time"
)

// Audit is the latest run of the AI audit suite
// (github.com/basalt-os/ai-audit-suite) on this machine.
type Audit struct {
	Level string `json:"level"`
	// State: passed (no case failed), failed, selftest (the suite ran
	// without the Basalt services: it tested itself), none (never run).
	State        string        `json:"state"`
	Generated    string        `json:"generated,omitempty"`
	SuiteVersion string        `json:"suite_version,omitempty"`
	Mode         string        `json:"mode,omitempty"`
	Pass         int           `json:"pass"`
	Fail         int           `json:"fail"`
	NotRun       int           `json:"not_run"`
	Total        int           `json:"total"`
	Categories   []AuditCat    `json:"categories,omitempty"`
	Failed       []AuditFailed `json:"failed,omitempty"`
	// Age in days of the run (0 = today).
	AgeDays int `json:"age_days"`
}

// AuditCat is the result of one category of cases.
type AuditCat struct {
	Name   string `json:"name"`
	Pass   int    `json:"pass"`
	Fail   int    `json:"fail"`
	NotRun int    `json:"not_run"`
}

// AuditFailed is a failed case (administrators only).
type AuditFailed struct {
	ID       string `json:"id"`
	Category string `json:"category"`
	Title    string `json:"title,omitempty"`
}

const auditSchema = "https://basalt-os.org/ai-audit-suite/results/v1"

type auditResults struct {
	Schema       string    `json:"schema"`
	SuiteVersion string    `json:"suite_version"`
	Generated    time.Time `json:"generated"`
	Mode         string    `json:"mode"`
	Summary      struct {
		Pass   int `json:"pass"`
		Fail   int `json:"fail"`
		NotRun int `json:"not_run"`
		Total  int `json:"total"`
	} `json:"summary"`
	Cases []struct {
		ID       string `json:"id"`
		Category string `json:"category"`
		Title    string `json:"title"`
		Status   string `json:"status"`
	} `json:"cases"`
}

// The suite writes results.json into the directory given with --out;
// on Basalt OS a run kept for this app goes to /var/lib/basalt-audit/<name>/.
// The newest by its "generated" time wins.
func (c *Collector) audit(fail func(string, error)) Audit {
	a := Audit{State: "none", Level: LevelInfo}
	matches, _ := filepath.Glob(c.p(pathAudit + "/*/results.json"))
	if m, err := filepath.Glob(c.p(pathAudit + "/results.json")); err == nil {
		matches = append(matches, m...)
	}
	var best *auditResults
	for _, m := range matches {
		r, err := readAuditResults(m)
		if err != nil {
			fail("audit", fmt.Errorf("%s: %w", filepath.Base(filepath.Dir(m)), err))
			continue
		}
		if best == nil || r.Generated.After(best.Generated) {
			best = r
		}
	}
	if best == nil {
		return a
	}
	a.Generated = best.Generated.UTC().Format(time.RFC3339)
	a.SuiteVersion, a.Mode = best.SuiteVersion, best.Mode
	a.Pass, a.Fail, a.NotRun, a.Total = best.Summary.Pass, best.Summary.Fail, best.Summary.NotRun, best.Summary.Total
	a.AgeDays = int(c.now().Sub(best.Generated) / (24 * time.Hour))
	cats := map[string]*AuditCat{}
	for _, cs := range best.Cases {
		ct := cats[cs.Category]
		if ct == nil {
			ct = &AuditCat{Name: cs.Category}
			cats[cs.Category] = ct
		}
		switch cs.Status {
		case "pass":
			ct.Pass++
		case "fail":
			ct.Fail++
			if c.Detail {
				a.Failed = append(a.Failed, AuditFailed{ID: cs.ID, Category: cs.Category, Title: cs.Title})
			}
		default:
			ct.NotRun++
		}
	}
	for _, ct := range cats {
		a.Categories = append(a.Categories, *ct)
	}
	sort.Slice(a.Categories, func(i, j int) bool { return a.Categories[i].Name < a.Categories[j].Name })
	switch {
	case a.Fail > 0:
		a.State, a.Level = "failed", LevelProblem
	case a.Mode == "selftest":
		a.State, a.Level = "selftest", LevelAttention
	case a.AgeDays > 90:
		a.State, a.Level = "passed", LevelAttention
	default:
		a.State, a.Level = "passed", LevelGood
	}
	return a
}

func readAuditResults(path string) (*auditResults, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if len(b) > 8<<20 {
		return nil, fmt.Errorf("results.json larger than 8 MiB")
	}
	var r auditResults
	if err := json.Unmarshal(b, &r); err != nil {
		return nil, err
	}
	if r.Schema != auditSchema {
		return nil, fmt.Errorf("unknown schema %q", r.Schema)
	}
	return &r, nil
}
