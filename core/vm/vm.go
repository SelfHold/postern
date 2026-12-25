// Package vm runs local virtual machines (QEMU with KVM) behind RDP hosts.
//
// A VM belongs to one device, not to the host list: its settings live in
// vms.json next to hosts.json, keyed by the host's id, and are never synced.
// The RDP host is how Postern reaches the VM: QEMU forwards
// 127.0.0.1:<the host's port> to the guest's RDP port (GNOME Remote Login
// listens on 3389), so connecting is the usual RDP session.
//
// QEMU runs daemonized and outlives the app; it is found again through its
// control socket (QMP) in the runtime dir. Stopping is an ACPI shutdown, so
// the guest shuts down cleanly.
package vm

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/SelfHold/postern/core/hosts"
)

// Config is how one VM is started.
type Config struct {
	// Key names the VM's runtime and data folders; it stays when the host
	// gets another id from Shard.
	Key       string `json:"key"`
	Disk      string `json:"disk"`
	MemoryMiB int    `json:"memory_mib,omitempty"`
	CPUs      int    `json:"cpus,omitempty"`
	// Window shows QEMU's own window (to type a disk passphrase at boot);
	// otherwise the VM runs without a screen and is used over RDP only.
	Window bool `json:"window,omitempty"`
	// Share puts the host's exchange folder into the guest (9p, tag
	// "postern").
	Share bool `json:"share,omitempty"`
	// BIOS boots with SeaBIOS instead of UEFI (OVMF).
	BIOS bool `json:"bios,omitempty"`
	// UEFIVars is the UEFI variable store ("" = a copy Postern keeps for
	// this VM). An installed system's boot entry lives there.
	UEFIVars  string `json:"uefi_vars,omitempty"`
	GuestPort int    `json:"guest_port,omitempty"` // 0 = 3389
	// ExtraArgs are added to QEMU's command line, split at spaces.
	ExtraArgs string `json:"extra_args,omitempty"`
	// SealedPassphrase is the disk passphrase, sealed with Shard's app key
	// (seal.go); Postern types it at GRUB's prompt (unlock.go). It never
	// leaves the core.
	SealedPassphrase string `json:"sealed_passphrase,omitempty"`
}

// Defaults of a VM.
const (
	DefaultMemoryMiB = 4096
	DefaultCPUs      = 2
	DefaultGuestPort = 3389
	ShareTag         = "postern"
)

func (c Config) withDefaults() Config {
	if c.MemoryMiB == 0 {
		c.MemoryMiB = DefaultMemoryMiB
	}
	if c.CPUs == 0 {
		c.CPUs = DefaultCPUs
	}
	if c.GuestPort == 0 {
		c.GuestPort = DefaultGuestPort
	}
	return c
}

// State of a VM.
type State int

const (
	Stopped State = iota + 1
	Running
	Paused
	Stopping // asked to shut down, still running
)

func (s State) String() string {
	return [...]string{"", "stopped", "running", "paused", "stopping"}[s]
}

// Status is a VM as the app shows it.
type Status struct {
	HostID string
	Config Config
	State  State
	Error  string // the last start or restart that failed ("" = none)
}

// Hosts gives the manager the host a VM belongs to.
type Hosts interface {
	Get(id string) (hosts.Host, error)
}

// Manager keeps the VMs of this device.
type Manager struct {
	path  string // vms.json
	data  string // per-VM files (UEFI variables), by key
	run   string // runtime: control sockets, pid files, by key
	hosts Hosts
	share func(id string) string

	// Binary is QEMU ("" = qemu-system-x86_64 on PATH); Firmware the UEFI
	// code and variable template ("" = looked up). Tests set them.
	Binary   string
	Firmware [2]string

	mu       sync.Mutex
	cfg      map[string]Config // by host id
	stopping map[string]bool   // by key
	errs     map[string]string // by key
	last     map[string]State  // by key, for change events
	onChange func()
	appKey   func(ctx context.Context) ([]byte, error)
}

// file is vms.json.
type file struct {
	Version int               `json:"version"`
	VMs     map[string]Config `json:"vms"`
}

