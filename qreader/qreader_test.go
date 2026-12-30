// The markdown viewer QReader on the plugins' kit's host (testkit): the marked text parsed, laid out and drawn,
// moved through by the text viewer's keys, the pages it needs.
package qreader

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// spectrum is a 128K with QC.OVR: the window, the fonts' page and the last page (its screen copy).
var spectrum = testkit.Clone{Name: "Spectrum 128 with QC.OVR", Pages: 3, Frame: testkit.Spectrum128Ticks}

// Key codes as FnKey gives them.
const (
	keyEdit     = 7
	keyPageUp   = 4
	keyPageDown = 5
	keyDown     = 10
	keyUp       = 11
	keyEnter    = 13
	keyStart    = 0xC7
	keyEnd      = 0xC8
)

// The layout's numbers: the text's columns (screen-zx.asm), a state's bytes (qreader.asm).
const (
	textLeft  = 3
	textRight = 252
	pitch     = 9 // a body line's rows
	stateSize = 16
)

// sym is the address of the plugin's label.
func sym(tt *testing.T, label string) uint16 {
	tt.Helper()
	return testkit.Sym(tt, "qreader.sym", label)
}

// viewed starts the viewer on the file (name: its 8.3 name, MD: QReader's link) on the machine c and runs it till
// its screen is drawn and it waits for a key.
func viewed(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	h := started(tt, c, name, file)
	waited(tt, h)
	return h
}

// started starts the viewer on the file, not run yet.
func started(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	return testkit.Start(tt, c, false, name, file, "SYS/QC/PLUGINS/MENU.INI",
		[]byte("QREADER:md,txt,htm\r\n"), "SYS/QC/PLUGINS/QREADER", testkit.Plugin(tt, "QREADER"),
		"SYS/QC/PLUGINS/QREAD256.FNT", testkit.Plugin(tt, "QREAD256.FNT"))
}

// waited runs the viewer till it waits for a key: the T-states it took.
func waited(tt *testing.T, h *testkit.Host) uint64 {
	tt.Helper()
	wait := sym(tt, "rd.waitKey")
	from, ticks := h.M.Ticks, uint64(0)
	h.M.Trace = func(pc uint16) {
		if pc == wait {
			ticks = h.M.Ticks - from
			h.M.Stop()
		}
	}
	require.NoError(tt, h.Run(5000))
	h.M.Trace = nil
	require.NotZero(tt, ticks, "no key waited for")
	require.Empty(tt, h.Broken)
	require.Equal(tt, -1, h.Reason)
	return ticks
}

// took gives the viewer the key and runs it till it waits for the next one: the T-states from taking the key to
// the screen drawn (QC's functions the host's, none of their time counted).
func took(tt *testing.T, h *testkit.Host, key byte) uint64 {
	tt.Helper()
	return tookWithin(tt, h, key, 5000)
}

func tookWithin(tt *testing.T, h *testkit.Host, key byte, frames int) uint64 {
	tt.Helper()
	wait := sym(tt, "rd.waitKey")
	taken := sym(tt, "rd.keyFind")
	var from, ticks uint64
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == taken && from == 0:
			from = h.M.Ticks
		case pc == wait && from != 0:
			ticks = h.M.Ticks - from
			h.M.Stop()
		}
	}
	h.Key(key)
	require.NoError(tt, h.Run(frames))
	h.M.Trace = nil
	require.NotZero(tt, ticks, "the key not taken")
	require.Empty(tt, h.Broken)
	require.Equal(tt, -1, h.Reason)
	return ticks
}

// mem is the viewer's memory from its label on.
func mem(tt *testing.T, h *testkit.Host, label string) []byte {
	tt.Helper()
	return h.M.RAM[2][sym(tt, "rd."+label)-0x8000:]
}

// word is the viewer's 16-bit variable.
func word(tt *testing.T, h *testkit.Host, label string) int {
	tt.Helper()
	m := mem(tt, h, label)
	return int(m[0]) | int(m[1])<<8
}

// pixels is the text's rows of the screen.
func pixels(h *testkit.Host) []byte {
	var b []byte
	for y := range 184 {
		a := testkit.PixelLine(y) - 0x4000
		b = append(b, h.M.RAM[5][a:a+32]...)
	}
	return b
}

// status is the status row's text, its runs of spaces one.
func status(h *testkit.Host) string { return strings.Join(strings.Fields(h.Screen()[23]), " ") }

// cp866 is the text in cp866 (its Cyrillic and ASCII alone).
func cp866(s string) []byte {
	var b []byte
	for _, r := range s {
		switch {
		case r < 0x80:
			b = append(b, byte(r))
		case r >= 'А' && r <= 'п':
			b = append(b, byte(r-'А'+0x80))
		case r >= 'р' && r <= 'я':
			b = append(b, byte(r-'р'+0xE0))
		case r == 'Ё':
			b = append(b, 0xF0)
		case r == 'ё':
			b = append(b, 0xF1)
		default:
			panic(fmt.Sprintf("no %q in cp866 here", r))
		}
	}
	return b
}

// shot writes the screen as a PNG (3 times its size) to the folder QREADER_SHOTS names, when it names one.
func shot(tt *testing.T, h *testkit.Host, name string) {
	tt.Helper()
	dir := os.Getenv("QREADER_SHOTS")
	if dir == "" {
		return
	}
	const scale = 3
	scr := h.M.RAM[5][:6912]
	img := image.NewRGBA(image.Rect(0, 0, 256*scale, 192*scale))
	pal := func(i int, bright bool) color.RGBA {
		v := byte(0xD7)
		if bright {
			v = 0xFF
		}
		c := color.RGBA{A: 255}
		if i&1 != 0 {
			c.B = v
		}
		if i&2 != 0 {
			c.R = v
		}
		if i&4 != 0 {
			c.G = v
		}
		return c
	}
	for y := range 192 {
		for x := range 256 {
			b := scr[y&0xC0<<5|y&7<<8|y&0x38<<2|x>>3]
			a := scr[6144+y/8*32+x/8]
			on := b&(0x80>>(x&7)) != 0
			ink := int(a & 7)
			if !on {
				ink = int(a >> 3 & 7)
			}
			c := pal(ink, a&0x40 != 0)
			for dy := range scale {
				for dx := range scale {
					img.Set(x*scale+dx, y*scale+dy, c)
				}
			}
		}
	}
	var buf bytes.Buffer
	require.NoError(tt, png.Encode(&buf, img))
	require.NoError(tt, os.WriteFile(filepath.Join(dir, name+".png"), buf.Bytes(), 0o644))
}

// sample is a page of the usual marks: headings, bold and italic, a list, code spans, a fence, a quote.
const sample = "# Quick Commander 4.20\n\n" +
	"**Файловый менеджер** для ZX Spectrum: дискеты TR-DOS, SD-карты, флешка Gotek и лента. Работает на _48К и больше_.\n\n" +
	"## Что нового в 4.20\n\n" +
	"- Лента без esxDOS: `TAP` и `TZX` с карты Z-Controller.\n" +
	"- Картинки: MultiArtist, BMP в 16 цветов на ZX Evo и GMX.\n" +
	"- Редактор текста: поиск, переход на строку, **кириллица**.\n\n" +
	"### Установка\n\n" +
	"Скопируйте файлы на карту и запустите:\n\n" +
	"```\nLOAD \"qc\" CODE\nRANDOMIZE USR 24576\n```\n\n" +
	"> QC запоминает настройки в _CMOS_, если она есть.\n\n" +
	"The quick brown fox jumps over the lazy dog. Съешь же ещё этих мягких французских булок, да выпей чаю.\n"

// long is a text of several screens: the sample's marks, numbered lists, a table, a rule, long paragraphs.
func long() []byte {
	var b strings.Builder
	for i := range 6 {
		b.WriteString(sample)
		fmt.Fprintf(&b, "\n%d. Пункт номер %d\n2. Second item, `code` and [a link](http://zxby.org)\n   - nested *one*\n\n", i+1, i+1)
		b.WriteString("| Key | Action |\n|-----|--------|\n| Enter | next file |\n| Edit | exit |\n\n---\n\n")
		b.WriteString(strings.Repeat("Длинный абзац из многих слов, перенесённых по ширине экрана. ", 8) + "\n\n")
	}
	return []byte(b.String())
}

