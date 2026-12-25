package rdpc

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/binary"
	"encoding/pem"
	"errors"
	"image"
	"io"
	"math/big"
	"net"
	"slices"
	"strings"
	"testing"
	"time"
	"unicode/utf16"
)

// A file as mstsc writes it (names changed).
const sampleFile = `screen mode id:i:2
use multimon:i:0
desktopwidth:i:1920
desktopheight:i:1080
session bpp:i:32
full address:s:ts4.corp.example
username:s:corp\alice
audiomode:i:0
redirectprinters:i:1
redirectsmartcards:i:1
redirectclipboard:i:1
redirectwebauthn:i:1
drivestoredirect:s:
alternate shell:s:
gatewayhostname:s:rdp.example.com:64000
gatewayusagemethod:i:2
gatewaycredentialssource:i:0
gatewayprofileusagemethod:i:1
promptcredentialonce:i:1
`

func utf16le(s string) []byte {
	out := []byte{0xFF, 0xFE}
	for _, u := range utf16.Encode([]rune(s)) {
		out = binary.LittleEndian.AppendUint16(out, u)
	}
	return out
}

func TestParseFile(t *testing.T) {
	for name, data := range map[string][]byte{
		"utf-8":          []byte(sampleFile),
		"utf-16le":       utf16le(strings.ReplaceAll(sampleFile, "\n", "\r\n")),
		"utf-8 with bom": append([]byte{0xEF, 0xBB, 0xBF}, sampleFile...),
	} {
		fs, err := ParseFile(data)
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if fs.Host != "ts4.corp.example" || fs.Port != 0 || fs.User != `corp\alice` {
			t.Fatalf("%s: %+v", name, fs)
		}
		g := fs.Gateway
		if g == nil || g.Host != "rdp.example.com" || g.Port != 64000 || !g.BypassLocal || !g.SameCredentials {
			t.Fatalf("%s: gateway %+v", name, g)
		}
		if !fs.Sound || fs.Microphone {
			t.Fatalf("%s: sound %v, microphone %v", name, fs.Sound, fs.Microphone)
		}
		want := []string{"printers", "smart cards", "WebAuthn"}
		if !slices.Equal(fs.Unsupported, want) {
			t.Fatalf("%s: unsupported %q", name, fs.Unsupported)
		}
	}

	fs, err := ParseFile([]byte("full address:s:[2001:db8::1]:3390\nusername:s:bob\ndomain:s:CORP\ngatewayhostname:s:gw\ngatewayusagemethod:i:0\n"))
	if err != nil || fs.Host != "2001:db8::1" || fs.Port != 3390 || fs.User != `CORP\bob` || fs.Gateway != nil {
		t.Fatalf("v6, domain, gateway off: %+v %v", fs, err)
	}
	fs, _ = ParseFile([]byte("full address:s:h\nserver port:i:3391\nredirectclipboard:i:0\naudiomode:i:2\n"))
	if fs.Port != 3391 || len(fs.Unsupported) != 0 || fs.Sound || fs.Microphone {
		t.Fatalf("server port, no sound: %+v", fs)
	}
	fs, _ = ParseFile([]byte("full address:s:h\naudiocapturemode:i:1\n"))
	if !fs.Sound || !fs.Microphone || len(fs.Unsupported) != 0 {
		t.Fatalf("microphone: %+v", fs)
	}
	fs, _ = ParseFile([]byte("full address:s:h\naudiomode:i:1\n"))
	if fs.Sound || !slices.Equal(fs.Unsupported, []string{"sound on the remote computer"}) {
		t.Fatalf("sound on the server: %+v", fs)
	}
	if _, err := ParseFile([]byte("username:s:x\n")); err == nil {
		t.Fatal("a file without an address was read")
	}
}

func TestScancode(t *testing.T) {
	for usage, want := range map[uint32]uint32{
		0x00070004: 0x1E,          // a
		0x00070028: 0x1C,          // enter
		0x00070052: kbdExt | 0x48, // up
		0x000700E6: kbdExt | 0x38, // right alt
		0x00070048: scanPause,
	} {
		if got, ok := Scancode(usage); !ok || got != want {
			t.Errorf("%#x: %#x %v", usage, got, ok)
		}
	}
	if _, ok := Scancode(0x000C00E9); ok { // consumer page: volume up
		t.Error("a consumer key has a scancode")
	}
}

