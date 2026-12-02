package fsys

import (
	"io"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestRooted(t *testing.T) {
	base := t.TempDir()
	dir := filepath.Join(base, "share")
	r := Rooted{Folder: dir}
	if h, _ := r.Home(); h != "/" {
		t.Fatal(h)
	}
	if err := r.MkdirAll("/a/b"); err != nil {
		t.Fatal(err)
	}
	w, err := r.Create("/a/b/f.txt", 0o644)
	if err != nil {
		t.Fatal(err)
	}
	io.WriteString(w, "hi")
	w.Close()
	if _, err := os.Stat(filepath.Join(dir, "a", "b", "f.txt")); err != nil {
		t.Fatal("not under the folder:", err)
	}
	es, err := r.ReadDir("/a/b")
	if err != nil || len(es) != 1 || es[0].Name != "f.txt" || es[0].Size != 2 {
		t.Fatalf("list: %+v %v", es, err)
	}
	if err := r.SetModified("/a/b/f.txt", time.Unix(1000, 0)); err != nil {
		t.Fatal(err)
	}
	if err := r.Rename("/a/b/f.txt", "/a/g.txt"); err != nil {
		t.Fatal(err)
	}

	// Nothing leads out of the folder.
	os.WriteFile(filepath.Join(base, "secret"), []byte("x"), 0o600)
	if p, _ := r.Abs("/../../secret"); p != "/secret" {
		t.Fatalf("abs: %q", p)
	}
	if _, err := r.Open("/../secret"); err == nil {
		t.Fatal("read a file outside the folder")
	}
	os.Symlink(filepath.Join(base, "secret"), filepath.Join(dir, "link"))
	if _, err := r.Open("/link"); err == nil {
		t.Fatal("followed a link out of the folder")
	}
	if err := r.RemoveAll("/"); err == nil {
		t.Fatal("removed the folder itself")
	}
	if err := r.RemoveAll("/a"); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(base, "secret")); err != nil {
		t.Fatal("a file outside was touched")
	}
}
