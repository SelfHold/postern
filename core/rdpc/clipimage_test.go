package rdpc

import (
	"bytes"
	"encoding/binary"
	"image"
	"image/color"
	"image/png"
	"testing"
)

func testPNG(t *testing.T, w, h int) ([]byte, *image.NRGBA) {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	for y := range h {
		for x := range w {
			img.SetNRGBA(x, y, color.NRGBA{uint8(x * 40), uint8(y * 60), 7, 255})
		}
	}
	img.SetNRGBA(0, 0, color.NRGBA{1, 2, 3, 128})
	var buf bytes.Buffer
	png.Encode(&buf, img)
	return buf.Bytes(), img
}

func decode(t *testing.T, p []byte) image.Image {
	t.Helper()
	img, err := png.Decode(bytes.NewReader(p))
	if err != nil {
		t.Fatal(err)
	}
	return img
}

func TestClipImageRoundTrip(t *testing.T) {
	p, src := testPNG(t, 5, 3)
	dib, h1, err := pngToDIB(p)
	if err != nil {
		t.Fatal(err)
	}
	if binary.LittleEndian.Uint32(dib) != 40 || len(dib) != 40+5*3*4 || int32(binary.LittleEndian.Uint32(dib[8:])) != 3 {
		t.Fatalf("header: % x", dib[:40])
	}
	// Bottom-up: the first row stored is the image's last.
	if dib[40] != 7 || dib[41] != 120 || dib[42] != 0 {
		t.Fatalf("first stored pixel: % x", dib[40:44])
	}
	back, h2, err := dibToPNG(dib)
	if err != nil || h1 != h2 {
		t.Fatalf("round trip: %v, same pixels %v", err, h1 == h2)
	}
	if got := color.NRGBAModel.Convert(decode(t, back).At(0, 0)).(color.NRGBA); got != src.NRGBAAt(0, 0) {
		t.Fatalf("pixel: %v", got)
	}
}

// dib24 is a 24-bit top-down bitmap (rows padded to 4 bytes).
func dib24(w, h int, px func(x, y int) [3]byte) []byte {
	stride := (w*3 + 3) &^ 3
	d := make([]byte, 40+stride*h)
	binary.LittleEndian.PutUint32(d[0:], 40)
	binary.LittleEndian.PutUint32(d[4:], uint32(w))
	binary.LittleEndian.PutUint32(d[8:], uint32(int32(-h)))
	binary.LittleEndian.PutUint16(d[12:], 1)
	binary.LittleEndian.PutUint16(d[14:], 24)
	for y := range h {
		for x := range w {
			c := px(x, y)
			copy(d[40+y*stride+x*3:], c[:])
		}
	}
	return d
}

func TestDIBFromServer(t *testing.T) {
	// 24 bits, top-down, padded rows.
	p, _, err := dibToPNG(dib24(3, 2, func(x, y int) [3]byte { return [3]byte{byte(x), byte(y), 200} }))
	if err != nil {
		t.Fatal(err)
	}
	if c := color.NRGBAModel.Convert(decode(t, p).At(2, 1)).(color.NRGBA); c != (color.NRGBA{200, 1, 2, 255}) {
		t.Fatalf("24-bit pixel: %v", c)
	}

	// 32 bits, BI_BITFIELDS with the masks after the header, alpha unused.
	d := make([]byte, 40+12+4)
	binary.LittleEndian.PutUint32(d[0:], 40)
	binary.LittleEndian.PutUint32(d[4:], 1)
	binary.LittleEndian.PutUint32(d[8:], 1)
	binary.LittleEndian.PutUint16(d[14:], 32)
	binary.LittleEndian.PutUint32(d[16:], 3)
	binary.LittleEndian.PutUint32(d[40:], 0xFF0000)
	binary.LittleEndian.PutUint32(d[44:], 0xFF00)
	binary.LittleEndian.PutUint32(d[48:], 0xFF)
	binary.LittleEndian.PutUint32(d[52:], 0x00112233)
	p, _, err = dibToPNG(d)
	if err != nil {
		t.Fatal(err)
	}
	if c := color.NRGBAModel.Convert(decode(t, p).At(0, 0)).(color.NRGBA); c != (color.NRGBA{0x11, 0x22, 0x33, 255}) {
		t.Fatalf("bitfields pixel: %v", c)
	}

	for name, bad := range map[string][]byte{
		"short":     make([]byte, 10),
		"truncated": dib24(100, 100, func(int, int) [3]byte { return [3]byte{} })[:500],
	} {
		if _, _, err := dibToPNG(bad); err == nil {
			t.Errorf("%s: read", name)
		}
	}
	if _, _, err := pngToDIB([]byte("not a png")); err == nil {
		t.Error("not a PNG: read")
	}
}

func TestClipStateLoop(t *testing.T) {
	var cs clipState
	p, _ := testPNG(t, 2, 2)
	_, hash, _ := pngToDIB(p)
	if !cs.fresh("", hash, true) {
		t.Fatal("first image")
	}
	// The same pixels back from this device's clipboard: not offered again.
	if cs.fresh("", hash, true) {
		t.Fatal("echo of the server's image")
	}
	if !cs.fresh("text", [32]byte{}, false) || cs.fresh("text", [32]byte{}, false) || !cs.fresh("", hash, true) {
		t.Fatal("text after image after text")
	}
}
