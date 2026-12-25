package rpc

import (
	"context"
	"errors"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/SelfHold/postern/core/hosts"
	"github.com/SelfHold/postern/core/rpc/pb"
	"github.com/SelfHold/postern/core/vm"
)

// SetVMs gives the service this device's virtual machines (nil = none).
func (s *Service) SetVMs(m *vm.Manager) {
	s.vms = m
	if m != nil {
		m.OnChange(func() { s.publish(&pb.Event{Kind: pb.Event_VMS}) })
		m.SetAppKey(func(ctx context.Context) ([]byte, error) {
			key, _, err := s.sync.AppKey(ctx)
			return key, err
		})
	}
}

// restartTimeout: how long a restart waits for the guest to shut down.
const restartTimeout = 3 * time.Minute

func (s *Service) vmManager() (*vm.Manager, error) {
	if s.vms == nil {
		return nil, status.Error(codes.FailedPrecondition, "virtual machines are not available here")
	}
	return s.vms, nil
}

func vmPB(st vm.Status) *pb.Vm {
	c := st.Config
	return &pb.Vm{
		HostId: st.HostID,
		Config: &pb.VmConfig{
			Disk: c.Disk, MemoryMib: uint32(c.MemoryMiB), Cpus: uint32(c.CPUs), Window: c.Window, Share: c.Share,
			Bios: c.BIOS, UefiVars: c.UEFIVars, GuestPort: uint32(c.GuestPort), ExtraArgs: c.ExtraArgs,
			DiskPassphraseSet: c.SealedPassphrase != "",
		},
		State: pb.Vm_State(st.State),
		Error: st.Error,
	}
}

func (s *Service) vmStatus(ctx context.Context, id string) (*pb.Vm, error) {
	st, ok := s.vms.Status(ctx, id)
	if !ok {
		return nil, status.Error(codes.NotFound, "this host has no virtual machine on this device")
	}
	return vmPB(st), nil
}

func (s *Service) ListVms(ctx context.Context, _ *pb.Empty) (*pb.VmList, error) {
	if s.vms == nil {
		return &pb.VmList{Unavailable: "virtual machines are not available here"}, nil
	}
	out := &pb.VmList{Unavailable: s.vms.Unavailable()}
	for _, st := range s.vms.List(ctx) {
		out.Vms = append(out.Vms, vmPB(st))
	}
	return out, nil
}

func (s *Service) SaveVm(ctx context.Context, in *pb.Vm) (*pb.Vm, error) {
	m, err := s.vmManager()
	if err != nil {
		return nil, err
	}
	c := in.GetConfig()
	st, err := m.Save(ctx, in.HostId, vm.Config{
		Disk: c.GetDisk(), MemoryMiB: int(c.GetMemoryMib()), CPUs: int(c.GetCpus()), Window: c.GetWindow(),
		Share: c.GetShare(), BIOS: c.GetBios(), UEFIVars: c.GetUefiVars(), GuestPort: int(c.GetGuestPort()),
		ExtraArgs: c.GetExtraArgs(),
	}, passphraseOf(c))
	if err != nil {
		if errors.Is(err, hosts.ErrNotFound) {
			return nil, mapErr(err)
		}
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	return vmPB(st), nil
}

func (s *Service) RemoveVm(_ context.Context, in *pb.HostRef) (*pb.Empty, error) {
	m, err := s.vmManager()
	if err != nil {
		return nil, err
	}
	if err := m.Remove(in.Id); err != nil {
		return nil, vmErr(err)
	}
	return &pb.Empty{}, nil
}

func (s *Service) PowerVm(ctx context.Context, in *pb.PowerRequest) (*pb.Vm, error) {
	m, err := s.vmManager()
	if err != nil {
		return nil, err
	}
	switch in.Action {
	case pb.PowerRequest_START:
		err = m.Start(ctx, in.HostId)
	case pb.PowerRequest_STOP:
		err = m.Stop(ctx, in.HostId, false)
	case pb.PowerRequest_FORCE_STOP:
		err = m.Stop(ctx, in.HostId, true)
	case pb.PowerRequest_RESTART:
		err = m.Restart(ctx, in.HostId, restartTimeout)
	default:
		return nil, status.Error(codes.InvalidArgument, "unknown action")
	}
	if err != nil {
		return nil, vmErr(err)
	}
	return s.vmStatus(ctx, in.HostId)
}

func (s *Service) WaitVm(ctx context.Context, in *pb.HostRef) (*pb.Vm, error) {
	m, err := s.vmManager()
	if err != nil {
		return nil, err
	}
	if err := m.WaitDesktop(ctx, in.Id); err != nil {
		if errors.Is(err, context.DeadlineExceeded) {
			return nil, status.Error(codes.DeadlineExceeded, "the VM's desktop did not answer in time")
		}
		return nil, vmErr(err)
	}
	return s.vmStatus(ctx, in.Id)
}

// passphraseOf is the disk passphrase SaveVm was sent: nil = keep.
func passphraseOf(c *pb.VmConfig) *string {
	if c == nil || c.DiskPassphrase == nil {
		return nil
	}
	p := c.GetDiskPassphrase()
	return &p
}

func vmErr(err error) error {
	switch {
	case errors.Is(err, vm.ErrRunning):
		return status.Error(codes.FailedPrecondition, err.Error())
	case errors.Is(err, context.Canceled):
		return status.Error(codes.Canceled, "cancelled")
	}
	return status.Error(codes.FailedPrecondition, err.Error())
}
