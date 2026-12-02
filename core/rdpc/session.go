package rdpc

import (
	"crypto/x509"
	"encoding/pem"
	"errors"
	"fmt"
	"image"
	"strings"
	"sync"
	"unicode/utf16"
)

// CertError: a certificate the session met is not trusted. The app shows
// Cert and, once the user trusts it, connects again.
type CertError struct {
	Cert    Cert
	Gateway bool // the Remote Desktop Gateway's, not the server's
	Changed bool // the host trusts other certificates
}

func (e *CertError) Error() string {
	who := "server"
	if e.Gateway {
		who = "gateway"
	}
	if e.Changed {
		return fmt.Sprintf("the %s's certificate has CHANGED since it was trusted", who)
	}
	return fmt.Sprintf("the %s's certificate is not trusted yet", who)
}

func (e *CertError) Unwrap() error {
	if e.Changed {
		return ErrCertChanged
	}
	return ErrCertUnknown
}

// authMissing is why FreeRDP asked for credentials (rdp_auth_reason):
// Postern never prompts, so a user or password is not set.
func authMissing(reason int) error {
	switch reason {
	case 3, 4, 5: // GW_AUTH_HTTP, GW_AUTH_RDG, GW_AUTH_RPC
		return errors.New("the gateway needs a user and password: set them on the host (or its gateway)")
	case 6, 8: // AUTH_SMARTCARD_PIN, AUTH_FIDO_PIN
		return errors.New("the server asks for a smart card or security key, which is not supported")
	}
	return errors.New("the server needs a user and password: set them on the host")
}

// verifyCert decides a certificate a session met. A gateway's is accepted
// when a public CA vouches for it, as a browser would, or when the user
// trusted it; the server's only when the user trusted it. gatewayKey is
// the gateway certificate accepted in this session, so it does not count
// as "another certificate" of the server.
func verifyCert(trusted []string, chainPEM []byte, host string, gateway bool, gatewayKey string) (Cert, error) {
	c, err := CertOfPEM(chainPEM)
	if err != nil {
		return Cert{}, err
	}
	if Trusted(trusted, c.Key) || gateway && caValid(chainPEM, host) {
		return c, nil
	}
	changed := false
	if !gateway {
		for _, t := range trusted {
			if k, err := NormalizeKey(t); err == nil && k != gatewayKey {
				changed = true
			}
		}
	}
	return c, &CertError{Cert: c, Gateway: gateway, Changed: changed}
}

// caValid checks a PEM chain against the system's roots and host name.
func caValid(chainPEM []byte, host string) bool {
	var certs []*x509.Certificate
	for rest := chainPEM; ; {
		var b *pem.Block
		b, rest = pem.Decode(rest)
		if b == nil {
			break
		}
		if c, err := x509.ParseCertificate(b.Bytes); err == nil {
			certs = append(certs, c)
		}
	}
	if len(certs) == 0 || host == "" {
		return false
	}
	inter := x509.NewCertPool()
	for _, c := range certs[1:] {
		inter.AddCert(c)
	}
	_, err := certs[0].Verify(x509.VerifyOptions{DNSName: host, Intermediates: inter})
	return err == nil
}

// frame is the session's copy of the desktop and what changed in it. It
// is written on the session's thread and read by Take.
type frame struct {
	mu      sync.Mutex
	pix     []byte // BGRA, stride w*4
	w, h    int
	dirty   []image.Rectangle
	resized bool
	changed chan struct{}
}

func newFrame() *frame { return &frame{changed: make(chan struct{}, 1)} }

func (f *frame) notify() {
	select {
	case f.changed <- struct{}{}:
	default:
	}
}

// resize takes a new desktop of w×h from src (stride bytes per row).
func (f *frame) resize(src []byte, stride, w, h int) {
	f.mu.Lock()
	f.w, f.h = w, h
	f.pix = make([]byte, w*h*4)
	f.copyLocked(src, stride, image.Rect(0, 0, w, h))
	f.dirty = []image.Rectangle{image.Rect(0, 0, w, h)}
	f.resized = true
	f.mu.Unlock()
	f.notify()
}

// paint takes the part r of src.
func (f *frame) paint(src []byte, stride, w, h int, r image.Rectangle) {
	f.mu.Lock()
	if w != f.w || h != f.h {
		f.mu.Unlock()
		f.resize(src, stride, w, h)
		return
	}
	r = r.Intersect(image.Rect(0, 0, w, h))
	if r.Empty() {
		f.mu.Unlock()
		return
	}
	f.copyLocked(src, stride, r)
	f.addLocked(r)
	f.mu.Unlock()
	f.notify()
}

const maxDirty = 64

