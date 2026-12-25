package vm

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"net"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/SelfHold/postern/core/hosts"
)

type fakeHosts map[string]hosts.Host

func (f fakeHosts) Get(id string) (hosts.Host, error) {
	if h, ok := f[id]; ok {
		return h, nil
	}
	return hosts.Host{}, hosts.ErrNotFound
}

func newManager(t *testing.T, hs fakeHosts) (*Manager, string) {
	t.Helper()
	dir := t.TempDir()
	// Unix socket paths are short: keep the runtime dir under /tmp.
	run, err := os.MkdirTemp("", "pvm")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { os.RemoveAll(run) })
	m, err := Open(dir, run, hs, nil)
	if err != nil {
		t.Fatal(err)
	}
	return m, dir
}

func disk(t *testing.T) string {
	t.Helper()
	p := filepath.Join(t.TempDir(), "disk.qcow2")
	if err := os.WriteFile(p, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	return p
}

var rdpHost = hosts.Host{ID: "h1", Protocol: hosts.ProtocolRDP, Name: "keep", Address: "127.0.0.1", Port: 3390}

func TestSaveValidatesAndPersists(t *testing.T) {
	hs := fakeHosts{
		"h1":  rdpHost,
		"ssh": {ID: "ssh", Name: "web", Address: "127.0.0.1"},
		"far": {ID: "far", Protocol: hosts.ProtocolRDP, Name: "far", Address: "10.0.0.5"},
	}
	m, dir := newManager(t, hs)
	d := disk(t)
	for name, tc := range map[string]struct {
		id  string
		cfg Config
	}{
		"ssh host":      {"ssh", Config{Disk: d}},
		"remote addr":   {"far", Config{Disk: d}},
		"no disk":       {"h1", Config{}},
		"missing disk":  {"h1", Config{Disk: "/nonexistent/disk.qcow2"}},
		"relative path": {"h1", Config{Disk: "disk.qcow2"}},
		"tiny memory":   {"h1", Config{Disk: d, MemoryMiB: 64}},
		"unknown host":  {"nope", Config{Disk: d}},
	} {
		if _, err := m.Save(context.Background(), tc.id, tc.cfg, nil); err == nil {
			t.Errorf("%s: saved", name)
		}
	}
	st, err := m.Save(context.Background(), "h1", Config{Disk: " " + d + " ", Share: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if st.State != Stopped || st.Config.Disk != d || st.Config.MemoryMiB != DefaultMemoryMiB || st.Config.Key == "" {
		t.Fatalf("status %+v", st)
	}
	key := st.Config.Key
	// Saving again keeps the key; reopening reads it back.
	if st, _ = m.Save(context.Background(), "h1", Config{Disk: d, CPUs: 4}, nil); st.Config.Key != key {
		t.Fatalf("key changed: %s -> %s", key, st.Config.Key)
	}
	fi, err := os.Stat(filepath.Join(dir, "vms.json"))
	if err != nil || fi.Mode().Perm() != 0o600 {
		t.Fatalf("vms.json: %v %v", fi, err)
	}
	m2, err := Open(dir, m.run, hs, nil)
	if err != nil {
		t.Fatal(err)
	}
	if st, ok := m2.Status(context.Background(), "h1"); !ok || st.Config.CPUs != 4 || st.Config.Key != key {
		t.Fatalf("reopened: %+v %v", st, ok)
	}
}

func TestRekeyAndRemove(t *testing.T) {
	hs := fakeHosts{"h1": rdpHost}
	m, _ := newManager(t, hs)
	if _, err := m.Save(context.Background(), "h1", Config{Disk: disk(t)}, nil); err != nil {
		t.Fatal(err)
	}
	m.Rekey("h1", "h2")
	hs["h2"] = hs["h1"]
	delete(hs, "h1")
	if _, ok := m.Status(context.Background(), "h2"); !ok {
		t.Fatal("not moved to h2")
	}
	if got := m.List(context.Background()); len(got) != 1 || got[0].HostID != "h2" {
		t.Fatalf("list %+v", got)
	}
	if err := m.Remove("h2"); err != nil {
		t.Fatal(err)
	}
	if _, ok := m.Status(context.Background(), "h2"); ok {
		t.Fatal("still there")
	}
}

func TestArgs(t *testing.T) {
	l := launch{
		Name: "keep, test", Key: "k1", Port: 3390,
		Config: Config{Disk: "/vm/a,b.qcow2", MemoryMiB: 6144, CPUs: 4, GuestPort: 3389, ExtraArgs: "-usb  -device usb-tablet"},
		Code:   "/fw/code.fd", Vars: "/vm/vars.fd", Share: "/x/share", Socket: "/run/k1/qmp.sock", PidFile: "/run/k1/qemu.pid",
	}
	got := strings.Join(l.args(), " ")
	for _, want := range []string{
		"-name keep,, test,process=postern-vm-k1",
		"-accel kvm -cpu host -m 6144 -smp 4",
		"-drive if=pflash,format=raw,readonly=on,file=/fw/code.fd -drive if=pflash,format=raw,file=/vm/vars.fd",
		"-drive file=/vm/a,,b.qcow2,if=virtio,format=qcow2",
		"hostfwd=tcp:127.0.0.1:3390-:3389",
		"-virtfs local,path=/x/share,mount_tag=postern,security_model=none",
		"-device virtio-vga -display none",
		"-qmp unix:/run/k1/qmp.sock,server=on,wait=off -pidfile /run/k1/qemu.pid -daemonize -usb -device usb-tablet",
	} {
		if !strings.Contains(got, want) {
			t.Errorf("missing %q in\n%s", want, got)
		}
	}
	l.Config.Window, l.Code, l.Share = true, "", ""
	a := l.args()
	if !slices.Contains(a, "gtk,gl=on") || slices.Contains(a, "-virtfs") || strings.Contains(strings.Join(a, " "), "pflash") {
		t.Fatalf("window/BIOS args: %v", a)
	}
	if diskFormat("/a/disk.img") != "raw" {
		t.Fatal("raw format")
	}
}

// fakeQEMU answers QMP on the VM's socket like QEMU does.
type fakeQEMU struct {
	mu     sync.Mutex
	status string
	got    []string
	lis    net.Listener
}

func startFake(t *testing.T, path, status string) *fakeQEMU {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		t.Fatal(err)
	}
	lis, err := net.Listen("unix", path)
	if err != nil {
		t.Fatal(err)
	}
	f := &fakeQEMU{status: status, lis: lis}
	t.Cleanup(f.close)
	go func() {
		for {
			c, err := lis.Accept()
			if err != nil {
				return
			}
			go f.serve(c)
		}
	}()
	return f
}

func (f *fakeQEMU) close() { f.lis.Close() }

func (f *fakeQEMU) serve(c net.Conn) {
	defer c.Close()
	w := json.NewEncoder(c)
	w.Encode(map[string]any{"QMP": map[string]any{"version": map[string]any{}}})
	r := bufio.NewScanner(c)
	for r.Scan() {
		var req struct{ Execute string }
		json.Unmarshal(r.Bytes(), &req)
		f.mu.Lock()
		f.got = append(f.got, req.Execute)
		st := f.status
		f.mu.Unlock()
		// An event first, as QEMU may send one at any time.
		w.Encode(map[string]any{"event": "NIC_RX_FILTER_CHANGED"})
		switch req.Execute {
		case "query-status":
			w.Encode(map[string]any{"return": map[string]any{"status": st, "running": st == "running"}})
		case "bogus":
			w.Encode(map[string]any{"error": map[string]any{"class": "CommandNotFound", "desc": "The command bogus has not been found"}})
		case "quit":
			w.Encode(map[string]any{"return": map[string]any{}})
			f.close()
			return
		default:
			w.Encode(map[string]any{"return": map[string]any{}})
		}
	}
}

func (f *fakeQEMU) commands() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.got)
}

