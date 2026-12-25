//go:build linux && cgo && !android

package rdpc

/*
#cgo pkg-config: freerdp3 freerdp-client3 winpr3
#cgo CFLAGS: -Wno-deprecated-declarations
#include <stdlib.h>
#include "glue.h"
*/
import "C"

import (
	"context"
	"errors"
	"image"
	"runtime"
	"runtime/cgo"
	"sync"
	"sync/atomic"
	"unsafe"
)

// Available reports whether this build can open remote desktops.
const Available = true

// Session is one remote desktop. Its FreeRDP context lives on one locked
// OS thread (run); other goroutines only queue input and wake it.
type Session struct {
	opts  Options
	h     cgo.Handle
	frame *frame
	clip  latest // what was copied on the server
	clips clipState

	mu sync.Mutex
	ps *C.pst_session // nil once freed

	inMu  sync.Mutex
	input []inputEvent

	closing atomic.Bool
	done    chan struct{}
	err     error

	// Owned by the session thread.
	certErr    error
	authErr    error
	gatewayKey string
	pressed    map[uint32]bool
	buttons    uint32
	px, py     int
}

// Connect opens a session and returns once the desktop is there (or the
// connection failed). A certificate the user has not trusted fails with a
// *CertError.
func Connect(ctx context.Context, o Options) (*Session, error) {
	o.Width, o.Height = clampSize(o.Width, o.Height)
	s := &Session{opts: o, frame: newFrame(), clip: newLatest(), done: make(chan struct{}), pressed: map[uint32]bool{}, px: -1, py: -1}
	s.h = cgo.NewHandle(s)
	ready := make(chan error, 1)
	go s.run(ready)
	select {
	case err := <-ready:
		if err != nil {
			<-s.done
			return nil, err
		}
		return s, nil
	case <-ctx.Done():
		s.Close()
		<-s.done
		return nil, ctx.Err()
	}
}

// Changed is signalled when Take has something new.
func (s *Session) Changed() <-chan struct{} { return s.frame.changed }

// Take returns the changes since the last call.
func (s *Session) Take() Update { return s.frame.take() }

// Done is closed when the session ended; Err then says why (nil = the
// server ended it).
func (s *Session) Done() <-chan struct{} { return s.done }

// Err is why the session ended.
func (s *Session) Err() error {
	<-s.done
	return s.err
}

// Close ends the session; Done tells when it is over.
func (s *Session) Close() {
	if s.closing.Swap(true) {
		return
	}
	s.mu.Lock()
	if s.ps != nil {
		C.pst_abort(s.ps)
	}
	s.mu.Unlock()
}

// Pointer moves the pointer to (x, y) with buttons held; wheel and hwheel
// are steps.
func (s *Session) Pointer(x, y int, buttons uint32, wheel, hwheel int) {
	s.queue(inputEvent{kind: inputPointer, x: x, y: y, buttons: buttons, wheel: wheel, hwheel: hwheel})
}

// Key presses or releases the key with a USB HID usage.
func (s *Session) Key(usage uint32, down bool) {
	s.queue(inputEvent{kind: inputKey, usage: usage, down: down})
}

// Clipboard delivers text copied on the remote desktop.
func (s *Session) Clipboard() <-chan Clip { return s.clip.ch }

// SetClipboard offers this device's clipboard text to the server.
func (s *Session) SetClipboard(text string) {
	if len(text) > maxClipboard || !s.clips.fresh(text, [32]byte{}, false) {
		return
	}
	s.queue(inputEvent{kind: inputClip, format: cfUnicodeText, data: clipToServer(text)})
}

// SetClipboardImage offers an image (PNG) on this device's clipboard to
// the server, as a bitmap.
func (s *Session) SetClipboardImage(p []byte) error {
	if len(p) > maxClipImage {
		return errors.New("the image is too large")
	}
	dib, hash, err := pngToDIB(p)
	if err != nil {
		return err
	}
	if s.clips.fresh("", hash, true) {
		s.queue(inputEvent{kind: inputClip, format: cfDIB, data: dib})
	}
	return nil
}

// ReleaseAll lifts every key and button held (the view lost focus).
func (s *Session) ReleaseAll() { s.queue(inputEvent{kind: inputRelease}) }

func (s *Session) queue(e inputEvent) {
	s.inMu.Lock()
	if len(s.input) < maxQueuedEvts {
		s.input = append(s.input, e)
	}
	s.inMu.Unlock()
	s.mu.Lock()
	if s.ps != nil {
		C.pst_wake(s.ps)
	}
	s.mu.Unlock()
}

// cstr is a C copy of v; free clears it before freeing (passwords).
func cstr(v string) (*C.char, func()) {
	if v == "" {
		return nil, func() {}
	}
	p := C.CString(v)
	return p, func() {
		clear(unsafe.Slice((*byte)(unsafe.Pointer(p)), len(v)))
		C.free(unsafe.Pointer(p))
	}
}