// A line's marks as the viewer reads them: its kind, its heading's level, its list's mark, its quotes, its text with
// the style codes (#10 and Style* bits: 1 bold, 2 italic, 4 code, 8 a link; #01 a code span's space).
func TestMarkParsed(tt *testing.T) {
	type marks struct {
		kind, level, mark, quote byte
		line                     string
	}
	for _, c := range []struct {
		text string
		want marks
	}{
		{"# Title", marks{1, 1, 0, 0, "Title"}},
		{"###### Six #", marks{1, 6, 0, 0, "Six"}},
		{"#hashtag", marks{1, 0, 0, 0, "#hashtag"}},
		{"foo**bar**baz", marks{1, 0, 0, 0, "foo\x11bar\x10baz"}},
		{"snake_case_name", marks{1, 0, 0, 0, "snake_case_name"}},
		{"a *b* _c_ __d__", marks{1, 0, 0, 0, "a \x12b\x10 \x12c\x10 \x11d\x10"}},
		{"**open", marks{1, 0, 0, 0, "**open"}},
		{"- item", marks{1, 0, 1, 0, "item"}},
		{"+ item", marks{1, 0, 1, 0, "item"}},
		{"-not a list", marks{1, 0, 0, 0, "-not a list"}},
		{"1. first", marks{1, 0, 2, 0, "first"}},
		{"12) twelve", marks{1, 0, 2, 0, "twelve"}},
		{"```\nx = *y*", marks{2, 0, 0, 0, "x = *y*"}},
		{"\\*not\\* \\a", marks{1, 0, 0, 0, "*not* \\a"}},
		{"`a b` and `` c`d ``", marks{1, 0, 0, 0, "\x14a\x01b\x10 and \x14c`d\x10"}},
		{"[link](http://x) ![img](y)", marks{1, 0, 0, 0, "\x18link\x10 \x18img\x10"}},
		{"> quote", marks{1, 0, 0, 1, "quote"}},
		{">> deep", marks{1, 0, 0, 2, "deep"}},
		{"---", marks{4, 0, 0, 0, ""}},
		{"***", marks{4, 0, 0, 0, ""}},
		{"| a | b |", marks{1, 0, 0, 0, "a \x02 b"}},
	} {
		h := viewed(tt, spectrum, "T.MD", []byte(c.text+"\n"))
		line := mem(tt, h, "Line")
		got := marks{mem(tt, h, "lineKind")[0], mem(tt, h, "lineLevel")[0], mem(tt, h, "lineMark")[0],
			mem(tt, h, "lineQuote")[0], string(line[:bytes.IndexByte(line, 0)])}
		assert.Equal(tt, c.want, got, "%q", c.text)
	}
}

// A paragraph's style goes on past its line's end (a soft break): the next line starts in it (no code: the line
// before ends in it), the screen as of one line; a blank line or a heading ends it.
func TestMarkCarried(tt *testing.T) {
	for _, c := range []struct{ text, last string }{
		{"a **b\nc** d", "c\x10 d"},
		{"a _b\nc\nd_ e", "d\x10 e"},
		{"- a *b\n  c* d", "c\x10 d"},
		{"a `b\nc` d", "c\x10 d"},
		{"a `b\nc\nd` e", "d\x10 e"},
		{"a **b\n\nc** d", "c** d"},
		{"# a **b\nc** d", "c** d"},
		{"a ``b\nc`` d", "c`` d"},
	} {
		h := viewed(tt, spectrum, "T.MD", []byte(c.text+"\n"))
		line := mem(tt, h, "Line")
		assert.Equal(tt, c.last, string(line[:bytes.IndexByte(line, 0)]), "%q", c.text)
	}
	words := strings.Repeat("words in bold over the screen's width ", 4)
	for _, c := range [][2]string{{"a **b\nc** d", "a **b c** d"}, {"x _y\nz_ w", "x _y z_ w"},
		{"a **" + words + "\n" + words + "** d", "a **" + words + " " + words + "** d"}} {
		assert.True(tt, bytes.Equal(pixels(viewed(tt, spectrum, "T.MD", []byte(c[1]+"\n"))),
			pixels(viewed(tt, spectrum, "T.MD", []byte(c[0]+"\n")))), "%q drawn as %q", c[0], c[1])
	}
}

// A line of 4 spaces' indent (or a tab) out of a paragraph and a list is code: as it is past the indent;
// in a paragraph it goes on with it, in a list (past its blank lines) it is the item's.
func TestMarkIndented(tt *testing.T) {
	for _, c := range []struct {
		text string
		kind byte
		line string
	}{
		{"    x = *y*", 2, "x = *y*"},
		{"\tcode", 2, "code"},
		{"text\n\n      deeper", 2, "  deeper"},
		{"para\n    lazy", 1, "lazy"},
		{"- item\n\n    more", 1, "more"},
		{"- item\n\n  two\n\n    more", 1, "more"},
		{"- item\n\ntext\n\n    code", 2, "code"},
		{"   three", 1, "three"},
	} {
		h := viewed(tt, spectrum, "T.MD", []byte(c.text+"\n"))
		line := mem(tt, h, "Line")
		assert.Equal(tt, c.kind, mem(tt, h, "lineKind")[0], "%q", c.text)
		assert.Equal(tt, c.line, string(line[:bytes.IndexByte(line, 0)]), "%q", c.text)
	}
	// The blank inside the block takes one code row; a regular gap uses its own pitch.
	base := pixels(viewed(tt, spectrum, "T.MD", []byte("    a\n    b\n")))
	blank := pixels(viewed(tt, spectrum, "T.MD", []byte("    a\n\n    b\n")))
	codePitch := int(testkit.Sym(tt, "qreader.sym", "rd.CodePitch"))
	require.Equal(tt, base[codePitch*32:2*codePitch*32], blank[2*codePitch*32:3*codePitch*32])
	require.Equal(tt, make([]byte, codePitch*32), blank[codePitch*32:2*codePitch*32])
}

// The status row names the file by its long name (QC's ValLongName; none: 8.3), cut to its field so the coding and
// the place past it stay.
func TestMarkName(tt *testing.T) {
	text := []byte("# Title\n")
	for long, want := range map[string]string{
		"":              "README~1.MD UTF 0% of 8",
		"README_rus.md": "README_rus.md UTF 0% of 8",
		strings.Repeat("Long name ", 5) + ".md": strings.TrimSpace(strings.Repeat("Long name ", 4)[:28]) +
			" UTF 0% of 8",
	} {
		h := started(tt, spectrum, "README~1.MD", text)
		h.LongName = long
		waited(tt, h)
		assert.Equal(tt, want, status(h), "%q", long)
	}
}

// Code uses ordinary ink and a dotted underline on the link's row, even across a clipped viewport.
func TestMarkCodeUnderline(tt *testing.T) {
	row := func(p []byte, y int) []byte { return p[y*32 : (y+1)*32] }
	dots := func(x, width int, linked bool) []byte {
		want := make([]byte, 32)
		if !linked {
			width--
		}
		for i := x; i < x+width; i++ {
			if linked || i%2 == 0 {
				want[i/8] |= 0x80 >> (i % 8)
			}
		}
		return want
	}
	page := func(text string) *testkit.Host { return viewed(tt, spectrum, "T.MD", []byte(text)) }
	h := page("`00`\n")
	code := int(sym(tt, "rd.FontIdCode"))
	width := 2 * int(mem(tt, h, "Advances")[code*256+'0'])
	body := int(sym(tt, "rd.BodyBase"))
	heading := int(sym(tt, "rd.FontHeading1Nominal"))
	first := pixels(h)
	require.Equal(tt, dots(textLeft, width, false), row(first, body+1))
	require.Equal(tt, make([]byte, 32), row(first, body-8), "the row above the digits")
	require.NotEqual(tt, make([]byte, 32), row(first, body-1), "digits sit on the baseline")
	require.Equal(tt, dots(textLeft, width, true), row(pixels(page("[`00`](x)\n")), body+1))
	require.Equal(tt, dots(textLeft, width, false), row(pixels(page("# `00`\n")), heading+1))
	require.Equal(tt, dots(textLeft, width, false), row(pixels(page("| `00` | \n")), body+1))
	require.Empty(tt, rowsDiffer(pixels(page("x `aa bb` y\n")), pixels(page("x `aa\nbb` y\n"))))

	text := strings.Repeat("plain  \n", 19) + "`00`  \n`00`  \n" + strings.Repeat("plain  \n", 30)
	h = page(text)
	require.Equal(tt, dots(textLeft, width, false), row(pixels(h), 19*pitch+body+1), "last full row")
	runFromWait(tt, h, "scrollDown", 7, 0)
	require.Equal(tt, dots(textLeft, width, false), row(pixels(h), 183), "underline entering at the bottom")
	for range 21 {
		runFromWait(tt, h, "scrollDown", 8, 0)
	}
	runFromWait(tt, h, "scrollDown", 6, 0)
	p := pixels(h)
	require.Equal(tt, dots(textLeft, width, false), row(p, 0), "underline leaving at the top")
	require.Equal(tt, dots(textLeft, width, false), row(p, pitch), "the first new line")
	item, skip := screenPosition(tt, h)
	fresh := page(text)
	runFromWait(tt, fresh, "setPosition", byte(skip), item)
	require.Empty(tt, rowsDiffer(p, pixels(fresh)))

	long := pixels(page("`" + strings.Repeat("0", 80) + "`\n"))
	fitted := (textRight - textLeft) / (width / 2) * (width / 2)
	require.Equal(tt, dots(textLeft, fitted, false), row(long, body+1), "one span across a wrapped monospace word")
}

