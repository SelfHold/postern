package rpc

import (
	"net"
	"strings"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/SelfHold/postern/core/hosts"
	"github.com/SelfHold/postern/core/rdpc"
	"github.com/SelfHold/postern/core/rpc/pb"
)

func TestRDPAudioOptions(t *testing.T) {
	h := hosts.Host{Protocol: hosts.ProtocolRDP, Address: "a"}
	if o := rdpOptions(h, 0, 0); !o.Sound || o.Microphone {
		t.Fatalf("default: %+v", o)
	}
	h.SoundOff, h.Microphone = true, true
	if o := rdpOptions(h, 0, 0); o.Sound || !o.Microphone {
		t.Fatalf("sound off, microphone on: %+v", o)
	}
}

func TestRDPHosts(t *testing.T) {
	c, ctx := client(t)
	file := "full address:s:ts.corp.example:3390\r\nusername:s:corp\\alice\r\n" +
		"gatewayhostname:s:gw.example:64000\r\ngatewayusagemethod:i:1\r\nredirectprinters:i:1\r\naudiocapturemode:i:1\r\n"
	imp, err := c.ImportRdpFile(ctx, &pb.RdpFile{Name: "/tmp/Office PC.rdp", Data: []byte(file)})
	if err != nil {
		t.Fatal(err)
	}
	h := imp.Host
	if h.Name != "Office PC" || h.Protocol != pb.Host_RDP || h.Address != "ts.corp.example" || h.Port != 3390 ||
		h.User != `corp\alice` || h.Gateway.GetAddress() != "gw.example:64000" || h.Gateway.BypassLocal || h.Id != "" ||
		h.SoundOff || !h.Microphone ||
		!strings.Contains(strings.Join(imp.Unsupported, ","), "printers") {
		t.Fatalf("import: %+v %q", h, imp.Unsupported)
	}
	if _, err := c.ImportRdpFile(ctx, &pb.RdpFile{Data: []byte("nothing")}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("a bad file: %v", err)
	}

	// Saved: only a password login; a gateway without its own user has no password.
	h.Password, h.Auth, h.PrivateKey, h.StartDir = "pw", pb.Host_KEY, "KEY", "/srv"
	h.Gateway.Password = "stray"
	saved, err := c.SaveHost(ctx, h)
	if err != nil {
		t.Fatal(err)
	}
	if saved.Auth != pb.Host_PASSWORD || saved.Password != "pw" || saved.PrivateKey != "" || saved.StartDir != "" ||
		saved.Gateway.GetPassword() != "" || saved.Protocol != pb.Host_RDP || saved.SoundOff || !saved.Microphone {
		t.Fatalf("saved: %+v", saved)
	}
	// An SSH host has neither.
	box, err := c.SaveHost(ctx, &pb.Host{Name: "box", Address: "b", User: "u", Auth: pb.Host_PASSWORD, SoundOff: true, Microphone: true})
	if err != nil || box.SoundOff || box.Microphone {
		t.Fatalf("ssh: %+v %v", box, err)
	}

	// Trust takes certificate lines only.
	cert, _ := rdpc.NormalizeKey(rdpc.KeyPrefix + strings.Repeat("B", 43))
	if _, err := c.TrustHostKey(ctx, &pb.TrustRequest{Id: saved.Id, Key: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA"}); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("an SSH key on an RDP host: %v", err)
	}
	tr, err := c.TrustHostKey(ctx, &pb.TrustRequest{Id: saved.Id, Key: cert})
	if err != nil || len(tr.HostKeys) != 1 || tr.HostKeys[0] != cert {
		t.Fatalf("trust: %+v %v", tr, err)
	}
	// Behind a gateway the certificate is checked while connecting.
	if k, err := c.ProbeHostKey(ctx, &pb.HostRef{Id: saved.Id}); err != nil || k.Status != pb.HostKey_KNOWN {
		t.Fatalf("probe behind a gateway: %+v %v", k, err)
	}

	// No terminal and no files on a remote desktop.
	if _, err := c.ListDir(ctx, &pb.DirRequest{Side: saved.Id}); status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("files of an RDP host: %v", err)
	}

	// A desktop that does not answer.
	l, _ := net.Listen("tcp", "127.0.0.1:0")
	port := l.Addr().(*net.TCPAddr).Port
	l.Close()
	direct, err := c.SaveHost(ctx, &pb.Host{Name: "down", Protocol: pb.Host_RDP, Address: "127.0.0.1", Port: uint32(port), User: "u", Auth: pb.Host_PASSWORD})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := c.ProbeHostKey(ctx, &pb.HostRef{Id: direct.Id}); status.Code(err) != codes.Unavailable {
		t.Fatalf("probe of a closed port: %v", err)
	}
	st, err := c.Desktop(ctx)
	if err != nil {
		t.Fatal(err)
	}
	st.Send(&pb.DesktopIn{Msg: &pb.DesktopIn_Open_{Open: &pb.DesktopIn_Open{HostId: direct.Id, Width: 800, Height: 600}}})
	if _, err := st.Recv(); status.Code(err) == codes.OK {
		t.Fatal("a desktop on a closed port opened")
	} else if rdpc.Available && status.Code(err) != codes.Unavailable {
		t.Fatalf("closed port: %v", err)
	}

	// A desktop of an SSH host.
	ssh, _ := c.SaveHost(ctx, &pb.Host{Name: "s", Address: "h", User: "u", Auth: pb.Host_PASSWORD})
	st, _ = c.Desktop(ctx)
	st.Send(&pb.DesktopIn{Msg: &pb.DesktopIn_Open_{Open: &pb.DesktopIn_Open{HostId: ssh.Id}}})
	if _, err := st.Recv(); status.Code(err) != codes.InvalidArgument {
		t.Fatalf("desktop of an SSH host: %v", err)
	}
}

func TestSplitRects(t *testing.T) {
	r := rdpc.Rect{W: 10, H: 7, Pixels: make([]byte, 10*7*4)}
	parts := splitRects([]rdpc.Rect{r}, 100) // 2 rows of 40 bytes each
	if len(parts) != 4 || parts[3].Y != 6 || parts[3].H != 1 || len(parts[3].Pixels) != 40 {
		t.Fatalf("parts: %+v", parts)
	}
	var sent []*pb.DesktopOut
	if err := sendFrames(func(m *pb.DesktopOut) error { sent = append(sent, m); return nil }, []rdpc.Rect{r, r}); err != nil || len(sent) != 1 {
		t.Fatalf("small rects in one message: %d %v", len(sent), err)
	}
}