func cbool(b bool) C.int {
	if b {
		return 1
	}
	return 0
}

func (s *Session) run(ready chan<- error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	defer close(s.done)
	defer s.h.Delete()

	ps := C.pst_new(C.uintptr_t(s.h))
	if ps == nil {
		s.err = errors.New("cannot start the RDP client")
		ready <- s.err
		return
	}
	s.mu.Lock()
	s.ps = ps
	s.mu.Unlock()
	defer func() {
		s.mu.Lock()
		s.ps = nil
		s.mu.Unlock()
		C.pst_free(ps)
	}()

	if err := s.configure(ps); err != nil {
		s.err = err
		ready <- err
		return
	}
	if s.closing.Load() || C.pst_connect(ps) == 0 {
		s.err = s.failure(ps, "could not connect")
		if s.closing.Load() {
			s.err = context.Canceled
		}
		ready <- s.err
		return
	}
	ready <- nil

	for !s.closing.Load() {
		if C.pst_wait(ps, pollMillis) == 0 {
			s.err = errors.New("the connection broke")
			return
		}
		s.drain(ps)
		if C.pst_check(ps) == 0 {
			if !s.closing.Load() {
				s.err = s.failure(ps, "")
			}
			return
		}
	}
}

func (s *Session) configure(ps *C.pst_session) error {
	o := s.opts
	user, domain := SplitUser(o.User)
	host, freeHost := cstr(o.Host)
	defer freeHost()
	cu, freeUser := cstr(user)
	defer freeUser()
	cd, freeDomain := cstr(domain)
	defer freeDomain()
	cp, freePass := cstr(o.Password)
	defer freePass()
	port := o.Port
	if port == 0 {
		port = DefaultPort
	}
	if C.pst_configure(ps, host, C.uint32_t(port), cu, cd, cp, C.uint32_t(o.Width), C.uint32_t(o.Height)) == 0 {
		return errors.New("bad RDP settings")
	}
	if C.pst_set_audio(ps, cbool(o.Sound), cbool(o.Microphone)) == 0 {
		return errors.New("cannot set up the sound")
	}
	if o.Drive != "" {
		name, freeName := cstr(DriveName)
		defer freeName()
		dir, freeDir := cstr(o.Drive)
		defer freeDir()
		if C.pst_add_drive(ps, name, dir) == 0 {
			return errors.New("cannot share the exchange folder")
		}
	}
	g := o.Gateway
	if g == nil {
		return nil
	}
	gport := g.Port
	if gport == 0 {
		gport = 443
	}
	same := 0
	gu, gd, gpass := "", "", g.Password
	if g.SameCredentials || g.User == "" {
		same = 1
		gu, gd, gpass = user, domain, o.Password
	} else {
		gu, gd = SplitUser(g.User)
	}
	gh, freeGH := cstr(g.Host)
	defer freeGH()
	cgu, freeGU := cstr(gu)
	defer freeGU()
	cgd, freeGD := cstr(gd)
	defer freeGD()
	cgp, freeGP := cstr(gpass)
	defer freeGP()
	bypass := 0
	if g.BypassLocal {
		bypass = 1
	}
	if C.pst_set_gateway(ps, gh, C.uint32_t(gport), C.int(bypass), C.int(same), cgu, cgd, cgp) == 0 {
		return errors.New("bad gateway settings")
	}
	return nil
}

// failure is why FreeRDP stopped: an untrusted certificate first, then
// FreeRDP's last error; "" fallback = an ordinary end.
func (s *Session) failure(ps *C.pst_session, fallback string) error {
	if s.certErr != nil {
		return s.certErr
	}
	if s.authErr != nil {
		return s.authErr
	}
	if code := uint32(C.pst_last_error(ps)); code != 0 {
		return errors.New(C.GoString(C.pst_error_string(C.uint32_t(code))))
	}
	if fallback != "" {
		return errors.New(fallback)
	}
	return nil
}

func (s *Session) drain(ps *C.pst_session) {
	s.inMu.Lock()
	evs := s.input
	s.input = nil
	s.inMu.Unlock()
	for _, e := range evs {
		switch e.kind {
		case inputPointer:
			s.pointer(ps, e)
		case inputKey:
			s.key(ps, e.usage, e.down)
		case inputClip:
			b := e.data
			var p *C.char
			if len(b) > 0 {
				p = (*C.char)(C.CBytes(b))
			}
			C.pst_clip_set(ps, C.uint32_t(e.format), p, C.size_t(len(b)))
			if p != nil {
				clear(unsafe.Slice((*byte)(unsafe.Pointer(p)), len(b)))
				C.free(unsafe.Pointer(p))
			}
		case inputRelease:
			for u := range s.pressed {
				s.key(ps, u, false)
			}
			if s.buttons != 0 && s.px >= 0 {
				s.pointer(ps, inputEvent{x: s.px, y: s.py})
			}
		}
	}
}

