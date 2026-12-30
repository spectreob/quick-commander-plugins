package main

import (
	"fmt"
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// sets are the two font files' makers, their BDF fonts, faces and the metrics the readers are assembled with.
var sets = []struct {
	name, dir, metrics string
	make               func(string) ([]byte, []byte, error)
	faces              []rasterFace
}{
	{"256", "../fonts", "../fonts-256.asm", sansFonts, sansFaces},
	{"narrow", "../fonts/narrow", "../fonts-gmx.asm", narrowFonts, narrowFaces},
}

// The readers' metrics are what the converter writes from the BDF fonts.
func TestSourceAsBuilt(tt *testing.T) {
	for _, s := range sets {
		_, got, err := s.make(s.dir)
		require.NoError(tt, err)
		want, err := os.ReadFile(s.metrics)
		require.NoError(tt, err)
		assert.Equal(tt, string(want), string(got), "%s differs from the converter's (just build)", s.metrics)
	}
}

// Each font draws the signs at their codes.
func TestSigns(tt *testing.T) {
	for _, s := range sets {
		for _, face := range s.faces {
			font, err := LoadBDF(filepath.Join(s.dir, face.name+".bdf"))
			require.NoError(tt, err)
			for r, code := range Signs {
				assert.NotNil(tt, font.Glyphs[code], "%s: %c at #%02X", face.name, r, code)
			}
		}
	}
}

// Every character of a font file, drawn from its metrics and bitmap, is the BDF font's, its rows at the glyph's height,
// whatever bitmaps share their bytes.
func TestCharactersAsDrawn(tt *testing.T) {
	for _, s := range sets {
		data, _, err := s.make(s.dir)
		require.NoError(tt, err)
		for i, face := range s.faces {
			font, err := LoadBDF(filepath.Join(s.dir, face.name+".bdf"))
			require.NoError(tt, err)
			ascent := 0
			for _, g := range font.Glyphs {
				ascent = max(ascent, g.Ascent)
			}
			for code := First; code < 256; code++ {
				context := fmt.Sprintf("%s: %s #%02X", s.name, face.name, code)
				g := font.Glyphs[code]
				if g == nil && s.name == "256" {
					g = font.Glyphs['?']
				}
				m := data[i*metricsSize+code:]
				advance, kern, shift, rows := int(m[512]&31), int(m[512]>>5), int(m[768]>>4), int(m[768]&15)
				if g == nil {
					assert.Zero(tt, rows, context)
					continue
				}
				require.Equal(tt, len(g.Rows), rows, context)
				if rows == 0 {
					continue
				}
				assert.Equal(tt, ascent-g.Ascent, shift, context)
				at := int(m[0]) + int(m[256])<<8 - 0xc000
				rowBytes := (advance + kern + 7) / 8
				for y, row := range g.Rows {
					want := make([]byte, rowBytes)
					for x, on := range row {
						if on {
							column := x + g.Lsb + kern
							want[column/8] |= 0x80 >> (column % 8)
						}
					}
					require.Equal(tt, want, data[at+y*rowBytes:][:rowBytes], "%s: row %d", context, y)
				}
			}
		}
	}
}

// The 256x192 reader's page has room for the fonts below its scroll buffer; the faces' order shares more
// of their bytes than the metrics' one.
func TestSansFit(tt *testing.T) {
	data, _, err := sansFonts("../fonts")
	require.NoError(tt, err)
	assert.LessOrEqual(tt, len(data), sansLimit)
	apart, _, err := rasterFonts("../fonts", sansFaces, []int{0, 1, 2, 3, 4, 5})
	require.NoError(tt, err)
	assert.Less(tt, len(data), len(apart), "the faces' order")
}

// cp866's upper half has its 128 characters; a BDF's Unicode codes are read as cp866's (Cyrillic, №), the ones it
// lacks left out; a glyph's box and rows as BBX and BITMAP give them.
func TestLoadBDF(tt *testing.T) {
	assert.Len(tt, []rune(CP866), 128)
	path := filepath.Join(tt.TempDir(), "t.bdf")
	require.NoError(tt, os.WriteFile(path, []byte(`STARTFONT 2.1
FONT -t-T-Medium-R-Normal--10-100-72-72-P-50-ISO10646-1
SIZE 10 72 72
FONTBOUNDINGBOX 8 12 0 -3
STARTPROPERTIES 2
FONT_ASCENT 9
FONT_DESCENT 3
ENDPROPERTIES
CHARS 3
STARTCHAR U+0419
ENCODING 1049
SWIDTH 500 0
DWIDTH 6 0
BBX 4 3 1 -1
BITMAP
90
F0
60
ENDCHAR
STARTCHAR U+2116
ENCODING 8470
DWIDTH 9 0
BBX 1 1 0 0
BITMAP
80
ENDCHAR
STARTCHAR U+20AC
ENCODING 8364
DWIDTH 6 0
BBX 1 1 0 0
BITMAP
80
ENDCHAR
ENDFONT
`), 0o644))
	f, err := LoadBDF(path)
	require.NoError(tt, err)
	assert.Equal(tt, 9, f.Ascent)
	assert.Equal(tt, 3, f.Descent)
	assert.Len(tt, f.Glyphs, 2, "the euro sign left out")
	g := f.Glyphs[0x89]
	require.NotNil(tt, g, "Й at #89")
	assert.Equal(tt, Glyph{Lsb: 1, Rsb: 5, Width: 6, Ascent: 2, Descent: 1, Rows: [][]bool{
		{true, false, false, true}, {true, true, true, true}, {false, true, true, false}}}, *g)
	assert.NotNil(tt, f.Glyphs[0xFC], "№ at #FC")
}

// A code span's space (code 1, the reader's HardSpace) advances as the face's space; the cell separator (code 2)
// as nine pixels.
func TestHardSpace(tt *testing.T) {
	for _, s := range sets {
		metrics, _, err := s.make(s.dir)
		require.NoError(tt, err)
		for i, face := range s.faces {
			advances := metrics[i*metricsSize+512:][:256]
			assert.NotEqual(tt, byte(1), advances[' ']&31, "%s: the space", face.name)
			assert.Equal(tt, advances[' '], advances[1], "%s: HardSpace", face.name)
			assert.Equal(tt, byte(9), advances[2], "%s: the cell separator", face.name)
		}
	}
}