// Twenty full body rows fit above the status. The next row is clipped at the screen boundary.
func TestReaderBodyPitch(tt *testing.T) {
	h := viewed(tt, spectrum, "PITCH.TXT", []byte(strings.Repeat("Йурф Q\n", 30)))
	heights := mem(tt, h, "SlotHeights")[:int(mem(tt, h, "slotsLast")[0])+1]
	require.GreaterOrEqual(tt, len(heights), 21)
	for _, height := range heights[:21] {
		require.Equal(tt, byte(9), height)
	}
	require.Equal(tt, byte(h.Look>>8), h.M.RAM[5][6144+23*32], "the text does not recolour the status")
}

// A code line cut at the right edge gets a triangle just inside the frame; a line that fits,
// or whose cut part is spaces alone, doesn't.
func TestMarkCodeCut(tt *testing.T) {
	long := strings.Repeat("x", 60)
	for text, marked := range map[string]bool{
		"    " + long:                         true,
		"```\n" + long + "\n```":              true,
		"    " + long[:41]:                    true,
		"    " + long[:40]:                    false,
		"    short":                           false,
		"    short" + strings.Repeat(" ", 60): false,
	} {
		p, column := pixels(viewed(tt, spectrum, "T.MD", []byte(text+"\n"))), []byte{}
		for y := range 3 * pitch {
			column = append(column, p[y*32+31]&0x70)
		}
		assert.Equal(tt, marked, bytes.Contains(column, []byte{0x40, 0x60, 0x70, 0x60, 0x40}), "%q: %x", text,
			column)
	}
}

// A paragraph's line over a line of "=" (or "-") alone is a heading of level 1 (2), the line under it a blank one.
func TestMarkSetext(tt *testing.T) {
	for _, c := range [][2]string{
		{"Title\n===\n\ntext", "# Title\n\ntext"},
		{"Sub\n---\n\ntext", "## Sub\n\ntext"},
		{"Sub\n  -  \n\ntext", "## Sub\n\ntext"},
		{"para\n= x", "para = x"},
		{"para\n==-", "para ==-"},
	} {
		assert.True(tt, bytes.Equal(pixels(viewed(tt, spectrum, "T.MD", []byte(c[1]+"\n"))),
			pixels(viewed(tt, spectrum, "T.MD", []byte(c[0]+"\n")))), "%q drawn as %q", c[0], c[1])
	}
}

// A table's row is text: its cells marked as a paragraph's, a bar (#02) between them, the first and the last "|"
// dropped; its delimiter row a rule.
func TestMarkTable(tt *testing.T) {
	for _, c := range []struct {
		text string
		kind byte
		line string
	}{
		{"| a | b |", 1, "a \x02 b"},
		{"|a|b", 1, "a\x02b"},
		{"| `x` | **y** |  ", 1, "\x14x\x10 \x02 \x11y\x10"},
		{"| a \\| b |", 1, "a | b"},
		{"|---|:-:|", 4, ""},
		{"| -- | x |", 1, "-- \x02 x"},
		{"|", 1, ""},
		{"| | b |", 1, "b"},
		{"| |  | c | d |", 1, "c \x02 d"},
	} {
		h := viewed(tt, spectrum, "T.MD", []byte(c.text+"\n"))
		line := mem(tt, h, "Line")
		assert.Equal(tt, c.kind, mem(tt, h, "lineKind")[0], "%q", c.text)
		assert.Equal(tt, c.line, string(line[:bytes.IndexByte(line, 0)]), "%q", c.text)
	}
	// a row whose first cells are empty goes on the last cell of the row before (lineTable 3): its text in the last
	// column, here (no table before) from the hanging indent
	for text, table := range map[string]byte{"| a | b |": 1, "| | b |": 3, "| |  | c |": 3, "- x\n\n  | | b |": 3} {
		h := viewed(tt, spectrum, "T.MD", []byte(text+"\n"))
		assert.Equal(tt, table, mem(tt, h, "lineTable")[0], "%q", text)
	}
	for _, text := range []string{"| | b |", "| |  | c |"} {
		p := pixels(viewed(tt, spectrum, "T.MD", []byte(text+"\n")))
		for y := range pitch {
			assert.Zero(tt, p[y*32]|p[y*32+1]&0xF8, "%q: nothing left of the indent", text)
		}
	}
	// the row over a delimiter row is the header: bold, its marks as in any row
	row := func(text string) []byte { return pixels(viewed(tt, spectrum, "T.MD", []byte(text)))[:pitch*32] }
	for header, as := range map[string]string{
		"| a | b |\n|---|---|\n":     "| **a | b** |\n",
		"| a | `c` |\n| - | :-: |\n": "| **a | `c`** |\n",
		"|   | b |\n|---|---|\n":     "| **| b** |\n",
		"| a | b |\n| c | d |\n":     "| a | b |\n",
		"| a | b |\n---\n":           "| a | b |\n",
		"| a | b |\n| x | - |\n":     "| a | b |\n",
	} {
		assert.True(tt, bytes.Equal(row(as), row(header)), "%q drawn as %q", header, as)
	}
	// a row wider than the screen goes on in the next rows, from a hanging indent
	p := pixels(viewed(tt, spectrum, "T.MD", []byte("| Wide | "+strings.Repeat("words ", 30)+"|\n")))
	left := func(row int) (ink bool) {
		for y := row*pitch + 1; y <= row*pitch+pitch; y++ {
			ink = ink || p[y*32]&^0x10|p[y*32+1]&0xF8 != 0
		}
		return
	}
	assert.True(tt, left(0), "the row's start at the left")
	assert.False(tt, left(1), "its next row past the indent")
	assert.False(tt, left(2), "its next row past the indent")
}

// Revisiting a table's first row after the marked line has changed keeps the measured column widths.
func TestReaderTableMemo(tt *testing.T) {
	text := "| Key | Action |\n|---|---|\n| Enter | Open the file |\n"
	h := viewed(tt, spectrum, "TABLE.MD", []byte(text))
	mem(tt, h, "lineOff")[2] = 0xff
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	measure := testkit.Sym(tt, "qreader.sym", "rd.measureTable")
	measured, done := false, false
	h.M.Trace = func(pc uint16) {
		if pc == measure {
			measured = true
		}
		if pc == wait {
			done = true
			h.M.Stop()
		}
	}
	s := h.M.State()
	s.SP += 2
	s.PC = testkit.Sym(tt, "qreader.sym", "rd.fetchLine")
	h.M.SetState(s)
	require.NoError(tt, h.Run(20))
	require.True(tt, done)
	require.False(tt, measured, "revisiting the header must not measure the whole table again")
	require.NotZero(tt, mem(tt, h, "columnX")[0])
}

