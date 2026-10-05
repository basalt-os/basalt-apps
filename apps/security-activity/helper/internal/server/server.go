// Package server answers status requests on a Unix socket: one JSON
// request per line, one JSON reply per line, like basalt-ledger's API.
//
//	{"op":"status"}    the status (collected at most every 30 s)
//	{"op":"refresh"}   collect again now (at most every 5 s)
//	{"op":"ping"}
//
// Every local user may ask; administrators (root and members of wheel)
// also get the lists (failed audit cases, pending package names).
package server

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"log"
	"net"
	"os/user"
	"strconv"
	"sync"
	"syscall"
	"time"

	"github.com/basalt-os/basalt-apps/apps/security-activity/helper/internal/status"
)

// Cache times.
var (
	MaxAge     = 30 * time.Second
	MinRefresh = 5 * time.Second
)

// Server holds the collector and the cached documents (one with the
// lists, one without).
type Server struct {
	Collector status.Collector
	// IsAdmin decides who gets the lists (tests replace it).
	IsAdmin func(uid int) bool

	mu    sync.Mutex
	cache map[bool]cached
}

type cached struct {
	at  time.Time
	doc status.Status
}

// Request is one line.
type Request struct {
	Op string `json:"op"`
}

// Reply is the answer line.
type Reply struct {
	OK     bool           `json:"ok"`
	Error  string         `json:"error,omitempty"`
	Admin  bool           `json:"admin,omitempty"`
	Status *status.Status `json:"status,omitempty"`
}

// Get returns the status for a peer, collecting it when the cache is too old.
func (s *Server) Get(ctx context.Context, admin, force bool) status.Status {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.cache == nil {
		s.cache = map[bool]cached{}
	}
	c, ok := s.cache[admin]
	age := time.Since(c.at)
	if ok && (age < MinRefresh || (!force && age < MaxAge)) {
		return c.doc
	}
	col := s.Collector
	col.Detail = admin
	cctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	doc := col.Collect(cctx)
	s.cache[admin] = cached{at: time.Now(), doc: doc}
	return doc
}

// Handle answers one request.
func (s *Server) Handle(ctx context.Context, uid int, req Request) Reply {
	admin := s.isAdmin(uid)
	switch req.Op {
	case "ping":
		return Reply{OK: true}
	case "status", "refresh":
		doc := s.Get(ctx, admin, req.Op == "refresh")
		return Reply{OK: true, Admin: admin, Status: &doc}
	}
	return Reply{Error: "unknown operation"}
}

func (s *Server) isAdmin(uid int) bool {
	if s.IsAdmin != nil {
		return s.IsAdmin(uid)
	}
	return IsAdmin(uid)
}

// IsAdmin: root, or a member of the wheel group (Fedora's administrators).
func IsAdmin(uid int) bool {
	if uid == 0 {
		return true
	}
	u, err := user.LookupId(strconv.Itoa(uid))
	if err != nil {
		return false
	}
	g, err := user.LookupGroup("wheel")
	if err != nil {
		return false
	}
	ids, err := u.GroupIds()
	if err != nil {
		return false
	}
	for _, id := range ids {
		if id == g.Gid {
			return true
		}
	}
	return false
}

// Serve accepts connections until the listener closes.
func (s *Server) Serve(ctx context.Context, ln *net.UnixListener) error {
	for {
		c, err := ln.AcceptUnix()
		if err != nil {
			if errors.Is(err, net.ErrClosed) {
				return nil
			}
			log.Printf("accept: %v", err)
			time.Sleep(100 * time.Millisecond)
			continue
		}
		go s.serveConn(ctx, c)
	}
}

func (s *Server) serveConn(ctx context.Context, c *net.UnixConn) {
	defer c.Close()
	uid, err := peerUID(c)
	if err != nil {
		return
	}
	br := bufio.NewReaderSize(c, 4096)
	for {
		_ = c.SetDeadline(time.Now().Add(5 * time.Minute))
		line, err := br.ReadSlice('\n')
		if err != nil {
			if errors.Is(err, bufio.ErrBufferFull) {
				b, _ := json.Marshal(Reply{Error: "request too large"})
				_, _ = c.Write(append(b, '\n'))
			}
			return
		}
		var req Request
		var rep Reply
		if err := json.Unmarshal(line, &req); err != nil {
			rep = Reply{Error: "bad request"}
		} else {
			rep = s.Handle(ctx, uid, req)
		}
		b, _ := json.Marshal(rep)
		if _, err := c.Write(append(b, '\n')); err != nil {
			return
		}
	}
}

// peerUID is the kernel's view of the client (SO_PEERCRED).
func peerUID(c *net.UnixConn) (int, error) {
	raw, err := c.SyscallConn()
	if err != nil {
		return 0, err
	}
	var uid = -1
	var cerr error
	if err := raw.Control(func(fd uintptr) {
		cred, err := syscall.GetsockoptUcred(int(fd), syscall.SOL_SOCKET, syscall.SO_PEERCRED)
		if err != nil {
			cerr = err
			return
		}
		uid = int(cred.Uid)
	}); err != nil {
		return 0, err
	}
	return uid, cerr
}
