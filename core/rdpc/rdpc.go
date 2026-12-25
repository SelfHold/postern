// Package rdpc is the remote desktop (RDP) side of the core: the
// certificate check before the first connection, and sessions (through
// libfreerdp where the build has it, see session_freerdp.go).
//
// Trust works as for SSH host keys: the server's TLS certificate is probed
// and shown, the user confirms it, and its fingerprint is kept on the host
// ("x509 SHA256:<base64>"). A session accepts only a certificate on record.
package rdpc

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net"
	"strings"
	"time"
)

// KeyPrefix starts a trusted certificate in Host.HostKeys.
const KeyPrefix = "x509 SHA256:"

// ErrCertUnknown: the host has no trusted certificate on record yet.
var ErrCertUnknown = errors.New("the server's certificate is not trusted yet")

// ErrCertChanged: the server shows another certificate than the ones on record.
var ErrCertChanged = errors.New("the server's certificate has CHANGED since it was trusted")

// ErrUnsupported: this build has no RDP client (no libfreerdp).
var ErrUnsupported = errors.New("remote desktop is not available in this build")

const dialTimeout = 15 * time.Second

// Cert is a server certificate as the user is shown it.
type Cert struct {
	Key         string // KeyPrefix + base64: what Host.HostKeys keeps
	Fingerprint string // "SHA256:..."
	Subject     string
}

// CertOf describes a DER certificate.
func CertOf(der []byte) Cert {
	sum := sha256.Sum256(der)
	b64 := base64.RawStdEncoding.EncodeToString(sum[:])
	c := Cert{Key: KeyPrefix + b64, Fingerprint: "SHA256:" + b64}
	if x, err := x509.ParseCertificate(der); err == nil {
		c.Subject = x.Subject.String()
	}
	return c
}

// CertOfPEM describes the first certificate of a PEM chain (the server's).
func CertOfPEM(data []byte) (Cert, error) {
	for {
		var b *pem.Block
		b, data = pem.Decode(data)
		if b == nil {
			return Cert{}, errors.New("no certificate in the chain")
		}
		if b.Type == "CERTIFICATE" {
			return CertOf(b.Bytes), nil
		}
	}
}

// NormalizeKey checks a trusted certificate line and returns it in one form.
func NormalizeKey(line string) (string, error) {
	line = strings.TrimSpace(line)
	rest, ok := strings.CutPrefix(line, KeyPrefix)
	if !ok {
		return "", fmt.Errorf("not a certificate fingerprint (%s...)", KeyPrefix)
	}
	b, err := base64.RawStdEncoding.DecodeString(strings.TrimRight(rest, "="))
	if err != nil || len(b) != sha256.Size {
		return "", errors.New("bad certificate fingerprint")
	}
	return KeyPrefix + base64.RawStdEncoding.EncodeToString(b), nil
}

// Trusted reports whether key is among the trusted lines.
func Trusted(trusted []string, key string) bool {
	for _, t := range trusted {
		if n, err := NormalizeKey(t); err == nil && n == key {
			return true
		}
	}
	return false
}

// Check is the trust decision for a certificate a server showed.
func Check(trusted []string, c Cert) error {
	switch {
	case Trusted(trusted, c.Key):
		return nil
	case len(trusted) == 0:
		return ErrCertUnknown
	}
	return ErrCertChanged
}

// RDP negotiation (MS-RDPBCGR 2.2.1.1, 2.2.1.2).
const (
	protoSSL      = 0x1
	protoHybrid   = 0x2
	protoHybridEx = 0x8
	negReq        = 0x01
	negRsp        = 0x02
	negFailure    = 0x03
)