func testCert(t *testing.T, cn string, ca *x509.Certificate, caKey *ecdsa.PrivateKey) (*x509.Certificate, *ecdsa.PrivateKey, []byte) {
	t.Helper()
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	tmpl := &x509.Certificate{
		SerialNumber: big.NewInt(time.Now().UnixNano()), Subject: pkix.Name{CommonName: cn}, DNSNames: []string{cn},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour),
		KeyUsage: x509.KeyUsageDigitalSignature | x509.KeyUsageCertSign, BasicConstraintsValid: true, IsCA: ca == nil,
		ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}
	parent, signer := tmpl, key
	if ca != nil {
		parent, signer = ca, caKey
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, parent, &key.PublicKey, signer)
	if err != nil {
		t.Fatal(err)
	}
	c, _ := x509.ParseCertificate(der)
	return c, key, der
}

func pemOf(ders ...[]byte) []byte {
	var out []byte
	for _, d := range ders {
		out = append(out, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: d})...)
	}
	return out
}

func TestTrust(t *testing.T) {
	_, _, srvDER := testCert(t, "srv", nil, nil)
	_, _, gwDER := testCert(t, "gw.example", nil, nil)
	srv, gw := CertOf(srvDER), CertOf(gwDER)
	if !strings.HasPrefix(srv.Key, KeyPrefix) || srv.Subject != "CN=srv" || srv.Fingerprint != "SHA256:"+strings.TrimPrefix(srv.Key, KeyPrefix) {
		t.Fatalf("cert: %+v", srv)
	}
	if k, err := NormalizeKey(" " + srv.Key + "= "); err != nil || k != srv.Key {
		t.Fatalf("normalize: %q %v", k, err)
	}
	for _, bad := range []string{"ssh-ed25519 AAAA", KeyPrefix + "AAAA", ""} {
		if _, err := NormalizeKey(bad); err == nil {
			t.Errorf("%q accepted", bad)
		}
	}

	// The server's: only a trusted one.
	if _, err := verifyCert(nil, pemOf(srvDER), "srv", false, ""); !errors.Is(err, ErrCertUnknown) {
		t.Fatalf("first time: %v", err)
	}
	if _, err := verifyCert([]string{srv.Key}, pemOf(srvDER), "srv", false, ""); err != nil {
		t.Fatalf("trusted: %v", err)
	}
	var ce *CertError
	if _, err := verifyCert([]string{gw.Key}, pemOf(srvDER), "srv", false, ""); !errors.As(err, &ce) || !ce.Changed || ce.Gateway {
		t.Fatalf("changed: %v", err)
	}
	// The gateway's certificate on record does not make the server's "changed".
	if _, err := verifyCert([]string{gw.Key}, pemOf(srvDER), "srv", false, gw.Key); !errors.As(err, &ce) || ce.Changed {
		t.Fatalf("after the gateway: %v", err)
	}
	// A gateway: trusted by the user, or not at all (no public CA here).
	if _, err := verifyCert(nil, pemOf(gwDER), "gw.example", true, ""); !errors.As(err, &ce) || !ce.Gateway || ce.Cert.Key != gw.Key {
		t.Fatalf("gateway: %v", err)
	}
	if _, err := verifyCert([]string{gw.Key}, pemOf(gwDER), "gw.example", true, ""); err != nil {
		t.Fatalf("trusted gateway: %v", err)
	}
	if caValid(pemOf(gwDER), "gw.example") {
		t.Fatal("a self-signed certificate passed as CA-signed")
	}
	if Check([]string{srv.Key}, srv) != nil || !errors.Is(Check(nil, srv), ErrCertUnknown) || !errors.Is(Check([]string{gw.Key}, srv), ErrCertChanged) {
		t.Fatal("Check")
	}
}

// fakeRDP answers the X.224 negotiation like a server, then speaks TLS.
func fakeRDP(t *testing.T, der []byte, key *ecdsa.PrivateKey, selected uint32) string {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { l.Close() })
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				return
			}
			go func() {
				defer c.Close()
				var hdr [4]byte
				if _, err := io.ReadFull(c, hdr[:]); err != nil {
					return
				}
				rest := make([]byte, int(binary.BigEndian.Uint16(hdr[2:]))-4)
				if _, err := io.ReadFull(c, rest); err != nil {
					return
				}
				resp := []byte{0x03, 0, 0, 19, 14, 0xD0, 0, 0, 0x12, 0x34, 0, negRsp, 0, 8, 0, 0, 0, 0, 0}
				binary.LittleEndian.PutUint32(resp[15:], selected)
				c.Write(resp)
				if selected == 0 {
					return
				}
				tc := tls.Server(c, &tls.Config{Certificates: []tls.Certificate{{Certificate: [][]byte{der}, PrivateKey: key}}})
				tc.Handshake()
				io.Copy(io.Discard, tc)
			}()
		}
	}()
	return l.Addr().String()
}