// Open reads the VM settings of this device. dir holds vms.json and the
// VMs' files, run their sockets.
func Open(dir, run string, hs Hosts, share func(id string) string) (*Manager, error) {
	m := &Manager{
		path: filepath.Join(dir, "vms.json"), data: filepath.Join(dir, "vms"), run: run,
		hosts: hs, share: share,
		cfg: map[string]Config{}, stopping: map[string]bool{}, errs: map[string]string{}, last: map[string]State{},
	}
	data, err := os.ReadFile(m.path)
	if errors.Is(err, os.ErrNotExist) {
		return m, nil
	}
	if err != nil {
		return nil, err
	}
	var f file
	if err := json.Unmarshal(data, &f); err != nil {
		return nil, fmt.Errorf("vms.json: %w", err)
	}
	for id, c := range f.VMs {
		m.cfg[id] = c
	}
	return m, nil
}

// SetAppKey gives the manager Shard's app key, which seals the VMs' disk
// passphrases.
func (m *Manager) SetAppKey(fn func(ctx context.Context) ([]byte, error)) { m.appKey = fn }

func (m *Manager) key(ctx context.Context) ([]byte, error) {
	if m.appKey == nil {
		return nil, errors.New("Shard is not available here")
	}
	return m.appKey(ctx)
}

// OnChange is called when a VM is added, changed or removed, or its state
// changes.
func (m *Manager) OnChange(fn func()) { m.onChange = fn }

func (m *Manager) changed() {
	if m.onChange != nil {
		m.onChange()
	}
}

// Unavailable says why VMs cannot run on this device ("" = they can).
func (m *Manager) Unavailable() string {
	if runtime.GOOS != "linux" {
		return "virtual machines need Linux (QEMU with KVM)"
	}
	if _, err := m.binary(); err != nil {
		return err.Error()
	}
	return ""
}

func (m *Manager) saveLocked() error {
	f := file{Version: 1, VMs: m.cfg}
	data, err := json.MarshalIndent(f, "", "  ")
	if err != nil {
		return err
	}
	return hosts.WriteAtomic(m.path, append(data, '\n'))
}

// List is every VM of a host that still exists, by host id.
func (m *Manager) List(ctx context.Context) []Status {
	m.mu.Lock()
	ids := make([]string, 0, len(m.cfg))
	for id := range m.cfg {
		ids = append(ids, id)
	}
	m.mu.Unlock()
	slices.Sort(ids)
	var out []Status
	for _, id := range ids {
		if _, err := m.hosts.Get(id); err != nil {
			continue
		}
		if st, ok := m.Status(ctx, id); ok {
			out = append(out, st)
		}
	}
	return out
}

// Status is the VM of host id; false if it has none.
func (m *Manager) Status(ctx context.Context, id string) (Status, bool) {
	m.mu.Lock()
	c, ok := m.cfg[id]
	m.mu.Unlock()
	if !ok {
		return Status{}, false
	}
	st := m.state(ctx, c.Key)
	m.mu.Lock()
	defer m.mu.Unlock()
	return Status{HostID: id, Config: c.withDefaults(), State: st, Error: m.errs[c.Key]}, true
}

func (m *Manager) state(ctx context.Context, key string) State {
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	q, err := dialQMP(ctx, m.socket(key))
	if err != nil {
		m.mu.Lock()
		delete(m.stopping, key)
		m.mu.Unlock()
		return Stopped
	}
	defer q.Close()
	var r struct {
		Status string `json:"status"`
	}
	if err := q.Do("query-status", nil, &r); err != nil {
		return Running // it answers, so it runs
	}
	m.mu.Lock()
	stopping := m.stopping[key]
	m.mu.Unlock()
	switch {
	case r.Status == "shutdown":
		return Stopping
	case stopping:
		return Stopping
	case r.Status == "paused", r.Status == "suspended":
		return Paused
	}
	return Running
}