// Probe connects to address ("host:port"), asks for TLS as a client
// would, and returns the server's certificate. Nothing is sent after the
// TLS handshake: no credentials are involved.
func Probe(ctx context.Context, address string) (Cert, error) {
	d := net.Dialer{Timeout: dialTimeout}
	conn, err := d.DialContext(ctx, "tcp", address)
	if err != nil {
		return Cert{}, err
	}
	defer conn.Close()
	deadline := time.Now().Add(dialTimeout)
	if dl, ok := ctx.Deadline(); ok && dl.Before(deadline) {
		deadline = dl
	}
	_ = conn.SetDeadline(deadline)
	stop := context.AfterFunc(ctx, func() { conn.Close() })
	defer stop()

	if err := negotiate(conn); err != nil {
		return Cert{}, err
	}
	host, _, _ := net.SplitHostPort(address)
	tc := tls.Client(conn, &tls.Config{
		// The certificate is checked by the user, not by a CA: RDP servers
		// mostly have self-signed ones.
		InsecureSkipVerify: true,
		ServerName:         host,
		MinVersion:         tls.VersionTLS10,
	})
	if err := tc.HandshakeContext(ctx); err != nil {
		return Cert{}, fmt.Errorf("TLS: %w", err)
	}
	certs := tc.ConnectionState().PeerCertificates
	if len(certs) == 0 {
		return Cert{}, errors.New("the server sent no certificate")
	}
	return CertOf(certs[0].Raw), nil
}

// negotiate sends an X.224 Connection Request asking for TLS or NLA and
// reads the Connection Confirm.
func negotiate(rw io.ReadWriter) error {
	req := []byte{
		0x03, 0x00, 0x00, 19, // TPKT, length 19
		14, 0xE0, 0, 0, 0, 0, 0, // X.224 CR, LI 14
		negReq, 0, 8, 0, // RDP_NEG_REQ, length 8
		0, 0, 0, 0, // requestedProtocols, below
	}
	binary.LittleEndian.PutUint32(req[15:], protoSSL|protoHybrid|protoHybridEx)
	if _, err := rw.Write(req); err != nil {
		return err
	}
	var hdr [4]byte
	if _, err := io.ReadFull(rw, hdr[:]); err != nil {
		return fmt.Errorf("no RDP answer: %w", err)
	}
	n := int(binary.BigEndian.Uint16(hdr[2:]))
	if hdr[0] != 0x03 || n < 11 || n > 512 {
		return errors.New("not an RDP server")
	}
	body := make([]byte, n-4)
	if _, err := io.ReadFull(rw, body); err != nil {
		return fmt.Errorf("no RDP answer: %w", err)
	}
	if body[1]&0xF0 != 0xD0 {
		return errors.New("not an RDP server")
	}
	neg := body[7:]
	if len(neg) < 8 {
		return errors.New("the server offers no TLS (standard RDP security only)")
	}
	code := binary.LittleEndian.Uint32(neg[4:])
	switch neg[0] {
	case negRsp:
		if code == 0 {
			return errors.New("the server offers no TLS (standard RDP security only)")
		}
		return nil
	case negFailure:
		return fmt.Errorf("the server refused the security negotiation (code %d)", code)
	}
	return errors.New("not an RDP server")
}

// SplitUser reads "DOMAIN\user"; "user@domain" stays whole (a UPN).
func SplitUser(s string) (user, domain string) {
	if d, u, ok := strings.Cut(s, `\`); ok {
		return u, d
	}
	return s, ""
}

// Rect is a changed part of the desktop; Pixels are BGRA rows, alpha 255,
// stride W*4.
type Rect struct {
	X, Y, W, H int
	Pixels     []byte
}

// Update is what changed since the last Take.
type Update struct {
	Resized bool // the desktop has a new size (Width, Height); Rects cover it
	Width   int
	Height  int
	Rects   []Rect
}

// Options of a session.
type Options struct {
	Host     string
	Port     int
	User     string // "user", "DOMAIN\user" or "user@domain"
	Password string
	Width    int
	Height   int
	Trusted  []string // Host.HostKeys
	Gateway  *Gateway // nil = direct
	// Drive is a folder of this device shared into the session as the
	// drive DriveName (\\tsclient\Postern); "" = none.
	Drive string
	// Sound plays the session's sound on this device; Microphone records
	// this device's microphone into the session.
	Sound      bool
	Microphone bool
}

// DriveName is how the exchange folder shows on the server.
const DriveName = "Postern"

// Mouse buttons in Pointer.
const (
	ButtonLeft = 1 << iota
	ButtonRight
	ButtonMiddle
	ButtonBack
	ButtonForward
)

// clampSize keeps a requested desktop size within what servers accept.
func clampSize(w, h int) (int, int) {
	if w <= 0 || h <= 0 {
		return 1280, 800
	}
	w, h = min(max(w, 640), 8192), min(max(h, 480), 8192)
	return w &^ 1, h // an even width: some servers refuse odd ones
}
