//go:build !(linux && cgo && !android)

package rdpc

import "context"

// Available reports whether this build can open remote desktops.
const Available = false

// Session is not available in this build.
type Session struct{}

// Connect fails: this build has no RDP client.
func Connect(context.Context, Options) (*Session, error) { return nil, ErrUnsupported }

func (*Session) Changed() <-chan struct{}              { return nil }
func (*Session) Take() Update                          { return Update{} }
func (*Session) Done() <-chan struct{}                 { return nil }
func (*Session) Err() error                            { return ErrUnsupported }
func (*Session) Close()                                {}
func (*Session) Pointer(x, y int, b uint32, w, hw int) {}
func (*Session) Key(usage uint32, down bool)           {}
func (*Session) Clipboard() <-chan Clip                { return nil }
func (*Session) SetClipboardImage([]byte) error        { return ErrUnsupported }
func (*Session) SetClipboard(string)                   {}
func (*Session) ReleaseAll()                           {}
