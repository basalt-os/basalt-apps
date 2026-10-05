// basalt-security-status: the read-only collector behind the Security and
// Activity app. It runs as a small system service (root, in its own
// SELinux domain, no network, no capabilities) because some of what the
// app shows is readable only by root: the LUKS header (is the disk
// unlocked by the TPM?), snapper's snapshot list, the audit suite results.
// It changes nothing.
//
//	basalt-security-status serve [--socket PATH]   the service
//	basalt-security-status show [--root DIR]      print the status as JSON once
//	basalt-security-status version
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"

	"github.com/basalt-os/basalt-apps/apps/security-activity/helper/internal/server"
	"github.com/basalt-os/basalt-apps/apps/security-activity/helper/internal/status"
)

var version = "dev"

const defaultSocket = "/run/basalt-security-status/status.sock"

func main() {
	log.SetFlags(0)
	if len(os.Args) < 2 {
		usage()
	}
	switch os.Args[1] {
	case "serve":
		fs := flag.NewFlagSet("serve", flag.ExitOnError)
		sock := fs.String("socket", defaultSocket, "socket path")
		root := fs.String("root", "/", "read the system under this directory (tests)")
		_ = fs.Parse(os.Args[2:])
		if err := serve(*sock, *root); err != nil {
			log.Fatalf("basalt-security-status: %v", err)
		}
	case "show":
		fs := flag.NewFlagSet("show", flag.ExitOnError)
		root := fs.String("root", "/", "read the system under this directory (tests)")
		detail := fs.Bool("detail", os.Geteuid() == 0, "include package and failed case lists")
		_ = fs.Parse(os.Args[2:])
		c := status.Collector{Root: *root, Detail: *detail}
		enc := json.NewEncoder(os.Stdout)
		enc.SetIndent("", "  ")
		_ = enc.Encode(c.Collect(context.Background()))
	case "version", "--version":
		fmt.Println(version)
	default:
		usage()
	}
}

func usage() {
	fmt.Fprintln(os.Stderr, "usage: basalt-security-status serve [--socket PATH] | show [--root DIR] [--detail] | version")
	os.Exit(2)
}

func serve(path, root string) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	if err := os.Remove(path); err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	ln, err := net.ListenUnix("unix", &net.UnixAddr{Name: path, Net: "unix"})
	if err != nil {
		return err
	}
	// Every local user may connect; what each gets is decided per peer.
	if err := os.Chmod(path, 0o666); err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stop()
	go func() { <-ctx.Done(); ln.Close() }()
	s := &server.Server{Collector: status.Collector{Root: root}}
	log.Printf("basalt-security-status %s listening on %s", version, path)
	return s.Serve(ctx, ln)
}
