package vm

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net"
	"time"
)

// Typing the disk passphrase: GRUB asks for it on every terminal it uses,
// so with its serial terminal on (GRUB_TERMINAL_INPUT="console serial" in
// the guest) the prompt also comes out of the VM's serial port. The VM
// starts paused, Postern attaches to that port, then lets the VM run, so
// the prompt cannot pass unseen. Typed into the serial line, the
// passphrase does not depend on a keyboard layout.

// How long the boot may take to ask, and to answer a wrong passphrase.
var (
	promptWait = 3 * time.Minute
	verdict    = 15 * time.Second
)

var (
	promptMark = []byte("passphrase")
	refused    = [][]byte{[]byte("access denied"), []byte("invalid passphrase"), []byte("no key available")}
)

// errNoPrompt: the guest's GRUB does not use the serial terminal.
var errNoPrompt = errors.New("the VM did not ask for its disk passphrase on the serial console: in the guest, " +
	`set GRUB_TERMINAL_INPUT="console serial" and GRUB_SERIAL_COMMAND="serial --unit=0 --speed=115200" ` +
	"in /etc/default/grub, then run grub-mkconfig -o /boot/grub/grub.cfg")

// typePassphrase waits on conn for the passphrase prompt, types pass and
// Enter, and reports a refusal. It clears pass.
func typePassphrase(conn net.Conn, pass []byte) error {
	defer clear(pass)
	var seen []byte
	read := func(until time.Time, want func([]byte) bool) (bool, error) {
		buf := make([]byte, 4096)
		for {
			conn.SetReadDeadline(until)
			n, err := conn.Read(buf)
			if n > 0 {
				seen = append(seen, bytes.ToLower(buf[:n])...)
				if len(seen) > 8192 {
					seen = seen[len(seen)-4096:]
				}
				if want(seen) {
					return true, nil
				}
			}
			if err != nil {
				var ne net.Error
				if errors.As(err, &ne) && ne.Timeout() {
					return false, nil
				}
				if errors.Is(err, io.EOF) {
					return false, errors.New("the VM stopped before it asked for its disk passphrase")
				}
				return false, err
			}
		}
	}
	ok, err := read(time.Now().Add(promptWait), func(b []byte) bool { return bytes.Contains(b, promptMark) })
	if err != nil {
		return err
	}
	if !ok {
		return errNoPrompt
	}
	// Let GRUB finish printing the prompt and start reading.
	time.Sleep(200 * time.Millisecond)
	line := append(append([]byte(nil), pass...), '\r')
	_, err = conn.Write(line)
	clear(line)
	if err != nil {
		return err
	}
	// Only GRUB's refusal counts now: the line staying quiet or closing
	// says nothing about the passphrase.
	seen = seen[:0]
	denied, _ := read(time.Now().Add(verdict), func(b []byte) bool {
		for _, r := range refused {
			if bytes.Contains(b, r) {
				return true
			}
		}
		return false
	})
	if denied {
		return errors.New("the VM refused the disk passphrase: set the right one on the host")
	}
	return nil
}

// dialSerial connects to the VM's serial socket, which QEMU opens at once.
func dialSerial(ctx context.Context, path string) (net.Conn, error) {
	var d net.Dialer
	for i := 0; ; i++ {
		c, err := d.DialContext(ctx, "unix", path)
		if err == nil || i == 20 {
			return c, err
		}
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(100 * time.Millisecond):
		}
	}
}
