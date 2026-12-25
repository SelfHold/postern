package vm

import (
	"bytes"
	"context"
	"errors"
	"net"
	"os"
	"strings"
	"testing"
	"time"
)

func TestSeal(t *testing.T) {
	key := bytes.Repeat([]byte{1}, 32)
	s, err := seal(key, []byte("correct horse"))
	if err != nil || strings.Contains(s, "horse") {
		t.Fatalf("%v %q", err, s)
	}
	if p, err := unseal(key, s); err != nil || string(p) != "correct horse" {
		t.Fatalf("%v %q", err, p)
	}
	if _, err := unseal(bytes.Repeat([]byte{2}, 32), s); err == nil {
		t.Fatal("opened with another key")
	}
	if _, err := unseal(key, "!!"); err == nil {
		t.Fatal("opened garbage")
	}
}

func TestSavePassphrase(t *testing.T) {
	m, dir := newManager(t, fakeHosts{"h1": rdpHost})
	ctx := context.Background()
	d := disk(t)
	pass := "s3cret pass"
	// Without Shard's key the passphrase cannot be kept.
	if _, err := m.Save(ctx, "h1", Config{Disk: d}, &pass); err == nil {
		t.Fatal("saved without a key")
	}
	key := bytes.Repeat([]byte{9}, 32)
	m.SetAppKey(func(context.Context) ([]byte, error) { return key, nil })
	if _, err := m.Save(ctx, "h1", Config{Disk: d}, &pass); err != nil {
		t.Fatal(err)
	}
	data, _ := os.ReadFile(dir + "/vms.json")
	if bytes.Contains(data, []byte("s3cret")) || !bytes.Contains(data, []byte("sealed_passphrase")) {
		t.Fatalf("vms.json: %s", data)
	}
	sealed := m.cfg["h1"].SealedPassphrase
	// nil keeps it, even when the caller sends a sealed value of its own.
	if _, err := m.Save(ctx, "h1", Config{Disk: d, CPUs: 3, SealedPassphrase: "forged"}, nil); err != nil || m.cfg["h1"].SealedPassphrase != sealed {
		t.Fatalf("not kept: %v", err)
	}
	empty := ""
	if _, err := m.Save(ctx, "h1", Config{Disk: d}, &empty); err != nil || m.cfg["h1"].SealedPassphrase != "" {
		t.Fatalf("not removed: %v", err)
	}
}

// fakeGRUB plays GRUB on a serial line: boot noise, the prompt, then
// "access denied" unless it reads want.
func fakeGRUB(t *testing.T, want string, prompt bool) net.Conn {
	t.Helper()
	vmSide, postern := net.Pipe()
	go func() {
		defer vmSide.Close()
		vmSide.Write([]byte("\x1b[2J BdsDxe: loading Boot0001\r\n"))
		if !prompt {
			time.Sleep(time.Second)
			return
		}
		vmSide.Write([]byte("Enter passphrase for hd0,gpt2 (5a1c...): "))
		buf := make([]byte, 256)
		var got []byte
		for !bytes.Contains(got, []byte("\r")) {
			n, err := vmSide.Read(buf)
			if err != nil {
				return
			}
			got = append(got, buf[:n]...)
		}
		if strings.TrimSuffix(string(got), "\r") != want {
			vmSide.Write([]byte("\r\nerror: access denied.\r\n"))
		} else {
			vmSide.Write([]byte("\r\nSlot 0 opened\r\n"))
		}
		time.Sleep(200 * time.Millisecond)
	}()
	return postern
}

func TestTypePassphrase(t *testing.T) {
	old := [2]time.Duration{promptWait, verdict}
	promptWait, verdict = 2*time.Second, 500*time.Millisecond
	t.Cleanup(func() { promptWait, verdict = old[0], old[1] })

	pass := []byte("right")
	if err := typePassphrase(fakeGRUB(t, "right", true), pass); err != nil {
		t.Fatalf("right passphrase: %v", err)
	}
	if !bytes.Equal(pass, make([]byte, 5)) {
		t.Fatal("the passphrase was not cleared")
	}
	if err := typePassphrase(fakeGRUB(t, "right", true), []byte("wrong")); err == nil || !strings.Contains(err.Error(), "refused") {
		t.Fatalf("wrong passphrase: %v", err)
	}
	err := typePassphrase(fakeGRUB(t, "", false), []byte("x"))
	if err == nil || !(errors.Is(err, errNoPrompt) || strings.Contains(err.Error(), "stopped")) {
		t.Fatalf("no prompt: %v", err)
	}
}

func TestArgsSerial(t *testing.T) {
	l := launch{Name: "a", Key: "k", Config: Config{Disk: "/d.img", MemoryMiB: 1, CPUs: 1}, Serial: "/r/serial.sock", Paused: true, Socket: "/r/q", PidFile: "/r/p"}
	got := strings.Join(l.args(), " ")
	if !strings.Contains(got, "-serial unix:/r/serial.sock,server=on,wait=off -S ") {
		t.Fatal(got)
	}
}