func TestStateAndStop(t *testing.T) {
	m, _ := newManager(t, fakeHosts{"h1": rdpHost})
	st, err := m.Save(context.Background(), "h1", Config{Disk: disk(t)}, nil)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	changes := 0
	m.OnChange(func() { changes++ })
	// Stopping a stopped VM is a no-op.
	if err := m.Stop(ctx, "h1", false); err != nil {
		t.Fatal(err)
	}
	q := startFake(t, m.socket(st.Config.Key), "running")
	if st, _ := m.Status(ctx, "h1"); st.State != Running {
		t.Fatalf("state %v", st.State)
	}
	if err := m.Stop(ctx, "h1", false); err != nil {
		t.Fatal(err)
	}
	if st, _ := m.Status(ctx, "h1"); st.State != Stopping {
		t.Fatalf("after powerdown: %v", st.State)
	}
	if !slices.Contains(q.commands(), "system_powerdown") {
		t.Fatalf("commands %v", q.commands())
	}
	if err := m.Remove("h1"); !errors.Is(err, ErrRunning) {
		t.Fatalf("remove while running: %v", err)
	}
	if err := m.Stop(ctx, "h1", true); err != nil {
		t.Fatal(err)
	}
	if !slices.Contains(q.commands(), "quit") {
		t.Fatalf("commands %v", q.commands())
	}
	if st, _ := m.Status(ctx, "h1"); st.State != Stopped {
		t.Fatalf("after quit: %v", st.State)
	}
	if changes == 0 {
		t.Fatal("no change reported")
	}
}