func (s *Session) pointer(ps *C.pst_session, e inputEvent) {
	s.frame.mu.Lock()
	w, h := s.frame.w, s.frame.h
	s.frame.mu.Unlock()
	if w == 0 || h == 0 {
		return
	}
	x, y := min(max(e.x, 0), w-1), min(max(e.y, 0), h-1)
	cx, cy := C.uint16_t(x), C.uint16_t(y)
	if x != s.px || y != s.py {
		C.pst_mouse(ps, ptrMove, cx, cy)
		s.px, s.py = x, y
	}
	changed := e.buttons ^ s.buttons
	for _, b := range []struct {
		bit   uint32
		flag  uint16
		extra bool
	}{
		{ButtonLeft, ptrButton1, false}, {ButtonRight, ptrButton2, false}, {ButtonMiddle, ptrButton3, false},
		{ButtonBack, ptrXButton1, true}, {ButtonForward, ptrXButton2, true},
	} {
		if changed&b.bit == 0 {
			continue
		}
		f := b.flag
		if e.buttons&b.bit != 0 {
			f |= ptrDown // ptrXDown has the same value
		}
		if b.extra {
			C.pst_xmouse(ps, C.uint16_t(f), cx, cy)
		} else {
			C.pst_mouse(ps, C.uint16_t(f), cx, cy)
		}
	}
	s.buttons = e.buttons
	wheel := func(steps int, flag uint16) {
		for ; steps != 0; steps -= sign(steps) {
			v := uint16(int16(sign(steps)*wheelStep)) & wheelMask
			C.pst_mouse(ps, C.uint16_t(flag|v), cx, cy)
		}
	}
	wheel(clampSteps(e.wheel), ptrWheel)
	wheel(clampSteps(e.hwheel), ptrHWheel)
}

func sign(n int) int {
	if n < 0 {
		return -1
	}
	return 1
}

func clampSteps(n int) int { return min(max(n, -20), 20) }

func (s *Session) key(ps *C.pst_session, usage uint32, down bool) {
	sc, ok := Scancode(usage)
	if !ok {
		return
	}
	if down {
		s.pressed[usage] = true
	} else {
		delete(s.pressed, usage)
	}
	if sc == scanPause {
		if down {
			C.pst_pause(ps)
		}
		return
	}
	d := 0
	if down {
		d = 1
	}
	C.pst_key(ps, C.int(d), C.uint32_t(sc))
}

func sessionOf(h C.uintptr_t) *Session { return cgo.Handle(h).Value().(*Session) }

func pixels(buf *C.char, stride C.uint, h C.int) []byte {
	return unsafe.Slice((*byte)(unsafe.Pointer(buf)), int(stride)*int(h))
}

//export pstPaint
func pstPaint(h C.uintptr_t, buf *C.char, stride C.uint, w, hh, x, y, rw, rh C.int) {
	s := sessionOf(h)
	s.frame.paint(pixels(buf, stride, hh), int(stride), int(w), int(hh),
		image.Rect(int(x), int(y), int(x+rw), int(y+rh)))
}

//export pstResize
func pstResize(h C.uintptr_t, buf *C.char, stride C.uint, w, hh C.int) {
	sessionOf(h).frame.resize(pixels(buf, stride, hh), int(stride), int(w), int(hh))
}

//export pstAuthMissing
func pstAuthMissing(h C.uintptr_t, reason C.int) {
	sessionOf(h).authErr = authMissing(int(reason))
}

//export pstClipRemote
func pstClipRemote(h C.uintptr_t, format C.uint, data *C.char, n C.uint) {
	s := sessionOf(h)
	switch format {
	case cfUnicodeText:
		if n > 2*maxClipboard {
			return
		}
		text := clipFromServer(C.GoBytes(unsafe.Pointer(data), C.int(n)))
		s.clips.fresh(text, [32]byte{}, false)
		s.clip.put(Clip{Text: text})
	case cfDIB:
		if n > maxClipImage {
			return
		}
		dib := C.GoBytes(unsafe.Pointer(data), C.int(n))
		go func() { // decoding a large bitmap must not hold up the session
			p, hash, err := dibToPNG(dib)
			if err != nil {
				return
			}
			s.clips.fresh("", hash, true)
			s.clip.put(Clip{PNG: p})
		}()
	}
}

//export pstVerify
func pstVerify(h C.uintptr_t, data *C.char, n C.size_t, host *C.char, flags C.uint) C.int {
	s := sessionOf(h)
	gateway := uint32(flags)&flagsGateway != 0
	c, err := verifyCert(s.opts.Trusted, C.GoBytes(unsafe.Pointer(data), C.int(n)), C.GoString(host), gateway, s.gatewayKey)
	if err != nil {
		s.certErr = err
		return 0
	}
	if gateway {
		s.gatewayKey = c.Key
	}
	return 2 // for this session only: FreeRDP stores nothing
}
