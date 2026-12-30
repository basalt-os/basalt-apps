package status

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// assistantReport writes the system assistant's updates report with a
// check outcome (basalt-assistant internal/updates, field "check").
func assistantReport(f *fixture, state string, at, lastOK time.Time, repos string) {
	ts := func(t time.Time) string {
		if t.IsZero() {
			return ""
		}
		return t.UTC().Format(time.RFC3339)
	}
	f.write(pathAssistantUpdates, []byte(`{"checked":"`+ts(lastOK)+`","updates":[{"name":"x","nevra":"x-1-1.fc44.noarch"}],
		"boot_id":"b","check":{"at":"`+ts(at)+`","state":"`+state+`","notice":true,"repos":[`+repos+`],
		"clock":{"now":"`+ts(now)+`","synced":true},"last_ok":"`+ts(lastOK)+`","offline_limit_hours":168,"transport_limit_hours":48,"future_field":1}}`))
}

// nothingWaiting: the app's own list (from dnf's cache) is empty and new.
func nothingWaiting(t *testing.T) *fixture {
	f := standard(t)
	f.write("var/lib/basalt-security-status/updates.txt", nil)
	return f
}

const (
	repoOK      = `{"id":"basalt","basalt":true,"ok":true},{"id":"fedora","fedora":true,"ok":true},{"id":"updates","fedora":true,"ok":true}`
	repoExpired = `{"id":"basalt","basalt":true,"ok":false,"cause":"signature_expired","lasting":true},{"id":"fedora","fedora":true,"ok":true}`
	repoVendor  = `{"id":"fedora","fedora":true,"ok":true},{"id":"vendor-tools","ok":false,"cause":"unreachable"}`
)

// The app says "current" only when the assistant checked every
// repository within 48 hours; every other outcome says what it is, in
// the words of Settings, Updates.
func TestUpdatesFollowTheAssistantsCheck(t *testing.T) {
	for _, c := range []struct {
		name, state  string
		at, lastOK   time.Time
		repos        string
		want, level  string
		stale        bool
		failed       int
		failedOthers int
	}{
		{"ok, recent", "ok", now.Add(-3 * time.Hour), now.Add(-3 * time.Hour), repoOK, "current", LevelGood, false, 0, 0},
		{"ok, last worked 3 days ago", "ok", now.Add(-72 * time.Hour), now.Add(-72 * time.Hour), repoOK, "stale", LevelAttention, true, 0, 0},
		{"ok, 47 hours", "ok", now.Add(-47 * time.Hour), now.Add(-47 * time.Hour), repoOK, "current", LevelGood, false, 0, 0},
		{"running", "running", now.Add(-2 * time.Minute), now.Add(-20 * time.Hour), repoOK, "checking", LevelInfo, false, 0, 0},
		{"running for too long", "running", now.Add(-time.Hour), now.Add(-20 * time.Hour), repoOK, "incomplete", LevelAttention, false, 0, 0},
		{"incomplete", "incomplete", now.Add(-time.Hour), now.Add(-20 * time.Hour), repoOK, "incomplete", LevelAttention, false, 0, 0},
		{"failed", "failed", now.Add(-time.Hour), now.Add(-30 * time.Hour), repoExpired, "not_checked", LevelAttention, false, 1, 0},
		{"offline", "offline", now.Add(-time.Hour), now.Add(-30 * time.Hour), repoVendor, "offline", LevelInfo, false, 0, 1},
		{"never", "never", time.Time{}, time.Time{}, "", "never", LevelUnknown, true, 0, 0},
		// A newer assistant's outcome this app does not know: never "checked".
		{"unknown outcome", "partly", now.Add(-time.Hour), now.Add(-time.Hour), repoOK, "not_checked", LevelAttention, false, 0, 0},
	} {
		f := nothingWaiting(t)
		assistantReport(f, c.state, c.at, c.lastOK, c.repos)
		u := f.collect(false).Updates
		if u.State != c.want || u.Level != c.level || u.Check == nil {
			t.Errorf("%s: state %s level %s check %+v", c.name, u.State, u.Level, u.Check)
			continue
		}
		if u.Check.Stale != c.stale || len(u.Check.Failed) != c.failed || u.Check.FailedOther != c.failedOthers {
			t.Errorf("%s: check %+v", c.name, u.Check)
		}
	}
}

// Updates waiting stay "available" whatever the check says, and the check
// comes along so the card can say more may be waiting.
func TestAvailableKeepsTheCheck(t *testing.T) {
	f := standard(t)
	assistantReport(f, "failed", now.Add(-time.Hour), now.Add(-30*time.Hour), repoExpired)
	u := f.collect(false).Updates
	if u.State != "available" || u.Count != 2 || u.Check == nil || u.Check.State != "failed" || u.Check.Failed[0].ID != "basalt" ||
		u.Check.Failed[0].Cause != "signature_expired" {
		t.Errorf("updates %+v check %+v", u, u.Check)
	}
}

// A source the person added is counted, never named.
func TestCheckNamesOnlySystemRepositories(t *testing.T) {
	f := nothingWaiting(t)
	assistantReport(f, "offline", now.Add(-time.Hour), now.Add(-30*time.Hour), repoVendor)
	s := f.collect(true)
	b, _ := jsonOf(s)
	if strings.Contains(b, "vendor-tools") {
		t.Errorf("a source the person added is named: %s", b)
	}
}

// An older assistant (no check field, or no report at all): the card says
// what the package list says, as before, but never "up to date" from a
// new list made from old package metadata.
func TestOlderAssistant(t *testing.T) {
	f := nothingWaiting(t)
	f.write(pathAssistantUpdates, []byte(`{"checked":"2026-10-04T09:00:00Z","updates":[]}`))
	u := f.collect(false).Updates
	if u.State != "current" || u.Level != LevelGood || u.Check != nil {
		t.Errorf("older assistant, fresh metadata: %+v", u)
	}
	// The same list, made an hour ago from metadata downloaded ten days ago.
	f.write("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", nil)
	f.mtime("var/cache/libdnf5/fedora-abc/repodata/repomd.xml", now.Add(-10*24*time.Hour))
	u = f.collect(false).Updates
	if u.State != "current" || u.Level != LevelAttention || u.AsOf != now.Add(-10*24*time.Hour).Format(time.RFC3339) {
		t.Errorf("older assistant, old metadata: %+v", u)
	}
	// No metadata at all: not known to be new.
	g := nothingWaiting(t)
	g.remove("var/cache/libdnf5/fedora-abc/repodata/repomd.xml")
	if u := g.collect(false).Updates; u.Level == LevelGood {
		t.Errorf("no metadata, still good: %+v", u)
	}
	// A report that cannot be parsed counts as none.
	h := nothingWaiting(t)
	h.write(pathAssistantUpdates, []byte(`{"check": `))
	if u := h.collect(false).Updates; u.Check != nil || u.State != "current" {
		t.Errorf("broken report: %+v", u)
	}
}

func (f *fixture) remove(rel string) {
	f.t.Helper()
	if err := os.Remove(filepath.Join(f.root, rel)); err != nil {
		f.t.Fatal(err)
	}
}

func jsonOf(v any) (string, error) {
	b, err := json.Marshal(v)
	return string(b), err
}
