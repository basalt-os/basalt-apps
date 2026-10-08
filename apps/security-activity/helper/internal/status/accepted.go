package status

import (
	"encoding/json"
	"errors"
	"os"
	"regexp"
	"time"
)

// AcceptedRisk is a warning an administrator accepted ("I accept this
// risk" in the app). The assistant's executor writes the file after the
// approval gate allowed a risk.accept; this service only reads it.
type AcceptedRisk struct {
	By string `json:"by"`
	At string `json:"at"`
}

const pathAccepted = "etc/basalt/security/accepted-risks.json"

// The items whose risk may be accepted (the assistant refuses others);
// anything else in the file is ignored.
var acceptable = map[string]bool{"encryption": true, "secure_boot": true, "tpm": true, "audit": true, "ledger": true}

var reAcceptedBy = regexp.MustCompile(`^[a-z_][a-z0-9_.-]{0,31}\$?$`)

// accepted reads the accepted risks; a missing file is none.
func (c *Collector) accepted(fail func(string, error)) map[string]AcceptedRisk {
	b, err := os.ReadFile(c.p(pathAccepted))
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err == nil && len(b) > 64<<10 {
		err = errors.New("file too large")
	}
	if err != nil {
		fail("accepted", err)
		return nil
	}
	var f struct {
		Risks map[string]struct {
			By string    `json:"by"`
			At time.Time `json:"at"`
		} `json:"risks"`
	}
	if err := json.Unmarshal(b, &f); err != nil {
		fail("accepted", err)
		return nil
	}
	out := map[string]AcceptedRisk{}
	for k, v := range f.Risks {
		if acceptable[k] && reAcceptedBy.MatchString(v.By) && !v.At.IsZero() {
			out[k] = AcceptedRisk{By: v.By, At: v.At.UTC().Format(time.RFC3339)}
		}
	}
	if len(out) == 0 {
		return nil
	}
	return out
}