// Save sets the VM of host id. The host must be an RDP host on this
// device's loopback address. passphrase is the disk passphrase to keep,
// sealed with Shard's key: nil keeps the one there is, "" removes it.
func (m *Manager) Save(ctx context.Context, id string, c Config, passphrase *string) (Status, error) {
	h, err := m.hosts.Get(id)
	if err != nil {
		return Status{}, err
	}
	if !h.IsRDP() {
		return Status{}, errors.New("only a remote desktop (RDP) host can have a virtual machine")
	}
	if !IsLoopback(h.Address) {
		return Status{}, errors.New("the host's address must be 127.0.0.1: QEMU forwards that port to the VM")
	}
	c.Disk = strings.TrimSpace(c.Disk)
	c.UEFIVars = strings.TrimSpace(c.UEFIVars)
	c.ExtraArgs = strings.TrimSpace(c.ExtraArgs)
	if c.Disk == "" {
		return Status{}, errors.New("the disk image is required")
	}
	if !filepath.IsAbs(c.Disk) || (c.UEFIVars != "" && !filepath.IsAbs(c.UEFIVars)) {
		return Status{}, errors.New("paths must be absolute")
	}
	if fi, err := os.Stat(c.Disk); err != nil || fi.IsDir() {
		return Status{}, fmt.Errorf("no disk image at %s", c.Disk)
	}
	if c.UEFIVars != "" {
		if fi, err := os.Stat(c.UEFIVars); err != nil || fi.IsDir() {
			return Status{}, fmt.Errorf("no UEFI variable store at %s", c.UEFIVars)
		}
	}
	switch {
	case c.MemoryMiB != 0 && c.MemoryMiB < 256:
		return Status{}, errors.New("memory must be at least 256 MiB")
	case c.CPUs < 0 || c.CPUs > 256:
		return Status{}, errors.New("CPUs must be 1–256")
	case c.GuestPort < 0 || c.GuestPort > 65535:
		return Status{}, errors.New("the guest port must be 1–65535")
	}
	c.SealedPassphrase = ""
	if passphrase != nil && *passphrase != "" {
		key, err := m.key(ctx)
		if err != nil {
			return Status{}, fmt.Errorf("the disk passphrase is kept sealed with Shard's key: %w", err)
		}
		if c.SealedPassphrase, err = seal(key, []byte(*passphrase)); err != nil {
			return Status{}, err
		}
	}
	m.mu.Lock()
	if old, ok := m.cfg[id]; ok {
		c.Key = old.Key
		if passphrase == nil {
			c.SealedPassphrase = old.SealedPassphrase
		}
	} else {
		c.Key = hosts.NewID()[:12]
	}
	m.cfg[id] = c
	err = m.saveLocked()
	m.mu.Unlock()
	if err != nil {
		return Status{}, err
	}
	m.changed()
	st, _ := m.Status(ctx, id)
	return st, nil
}

// Remove forgets the VM of host id; its disk is not touched. A running VM
// must be stopped first.
func (m *Manager) Remove(id string) error {
	m.mu.Lock()
	c, ok := m.cfg[id]
	m.mu.Unlock()
	if !ok {
		return nil
	}
	if m.state(context.Background(), c.Key) != Stopped {
		return ErrRunning
	}
	m.mu.Lock()
	delete(m.cfg, id)
	err := m.saveLocked()
	m.mu.Unlock()
	if err == nil {
		// Postern's copy of the UEFI variables goes with it; a store the user
		// picked stays.
		os.RemoveAll(filepath.Join(m.data, c.Key))
		m.changed()
	}
	return err
}

// ErrRunning: the VM must be stopped first.
var ErrRunning = errors.New("the virtual machine is running: stop it first")

// Rekey moves a VM to the host's new id.
func (m *Manager) Rekey(from, to string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, ok := m.cfg[from]
	if !ok {
		return
	}
	if _, taken := m.cfg[to]; taken {
		return
	}
	delete(m.cfg, from)
	m.cfg[to] = c
	_ = m.saveLocked()
}

func (m *Manager) get(id string) (Config, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	c, ok := m.cfg[id]
	if !ok {
		return Config{}, errors.New("this host has no virtual machine on this device")
	}
	return c.withDefaults(), nil
}

func (m *Manager) dir(key string) string    { return filepath.Join(m.run, key) }
func (m *Manager) socket(key string) string { return filepath.Join(m.dir(key), "qmp.sock") }
func (m *Manager) serial(key string) string { return filepath.Join(m.dir(key), "serial.sock") }
func (m *Manager) pidfile(key string) string {
	return filepath.Join(m.dir(key), "qemu.pid")
}

func (m *Manager) setErr(key, msg string) {
	m.mu.Lock()
	if msg == "" {
		delete(m.errs, key)
	} else {
		m.errs[key] = msg
	}
	m.mu.Unlock()
}

// Start boots the VM of host id; a running VM is left as it is.
func (m *Manager) Start(ctx context.Context, id string) error {
	if why := m.Unavailable(); why != "" {
		return errors.New(why)
	}
	c, err := m.get(id)
	if err != nil {
		return err
	}
	if m.state(ctx, c.Key) != Stopped {
		return nil
	}
	warn, err := m.start(ctx, id, c)
	if err != nil {
		m.setErr(c.Key, err.Error())
	} else {
		m.setErr(c.Key, warn)
	}
	m.changed()
	return err
}

