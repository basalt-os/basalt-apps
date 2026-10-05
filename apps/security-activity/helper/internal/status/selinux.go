package status

import (
	"bufio"
	"errors"
	"io/fs"
	"os"
	"strings"
)

// SELinux is the mandatory access control state.
type SELinux struct {
	Level string `json:"level"`
	// Mode now: enforcing, permissive or disabled.
	Mode string `json:"mode"`
	// Mode configured for the next boot (/etc/selinux/config).
	Configured string `json:"configured,omitempty"`
	Policy     string `json:"policy,omitempty"`
}

func (c *Collector) selinux(fail func(string, error)) SELinux {
	var s SELinux
	cfg, typ, err := readSELinuxConfig(c.p(pathSELinuxConfig))
	if err == nil {
		s.Configured, s.Policy = cfg, typ
	}
	v, err := readTrim(c.p(pathSELinuxFS + "/enforce"))
	switch {
	case errors.Is(err, fs.ErrNotExist):
		s.Mode = "disabled"
	case err != nil:
		fail("selinux", err)
		s.Mode, s.Level = "unknown", LevelUnknown
		return s
	case v == "1":
		s.Mode = "enforcing"
	default:
		s.Mode = "permissive"
	}
	switch {
	case s.Mode == "enforcing" && (s.Configured == "" || s.Configured == "enforcing"):
		s.Level = LevelGood
	case s.Mode == "enforcing":
		// Enforcing now, but the next boot will not be.
		s.Level = LevelAttention
	default:
		s.Level = LevelProblem
	}
	return s
}

func readSELinuxConfig(path string) (mode, typ string, err error) {
	f, err := os.Open(path)
	if err != nil {
		return "", "", err
	}
	defer f.Close()
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if k, v, ok := strings.Cut(line, "="); ok {
			v = strings.Trim(strings.TrimSpace(v), `"`)
			switch strings.TrimSpace(k) {
			case "SELINUX":
				mode = strings.ToLower(v)
			case "SELINUXTYPE":
				typ = v
			}
		}
	}
	return mode, typ, sc.Err()
}

func readTrim(path string) (string, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(string(b)), nil
}
