package rdpc

import (
	"bytes"
	"errors"
	"net"
	"strconv"
	"strings"
	"unicode/utf16"
)

// FileSettings is what Postern takes from an .rdp file (as mstsc writes
// it): where to connect, as whom, and through which gateway.
type FileSettings struct {
	Host    string
	Port    int // 0 = 3389
	User    string
	Gateway *Gateway
	// Sound: the session's sound plays here (audiomode 0, mstsc's
	// default); Microphone: this device's microphone records into it
	// (audiocapturemode 1).
	Sound      bool
	Microphone bool
	// Unsupported names what the file asks for that Postern does not do
	// (device redirection, RemoteApp, ...), for the user to see.
	Unsupported []string
}

// Gateway is a Remote Desktop Gateway.
type Gateway struct {
	Host        string
	Port        int  // 0 = 443
	BypassLocal bool // connect directly to local addresses
	// SameCredentials: log in to the gateway with the host's user and
	// password; otherwise User and Password.
	SameCredentials bool
	User            string
	Password        string
}

// ParseFile reads an .rdp file: UTF-16 (with a byte order mark) or UTF-8
// lines "name:type:value". Unknown lines are skipped.
func ParseFile(data []byte) (FileSettings, error) {
	text, err := decodeText(data)
	if err != nil {
		return FileSettings{}, err
	}
	kv := map[string]string{}
	for line := range strings.SplitSeq(text, "\n") {
		name, rest, ok := strings.Cut(strings.TrimSpace(line), ":")
		if !ok {
			continue
		}
		_, value, ok := strings.Cut(rest, ":")
		if !ok {
			continue
		}
		kv[strings.ToLower(strings.TrimSpace(name))] = strings.TrimSpace(value)
	}
	num := func(k string, def int) int {
		if n, err := strconv.Atoi(kv[k]); err == nil {
			return n
		}
		return def
	}

	var fs FileSettings
	addr := kv["full address"]
	if addr == "" {
		return FileSettings{}, errors.New("the file has no address (full address)")
	}
	fs.Host, fs.Port = SplitAddr(addr)
	if fs.Host == "" {
		return FileSettings{}, errors.New("the file has a bad address: " + addr)
	}
	if p := num("server port", 0); fs.Port == 0 && p > 0 && p <= 65535 && p != DefaultPort {
		fs.Port = p
	}
	if fs.Port == DefaultPort {
		fs.Port = 0
	}
	fs.User = kv["username"]
	if d := kv["domain"]; d != "" && fs.User != "" && !strings.ContainsAny(fs.User, `\@`) {
		fs.User = d + `\` + fs.User
	}

	// gatewayusagemethod: 0, 4 = none; 1 = always; 2 = except local
	// addresses; 3 = the default (on when a gateway is named).
	if gh := kv["gatewayhostname"]; gh != "" {
		method := num("gatewayusagemethod", 3)
		if method == 1 || method == 2 || method == 3 {
			g := &Gateway{BypassLocal: method == 2 || num("gatewaybypasslocal", 0) != 0}
			g.Host, g.Port = SplitAddr(gh)
			if g.Port == 443 {
				g.Port = 0
			}
			// promptcredentialonce: the server's credentials are used for
			// the gateway too (mstsc's default).
			g.SameCredentials = num("promptcredentialonce", 1) != 0
			if g.Host != "" {
				fs.Gateway = g
			}
		}
	}

	// audiomode: 0 = play here, 1 = play on the remote computer, 2 = none.
	fs.Sound = num("audiomode", 0) == 0
	fs.Microphone = num("audiocapturemode", 0) != 0

	unsupported := []struct {
		on   bool
		what string
	}{
		{num("remoteapplicationmode", 0) != 0, "RemoteApp"},
		{kv["alternate shell"] != "" || kv["shell working directory"] != "", "alternate shell"},
		{kv["drivestoredirect"] != "", "drives"},
		{num("redirectprinters", 0) != 0, "printers"},
		{num("redirectsmartcards", 0) != 0, "smart cards"},
		{num("redirectcomports", 0) != 0, "COM ports"},
		{num("redirectposdevices", 0) != 0, "POS devices"},
		{num("redirectwebauthn", 0) != 0, "WebAuthn"},
		{kv["usbdevicestoredirect"] != "" || kv["devicestoredirect"] != "", "devices"},
		{kv["camerastoredirect"] != "", "cameras"},
		{num("audiomode", 0) == 1, "sound on the remote computer"},
		{num("use multimon", 0) != 0, "several monitors"},
		{num("enablerdsaadauth", 0) != 0, "Microsoft Entra sign-in"},
		{kv["kdcproxyname"] != "", "KDC proxy"},
		{kv["password 51"] != "", "saved password (encrypted by Windows)"},
	}
	for _, u := range unsupported {
		if u.on {
			fs.Unsupported = append(fs.Unsupported, u.what)
		}
	}
	return fs, nil
}

// DefaultPort of RDP.
const DefaultPort = 3389

// SplitAddr reads "host", "host:port", "[v6]:port" or a bare IPv6 address.
func SplitAddr(s string) (string, int) {
	if h, p, err := net.SplitHostPort(s); err == nil {
		n, err := strconv.Atoi(p)
		if err != nil || n < 1 || n > 65535 {
			return "", 0
		}
		return h, n
	}
	return strings.Trim(s, "[]"), 0
}

func decodeText(b []byte) (string, error) {
	switch {
	case bytes.HasPrefix(b, []byte{0xFF, 0xFE}):
		return utf16Text(b[2:], false)
	case bytes.HasPrefix(b, []byte{0xFE, 0xFF}):
		return utf16Text(b[2:], true)
	case bytes.HasPrefix(b, []byte{0xEF, 0xBB, 0xBF}):
		return string(b[3:]), nil
	case len(b) >= 2 && b[1] == 0 && b[0] != 0:
		return utf16Text(b, false) // UTF-16LE without a mark
	}
	return string(b), nil
}

func utf16Text(b []byte, bigEndian bool) (string, error) {
	if len(b)%2 != 0 {
		b = b[:len(b)-1]
	}
	u := make([]uint16, len(b)/2)
	for i := range u {
		if bigEndian {
			u[i] = uint16(b[2*i])<<8 | uint16(b[2*i+1])
		} else {
			u[i] = uint16(b[2*i+1])<<8 | uint16(b[2*i])
		}
	}
	return string(utf16.Decode(u)), nil
}