// start runs QEMU. warn is what went wrong without stopping the VM (its
// disk passphrase could not be typed).
func (m *Manager) start(ctx context.Context, id string, c Config) (warn string, err error) {
	h, err := m.hosts.Get(id)
	if err != nil {
		return "", err
	}
	bin, err := m.binary()
	if err != nil {
		return "", err
	}
	if _, err := os.Stat("/dev/kvm"); err != nil {
		return "", errors.New("KVM is not available (/dev/kvm): turn on virtualization in the firmware settings")
	}
	if err := os.MkdirAll(m.dir(c.Key), 0o700); err != nil {
		return "", err
	}
	os.Remove(m.socket(c.Key))
	l := launch{
		Name: h.Name, Key: c.Key, Config: c, Port: h.PortOrDefault(),
		Socket: m.socket(c.Key), PidFile: m.pidfile(c.Key),
	}
	if !c.BIOS {
		if l.Code, l.Vars, err = m.uefi(c); err != nil {
			return "", err
		}
	}
	if c.Share && m.share != nil {
		if dir := m.share(id); dir != "" {
			if err := os.MkdirAll(dir, 0o700); err != nil {
				return "", err
			}
			l.Share = dir
		}
	}
	// The disk passphrase: the VM starts paused with a serial port, so
	// GRUB's prompt is read from the start (unlock.go).
	var pass []byte
	if c.SealedPassphrase != "" {
		key, kerr := m.key(ctx)
		if kerr == nil {
			pass, kerr = unseal(key, c.SealedPassphrase)
		}
		if kerr != nil {
			warn = "the disk passphrase was not typed (" + kerr.Error() + "): type it in QEMU's window"
		} else {
			l.Serial, l.Paused = m.serial(c.Key), true
			os.Remove(l.Serial)
		}
	}
	ctx, cancel := context.WithTimeout(ctx, time.Minute)
	defer cancel()
	// With -daemonize QEMU's first process waits until the VM is set up,
	// then exits: errors (a busy port, a locked disk) come back here.
	out, err := command(ctx, bin, l.args()...).CombinedOutput()
	if err != nil {
		clear(pass)
		msg := strings.TrimSpace(string(out))
		if msg == "" {
			msg = err.Error()
		}
		return "", fmt.Errorf("QEMU did not start: %s", lastLines(msg, 4))
	}
	if pass != nil {
		if err := m.unlock(ctx, c.Key, pass); err != nil {
			return err.Error(), nil
		}
	}
	return warn, nil
}

// unlock attaches to the paused VM's serial port, lets the VM run and
// types pass at GRUB's prompt in the background; a failure there shows in
// the VM's error. The error returned is one that kept it from trying.
func (m *Manager) unlock(ctx context.Context, key string, pass []byte) error {
	dctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	conn, serr := dialSerial(dctx, m.serial(key))
	cancel()
	// Whatever happens, the VM must not stay paused.
	qctx, qcancel := context.WithTimeout(ctx, 3*time.Second)
	defer qcancel()
	q, err := dialQMP(qctx, m.socket(key))
	if err == nil {
		err = q.Do("cont", nil, nil)
		q.Close()
	}
	if err != nil {
		clear(pass)
		if conn != nil {
			conn.Close()
		}
		return fmt.Errorf("the VM could not be resumed: %w", err)
	}
	if serr != nil {
		clear(pass)
		return errors.New("the disk passphrase was not typed: no serial console")
	}
	go func() {
		defer conn.Close()
		if err := typePassphrase(conn, pass); err != nil {
			m.setErr(key, err.Error())
			m.changed()
		}
	}()
	return nil
}

// uefi is the firmware code and the VM's variable store, copying the
// template the first time.
func (m *Manager) uefi(c Config) (code, vars string, err error) {
	code, tmpl := m.Firmware[0], m.Firmware[1]
	if code == "" {
		if code, tmpl = FindOVMF(); code == "" {
			return "", "", errors.New("no UEFI firmware (OVMF) found: install edk2-ovmf, or boot with BIOS")
		}
	}
	if c.UEFIVars != "" {
		return code, c.UEFIVars, nil
	}
	vars = filepath.Join(m.data, c.Key, "vars.fd")
	if _, err := os.Stat(vars); err == nil {
		return code, vars, nil
	}
	data, err := os.ReadFile(tmpl)
	if err != nil {
		return "", "", fmt.Errorf("UEFI variable template: %w", err)
	}
	if err := os.MkdirAll(filepath.Dir(vars), 0o700); err != nil {
		return "", "", err
	}
	return code, vars, os.WriteFile(vars, data, 0o600)
}

