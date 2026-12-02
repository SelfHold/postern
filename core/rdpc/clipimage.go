package rdpc

import (
	"bytes"
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"image"
	"image/draw"
	"image/png"
	"math/bits"
)

// Clipboard formats of the RDP clipboard (cliprdr) Postern speaks.
const (
	cfUnicodeText = 13 // CF_UNICODETEXT
	cfDIB         = 8  // CF_DIB: a device-independent bitmap
)

// Images on the clipboard are capped (bytes of PNG or of a bitmap).
const maxClipImage = 64 << 20

// Clip is what was copied: text or an image (PNG).
type Clip struct {
	Text string
	PNG  []byte
}

// maxSide bounds an image's width and height.
const maxSide = 16384

// pngToDIB turns a PNG into a CF_DIB: BITMAPINFOHEADER and 32-bit BGRA
// rows, bottom-up. It also returns the image's pixel hash.
func pngToDIB(p []byte) ([]byte, [32]byte, error) {
	img, err := png.Decode(bytes.NewReader(p))
	if err != nil {
		return nil, [32]byte{}, err
	}
	n := toNRGBA(img)
	w, h := n.Rect.Dx(), n.Rect.Dy()
	if w <= 0 || h <= 0 || w > maxSide || h > maxSide {
		return nil, [32]byte{}, errors.New("image size out of range")
	}
	out := make([]byte, 40, 40+w*h*4)
	binary.LittleEndian.PutUint32(out[0:], 40)
	binary.LittleEndian.PutUint32(out[4:], uint32(w))
	binary.LittleEndian.PutUint32(out[8:], uint32(h)) // positive: bottom-up
	binary.LittleEndian.PutUint16(out[12:], 1)
	binary.LittleEndian.PutUint16(out[14:], 32)
	binary.LittleEndian.PutUint32(out[20:], uint32(w*h*4))
	for y := h - 1; y >= 0; y-- {
		row := n.Pix[y*n.Stride : y*n.Stride+w*4]
		for x := 0; x < w; x++ {
			r, g, b, a := row[x*4], row[x*4+1], row[x*4+2], row[x*4+3]
			out = append(out, b, g, r, a)
		}
	}
	return out, pixelHash(n), nil
}

// dibToPNG reads a CF_DIB (BITMAPINFOHEADER or a later one; 24 or 32 bits,
// BI_RGB or BI_BITFIELDS) into a PNG and its pixel hash.
func dibToPNG(d []byte) ([]byte, [32]byte, error) {
	bad := func(why string) ([]byte, [32]byte, error) { return nil, [32]byte{}, errors.New("bitmap: " + why) }
	if len(d) < 40 {
		return bad("too short")
	}
	hs := int(binary.LittleEndian.Uint32(d[0:]))
	w := int(int32(binary.LittleEndian.Uint32(d[4:])))
	h := int(int32(binary.LittleEndian.Uint32(d[8:])))
	bpp := int(binary.LittleEndian.Uint16(d[14:]))
	comp := binary.LittleEndian.Uint32(d[16:])
	if hs < 40 || hs > len(d) {
		return bad("bad header")
	}
	topDown := h < 0
	if topDown {
		h = -h
	}
	if w <= 0 || h <= 0 || w > maxSide || h > maxSide {
		return bad("size out of range")
	}
	if bpp != 24 && bpp != 32 {
		return bad("only 24- and 32-bit bitmaps are supported")
	}
	masks := [4]uint32{0xFF0000, 0xFF00, 0xFF, 0}
	off := hs
	switch comp {
	case 0: // BI_RGB
		if bpp == 32 {
			masks[3] = 0xFF000000
		}
	case 3, 6: // BI_BITFIELDS, BI_ALPHABITFIELDS
		if bpp != 32 {
			return bad("bitfields need 32 bits")
		}
		at := 40
		if hs == 40 {
			at, off = hs, hs+12
			if comp == 6 {
				off += 4
			}
		}
		if at+12 > len(d) {
			return bad("no masks")
		}
		for i := range 3 {
			masks[i] = binary.LittleEndian.Uint32(d[at+4*i:])
		}
		if hs >= 56 || comp == 6 {
			if at+16 <= len(d) {
				masks[3] = binary.LittleEndian.Uint32(d[at+12:])
			}
		}
	default:
		return bad("compressed bitmaps are not supported")
	}
	stride := (w*bpp/8 + 3) &^ 3
	if off+stride*h > len(d) {
		return bad("truncated")
	}
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	anyAlpha := false
	for y := range h {
		src := d[off+y*stride:]
		dy := h - 1 - y
		if topDown {
			dy = y
		}
		row := img.Pix[dy*img.Stride:]
		for x := range w {
			var r, g, b, a uint8
			if bpp == 24 {
				b, g, r, a = src[x*3], src[x*3+1], src[x*3+2], 0xFF
			} else {
				v := binary.LittleEndian.Uint32(src[x*4:])
				r, g, b = channel(v, masks[0]), channel(v, masks[1]), channel(v, masks[2])
				a = 0xFF
				if masks[3] != 0 {
					a = channel(v, masks[3])
				}
			}
			if a != 0 {
				anyAlpha = true
			}
			row[x*4], row[x*4+1], row[x*4+2], row[x*4+3] = r, g, b, a
		}
	}
	if !anyAlpha {
		// A 32-bit bitmap with an unused alpha byte: opaque, not invisible.
		for i := 3; i < len(img.Pix); i += 4 {
			img.Pix[i] = 0xFF
		}
	}
	var buf bytes.Buffer
	if err := (&png.Encoder{CompressionLevel: png.BestSpeed}).Encode(&buf, img); err != nil {
		return nil, [32]byte{}, err
	}
	return buf.Bytes(), pixelHash(img), nil
}

// channel extracts a mask's value scaled to 8 bits.
func channel(v, mask uint32) uint8 {
	if mask == 0 {
		return 0
	}
	shift := bits.TrailingZeros32(mask)
	width := bits.OnesCount32(mask)
	x := (v & mask) >> shift
	if width >= 8 {
		return uint8(x >> (width - 8))
	}
	return uint8(x * 255 / (1<<width - 1))
}

func toNRGBA(img image.Image) *image.NRGBA {
	if n, ok := img.(*image.NRGBA); ok && n.Rect.Min == (image.Point{}) {
		return n
	}
	b := img.Bounds()
	n := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	draw.Draw(n, n.Rect, img, b.Min, draw.Src)
	return n
}

// pixelHash tells images apart by their pixels, not their encoding: an
// image from the server that comes back from this device's clipboard (as
// another PNG) is the same image.
func pixelHash(n *image.NRGBA) [32]byte {
	h := sha256.New()
	var dims [8]byte
	binary.LittleEndian.PutUint32(dims[0:], uint32(n.Rect.Dx()))
	binary.LittleEndian.PutUint32(dims[4:], uint32(n.Rect.Dy()))
	h.Write(dims[:])
	w := n.Rect.Dx() * 4
	buf := make([]byte, w)
	for y := range n.Rect.Dy() {
		copy(buf, n.Pix[y*n.Stride:y*n.Stride+w])
		// Fully transparent pixels carry no colour.
		for x := 0; x < len(buf); x += 4 {
			if buf[x+3] == 0 {
				buf[x], buf[x+1], buf[x+2] = 0, 0, 0
			}
		}
		h.Write(buf)
	}
	var out [32]byte
	copy(out[:], h.Sum(nil))
	return out
}