// Stop the old alignment pass when it cannot align the rows. The wrapped pass then measures each cell.
func TestReaderMeasuresWrappedTable(tt *testing.T) {
	wide := strings.Repeat("W", 40)
	for _, f := range []struct {
		name, rows string
		measured   int
	}{
		{"two columns", "| " + wide + " | b |\n", 1},
		{"three columns", "| A | B | C |\n| x | " + wide + " | z |\n", 2},
		{"six columns", "| A | B | C | D | E | F |\n| one | two | three | four | five | six |\n", 1},
	} {
		tt.Run(f.name, func(tt *testing.T) {
			h := started(tt, spectrum, "TABLE.MD", []byte(f.rows+strings.Repeat("| a | b | c |\n", 24)))
			measureRow := testkit.Sym(tt, "qreader.sym", "rd.measureRow")
			wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
			wrapStart, wrapEnd := sym(tt, "rd.FontCodeLayout"), sym(tt, "rd.FontTableLayoutEnd")
			extraStart, extraEnd := sym(tt, "rd.TableExtraAt"), sym(tt, "rd.TableExtraEnd")
			distStart, distEnd := sym(tt, "rd.wrapDistribute"), sym(tt, "rd.TableDistributionEnd")
			fontPage := &h.Page(1)[0]
			measured, done := 0, false
			laidOut := false
			h.M.Trace = func(pc uint16) {
				if pc >= wrapStart && pc < wrapEnd || pc >= extraStart && pc < extraEnd || pc >= distStart && pc < distEnd {
					laidOut = true
					if &h.M.RAM[h.M.Slot][0] != fontPage {
						tt.Fatalf("table code #%04x uses page %d", pc, h.M.Slot)
					}
				}
				switch pc {
				case measureRow:
					measured++
				case wait:
					done = true
					h.M.Stop()
				}
			}
			require.NoError(tt, h.Run(5000))
			require.True(tt, done)
			require.True(tt, laidOut)
			require.Equal(tt, f.measured, measured)
			require.NotZero(tt, mem(tt, h, "TableWidths")[0])
			widthTag := mem(tt, h, "TableWidthEnd")[0]
			require.NotZero(tt, widthTag&4)
			if f.name == "six columns" {
				require.NotZero(tt, widthTag&^4, "the fifth column's width survives in the state")
			}
		})
	}
}

// A table of three columns at most, its columns but the last 170 dots wide at most, is aligned: the bars before the
// second and the last column on one x in every row, the header's too; the last column's text wrapped in it, a row
// going on (its first cells empty) in it. A wider table wraps its cells separately.
func TestMarkAligned(tt *testing.T) {
	text := "| A | Name | What |\n|---|------|------|\n| 1 | `Fn` | short |\n" +
		"| 20 | `FnScreenSecond` | " + strings.Repeat("words ", 12) + "|\n|  |  | going on in the last column |\n"
	h := viewed(tt, spectrum, "T.MD", []byte(text))
	p := pixels(h)
	ink := func(x, y int) bool { return p[y*32+x/8]&(0x80>>(x%8)) != 0 }
	bars := func(y, height int) (xs []int) {
		for x := range 256 {
			full := true
			for r := y; r < y+height && full; r++ {
				full = ink(x, r)
			}
			if full {
				xs = append(xs, x)
			}
		}
		return
	}
	heights, states := mem(tt, h, "SlotHeights"), mem(tt, h, "SlotStates")
	var header []int
	last, rows, hung := 0, 0, 0
	for i, y := 0, 0; i < int(mem(tt, h, "slotsLast")[0]); i++ {
		height := int(heights[i])
		start := states[i*stateSize+3]|states[i*stateSize+4]&0x0F == 0
		switch {
		case i == 0:
			header = bars(y, height)
			require.Len(tt, header, 4, "the header's sides and column bars")
			last = header[2] + 3
		case start && i < 4:
			// Tall glyphs can contain other columns of solid ink.
			assert.Subset(tt, bars(y, height), header, "row %d's bars", i)
			rows++
		default:
			// The preceding cell's descenders and underline can reach into this item.
			left := false
			for r := y + 2; r < y+pitch; r++ {
				for x := range last {
					if x == header[0] || x == header[1] || x == header[2] {
						continue
					}
					left = left || ink(x, r)
				}
			}
			assert.Subset(tt, bars(y, height), header, "item %d: the frame continues", i)
			right := false
			for r := y; r < y+height; r++ {
				for x := last; x < last+8; x++ {
					right = right || ink(x, r)
				}
			}
			assert.False(tt, left, "item %d: in the last column", i)
			assert.True(tt, right, "item %d: from the last column's x", i)
			hung++
		}
		y += height
	}
	assert.Equal(tt, 2, rows, "the rows under the header")
	assert.GreaterOrEqual(tt, hung, 2, "the long row's next rows and the row going on")
	// A wrapped table keeps its frame. More than six columns retain the flowing layout.
	row := func(text string) []byte { return pixels(viewed(tt, spectrum, "T.MD", []byte(text)))[:pitch*32] }
	wide := "| a | b | c |\n| " + strings.Repeat("w", 40) + " | x | y |\n"
	assert.NotZero(tt, row(wide)[0]&0x10, "a wide table with wrapped cells is framed")
	assert.Zero(tt, row("| a | b | c | d | e | f | g |\n")[0]&0x10, "seven columns keep the flowing layout")
	assert.NotZero(tt, row("| a | b | c |\n| wide | x | y |\n")[0]&0x10, "a narrow one framed")
}

// A paragraph's line ending in two spaces or "\\" breaks its row: the next line goes on in the paragraph from the
// next row.
func TestMarkHardBreak(tt *testing.T) {
	rows := func(h *testkit.Host) (offs []int) {
		states := mem(tt, h, "SlotStates")
		for i := range int(mem(tt, h, "slotsLast")[0]) {
			s := states[i*stateSize:]
			offs = append(offs, int(s[0])|int(s[1])<<8)
		}
		return
	}
	for text, want := range map[string][]int{
		"a  \nb\nc":        {0, 4},
		"a\\\nb":           {0, 3},
		"a \nb":            {0},
		"- item  \n  more": {0, 9},
		"x\\\n\ny":         {0, 3, 4},
	} {
		assert.Equal(tt, want, rows(viewed(tt, spectrum, "T.MD", []byte(text+"\n"))), "%q", text)
	}
	assert.True(tt, bytes.Equal(pixels(viewed(tt, spectrum, "T.MD", []byte("a  \nb\n"))),
		pixels(viewed(tt, spectrum, "T.MD", []byte("a\\\nb\n")))), "the \\ not drawn")
	assert.True(tt, bytes.Equal(pixels(viewed(tt, spectrum, "T.MD", []byte("**a**\\\n**b**\n"))),
		pixels(viewed(tt, spectrum, "T.MD", []byte("**a\\\nb**\n")))), "the style goes on past the break")
}

// An ordered list's number is drawn as the line has it, its "." or ")" a ".".
func TestMarkNumber(tt *testing.T) {
	h := viewed(tt, spectrum, "T.MD", []byte("42) answer\n"))
	assert.Equal(tt, "42.", string(mem(tt, h, "Mark")[:mem(tt, h, "markLength")[0]]))
}

// A paragraph's words wrapped at the right edge: each row as many words as fit, the next word past it; a word wider
// than the line broken by characters, as many as fit.
func TestMarkWrapped(tt *testing.T) {
	text := "The quick brown fox jumps over the lazy dog and then some more words of different lengths follow " +
		"here: a, an, the, international, Spectrum, i, ok, wrapping, proportional, fonts."
	h := viewed(tt, spectrum, "T.MD", []byte(text+"\n"))
	advances := bytes.Clone(mem(tt, h, "Advances")[:256]) // the text's font
	width := func(s string) int {
		w := 0
		for _, c := range []byte(s) {
			w += int(advances[c])
		}
		return w
	}
	rows := placesOf(tt, h)
	require.Greater(tt, len(rows), 2, "a paragraph of several rows")
	for i, at := range rows {
		end := len(text)
		if i+1 < len(rows) {
			end = rows[i+1]
		}
		row := strings.TrimRight(text[at:end], " ")
		assert.LessOrEqual(tt, width(row), textRight-textLeft, "row %d %q fits", i, row)
		if i+1 < len(rows) {
			next := strings.Fields(text[end:])[0]
			assert.Greater(tt, width(row+" "+next), textRight-textLeft, "row %d %q: %q past it", i, row, next)
		}
	}
	h = viewed(tt, spectrum, "T.MD", []byte(strings.Repeat("x", 80)+"\n"))
	fit := (textRight - textLeft) / int(advances['x'])
	assert.Equal(tt, []int{0, fit}, placesOf(tt, h), "the characters that fit, the rest below")
}

// placesOf is the places in the text's first line of the screen's items.
func placesOf(tt *testing.T, h *testkit.Host) []int {
	tt.Helper()
	states := mem(tt, h, "SlotStates")
	last := int(mem(tt, h, "slotsLast")[0])
	var places []int
	for i := 0; i < last; i++ {
		s := states[i*stateSize:]
		if s[0]|s[1]|s[2] != 0 {
			break
		}
		places = append(places, int(s[3])|int(s[4]&0x0F)<<8)
	}
	return places
}