// Stop shuts the VM down through ACPI, like the power button; force ends
// QEMU at once (unsaved data in the guest is lost).
func (m *Manager) Stop(ctx context.Context, id string, force bool) error {
	c, err := m.get(id)
	if err != nil {
		return err
	}
	defer m.changed()
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	q, err := dialQMP(ctx, m.socket(c.Key))
	if err != nil {
		if force {
			return m.kill(c.Key)
		}
		return nil // not running
	}
	defer q.Close()
	if force {
		if err := q.Do("quit", nil, nil); err != nil {
			return m.kill(c.Key)
		}
		return nil
	}
	if err := q.Do("system_powerdown", nil, nil); err != nil {
		return err
	}
	m.mu.Lock()
	m.stopping[c.Key] = true
	m.mu.Unlock()
	return nil
}

// kill ends the QEMU of a VM by its pid file, if it is still that QEMU.
func (m *Manager) kill(key string) error {
	data, err := os.ReadFile(m.pidfile(key))
	if err != nil {
		return nil
	}
	pid, err := strconv.Atoi(strings.TrimSpace(string(data)))
	if err != nil || pid <= 1 {
		return nil
	}
	cmdline, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", pid))
	if err != nil || !strings.Contains(string(cmdline), m.socket(key)) {
		return nil // gone, or the pid is another process now
	}
	p, err := os.FindProcess(pid)
	if err != nil {
		return nil
	}
	return p.Kill()
}

// Restart shuts the VM down and starts it again. It returns once the
// shutdown is asked for; the start follows when QEMU has exited (at most
// timeout later), and a failure shows in the VM's error.
func (m *Manager) Restart(ctx context.Context, id string, timeout time.Duration) error {
	c, err := m.get(id)
	if err != nil {
		return err
	}
	if m.state(ctx, c.Key) == Stopped {
		return m.Start(ctx, id)
	}
	if err := m.Stop(ctx, id, false); err != nil {
		return err
	}
	go func() {
		end := time.Now().Add(timeout)
		for m.state(context.Background(), c.Key) != Stopped {
			if time.Now().After(end) {
				m.setErr(c.Key, "restart: the VM did not shut down in time; stop it by force")
				m.changed()
				return
			}
			time.Sleep(time.Second)
		}
		_ = m.Start(context.Background(), id)
	}()
	return nil
}

// WaitDesktop waits until the guest's RDP server answers on the host's
// port. It fails when the VM stops or ctx ends.
func (m *Manager) WaitDesktop(ctx context.Context, id string) error {
	c, err := m.get(id)
	if err != nil {
		return err
	}
	h, err := m.hosts.Get(id)
	if err != nil {
		return err
	}
	addr := fmt.Sprintf("127.0.0.1:%d", h.PortOrDefault())
	for {
		if m.state(ctx, c.Key) == Stopped {
			return errors.New("the virtual machine is not running")
		}
		if ProbeRDP(ctx, addr, 3*time.Second) {
			return nil
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(2 * time.Second):
		}
	}
}

// Run watches the VMs' states and reports changes until ctx ends.
func (m *Manager) Run(ctx context.Context, every time.Duration) {
	t := time.NewTicker(every)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
		m.mu.Lock()
		keys := make([]string, 0, len(m.cfg))
		for _, c := range m.cfg {
			keys = append(keys, c.Key)
		}
		m.mu.Unlock()
		diff := false
		for _, k := range keys {
			st := m.state(ctx, k)
			m.mu.Lock()
			if m.last[k] != st {
				m.last[k] = st
				diff = true
			}
			m.mu.Unlock()
		}
		if diff {
			m.changed()
		}
	}
}

// IsLoopback reports whether addr names this device.
func IsLoopback(addr string) bool {
	switch strings.ToLower(strings.Trim(strings.TrimSpace(addr), "[]")) {
	case "127.0.0.1", "localhost", "::1":
		return true
	}
	return false
}

func lastLines(s string, n int) string {
	lines := strings.Split(s, "\n")
	if len(lines) > n {
		lines = lines[len(lines)-n:]
	}
	return strings.Join(lines, " ")
}
