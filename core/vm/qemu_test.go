package vm

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// TestRealQEMU boots an empty disk in real QEMU (KVM, no screen): start,
// state, ACPI shutdown request, force stop. It runs only with
// POSTERN_QEMU_TEST=1.
func TestRealQEMU(t *testing.T) {
	if os.Getenv("POSTERN_QEMU_TEST") != "1" {
		t.Skip("set POSTERN_QEMU_TEST=1 to boot a real QEMU")
	}
	img, err := exec.LookPath("qemu-img")
	if err != nil {
		t.Skip("no qemu-img")
	}
	h := rdpHost
	h.Port = 33891
	m, _ := newManager(t, fakeHosts{"h1": h})
	if why := m.Unavailable(); why != "" {
		t.Skip(why)
	}
	disk := filepath.Join(t.TempDir(), "disk.qcow2")
	if out, err := exec.Command(img, "create", "-q", "-f", "qcow2", disk, "64M").CombinedOutput(); err != nil {
		t.Fatalf("%v: %s", err, out)
	}
	for _, bios := range []bool{true, false} {
		if !bios {
			if code, _ := FindOVMF(); code == "" {
				continue
			}
		}
		if _, err := m.Save(context.Background(), "h1", Config{Disk: disk, MemoryMiB: 256, CPUs: 1, BIOS: bios, Share: false}, nil); err != nil {
			t.Fatal(err)
		}
		ctx := context.Background()
		if err := m.Start(ctx, "h1"); err != nil {
			t.Fatalf("bios=%v: %v", bios, err)
		}
		st, _ := m.Status(ctx, "h1")
		if st.State != Running {
			t.Fatalf("bios=%v: state %v", bios, st.State)
		}
		// Nothing listens in the guest: the forwarded port must not look like RDP.
		if ProbeRDP(ctx, "127.0.0.1:33891", time.Second) {
			t.Fatal("the user network's empty port taken for RDP")
		}
		if err := m.Stop(ctx, "h1", false); err != nil {
			t.Fatal(err)
		}
		// A guest without an OS ignores ACPI: it stays up, shown as stopping.
		if st, _ := m.Status(ctx, "h1"); st.State != Stopping {
			t.Fatalf("after powerdown: %v", st.State)
		}
		if err := m.Stop(ctx, "h1", true); err != nil {
			t.Fatal(err)
		}
		deadline := time.Now().Add(10 * time.Second)
		for {
			if st, _ := m.Status(ctx, "h1"); st.State == Stopped {
				break
			}
			if time.Now().After(deadline) {
				t.Fatal("still running after force stop")
			}
			time.Sleep(200 * time.Millisecond)
		}
	}
}

// TestRealQEMUPassphrase: with a disk passphrase the VM starts paused with
// a serial console and is resumed; an empty disk never asks, which shows
// as the VM's error. Runs only with POSTERN_QEMU_TEST=1.
func TestRealQEMUPassphrase(t *testing.T) {
	if os.Getenv("POSTERN_QEMU_TEST") != "1" {
		t.Skip("set POSTERN_QEMU_TEST=1 to boot a real QEMU")
	}
	img, err := exec.LookPath("qemu-img")
	if err != nil {
		t.Skip("no qemu-img")
	}
	old := promptWait
	promptWait = 2 * time.Second
	t.Cleanup(func() { promptWait = old })
	h := rdpHost
	h.Port = 33892
	m, _ := newManager(t, fakeHosts{"h1": h})
	if why := m.Unavailable(); why != "" {
		t.Skip(why)
	}
	m.SetAppKey(func(context.Context) ([]byte, error) { return make([]byte, 32), nil })
	disk := filepath.Join(t.TempDir(), "disk.qcow2")
	if out, err := exec.Command(img, "create", "-q", "-f", "qcow2", disk, "64M").CombinedOutput(); err != nil {
		t.Fatalf("%v: %s", err, out)
	}
	pass := "pw"
	if _, err := m.Save(context.Background(), "h1", Config{Disk: disk, MemoryMiB: 256, CPUs: 1, BIOS: true}, &pass); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if err := m.Start(ctx, "h1"); err != nil {
		t.Fatal(err)
	}
	defer m.Stop(ctx, "h1", true)
	if st, _ := m.Status(ctx, "h1"); st.State != Running {
		t.Fatalf("state %v (still paused?)", st.State)
	}
	deadline := time.Now().Add(10 * time.Second)
	for {
		st, _ := m.Status(ctx, "h1")
		if strings.Contains(st.Error, "did not ask") {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("error %q", st.Error)
		}
		time.Sleep(200 * time.Millisecond)
	}
}
