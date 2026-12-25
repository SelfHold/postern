package vm

import (
	"context"
	"io"
	"net"
	"time"
)

// connectionRequest is an RDP X.224 Connection Request asking for TLS or
// NLA: TPKT header, X.224 CR, RDP negotiation request.
var connectionRequest = []byte{
	0x03, 0x00, 0x00, 0x13,
	0x0e, 0xe0, 0x00, 0x00, 0x00, 0x00, 0x00,
	0x01, 0x00, 0x08, 0x00, 0x03, 0x00, 0x00, 0x00,
}

// ProbeRDP reports whether an RDP server answers at addr. A TCP connect
// alone says nothing here: QEMU's user network accepts on the forwarded
// port even while nothing listens in the guest, then closes.
func ProbeRDP(ctx context.Context, addr string, timeout time.Duration) bool {
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	var d net.Dialer
	c, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return false
	}
	defer c.Close()
	dl, _ := ctx.Deadline()
	c.SetDeadline(dl)
	if _, err := c.Write(connectionRequest); err != nil {
		return false
	}
	var tpkt [4]byte
	if _, err := io.ReadFull(c, tpkt[:]); err != nil {
		return false
	}
	return tpkt[0] == 0x03 && tpkt[1] == 0x00
}
