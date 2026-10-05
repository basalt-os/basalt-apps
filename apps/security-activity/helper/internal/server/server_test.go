package server

import (
	"bufio"
	"context"
	"encoding/json"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/basalt-os/basalt-apps/apps/security-activity/helper/internal/status"
)

func fixtureRoot(t *testing.T) string {
	root := t.TempDir()
	write := func(rel, data string) {
		p := filepath.Join(root, rel)
		_ = os.MkdirAll(filepath.Dir(p), 0o755)
		if err := os.WriteFile(p, []byte(data), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write("sys/fs/selinux/enforce", "1")
	write("proc/self/mountinfo", "23 1 252:3 / / rw - ext4 /dev/vda3 rw\n")
	write("var/lib/basalt-security-status/updates.txt", "kernel.x86_64  7.2.9-200.fc44  updates\n")
	return root
}

func TestCacheAndDetail(t *testing.T) {
	s := &Server{Collector: status.Collector{Root: fixtureRoot(t)}, IsAdmin: func(uid int) bool { return uid == 0 }}
	ctx := context.Background()
	r := s.Handle(ctx, 1000, Request{Op: "status"})
	if !r.OK || r.Admin || r.Status == nil || r.Status.Updates.Count != 1 || r.Status.Updates.Packages != nil {
		t.Fatalf("user reply %+v", r)
	}
	first := r.Status.Generated
	r = s.Handle(ctx, 0, Request{Op: "status"})
	if !r.Admin || len(r.Status.Updates.Packages) != 1 {
		t.Fatalf("admin reply %+v", r.Status.Updates)
	}
	// Cached for the user: same document.
	if r := s.Handle(ctx, 1000, Request{Op: "refresh"}); r.Status.Generated != first {
		t.Errorf("refresh within MinRefresh collected again")
	}
	if r := s.Handle(ctx, 1000, Request{Op: "delete"}); r.OK || r.Error == "" {
		t.Errorf("unknown op accepted: %+v", r)
	}
}

func TestSocket(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "s.sock")
	ln, err := net.ListenUnix("unix", &net.UnixAddr{Name: path, Net: "unix"})
	if err != nil {
		t.Fatal(err)
	}
	s := &Server{Collector: status.Collector{Root: fixtureRoot(t)}, IsAdmin: func(int) bool { return false }}
	go func() { _ = s.Serve(context.Background(), ln) }()
	defer ln.Close()
	c, err := net.Dial("unix", path)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(10 * time.Second))
	br := bufio.NewReader(c)
	for _, req := range []string{`{"op":"ping"}`, `{"op":"status"}`, `not json`} {
		if _, err := c.Write([]byte(req + "\n")); err != nil {
			t.Fatal(err)
		}
		line, err := br.ReadBytes('\n')
		if err != nil {
			t.Fatal(err)
		}
		var r Reply
		if err := json.Unmarshal(line, &r); err != nil {
			t.Fatal(err)
		}
		switch req {
		case `not json`:
			if r.OK || r.Error != "bad request" {
				t.Errorf("bad request answered %+v", r)
			}
		case `{"op":"status"}`:
			if !r.OK || r.Status == nil || r.Status.SELinux.Mode != "enforcing" {
				t.Errorf("status %+v", r)
			}
		default:
			if !r.OK {
				t.Errorf("ping %+v", r)
			}
		}
	}
}