// The sample's screen as it was checked (testdata/sample.scr; PLUGINS_GOLDEN=write writes it anew): white on black,
// the name and the place on the last row in the status colours.
func TestMarkScreen(tt *testing.T) {
	h := viewed(tt, spectrum, "SAMPLE.MD", []byte(sample))
	shot(tt, h, "sample")
	assert.Equal(tt, "SAMPLE.MD UTF 0% of 856", status(h))
	assert.Equal(tt, byte(0x07), h.M.RAM[5][6144], "white on black")
	assert.Equal(tt, byte(0x07), h.M.RAM[5][6144+22*32+31], "the text's last row")
	assert.Equal(tt, byte(h.Look>>8), h.M.RAM[5][6144+23*32], "the status row: QC's look")
	testkit.GoldenFile(tt, "testdata/sample.scr", h.M.RAM[5][:6912])
}

// End on a long text, then a page up and another, draw the screens they were checked at (testdata/end.bin).
func TestMarkEnd(tt *testing.T) {
	h := viewed(tt, spectrum, "LONG.MD", bytes.Repeat(long(), 4))
	var screens []byte
	for _, key := range []byte{keyEnd, keyPageUp, keyPageUp} {
		took(tt, h, key)
		screens = append(screens, pixels(h)...)
		shot(tt, h, fmt.Sprintf("end-%d", len(screens)/(184*32)))
	}
	testkit.GoldenFile(tt, "testdata/end.bin", screens)
}

// A long layout (End on a text not laid out yet) runs in turbo with "Loading..." in the status row, then the normal
// speed and the place; the short ones (a page up, Start, a page down) keep the normal speed.
func TestMarkLong(tt *testing.T) {
	text := bytes.Repeat(long(), 4)
	h := viewed(tt, spectrum, "LONG.MD", text)
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	normal := testkit.Sym(tt, "qreader.sym", "rd.stateNormal")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	press := func(key byte) (turbo, waitShown bool) {
		started := false
		h.M.Trace = func(pc uint16) {
			turbo = turbo || h.Turbo
			switch pc {
			case taken:
				started = true
			case normal:
				waitShown = waitShown || status(h) == "LONG.MD UTF Loading..."
			case wait:
				if started {
					h.M.Stop()
				}
			}
		}
		h.Key(key)
		require.NoError(tt, h.Run(5000))
		h.M.Trace = nil
		return
	}
	turbo, waitShown := press(keyEnd)
	assert.True(tt, turbo, "End's layout in turbo")
	assert.True(tt, waitShown, "Loading... shown during it")
	assert.False(tt, h.Turbo, "the normal speed after it")
	assert.Equal(tt, fmt.Sprintf("LONG.MD UTF 100%% of %d", len(text)), status(h))
	for _, key := range []byte{keyPageUp, keyStart, keyPageDown, keyEnd} {
		turbo, waitShown = press(key)
		assert.False(tt, turbo || waitShown, "key %d: no turbo, no notice", key)
	}
}

// A page is 184 pixel rows. Home, End and a page in either direction keep their bearings.
func TestMarkMoved(tt *testing.T) {
	text := long()
	h := viewed(tt, spectrum, "LONG.MD", text)
	first := pixels(h)
	took(tt, h, keyPageDown)
	paged := pixels(h)
	top, skip := screenPosition(tt, h)
	require.Greater(tt, top, 10)
	took(tt, h, keyStart)
	require.Empty(tt, rowsDiffer(first, pixels(h)))
	for range 184 {
		took(tt, h, keyDown)
	}
	actualTop, actualSkip := screenPosition(tt, h)
	assert.Equal(tt, top, actualTop)
	assert.Equal(tt, skip, actualSkip)
	assert.Empty(tt, rowsDiffer(paged, pixels(h)), "pixel steps as a page down")
	for range 184 {
		took(tt, h, keyUp)
	}
	assert.Empty(tt, rowsDiffer(first, pixels(h)), "pixel steps back to the start")
	took(tt, h, keyUp)
	assert.Empty(tt, rowsDiffer(first, pixels(h)), "nothing above the start")

	took(tt, h, keyEnd)
	assert.Equal(tt, byte(1), mem(tt, h, "screenEnd")[0])
	assert.Equal(tt, fmt.Sprintf("LONG.MD UTF 100%% of %d", len(text)), status(h))
	end, endItem := pixels(h), word(tt, h, "topIndex")
	took(tt, h, keyDown)
	assert.Empty(tt, rowsDiffer(end, pixels(h)), "nothing below the end")
	took(tt, h, keyPageUp)
	assert.Less(tt, word(tt, h, "topIndex"), endItem)
	took(tt, h, keyPageDown)
	assert.Empty(tt, rowsDiffer(end, pixels(h)), "back at the end")
	took(tt, h, keyStart)
	assert.Empty(tt, rowsDiffer(first, pixels(h)))
}

// Consecutive Page Up presses reverse Page Down at the stored pixel origins without laying out a checkpoint.
func TestReaderPageTrail(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "README.MD", readme)
	frames := [][]byte{pixels(h)}
	for range 5 {
		took(tt, h, keyPageDown)
		frames = append(frames, pixels(h))
	}
	search := testkit.Sym(tt, "qreader.sym", "rd.pageUpFrom")
	walk := testkit.Sym(tt, "qreader.sym", "rd.stateWalk")
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	for i := len(frames) - 2; i >= 0; i-- {
		started, searched, finished := false, false, false
		h.M.Trace = func(pc uint16) {
			switch {
			case pc == taken:
				started = true
			case pc == search || pc == walk:
				searched = true
			case pc == wait && started:
				finished = true
				h.M.Stop()
			}
		}
		h.Key(keyPageUp)
		require.NoError(tt, h.Run(100))
		h.M.Trace = nil
		require.True(tt, finished)
		require.False(tt, searched, "Page Up after Page Down searched for the top or walked from a checkpoint")
		require.Empty(tt, rowsDiffer(frames[i], pixels(h)))
	}
}

func screenPosition(tt *testing.T, h *testkit.Host) (item, skip int) {
	tt.Helper()
	return word(tt, h, "topIndex"), int(mem(tt, h, "topSkip")[0])
}

// rowsDiffer is the text's pixel rows where two screens (pixels') differ.
func rowsDiffer(a, b []byte) (rows []int) {
	for y := 0; y*32 < len(a); y++ {
		if string(a[y*32:y*32+32]) != string(b[y*32:y*32+32]) {
			rows = append(rows, y)
		}
	}
	return
}

// runFromWait runs a reader routine with the key loop's return address on the stack.
func runFromWait(tt *testing.T, h *testkit.Host, label string, a byte, index int) uint64 {
	tt.Helper()
	s := h.M.State()
	s.SP += 2
	s.AF = uint16(a) << 8
	s.HL = uint16(index)
	s.PC = sym(tt, "rd."+label)
	h.M.SetState(s)
	return waited(tt, h)
}

// Compare each scrolled band with a full draw from the same item and pixel row. Keep both machines alive so
// the scrolled screen retains its band across consecutive steps and direction changes.
func TestMarkPixelDrawn(tt *testing.T) {
	deep := strings.Repeat("# Йод\n\nЙй уру ДЁД Qq `уй` **Йу** *Йру* у\nу\n\n```\nЙуQ\n```\n- Йу\n> уЙ\n\nЁ ру\n\n---\n", 12)
	hard, err := os.ReadFile("testdata/hard-64.txt")
	require.NoError(tt, err)
	soft, err := os.ReadFile("testdata/soft-utf8.txt")
	require.NoError(tt, err)
	for _, f := range []struct {
		name string
		text []byte
	}{
		{"DEEP.MD", []byte(deep + sample)},
		{"LONG.MD", long()},
		{"HARD.TXT", bytes.Repeat(hard, 3)},
		{"SOFT.TXT", bytes.Repeat(soft, 8)},
	} {
		tt.Run(f.name, func(tt *testing.T) {
			h := viewed(tt, spectrum, f.name, f.text)
			fresh := viewed(tt, spectrum, f.name, f.text)
			compare := func(action string) {
				item, skip := screenPosition(tt, h)
				runFromWait(tt, fresh, "setPosition", byte(skip), item)
				require.Empty(tt, rowsDiffer(pixels(fresh), pixels(h)), "%s at %d+%d", action, item, skip)
			}
			for _, key := range []byte{keyPageDown, keyPageDown, keyPageUp, keyEnd, keyStart} {
				took(tt, h, key)
				compare(fmt.Sprintf("key %d", key))
				for _, direction := range []string{"scrollDown", "scrollUp", "scrollDown"} {
					for _, step := range []byte{1, 2, 3, 4, 5, 6, 7, 8, 8, 4, 1, 8, 2} {
						runFromWait(tt, h, direction, step, 0)
						compare(fmt.Sprintf("%s %d", direction, step))
					}
				}
			}
		})
	}
}

