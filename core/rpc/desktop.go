package rpc

import (
	"context"
	"errors"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/SelfHold/postern/core/hosts"
	"github.com/SelfHold/postern/core/rdpc"
	"github.com/SelfHold/postern/core/rpc/pb"
)

// probeCert is ProbeHostKey of an RDP host: the certificate a session
// last refused, or else the server's, probed directly. A server behind a
// gateway is only reached by a session, so without a refused certificate
// there is nothing to show yet: it is checked while connecting.
func (s *Service) probeCert(ctx context.Context, h hosts.Host) (*pb.HostKey, error) {
	s.certMu.Lock()
	ce := s.certs[h.ID]
	s.certMu.Unlock()
	if ce != nil {
		out := &pb.HostKey{Status: pb.HostKey_UNKNOWN, Key: ce.Cert.Key, Fingerprint: ce.Cert.Fingerprint,
			Type: "x509", Subject: ce.Cert.Subject}
		if ce.Changed {
			out.Status = pb.HostKey_CHANGED
		}
		if ce.Gateway {
			out.Type = "x509 (gateway)"
		}
		return out, nil
	}
	if h.Gateway != nil {
		return &pb.HostKey{Status: pb.HostKey_KNOWN, Type: "x509"}, nil
	}
	c, err := rdpc.Probe(ctx, net.JoinHostPort(h.Address, strconv.Itoa(h.PortOrDefault())))
	if err != nil {
		return nil, status.Error(codes.Unavailable, err.Error())
	}
	out := &pb.HostKey{Key: c.Key, Fingerprint: c.Fingerprint, Type: "x509", Subject: c.Subject}
	switch err := rdpc.Check(h.HostKeys, c); {
	case err == nil:
		out.Status = pb.HostKey_KNOWN
	case errors.Is(err, rdpc.ErrCertChanged):
		out.Status = pb.HostKey_CHANGED
	default:
		out.Status = pb.HostKey_UNKNOWN
	}
	return out, nil
}

func (s *Service) ImportRdpFile(_ context.Context, in *pb.RdpFile) (*pb.RdpImport, error) {
	fs, err := rdpc.ParseFile(in.Data)
	if err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	name := strings.TrimSuffix(filepath.Base(in.Name), filepath.Ext(in.Name))
	if name == "" || name == "." {
		name = fs.Host
	}
	h := &pb.Host{Protocol: pb.Host_RDP, Name: name, Address: fs.Host, Port: uint32(fs.Port), User: fs.User,
		Auth: pb.Host_PASSWORD, SoundOff: !fs.Sound, Microphone: fs.Microphone}
	if g := fs.Gateway; g != nil {
		addr := g.Host
		if g.Port != 0 {
			addr = net.JoinHostPort(g.Host, strconv.Itoa(g.Port))
		}
		h.Gateway = &pb.RdpGateway{Address: addr, BypassLocal: g.BypassLocal}
	}
	return &pb.RdpImport{Host: h, Unsupported: fs.Unsupported}, nil
}

// rdpOptions is what a session of h needs.
func rdpOptions(h hosts.Host, width, height int) rdpc.Options {
	o := rdpc.Options{Host: h.Address, Port: h.Port, User: h.User, Password: h.Password,
		Width: width, Height: height, Trusted: h.HostKeys, Sound: !h.SoundOff, Microphone: h.Microphone}
	if g := h.Gateway; g != nil {
		host, port := rdpc.SplitAddr(g.Address)
		o.Gateway = &rdpc.Gateway{Host: host, Port: port, BypassLocal: g.BypassLocal,
			SameCredentials: g.User == "", User: g.User, Password: g.Password}
	}
	return o
}

// Frames go out in messages of about this size; a frame of a whole
// desktop is split in strips.
const maxFrameBytes = 2 << 20

// minFrameGap paces frames (about 60 per second at most).
const minFrameGap = 16 * time.Millisecond

