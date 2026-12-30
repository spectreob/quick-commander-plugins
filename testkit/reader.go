package testkit

import (
	"bytes"
	"fmt"
	"testing"
)

// ReaderFence checks the framed raster of a fence containing every printable
// glyph in the prepared code face. The four metric pages precede its bitmaps.
func ReaderFence(font []byte, face, ascent, stride, left, right int, wide bool) ([]byte, func(*testing.T, []byte, int)) {
	const pitch, baseline, capRows = 10, 8, 3
	var glyphs []readerCodeGlyph
	for code := 32; code < 256; code++ {
		g := codeGlyphAt(font, face, byte(code), wide)
		if code == 32 || g.rows != 0 {
			glyphs = append(glyphs, g)
		}
	}
	var file bytes.Buffer
	file.WriteString("```\n")
	var strips [][]byte
	for start := 0; start < len(glyphs); start += 20 {
		strip := make([]byte, pitch*stride)
		for y := range pitch {
			for _, edge := range []int{left, right} {
				strip[y*stride+edge/8] |= 0x80 >> (edge & 7)
			}
		}
		// Start with a printable character so no line resembles a fence closer.
		x := left + 3
		if wide {
			x = left + 7
		}
		for _, g := range append([]readerCodeGlyph{glyphs['A'-32]}, glyphs[start:min(start+20, len(glyphs))]...) {
			file.WriteByte(g.code)
			g.drawPixels(font, strip, stride, x, baseline-ascent, 0, pitch)
			x += g.advance
		}
		file.WriteByte('\n')
		strips = append(strips, strip)
	}
	file.WriteString("```\n\n")
	check := func(t *testing.T, raster []byte, skip int) {
		t.Helper()
		// In the accented capitals only the extra row is above the body.
		// The seven rows of the body must keep the same baseline as И and Е.
		for _, pair := range [][2]byte{{0x89, 0x88}, {0xf0, 0x85}} {
			var bottom [2]int
			for i, code := range pair {
				shape, height := font[face+512+int(code)], font[face+768+int(code)]
				shift, rows := int(shape&15), int(height&31)
				if wide {
					shift, rows = int(height>>4), int(height&15)
				}
				bottom[i] = shift + rows - ascent
			}
			if bottom[0] != bottom[1] {
				t.Fatalf("code face: capital %02x ends at %d, want %d as in %02x", pair[0], bottom[0], bottom[1], pair[1])
			}
		}
		var first string
		missing := 0
		for i, strip := range strips {
			for row := range pitch {
				y := capRows + i*pitch + row - skip
				if y < 0 || y >= len(raster)/stride {
					continue
				}
				if !bytes.Equal(strip[row*stride:(row+1)*stride], raster[y*stride:(y+1)*stride]) {
					if missing == 0 {
						first = fmt.Sprintf("line %d, row %d", i+1, row)
					}
					missing++
				}
			}
		}
		if missing != 0 {
			t.Fatalf("fence differs from code face, first mismatch: %s (%d rows differ)", first, missing)
		}
	}
	return bytes.Repeat(file.Bytes(), 5), check
}

type readerCodeGlyph struct {
	code                 byte
	width, advance, kern int
	shift, rows, bitmap  int
}

func codeGlyphAt(font []byte, face int, code byte, wide bool) readerCodeGlyph {
	at := face + int(code)
	shape, height := font[at+512], font[at+768]
	width, kern, shift, rows := int(shape>>4)+1, int(height>>5&3), int(shape&15), int(height&31)
	advance := width - kern
	if wide {
		advance, kern = int(shape&31), int(shape>>5)
		width, shift, rows = advance+kern, int(height>>4), int(height&15)
	}
	bitmap := (int(font[at]) | int(font[at+256])<<8) - 0xc000
	return readerCodeGlyph{code, width, advance, kern, shift, rows, bitmap}
}

func (g readerCodeGlyph) drawPixels(font, raster []byte, stride, x, base, top, bottom int) {
	rowBytes := (g.width + 7) / 8
	for row := range g.rows {
		y := base + g.shift + row
		if y < top || y >= bottom {
			continue
		}
		for col := range g.width {
			if font[g.bitmap+row*rowBytes+col/8]&(0x80>>(col&7)) != 0 {
				pixel := x - g.kern + col
				raster[y*stride+pixel/8] |= 0x80 >> (pixel & 7)
			}
		}
	}
}

// ReaderCodeUnderline checks a code span's glyphs and underline on separate rows of the first item.
func ReaderCodeUnderline(t *testing.T, font, raster []byte, face, ascent, baseline, stride, x int, wide bool) {
	t.Helper()
	const sample = "_$`j[Q]"
	bottom := baseline + 2
	want := make([]byte, bottom*stride)
	left := x
	for _, code := range []byte(sample) {
		g := codeGlyphAt(font, face, code, wide)
		g.drawPixels(font, want, stride, x, baseline-ascent, 0, bottom)
		x += g.advance
	}
	for col := left; col < x-1; col++ {
		if col%2 == 0 {
			want[(baseline+1)*stride+col/8] |= 0x80 >> (col & 7)
		}
	}
	for y := range bottom {
		at := y * stride
		if !bytes.Equal(want[at:at+stride], raster[at:at+stride]) {
			t.Fatalf("code span differs from its glyphs and underline in row %d", y)
		}
	}
}