// A text past the 16K window: its lines read across the windows' joins (Cyrillic's two bytes split by some), End's
// last line the file's.
func TestMarkWindows(tt *testing.T) {
	var b strings.Builder
	n := 0
	for b.Len() < 0xA000 {
		n++
		fmt.Fprintf(&b, "Строка %d: съешь же ещё этих мягких булок.\n", n)
	}
	text := b.String()
	h := viewed(tt, spectrum, "BIG.MD", []byte(text))
	shown := status(h)
	took(tt, h, keyEnd)
	line := mem(tt, h, "Line")
	last := fmt.Sprintf("Строка %d: съешь же ещё этих мягких булок.", n)
	assert.Equal(tt, cp866(last), line[:bytes.IndexByte(line, 0)])
	assert.Equal(tt, fmt.Sprintf("BIG.MD UTF 100%% of %d", len(text)), status(h))
	took(tt, h, keyStart)
	assert.Equal(tt, shown, status(h))
}

// A text that is no UTF-8 is cp866 as it is.
func TestMarkCp866(tt *testing.T) {
	text := append(cp866("Привет, "), 0xF0, 0xF1, '\n')
	h := viewed(tt, spectrum, "DOS.MD", text)
	line := mem(tt, h, "Line")
	assert.Equal(tt, text[:len(text)-1], line[:bytes.IndexByte(line, 0)])
}

// Enter and 0 leave for the next file, Edit to the panels.
func TestMarkLeft(tt *testing.T) {
	for key, reason := range map[byte]int{keyEnter: testkit.ReasonNext, '0': testkit.ReasonNext, keyEdit: testkit.ReasonEnd} {
		h := viewed(tt, spectrum, "SAMPLE.MD", []byte(sample))
		h.Key(key)
		require.NoError(tt, h.Run(20))
		assert.Equal(tt, reason, h.Reason, "the key %d", key)
	}
}

// With fewer than three pages (a 48K) the file is the text viewer's, the window as given.
func TestMarkPagesFew(tt *testing.T) {
	small := spectrum
	small.Pages = 2
	h := started(tt, small, "SAMPLE.MD", []byte(sample))
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
	assert.Equal(tt, []byte(sample), h.M.RAM[0][:len(sample)])
}

// With one work page, the normal format chain can continue. Explicit launch reports why the reader cannot run.
func TestReaderNoMemory(tt *testing.T) {
	small := spectrum
	small.Pages = 1
	for _, c := range []struct {
		name      string
		launchKey byte
		panelMode byte
		explicit  bool
	}{
		{"Enter", 0, testkit.PanelModeFiles, false},
		{"user menu", 'u', testkit.PanelModeFiles, true},
		{"hotkey", 'j', testkit.PanelModeFiles, true},
		{".qp", 0, testkit.PanelModeCommand, true},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			text := []byte(sample)
			h := started(tt, small, "SAMPLE.MD", text)
			h.LaunchKey = c.launchKey
			h.Panels = []byte{c.panelMode}
			require.NoError(tt, h.Run(20))
			require.Empty(tt, h.Broken)
			assert.Equal(tt, text, h.Page(0)[:len(text)])
			if c.explicit {
				assert.Equal(tt, testkit.ReasonError, h.Reason)
				assert.Equal(tt, "Not enough memory.", h.ErrorText)
			} else {
				assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
				assert.Empty(tt, h.ErrorText)
			}
		})
	}
}

// A text other than an .md (the plugins' menu gives it) is a plain text: UTF-8 or cp866, its lines ended by LF, CR LF
// or CR, each a paragraph, wrapped by words, no markup; a hard-wrapped one (QC's guide of 64 columns, the kit's readme
// of 80, a line of 50 Cyrillic letters in UTF-8's 100 bytes) too. A zero in the first window (ACEdit's text ends at it,
// its pictures past it; a binary file) leaves the file to the next plugin, the window as given.
func TestReaderPlain(tt *testing.T) {
	deep := append([]byte(strings.Repeat("A line of a text.\n", 600)), 0)
	for name, text := range map[string][]byte{
		"ACEdit's picture past the zero": append([]byte("\xff\x80\rText\r\x00"), bytes.Repeat([]byte{0x55}, 200)...),
		"a zero past 10K":                deep,
	} {
		h := started(tt, spectrum, "ZERO.TXT", text)
		require.NoError(tt, h.Run(20))
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, name)
		assert.Equal(tt, text, h.M.RAM[0][:len(text)], name)
	}
	for _, name := range []string{"hard-64.txt", "hard-80.txt", "50 letters", "hard-64.txt with CR", "soft-utf8.txt",
		"soft-866.txt", "soft-utf8.txt with CR"} {
		text := []byte(strings.Repeat("ж", 50) + "\n")
		if name != "50 letters" {
			var err error
			text, err = os.ReadFile("testdata/" + strings.TrimSuffix(name, " with CR"))
			require.NoError(tt, err)
		}
		if strings.HasSuffix(name, " with CR") {
			text = bytes.ReplaceAll(text, []byte("\n"), []byte("\r"))
		}
		h := viewed(tt, spectrum, "TEXT.TXT", text)
		shot(tt, h, name)
		if !strings.HasPrefix(name, "soft") {
			continue
		}
		heights := mem(tt, h, "SlotHeights")[:mem(tt, h, "slotsLast")[0]]
		rows := 0
		for _, height := range heights {
			if height == pitch {
				rows++
			}
		}
		assert.GreaterOrEqual(tt, rows, 9, "%s: the title and three paragraphs of several rows each", name)
	}
	h := viewed(tt, spectrum, "MARK.TXT", []byte("# b **a** `c` "+strings.Repeat("word ", 20)+"\n"))
	line := mem(tt, h, "Line")
	assert.Equal(tt, "# b **a** `c` "+strings.Repeat("word ", 20), string(line[:bytes.IndexByte(line, 0)]), "as it is")
	assert.Equal(tt, []byte{1, 0}, []byte{mem(tt, h, "lineKind")[0], mem(tt, h, "lineLevel")[0]}, "text, no heading")
}

// The guillemets and the dashes of a UTF-8 text are QC Sans' own glyphs (cp866 lacks them): read as the last four
// codes of box drawing (#DC..#DF, which QC Sans doesn't draw), unlike the '"' and "-" the viewers' table gives in their
// place; the quotes U+201C and U+201D stay '"'.
func TestReaderSigns(tt *testing.T) {
	h := viewed(tt, spectrum, "SIGNS.MD", []byte("«а» – б — в “г”\n"))
	line := mem(tt, h, "Line")
	assert.Equal(tt, []byte{0xDD, 0xA0, 0xDC, ' ', 0xDE, ' ', 0xA1, ' ', 0xDF, ' ', 0xA2, ' ', '"', 0xA3, '"'},
		line[:bytes.IndexByte(line, 0)])
	plain := viewed(tt, spectrum, "SIGNS.MD", []byte("\"а\" - б - в \"г\"\n"))
	assert.NotEmpty(tt, rowsDiffer(pixels(plain), pixels(h)), "drawn as glyphs of their own")
	shot(tt, h, "signs")
}

// A line ends in LF, CR LF or a CR alone (the Spectrum's editors' texts): the three draw the same screen, the
// look past a line (a setext heading, an indented code block, a span closed on the next line, a blank line) alike.
func TestReaderLineEnds(tt *testing.T) {
	text := "Title\n=====\n\nA *span\non two* lines and **bold\n\nnot closed** here.\n\n    code block\n    two\n\n" +
		"Sub\n---\n\n- item\n- item *two\n\nthree*\n\nA *span\non two\n\nthree* end.\n\n    one\n\n  \n  x\n\n" + sample
	var screens [][]byte
	for _, end := range []string{"\n", "\r\n", "\r"} {
		h := viewed(tt, spectrum, "ENDS.MD", []byte(strings.ReplaceAll(text, "\n", end)))
		took(tt, h, keyDown)
		took(tt, h, keyDown)
		took(tt, h, keyUp)
		screens = append(screens, pixels(h))
		took(tt, h, keyEnd)
		screens = append(screens, pixels(h))
	}
	for i := 2; i < len(screens); i++ {
		assert.Empty(tt, rowsDiffer(screens[i%2], screens[i]), "the ends %d, screen %d", i/2, i%2)
	}
}