func (s *Service) Desktop(stream grpc.BidiStreamingServer[pb.DesktopIn, pb.DesktopOut]) error {
	first, err := stream.Recv()
	if err != nil {
		return err
	}
	open := first.GetOpen()
	if open == nil {
		return status.Error(codes.InvalidArgument, "the first message must be open")
	}
	h, err := s.store.Get(open.HostId)
	if err != nil {
		return mapErr(err)
	}
	if !h.IsRDP() {
		return status.Error(codes.InvalidArgument, h.Name+" is not a remote desktop")
	}
	ctx := stream.Context()
	o := rdpOptions(h, int(open.Width), int(open.Height))
	if dir := s.shareOf(h.ID); dir != "" {
		if err := os.MkdirAll(dir, 0o700); err == nil {
			o.Drive = dir
		}
	}
	sess, err := rdpc.Connect(ctx, o)
	if err != nil {
		var ce *rdpc.CertError
		if errors.As(err, &ce) {
			s.certMu.Lock()
			s.certs[h.ID] = ce
			s.certMu.Unlock()
			return mapErr(err)
		}
		if errors.Is(err, context.Canceled) {
			return status.Error(codes.Canceled, "cancelled")
		}
		return status.Error(codes.Unavailable, err.Error())
	}
	defer sess.Close()

	var sendMu sync.Mutex
	send := func(m *pb.DesktopOut) error {
		sendMu.Lock()
		defer sendMu.Unlock()
		return stream.Send(m)
	}
	u := sess.Take()
	if err := send(&pb.DesktopOut{Msg: &pb.DesktopOut_Opened{Opened: &pb.DesktopOut_Size{
		Width: uint32(u.Width), Height: uint32(u.Height)}}}); err != nil {
		return err
	}
	if err := sendFrames(send, u.Rects); err != nil {
		return err
	}

	// Input from the app.
	go func() {
		for {
			in, err := stream.Recv()
			if err != nil {
				sess.Close()
				return
			}
			switch m := in.Msg.(type) {
			case *pb.DesktopIn_Pointer_:
				p := m.Pointer
				sess.Pointer(int(p.X), int(p.Y), p.Buttons, int(p.Wheel), int(p.Hwheel))
			case *pb.DesktopIn_Key_:
				sess.Key(m.Key.Usage, m.Key.Down)
			case *pb.DesktopIn_ReleaseAll:
				sess.ReleaseAll()
			case *pb.DesktopIn_Clipboard:
				sess.SetClipboard(m.Clipboard)
			case *pb.DesktopIn_ClipboardPng:
				_ = sess.SetClipboardImage(m.ClipboardPng) // not an image we can read: nothing offered
			}
		}
	}()

	last := time.Now()
	for {
		select {
		case <-sess.Changed():
			if gap := time.Since(last); gap < minFrameGap {
				time.Sleep(minFrameGap - gap) // more changes gather meanwhile
			}
			last = time.Now()
			u := sess.Take()
			if u.Resized {
				if err := send(&pb.DesktopOut{Msg: &pb.DesktopOut_Resized{Resized: &pb.DesktopOut_Size{
					Width: uint32(u.Width), Height: uint32(u.Height)}}}); err != nil {
					return err
				}
			}
			if err := sendFrames(send, u.Rects); err != nil {
				return err
			}
		case c := <-sess.Clipboard():
			m := &pb.DesktopOut{Msg: &pb.DesktopOut_Clipboard{Clipboard: c.Text}}
			if c.PNG != nil {
				m.Msg = &pb.DesktopOut_ClipboardPng{ClipboardPng: c.PNG}
			}
			if err := send(m); err != nil {
				return err
			}
		case <-sess.Done():
			why := ""
			if err := sess.Err(); err != nil {
				why = err.Error()
			}
			return send(&pb.DesktopOut{Msg: &pb.DesktopOut_Closed{Closed: why}})
		case <-ctx.Done():
			return nil
		}
	}
}

// sendFrames sends rects in messages of at most about maxFrameBytes.
func sendFrames(send func(*pb.DesktopOut) error, rects []rdpc.Rect) error {
	var cur []*pb.Rect
	size := 0
	flush := func() error {
		if len(cur) == 0 {
			return nil
		}
		err := send(&pb.DesktopOut{Msg: &pb.DesktopOut_Frame{Frame: &pb.Frame{Rects: cur}}})
		cur, size = nil, 0
		return err
	}
	for _, r := range splitRects(rects, maxFrameBytes) {
		if size > 0 && size+len(r.Pixels) > maxFrameBytes {
			if err := flush(); err != nil {
				return err
			}
		}
		cur = append(cur, &pb.Rect{X: uint32(r.X), Y: uint32(r.Y), Width: uint32(r.W), Height: uint32(r.H), Pixels: r.Pixels})
		size += len(r.Pixels)
	}
	return flush()
}

// splitRects cuts rects larger than limit bytes into strips of whole rows.
func splitRects(rects []rdpc.Rect, limit int) []rdpc.Rect {
	var out []rdpc.Rect
	for _, r := range rects {
		row := r.W * 4
		if len(r.Pixels) <= limit || row == 0 {
			out = append(out, r)
			continue
		}
		rows := max(1, limit/row)
		for y := 0; y < r.H; y += rows {
			n := min(rows, r.H-y)
			out = append(out, rdpc.Rect{X: r.X, Y: r.Y + y, W: r.W, H: n, Pixels: r.Pixels[y*row : (y+n)*row]})
		}
	}
	return out
}