func TestProbe(t *testing.T) {
	_, key, der := testCert(t, "win", nil, nil)
	c, err := Probe(context.Background(), fakeRDP(t, der, key, protoHybrid))
	if err != nil || c.Key != CertOf(der).Key {
		t.Fatalf("probe: %+v %v", c, err)
	}
	if _, err := Probe(context.Background(), fakeRDP(t, der, key, 0)); err == nil || !strings.Contains(err.Error(), "no TLS") {
		t.Fatalf("standard security only: %v", err)
	}
}

func TestFrame(t *testing.T) {
	f := newFrame()
	src := make([]byte, 4*3*4) // 4×3, stride 16, alpha 0
	for i := range src {
		src[i] = byte(i)
	}
	for i := 3; i < len(src); i += 4 {
		src[i] = 0
	}
	f.resize(src, 16, 4, 3)
	<-f.changed
	u := f.take()
	if !u.Resized || u.Width != 4 || u.Height != 3 || len(u.Rects) != 1 || len(u.Rects[0].Pixels) != 48 || u.Rects[0].Pixels[3] != 0xFF {
		t.Fatalf("first update: %+v", u)
	}
	src[16+4] = 99 // (1,1)
	f.paint(src, 16, 4, 3, rectOf(1, 1, 2, 1))
	f.paint(src, 16, 4, 3, rectOf(1, 1, 1, 1)) // inside the first
	f.paint(src, 16, 4, 3, rectOf(3, 2, 5, 5)) // clipped to 1×1
	u = f.take()
	if u.Resized || len(u.Rects) != 2 || u.Rects[0].Pixels[0] != 99 || u.Rects[1].W != 1 || u.Rects[1].H != 1 {
		t.Fatalf("paint: %+v", u)
	}
	if u := f.take(); len(u.Rects) != 0 {
		t.Fatalf("nothing new: %+v", u)
	}
	for i := range maxDirty + 5 {
		f.paint(src, 16, 4, 3, rectOf(i%4, 0, 1, 1).Add(pt(0, i%3)))
	}
	if u := f.take(); len(u.Rects) > maxDirty {
		t.Fatalf("%d rects kept", len(u.Rects))
	}
}

func TestClampSize(t *testing.T) {
	for _, c := range [][4]int{{0, 0, 1280, 800}, {1921, 1080, 1920, 1080}, {100, 100, 640, 480}, {99999, 99999, 8192, 8192}} {
		if w, h := clampSize(c[0], c[1]); w != c[2] || h != c[3] {
			t.Errorf("%v: %d×%d", c, w, h)
		}
	}
	if u, d := SplitUser(`CORP\alice`); u != "alice" || d != "CORP" {
		t.Fatal("domain user")
	}
	if u, d := SplitUser("alice@corp.example"); u != "alice@corp.example" || d != "" {
		t.Fatal("upn")
	}
}

func rectOf(x, y, w, h int) image.Rectangle { return image.Rect(x, y, x+w, y+h) }

func pt(x, y int) image.Point { return image.Pt(x, y) }

func TestClipboardText(t *testing.T) {
	b := clipToServer("a\nб\r\n😀")
	if len(b)%2 != 0 || b[len(b)-1] != 0 || b[len(b)-2] != 0 {
		t.Fatalf("not 0-terminated UTF-16: %v", b)
	}
	if got := clipFromServer(b); got != "a\nб\n😀" {
		t.Fatalf("round trip: %q", got)
	}
	if clipToServer("") != nil || clipFromServer([]byte{'x', 0, 0, 0, 'y', 0}) != "x" {
		t.Fatal("empty text, or text after the 0")
	}
}

func TestLatest(t *testing.T) {
	l := newLatest()
	l.put(Clip{Text: "a"})
	l.put(Clip{Text: "b"})
	if v := <-l.ch; v.Text != "b" {
		t.Fatalf("got %q", v)
	}
}

func TestAuthMissing(t *testing.T) {
	if !strings.Contains(authMissing(4).Error(), "gateway") || !strings.Contains(authMissing(0).Error(), "server") ||
		strings.Contains(authMissing(0).Error(), "cancel") {
		t.Fatal(authMissing(4), authMissing(0))
	}
}
