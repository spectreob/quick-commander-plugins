// Bdf2fzx writes QReader's font files, each of six faces made from the BDF fonts, in cp866 and with typographic signs:
// QREAD256.FNT (-256: QC Sans, for the 256x192 and 320x240 screens) and QREAD640.FNT (-narrow: QC Sans Narrow, for
// 640x200). A file is a page read at #C000: four metric pages a face (rasterFonts), then the glyphs' bitmaps.
//
// Usage, in the plugins' folder:
// go run ./qreader/bdf2fzx -256|-narrow BDF_DIR FONT_FILE METRICS_ASM [LINK_TRAILER...]
package main

import (
	"bufio"
	"bytes"
	"fmt"
	"os"
	"strconv"
	"strings"
)

// First is the first code a font has a glyph for.
const First = 32

func main() {
	if err := write(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "bdf2fzx:", err)
		os.Exit(1)
	}
}

// Glyph is a glyph: its bearings, advance, ascent, descent and rows of pixels (rsb-lsb wide).
type Glyph struct {
	Lsb, Rsb, Width, Ascent, Descent int
	Rows                             [][]bool
}

// Font is a font: its nominal ascent and descent, its glyphs by their cp866 codes.
type Font struct {
	Ascent, Descent int
	Glyphs          map[int]*Glyph
}

// CP866 is cp866's upper half, #80 to #FF.
const CP866 = "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмноп" +
	"░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀" +
	"рстуфхцчшщъыьэюяЁёЄєЇїЎў°∙·√№¤■\u00A0"

// Signs are the typographic signs cp866 lacks, at the last codes of its box drawing (QC Sans draws none of it; groups in
// a row pack best): the viewer reads comparisons, guillemets and dashes from UTF-8 text as these codes.
var Signs = map[rune]int{'≥': 0xD9, '≤': 0xDA, '≈': 0xDB, '»': 0xDC, '«': 0xDD, '–': 0xDE, '—': 0xDF}

// cp866 is the code of the code point r in cp866 or Signs, false if neither has it.
func cp866(r rune) (int, bool) {
	if r < 0x80 {
		return int(r), true
	}
	if c, ok := Signs[r]; ok {
		return c, true
	}
	for i, c := range []rune(CP866) {
		if c == r {
			return 0x80 + i, true
		}
	}
	return 0, false
}

// LoadBDF reads a BDF font file of Unicode's codes, its glyphs by their cp866 codes (one cp866 lacks left out).
func LoadBDF(path string) (*Font, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	f := &Font{Glyphs: map[int]*Glyph{}}
	var g *Glyph
	code, ok, bitmap := 0, false, false
	var w int
	ints := func(fields []string) ([]int, error) {
		var v []int
		for _, s := range fields {
			n, err := strconv.Atoi(s)
			if err != nil {
				return nil, fmt.Errorf("%s: %w", path, err)
			}
			v = append(v, n)
		}
		return v, nil
	}
	sc := bufio.NewScanner(bytes.NewReader(b))
	for sc.Scan() {
		fields := strings.Fields(sc.Text())
		if len(fields) == 0 {
			continue
		}
		key, args := fields[0], fields[1:]
		if bitmap && key != "ENDCHAR" {
			v, err := strconv.ParseUint(key, 16, 32)
			if err != nil {
				return nil, fmt.Errorf("%s: %w", path, err)
			}
			n := 4 * len(key)
			row := make([]bool, w)
			for x := range w {
				row[x] = v>>(n-1-x)&1 != 0
			}
			g.Rows = append(g.Rows, row)
			continue
		}
		var v []int
		switch key {
		case "FONT_ASCENT", "FONT_DESCENT", "ENCODING", "DWIDTH", "BBX":
			if v, err = ints(args); err != nil {
				return nil, err
			}
			if len(v) == 0 || key == "BBX" && len(v) < 4 {
				return nil, fmt.Errorf("%s: %s", path, sc.Text())
			}
		}
		switch key {
		case "FONT_ASCENT":
			f.Ascent = v[0]
		case "FONT_DESCENT":
			f.Descent = v[0]
		case "STARTCHAR":
			g, ok = &Glyph{}, false
		case "ENCODING":
			code, ok = cp866(rune(v[0]))
			ok = ok && v[0] >= 0
		case "DWIDTH":
			g.Width = v[0]
		case "BBX":
			w = v[0]
			g.Lsb, g.Rsb, g.Ascent, g.Descent = v[2], v[2]+v[0], v[1]+v[3], -v[3]
		case "BITMAP":
			bitmap = true
		case "ENDCHAR":
			bitmap = false
			if ok {
				if f.Glyphs[code] != nil {
					return nil, fmt.Errorf("%s: two glyphs for the code #%02X", path, code)
				}
				f.Glyphs[code] = g
			}
		}
	}
	if f.Ascent == 0 || len(f.Glyphs) == 0 {
		return nil, fmt.Errorf("%s: not a BDF font", path)
	}
	return f, sc.Err()
}
