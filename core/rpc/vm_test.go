package rpc

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/SelfHold/postern/core/rpc/pb"
)

func TestVMs(t *testing.T) {
	c, ctx := client(t)
	disk := filepath.Join(t.TempDir(), "disk.qcow2")
	if err := os.WriteFile(disk, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	ssh, err := c.SaveHost(ctx, &pb.Host{Name: "web", Address: "127.0.0.1", User: "u", Auth: pb.Host_PASSWORD})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := c.SaveVm(ctx, &pb.Vm{HostId: ssh.Id, Config: &pb.VmConfig{Disk: disk}}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("VM on an SSH host: %v", err)
	}
	if _, err := c.SaveVm(ctx, &pb.Vm{HostId: "nope", Config: &pb.VmConfig{Disk: disk}}); status.Code(err) != codes.NotFound {
		t.Fatalf("VM on no host: %v", err)
	}
	h, err := c.SaveHost(ctx, &pb.Host{Protocol: pb.Host_RDP, Name: "keep", Address: "127.0.0.1", Port: 3390, User: "u"})
	if err != nil {
		t.Fatal(err)
	}
	v, err := c.SaveVm(ctx, &pb.Vm{HostId: h.Id, Config: &pb.VmConfig{Disk: disk, MemoryMib: 6144, Share: true}})
	if err != nil {
		t.Fatal(err)
	}
	if v.State != pb.Vm_STOPPED || v.Config.MemoryMib != 6144 || v.Config.Cpus != 2 || v.Config.GuestPort != 3389 {
		t.Fatalf("vm %v", v)
	}
	// The passphrase needs Shard's key; this test has no Shard.
	pass := "disk secret"
	if _, err := c.SaveVm(ctx, &pb.Vm{HostId: h.Id, Config: &pb.VmConfig{Disk: disk, DiskPassphrase: &pass}}); err == nil ||
		!strings.Contains(err.Error(), "Shard") {
		t.Fatalf("passphrase without Shard: %v", err)
	}
	if v, _ := c.SaveVm(ctx, &pb.Vm{HostId: h.Id, Config: &pb.VmConfig{Disk: disk, MemoryMib: 6144, Share: true}}); v.Config.DiskPassphraseSet {
		t.Fatal("a passphrase was kept")
	}
	l, err := c.ListVms(ctx, &pb.Empty{})
	if err != nil || len(l.Vms) != 1 || l.Vms[0].HostId != h.Id {
		t.Fatalf("list %v %v", l, err)
	}
	// Stopping a stopped VM is fine; waiting for its desktop is not.
	if _, err := c.PowerVm(ctx, &pb.PowerRequest{HostId: h.Id, Action: pb.PowerRequest_STOP}); err != nil {
		t.Fatal(err)
	}
	if _, err := c.WaitVm(ctx, &pb.HostRef{Id: h.Id}); status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("wait on a stopped VM: %v", err)
	}
	// Deleting the host forgets its VM.
	if _, err := c.DeleteHost(ctx, &pb.HostRef{Id: h.Id}); err != nil {
		t.Fatal(err)
	}
	if l, _ := c.ListVms(ctx, &pb.Empty{}); len(l.Vms) != 0 {
		t.Fatalf("left %v", l.Vms)
	}
	if _, err := os.Stat(disk); err != nil {
		t.Fatalf("the disk went too: %v", err)
	}
}
