package vm

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strings"
)

// launch is everything one QEMU command line needs.
type launch struct {
	Name, Key string
	Config    Config
	Port      int    // 127.0.0.1:Port on this device -> the guest's RDP port
	Code      string // UEFI firmware ("" = BIOS)
	Vars      string // UEFI variable store
	Share     string // host folder put into the guest ("" = none)
	Socket    string // QMP
	PidFile   string
	Serial    string // the serial port as a socket ("" = none)
	Paused    bool   // start with the CPUs stopped (QMP "cont" runs them)
}

// args is QEMU's command line, without the binary.
func (l launch) args() []string {
	c := l.Config
	a := []string{
		"-name", opt(l.Name) + ",process=postern-vm-" + l.Key,
		"-accel", "kvm", "-cpu", "host",
		"-m", fmt.Sprint(c.MemoryMiB), "-smp", fmt.Sprint(c.CPUs),
	}
	if l.Code != "" {
		a = append(a,
			"-drive", "if=pflash,format=raw,readonly=on,file="+opt(l.Code),
			"-drive", "if=pflash,format=raw,file="+opt(l.Vars))
	}
	a = append(a, "-drive", "file="+opt(c.Disk)+",if=virtio,format="+diskFormat(c.Disk))
	a = append(a, "-nic", fmt.Sprintf("user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:%d-:%d", l.Port, c.GuestPort))
	if l.Share != "" {
		a = append(a, "-virtfs", "local,path="+opt(l.Share)+",mount_tag="+ShareTag+",security_model=none")
	}
	if c.Window {
		a = append(a, "-device", "virtio-vga-gl", "-display", "gtk,gl=on")
	} else {
		a = append(a, "-device", "virtio-vga", "-display", "none")
	}
	if l.Serial != "" {
		a = append(a, "-serial", "unix:"+opt(l.Serial)+",server=on,wait=off")
	}
	if l.Paused {
		a = append(a, "-S")
	}
	a = append(a,
		"-qmp", "unix:"+opt(l.Socket)+",server=on,wait=off",
		"-pidfile", l.PidFile,
		"-daemonize")
	return append(a, strings.Fields(c.ExtraArgs)...)
}

// opt escapes a value inside a QEMU option list: a comma is written twice.
func opt(s string) string { return strings.ReplaceAll(s, ",", ",,") }

func diskFormat(path string) string {
	if strings.HasSuffix(strings.ToLower(path), ".qcow2") {
		return "qcow2"
	}
	return "raw"
}

func (m *Manager) binary() (string, error) {
	if m.Binary != "" {
		return m.Binary, nil
	}
	p, err := exec.LookPath("qemu-system-x86_64")
	if err != nil {
		return "", errors.New("QEMU is not installed (qemu-system-x86_64; on Arch and Manjaro: qemu-desktop)")
	}
	return p, nil
}

// command runs QEMU; a variable so tests can replace it.
var command = func(ctx context.Context, bin string, args ...string) *exec.Cmd {
	return exec.CommandContext(ctx, bin, args...)
}

// ovmf: UEFI firmware code and variable template, as distributions place them.
var ovmf = [][2]string{
	{"/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/edk2/x64/OVMF_VARS.4m.fd"}, // Arch, Manjaro
	{"/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"},         // Debian, Ubuntu
	{"/usr/share/edk2/ovmf/OVMF_CODE.fd", "/usr/share/edk2/ovmf/OVMF_VARS.fd"},     // Fedora
	{"/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd"},
}

// FindOVMF is this device's UEFI firmware ("" = none).
func FindOVMF() (code, vars string) {
	for _, p := range ovmf {
		if exists(p[0]) && exists(p[1]) {
			return p[0], p[1]
		}
	}
	return "", ""
}

func exists(p string) bool {
	_, err := os.Stat(p)
	return err == nil
}
