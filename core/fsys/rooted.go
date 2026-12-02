package fsys

import (
	"errors"
	"io"
	"io/fs"
	"os"
	"path"
	"strings"
	"time"
)

// Rooted is a folder of this device shown as a tree of its own: "/" is
// Folder, and no path or link leads out of it (os.Root). An RDP host's
// exchange folder, shared into its session as a drive, is one.
type Rooted struct {
	Folder string
}

// rel turns "/a/b" into "a/b" ("." for the root).
func rel(p string) string {
	p = strings.TrimPrefix(path.Clean("/"+p), "/")
	if p == "" {
		return "."
	}
	return p
}

func (r Rooted) root() (*os.Root, error) {
	if err := os.MkdirAll(r.Folder, 0o700); err != nil {
		return nil, err
	}
	return os.OpenRoot(r.Folder)
}

func (r Rooted) with(fn func(*os.Root) error) error {
	rt, err := r.root()
	if err != nil {
		return err
	}
	defer rt.Close()
	return fn(rt)
}

func (Rooted) Home() (string, error) { return "/", nil }

func (r Rooted) ReadDir(p string) (out []Entry, err error) {
	err = r.with(func(rt *os.Root) error {
		f, err := rt.Open(rel(p))
		if err != nil {
			return err
		}
		defer f.Close()
		des, err := f.ReadDir(-1)
		if err != nil {
			return err
		}
		out = make([]Entry, 0, len(des))
		for _, d := range des {
			fi, err := d.Info()
			if err != nil {
				continue
			}
			out = append(out, entry(fi))
		}
		return nil
	})
	sortEntries(out)
	return out, err
}

func (r Rooted) Stat(p string) (e Entry, err error) {
	err = r.with(func(rt *os.Root) error {
		fi, err := rt.Stat(rel(p))
		if err == nil {
			e = entry(fi)
		}
		return err
	})
	return e, err
}

func (r Rooted) MkdirAll(p string) error {
	return r.with(func(rt *os.Root) error { return rt.MkdirAll(rel(p), 0o755) })
}

func (r Rooted) RemoveAll(p string) error {
	if rel(p) == "." {
		return errors.New("refusing to remove the exchange folder itself")
	}
	return r.with(func(rt *os.Root) error { return rt.RemoveAll(rel(p)) })
}

func (r Rooted) Rename(a, b string) error {
	return r.with(func(rt *os.Root) error { return rt.Rename(rel(a), rel(b)) })
}

func (r Rooted) Open(p string) (f io.ReadCloser, err error) {
	err = r.with(func(rt *os.Root) error {
		var e error
		f, e = rt.Open(rel(p))
		return e
	})
	return f, err
}

func (r Rooted) Create(p string, mode fs.FileMode) (f io.WriteCloser, err error) {
	err = r.with(func(rt *os.Root) error {
		var e error
		f, e = rt.OpenFile(rel(p), os.O_WRONLY|os.O_CREATE|os.O_TRUNC, mode.Perm()|0o600)
		return e
	})
	return f, err
}

func (r Rooted) SetModified(p string, t time.Time) error {
	return r.with(func(rt *os.Root) error { return rt.Chtimes(rel(p), t, t) })
}

func (Rooted) Join(e ...string) string { return path.Join(e...) }
func (Rooted) Dir(p string) string     { return path.Dir(p) }
func (Rooted) Base(p string) string    { return path.Base(p) }
func (Rooted) Abs(p string) (string, error) {
	return path.Clean("/" + p), nil
}