func TestQMPError(t *testing.T) {
	path := filepath.Join(t.TempDir(), "q.sock")
	if len(path) > 100 {
		t.Skip("temp dir too deep for a unix socket")
	}
	startFake(t, path, "paused")
	q, err := dialQMP(context.Background(), path)
	if err != nil {
		t.Fatal(err)
	}
	defer q.Close()
	if err := q.Do("bogus", nil, nil); err == nil || !strings.Contains(err.Error(), "bogus") {
		t.Fatalf("error %v", err)
	}
	var r struct{ Status string }
	if err := q.Do("query-status", nil, &r); err != nil || r.Status != "paused" {
		t.Fatalf("%v %+v", err, r)
	}
}

func TestProbeRDP(t *testing.T) {
	ctx := context.Background()
	serve := func(answer bool) string {
		lis, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { lis.Close() })
		go func() {
			for {
				c, err := lis.Accept()
				if err != nil {
					return
				}
				buf := make([]byte, len(connectionRequest))
				c.Read(buf)
				if answer {
					// Connection Confirm with a negotiation response (TLS).
					c.Write([]byte{0x03, 0x00, 0x00, 0x13, 0x0e, 0xd0, 0, 0, 0x12, 0x34, 0, 0x02, 0x00, 0x08, 0x00, 0x01, 0, 0, 0})
				}
				c.Close() // as QEMU's user network does when the guest has no listener
			}
		}()
		return lis.Addr().String()
	}
	if !ProbeRDP(ctx, serve(true), time.Second) {
		t.Fatal("server not seen")
	}
	if ProbeRDP(ctx, serve(false), time.Second) {
		t.Fatal("closed connection taken for a server")
	}
	if ProbeRDP(ctx, "127.0.0.1:1", time.Second) {
		t.Fatal("refused port taken for a server")
	}
}

func TestIsLoopback(t *testing.T) {
	for addr, want := range map[string]bool{"127.0.0.1": true, "localhost": true, "[::1]": true, " LOCALHOST ": true, "10.0.0.1": false, "": false} {
		if IsLoopback(addr) != want {
			t.Errorf("%q: %v", addr, !want)
		}
	}
}