func (f *frame) addLocked(r image.Rectangle) {
	for i, d := range f.dirty {
		if r.In(d) {
			return
		}
		if d.In(r) {
			f.dirty[i] = r
			return
		}
	}
	f.dirty = append(f.dirty, r)
	if len(f.dirty) > maxDirty {
		u := f.dirty[0]
		for _, d := range f.dirty[1:] {
			u = u.Union(d)
		}
		f.dirty = []image.Rectangle{u}
	}
}

// copyLocked copies r from src, making every pixel opaque.
func (f *frame) copyLocked(src []byte, stride int, r image.Rectangle) {
	for y := r.Min.Y; y < r.Max.Y; y++ {
		s := src[y*stride+r.Min.X*4 : y*stride+r.Max.X*4]
		d := f.pix[(y*f.w+r.Min.X)*4 : (y*f.w+r.Max.X)*4]
		copy(d, s)
		for i := 3; i < len(d); i += 4 {
			d[i] = 0xFF
		}
	}
}

// take returns what changed since the last call, with its pixels.
func (f *frame) take() Update {
	f.mu.Lock()
	defer f.mu.Unlock()
	u := Update{Resized: f.resized, Width: f.w, Height: f.h}
	f.resized = false
	for _, r := range f.dirty {
		px := make([]byte, 0, r.Dx()*r.Dy()*4)
		for y := r.Min.Y; y < r.Max.Y; y++ {
			px = append(px, f.pix[(y*f.w+r.Min.X)*4:(y*f.w+r.Max.X)*4]...)
		}
		u.Rects = append(u.Rects, Rect{X: r.Min.X, Y: r.Min.Y, W: r.Dx(), H: r.Dy(), Pixels: px})
	}
	f.dirty = nil
	return u
}

// Pointer flags (MS-RDPBCGR 2.2.8.1.1.3.1.1.3).
const (
	ptrMove       = 0x0800
	ptrDown       = 0x8000
	ptrButton1    = 0x1000 // left
	ptrButton2    = 0x2000 // right
	ptrButton3    = 0x4000 // middle
	ptrWheel      = 0x0200
	ptrHWheel     = 0x0400
	ptrXDown      = 0x8000
	ptrXButton1   = 0x0001
	ptrXButton2   = 0x0002
	wheelMask     = 0x01FF
	wheelStep     = 120
	flagsGateway  = 0x20 // VERIFY_CERT_FLAG_GATEWAY
	inputPointer  = 1
	inputKey      = 2
	inputRelease  = 3
	inputClip     = 4
	pollMillis    = 100
	maxQueuedEvts = 4096
)

// Clipboard text is capped: a bigger copy is not sent.
const maxClipboard = 1 << 20

// clipToServer is clipboard text as the server takes it: UTF-16LE with
// CRLF line ends and a terminating 0. nil = no text.
func clipToServer(text string) []byte {
	if text == "" {
		return nil
	}
	text = strings.ReplaceAll(strings.ReplaceAll(text, "\r\n", "\n"), "\n", "\r\n")
	u := utf16.Encode([]rune(text))
	out := make([]byte, 0, len(u)*2+2)
	for _, c := range u {
		out = append(out, byte(c), byte(c>>8))
	}
	return append(out, 0, 0)
}

// clipFromServer reads the server's clipboard text (UTF-16LE, up to the
// first 0), with LF line ends.
func clipFromServer(b []byte) string {
	u := make([]uint16, 0, len(b)/2)
	for i := 0; i+1 < len(b); i += 2 {
		c := uint16(b[i]) | uint16(b[i+1])<<8
		if c == 0 {
			break
		}
		u = append(u, c)
	}
	return strings.ReplaceAll(string(utf16.Decode(u)), "\r\n", "\n")
}

// latest keeps only the newest value: a slow reader skips old clipboards.
type latest struct {
	ch chan Clip
}

func newLatest() latest { return latest{ch: make(chan Clip, 1)} }

func (l latest) put(v Clip) {
	for {
		select {
		case l.ch <- v:
			return
		default:
			select {
			case <-l.ch:
			default:
			}
		}
	}
}

// clipState remembers what both sides last had on the clipboard, so what
// came from the server is not offered back to it (which would loop).
type clipState struct {
	mu    sync.Mutex
	text  string
	image [32]byte // pixel hash
}

// fresh reports whether the clipboard (text, or an image by its pixel
// hash) differs from the last one, and makes it the last one.
func (cs *clipState) fresh(text string, image [32]byte, isImage bool) bool {
	cs.mu.Lock()
	defer cs.mu.Unlock()
	if isImage {
		if image == cs.image {
			return false
		}
		cs.image, cs.text = image, "\x00" // no text matches
		return true
	}
	if text == cs.text {
		return false
	}
	cs.text, cs.image = text, [32]byte{}
	return true
}

type inputEvent struct {
	format        uint32
	data          []byte
	kind          int
	x, y          int
	buttons       uint32
	wheel, hwheel int
	usage         uint32
	down          bool
}