// C switches the coding (UTF-8, cp866): the status row's UTF or DOS, the text laid out again and the screen from its
// start, wherever it was; the line read again as the coding has it. C again gives the first screen as it was.
func TestReaderCoding(tt *testing.T) {
	var b strings.Builder
	for n := 1; n <= 30; n++ {
		fmt.Fprintf(&b, "Абзац %d: %s\n\n", n, strings.Repeat("съешь же ещё этих мягких французских булок, да выпей чаю. ", 4))
	}
	text := []byte(b.String())
	h := viewed(tt, spectrum, "CODING.MD", text)
	first := pixels(h)
	took(tt, h, keyPageDown)
	took(tt, h, keyPageDown)
	took(tt, h, keyDown)
	require.NotZero(tt, word(tt, h, "topIndex"))
	took(tt, h, 'c')
	assert.Contains(tt, status(h), "CODING.MD DOS ")
	assert.Zero(tt, word(tt, h, "topIndex"), "the text's start")
	read := mem(tt, h, "lineOff")
	from := int(read[0]) | int(read[1])<<8 | int(read[2])<<16
	end := from + bytes.IndexByte(text[from:], '\n')
	line := mem(tt, h, "Line")
	assert.Equal(tt, text[from:end], line[:bytes.IndexByte(line, 0)], "UTF-8's bytes as cp866")
	shot(tt, h, "coding-dos")
	took(tt, h, keyPageDown)
	took(tt, h, 'c')
	assert.Contains(tt, status(h), "CODING.MD UTF ")
	assert.Zero(tt, word(tt, h, "topIndex"))
	assert.Empty(tt, rowsDiffer(first, pixels(h)), "the first screen")
}

// The mouse (Kempston, ValPointer its place at the start): a left click at the text's left or right edge is a page up
// or down, in its upper or lower half a line up or down, as the keys; on the status row's name the next file, on its
// coding the coding, on the place nothing; the right button back to QC.
func TestReaderCodingAsciiPrefix(tt *testing.T) {
	filler := func(n int) string { return strings.Repeat("ascii words\n", n/12) + strings.Repeat("a", n%12) }
	for _, f := range []struct {
		name, text string
		coding     byte
	}{
		{"whole window", filler(0x4000) + "\x80", 0},
		{"multibyte at page edge", filler(255) + "А" + filler(520), 0},
		{"invalid at page edge", filler(255) + "\x80" + filler(520), 1},
		{"invalid on short page", filler(583) + "\x80", 1},
		{"sixteen sequences", filler(512) + strings.Repeat("А", 16) + "\x80", 0},
	} {
		tt.Run(f.name, func(tt *testing.T) {
			h := started(tt, spectrum, "ASCII.TXT", []byte(f.text))
			lead := testkit.Sym(tt, "qreader.sym", "rd.pageStep")
			fonts := testkit.Sym(tt, "qreader.sym", "rd.prepareFonts")
			probed, seen := 0, false
			h.M.Trace = func(pc uint16) {
				switch pc {
				case lead:
					probed++
				case fonts:
					seen = true
					h.M.Stop()
				}
			}
			require.NoError(tt, h.Run(5000))
			require.True(tt, seen)
			require.Equal(tt, f.coding, mem(tt, h, "coding")[0])
			if f.name == "whole window" || f.name == "sixteen sequences" {
				require.Less(tt, probed, 256, "the validator only needs the part past the ASCII prefix")
			}
		})
	}
}

func TestReaderMouse(tt *testing.T) {
	text := bytes.Repeat(long(), 2)
	clicked := func(x, y int, buttons byte) *testkit.Host {
		h := started(tt, spectrum, "LONG.MD", text)
		h.M.Mouse = &testkit.Mouse{Y: 0xFF}
		h.Pointer = uint16(y<<8 | x)
		waited(tt, h)
		took(tt, h, keyPageDown)
		h.Key(testkit.KeyMouse | buttons)
		require.NoError(tt, h.Run(30))
		return h
	}
	for _, c := range []struct {
		x, y int
		key  byte
	}{{20, 100, keyPageUp}, {230, 100, keyPageDown}, {128, 40, keyUp}, {128, 150, keyDown}} {
		h := clicked(c.x, c.y, 2)
		k := viewed(tt, spectrum, "LONG.MD", text)
		took(tt, k, keyPageDown)
		took(tt, k, c.key)
		assert.Equal(tt, word(tt, k, "topIndex"), word(tt, h, "topIndex"), "a click at %d,%d", c.x, c.y)
		assert.Empty(tt, rowsDiffer(pixels(k), pixels(h)), "a click at %d,%d", c.x, c.y)
	}
	assert.Equal(tt, testkit.ReasonNext, clicked(20, 188, 2).Reason, "the name")
	assert.Contains(tt, status(clicked(155, 188, 2)), " DOS ", "the coding")
	h := clicked(240, 188, 2)
	assert.Equal(tt, -1, h.Reason, "the place")
	assert.NotContains(tt, status(h), " DOS ")
	assert.Equal(tt, testkit.ReasonEnd, clicked(128, 100, 1).Reason, "the right button")
}

// A held mouse button repeats after the initial one-pixel step and stops when released.
func TestReaderMouseHeld(tt *testing.T) {
	h := started(tt, spectrum, "LONG.MD", bytes.Repeat(long(), 2))
	h.M.Mouse = &testkit.Mouse{Y: 0xFF}
	h.Pointer = 150<<8 | 128
	waited(tt, h)
	h.M.Mouse.Buttons = 2
	took(tt, h, testkit.KeyMouse|2)
	assert.Equal(tt, 1, int(mem(tt, h, "topSkip")[0]), "a click moves one pixel row")
	require.NoError(tt, h.Run(140))
	item, skip := screenPosition(tt, h)
	assert.Greater(tt, item, 5, "held: repeated")
	h.M.Mouse.Buttons = 0
	require.NoError(tt, h.Run(20))
	releasedItem, releasedSkip := screenPosition(tt, h)
	assert.GreaterOrEqual(tt, releasedItem*256+releasedSkip, item*256+skip)
	require.NoError(tt, h.Run(50))
	item, skip = screenPosition(tt, h)
	assert.Equal(tt, releasedItem, item, "released: stopped")
	assert.Equal(tt, releasedSkip, skip, "released: stopped within the item")
}

func TestReaderKeyHeld(tt *testing.T) {
	h := viewed(tt, spectrum, "LONG.MD", long())
	place := status(h)
	h.M.Hold("6")
	took(tt, h, keyDown)
	require.Equal(tt, 1, int(mem(tt, h, "topSkip")[0]))

	// Observe the requested widths at successive repeat actions, independent of how many frames it takes to draw.
	steps := []byte{2, 4, 8, 8, 8, 8}
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	action := testkit.Sym(tt, "qreader.sym", "rd.scrollKeyStep")
	for _, step := range steps {
		repeated := false
		h.M.Trace = func(pc uint16) {
			if pc == action {
				repeated = true
			}
			if pc == wait && repeated {
				h.M.Stop()
			}
		}
		require.NoError(tt, h.Run(80))
		h.M.Trace = nil
		require.True(tt, repeated, "the held key repeated")
		require.Equal(tt, step, mem(tt, h, "scrollWidth")[0])
	}
	// Measure the actual shifts, after the ramp. The buffer may be refilled between
	// shifts, but it does not change their cadence by more than one interrupt.
	shift := testkit.Sym(tt, "qreader.sym", "rd.scrollLimited")
	var times []uint64
	h.M.Trace = func(pc uint16) {
		if pc == shift {
			times = append(times, h.M.Ticks)
			if len(times) == 26 {
				h.M.Stop()
			}
		}
	}
	require.NoError(tt, h.Run(320))
	h.M.Trace = nil
	require.Len(tt, times, 26)
	minimum, maximum := times[1]-times[0], times[1]-times[0]
	for i := 2; i < len(times); i++ {
		elapsed := times[i] - times[i-1]
		minimum = min(minimum, elapsed)
		maximum = max(maximum, elapsed)
	}
	tt.Logf("held repeat intervals: %d..%d T", minimum, maximum)
	require.LessOrEqual(tt, maximum-minimum, uint64(testkit.Spectrum128Ticks))
	// Complete the last shift before releasing the key and checking the queued repeat.
	waited(tt, h)

	require.NotEqual(tt, place, status(h), "the status changes while scrolling")
	h.M.Release()
	h.Key(keyDown) // already queued by the keyboard's repeat
	before := pixels(h)
	require.NoError(tt, h.Run(6))
	require.Empty(tt, rowsDiffer(before, pixels(h)), "release discards the queued repeat")
	took(tt, h, keyDown)
	assert.Equal(tt, byte(1), mem(tt, h, "scrollWidth")[0], "the next press starts at one")
}

// Caps Shift+V and H give the file to the text viewer (ReasonKey with its key): as a text and as a dump.
func TestReaderOther(tt *testing.T) {
	for _, key := range []byte{'V', 'h'} {
		h := viewed(tt, spectrum, "SAMPLE.MD", []byte(sample))
		h.Key(key)
		require.NoError(tt, h.Run(20))
		assert.Equal(tt, testkit.ReasonKey, h.Reason, "%c", key)
		assert.Equal(tt, key, h.NextKey, "%c", key)
	}
}

// The kit's MENU.INI gives an .md and a web page to QReader before the text viewers that take them too, the 80x25 ones
// included, and any file to it in the plugins' menu (U*) alone: Enter on another file and V pass it by.
func TestMarkMenuFirst(tt *testing.T) {
	rules := strings.Split(string(testkit.Plugin(tt, "MENU.INI")), "\r\n")
	menu, enter := -1, -1
	for i, rule := range rules {
		name, _, _ := strings.Cut(rule, ":")
		name, _, _ = strings.Cut(name, "|")
		switch name {
		case "QReader":
			switch {
			case strings.HasPrefix(rule, "QReader|U*;"):
				menu = i
			case strings.HasPrefix(rule, "QReader:md,htm;"):
				enter = i
			default:
				tt.Fatalf("unexpected QReader rule %q", rule)
			}
		case "QViewTS", "QViewGMX", "QViewATM", "QView":
			require.GreaterOrEqual(tt, enter, 0, "%s before QReader's Enter rule", name)
		}
	}
	require.GreaterOrEqual(tt, menu, 0)
	require.Greater(tt, enter-3, menu, "U chooses the menu-only rule even on a file of its own")
	require.Equal(tt, []string{
		"QReadGMX#GMX:md,htm|V,V-txt,V-nfo,V-diz,V-me,V-cfg,V-ini;Quick Reader 80 columns",
		"QReadATM#ATM:md,htm|V,V-txt,V-nfo,V-diz,V-me,V-cfg,V-ini;Quick Reader 80 columns",
		"QReadTS#ETS:md,htm|V,V-txt,V-nfo,V-diz,V-me,V-cfg,V-ini;Quick Reader 320x240",
	}, rules[enter-3:enter])
}

// The keys' T-states (a 128K, QC's calls not counted) under the bounds they were measured at.
func TestMarkSpeed(tt *testing.T) {
	h := started(tt, spectrum, "LONG.MD", long())
	shown := waited(tt, h)
	page := took(tt, h, keyPageDown)
	down := took(tt, h, keyDown)
	up := took(tt, h, keyUp)
	back := took(tt, h, keyPageUp)
	end := took(tt, h, keyEnd)
	again := took(tt, h, keyStart)
	tt.Logf("T-states: shown %d, page down %d, line down %d, line up %d, page up %d, End %d, Start %d",
		shown, page, down, up, back, end, again)
	assert.Less(tt, page, uint64(2_000_000))
	assert.Less(tt, down, uint64(460_000)) // includes the first fill of the band at the bottom
	assert.Less(tt, up, uint64(600_000))
}

// Cache even a paragraph above the short-line limit. Use the marked length, and keep the first byte
// beyond the new limit out of the cache so that a following slot cannot be overwritten.
func TestReaderParsedParagraph(tt *testing.T) {
	maximum := int(testkit.Sym(tt, "qreader.sym", "rd.ParsedMost")) - 1 // the cached length includes the terminator
	for _, c := range []struct {
		name, source, marked string
		cached               bool
	}{
		{"maximum", strings.Repeat("a", maximum), strings.Repeat("a", maximum), true},
		{"too long", strings.Repeat("a", maximum+1), strings.Repeat("a", maximum+1), false},
		{"escaped", strings.Repeat(`\*`, 500), strings.Repeat("*", 500), true},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := viewed(tt, spectrum, "LONG.MD", []byte(c.source+"\n\nEnd\n"))
			line := mem(tt, h, "Line")
			end := int(testkit.Sym(tt, "qreader.sym", "rd.Line")) + len(c.marked)
			fetch := func() {
				mem(tt, h, "lineOff")[2] = 0xff // force a cache lookup instead of using the current line
				mem(tt, h, "parsedEnabled")[0] = 1
				runFromWait(tt, h, "fetchLine", 0, 0)
			}
			fetch()
			require.Equal(tt, c.marked, string(line[:bytes.IndexByte(line, 0)]))
			require.Equal(tt, end, word(tt, h, "lineEnd"))
			h.Page(0)[0] = 'b'
			fetch()
			if c.cached {
				assert.Equal(tt, c.marked, string(line[:bytes.IndexByte(line, 0)]))
				assert.Equal(tt, end, word(tt, h, "lineEnd"))
			} else {
				assert.Equal(tt, byte('b'), line[0], "the paragraph was read again")
			}
		})
	}
}

// With no font file beside the plugin, the plugin ends and tells why.
func TestReaderNoFonts(tt *testing.T) {
	h := testkit.Start(tt, spectrum, false, "TEXT.MD", []byte("text\n"), "SYS/QC/PLUGINS/MENU.INI",
		[]byte("QREADER:md\r\n"), "SYS/QC/PLUGINS/QREADER", testkit.Plugin(tt, "QREADER"),
		"SYS/QC/PLUGINS/OTHER.FNT", testkit.Plugin(tt, "QREAD256.FNT"))
	require.NoError(tt, h.Run(500))
	require.Empty(tt, h.Broken)
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Equal(tt, "Can't load QREAD256.FNT", h.ErrorText)
}

func TestPreparedFaces(tt *testing.T) {
	sy := func(name string) int {
		return int(testkit.Sym(tt, "qreader.sym", "rd."+name))
	}
	h := viewed(tt, spectrum, "FONTS.MD", []byte("# Heading one\n\n## Heading two\n\n«Test» — **bold** and _italic_.\n"))
	bitmaps, end := 6*1024, sy("FontHeadingsEnd")-0xc000
	advance := sy("Advances") - 0x8000
	page := h.Page(1)
	for i, face := range []string{"FontText", "FontBold", "FontItalic", "FontCode", "FontHeading1", "FontHeading2"} {
		at := sy(face) - 0xc000
		tt.Run(face, func(tt *testing.T) {
			metrics := func(c byte) [4]byte {
				x := at + int(c)
				return [4]byte{page[x], page[x+256], page[x+512], page[x+768]}
			}
			require.Equal(tt, metrics('?'), metrics(0xb0), "missing sign")
			for c := range 256 {
				m := metrics(byte(c))
				address := int(m[0]) + int(m[1])<<8 - 0xc000
				width, kern, rows := int(m[2]>>4)+1, int(m[3]>>5&3), int(m[3]&31)
				context := fmt.Sprintf("code #%02X", c)
				last := address + rows*((width+7)/8)
				if rows != 0 {
					require.True(tt, address >= bitmaps && last <= end, "%s: bitmap %04x..%04x", context, address, last)
				}
				moves := h.M.RAM[2][advance+256*i+c]
				if c >= ' ' {
					require.Equal(tt, byte(width-kern), moves, context)
				} else {
					require.Equal(tt, h.M.RAM[2][advance+256*i+' '], moves, context)
					if c == 1 && face == "FontCode" {
						require.Equal(tt, metrics(' '), m, "nonbreaking code space")
					} else {
						require.Zero(tt, rows, context)
					}
				}
			}
		})
	}
}

func TestReaderTableThenHeadingSigns(t *testing.T) {
	const table = "| A | B | C | D |\n| --- | --- | --- | --- |\n| a | b | c | d |\n\n"
	withSigns := viewed(t, spectrum, "TABLE.MD", []byte(table+"## a│├└─┐ «\n"))
	want := viewed(t, spectrum, "TABLE.MD", []byte(table+"## a????? «\n"))
	require.Equal(t, pixels(want), pixels(withSigns), "unavailable heading signs use the question glyph")
}
