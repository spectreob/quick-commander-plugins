package qreader

import (
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestReaderListNumberFitsBeforeText(tt *testing.T) {
	addr := func(label string) uint16 { return testkit.Sym(tt, "qreader.sym", "rd."+label) }
	draw, text, wait := addr("itemMarksDigit"), addr("textNoMarks"), addr("waitKey")
	pen, left := addr("penX"), addr("lineIndent")
	for _, item := range []struct {
		mark    string
		prefix  string
		minLeft int
	}{
		{"1.", "", textLeft},
		{"42.", "", textLeft},
		{"123.", "", textLeft},
		{"12345678.", "", textLeft},
		{"87654321)", ">   ", textLeft + 7},
	} {
		tt.Run(item.mark, func(tt *testing.T) {
			line := item.prefix + item.mark + " " + strings.Repeat("word ", 20) + "\n"
			h := started(tt, spectrum, "LIST.MD", []byte(line))
			var positions, indents []int
			var markEnd int
			waiting := false
			h.M.Trace = func(pc uint16) {
				switch pc {
				case draw:
					positions = append(positions, int(h.M.Peek(pen)))
				case text:
					if len(positions) == 0 {
						return
					}
					if len(indents) == 0 {
						markEnd = int(h.M.Peek(pen))
					}
					indents = append(indents, int(h.M.Peek(left)))
				case wait:
					waiting = true
					h.M.Stop()
				}
			}
			require.NoError(tt, h.Run(120))
			require.True(tt, waiting, "the first page finished")
			require.Len(tt, positions, len(item.mark))
			require.Greater(tt, len(indents), 1, "the text wraps")
			for _, x := range positions {
				require.GreaterOrEqual(tt, x, item.minLeft)
				require.Less(tt, x, markEnd)
			}
			for _, indent := range indents {
				require.Equal(tt, markEnd+3, indent, "the text keeps the gap after the mark")
			}
		})
	}
}

func TestReaderFenceGlyphs(t *testing.T) {
	probe := viewed(t, spectrum, "T.MD", []byte("code\n"))
	ascent := int(testkit.Sym(t, "qreader.sym", "rd.FontCodeAscent"))
	file, check := testkit.ReaderFence(probe.Page(1), 3*1024, ascent, 32, textLeft, textRight, false)
	h := viewed(t, spectrum, "FENCE.MD", file)
	check(t, pixels(h), 0)
	took(t, h, keyPageDown)
	took(t, h, keyPageUp)
	check(t, pixels(h), 0)
	for skip := 1; skip <= 12; skip++ {
		took(t, h, keyDown)
		check(t, pixels(h), skip)
	}
	for skip := 11; skip >= 0; skip-- {
		took(t, h, keyUp)
		check(t, pixels(h), skip)
	}
}

func TestReaderCodeFrame(t *testing.T) {
	for _, file := range []struct {
		name, open, close string
	}{
		{"CODE.MD", "```\n", "```\n"},
		{"CODE.HTM", "<pre>\n", "</pre>\n"},
	} {
		t.Run(file.name, func(t *testing.T) {
			for _, closed := range []bool{false, true} {
				source := file.open + "Й_\n\n"
				if closed {
					source += file.close
				}
				h := viewed(t, spectrum, file.name, []byte(source))
				p := pixels(h)
				for y := range 3 {
					for x := textLeft; x <= textRight; x++ {
						require.Equal(t, y == 2, p[y*32+x/8]&(0x80>>(x&7)) != 0, "upper edge at %d,%d", x, y)
						require.Equal(t, closed && y == 0, p[(23+y)*32+x/8]&(0x80>>(x&7)) != 0,
							"lower edge at %d,%d", x, 23+y)
					}
				}
				for y := 3; y < 23; y++ {
					for _, x := range []int{textLeft, textRight} {
						require.NotZero(t, p[y*32+x/8]&(0x80>>(x&7)), "side at %d,%d", x, y)
					}
				}
				for y := 13; y < 23; y++ {
					require.Equal(t, byte(0), p[y*32+1], "the empty code line at %d", y)
				}
			}
		})
	}
	t.Run("indented", func(t *testing.T) {
		h := viewed(t, spectrum, "CODE.MD", []byte("    Й_\n\n    LD HL,#C000\n"))
		p := pixels(h)
		codePitch := int(testkit.Sym(t, "qreader.sym", "rd.CodePitch"))
		for y := range 3 * codePitch {
			for _, x := range []int{textLeft, textRight} {
				require.Zero(t, p[y*32+x/8]&(0x80>>(x&7)), "border at %d,%d", x, y)
			}
		}
		require.NotEqual(t, make([]byte, codePitch*32), p[:codePitch*32], "glyphs remain visible")
	})
}

func TestReaderLeavesStartupArea(t *testing.T) {
	file, err := os.ReadFile("../README_rus.md")
	require.NoError(t, err)
	h := started(t, spectrum, "README.MD", file)
	sym := func(label string) uint16 { return testkit.Sym(t, "qreader.sym", "rd."+label) }
	from := sym("startupOnly")
	to := uint16(0x8000 + len(testkit.Plugin(t, "QREADER"))) // Includes the packed HTML parser and relocation sources.
	start, wait, taken := sym("drawScreen"), sym("waitKey"), sym("keyFind")
	var running, keyTaken bool
	waits := 0
	h.M.Trace = func(pc uint16) {
		if pc == start {
			running = true
		}
		if running && pc >= from && pc < to {
			t.Fatalf("executed startup memory at #%04x after setup", pc)
		}
		if pc == taken {
			keyTaken = true
		}
		if pc == wait && (waits == 0 || keyTaken) {
			waits++
			keyTaken = false
			h.M.Stop()
		}
	}
	require.NoError(t, h.Run(5000))
	require.True(t, running)
	require.Equal(t, 1, waits)
	for i, key := range []byte{keyPageDown, keyPageDown, keyDown, keyUp, keyEnd, keyPageUp, keyStart, 'c', keyEnd} {
		h.Key(key)
		require.NoError(t, h.Run(5000))
		require.Empty(t, h.Broken)
		require.Equal(t, -1, h.Reason)
		require.Equal(t, i+2, waits, "key %d", key)
	}
}

func TestReaderCodeUnderlineRaster(t *testing.T) {
	h := viewed(t, spectrum, "CODE.MD", []byte("``_$`j[Q]``\n"))
	sym := func(name string) int { return int(testkit.Sym(t, "qreader.sym", "rd."+name)) }
	testkit.ReaderCodeUnderline(t, h.Page(1), pixels(h), 3*1024, sym("FontCodeAscent"), sym("BodyBase"), 32, textLeft, false)

	file := []byte(strings.Repeat("gjpq ЁЙ  \n``_$`j[Q]``  \ny ЁЙ  \n``_$`j[Q]``  \n", 26))
	h = viewed(t, spectrum, "CODE.MD", file)
	fresh := viewed(t, spectrum, "CODE.MD", file)
	for _, key := range []byte{keyPageDown, keyPageUp, keyDown, keyDown, keyUp, keyUp, keyPageDown, keyUp} {
		took(t, h, key)
		item, skip := screenPosition(t, h)
		runFromWait(t, fresh, "setPosition", byte(skip), item)
		require.Empty(t, rowsDiffer(pixels(h), pixels(fresh)), "key %d at %d+%d", key, item, skip)
	}
}

func TestReaderHeadingRule(t *testing.T) {
	for _, file := range []struct {
		name, text string
		level      int
	}{
		{"H1.MD", "# Test gjpq\n", 1},
		{"H2.MD", "## Test gjpq\n", 2},
		{"SET1.MD", "Test gjpq\n=========\n", 1},
		{"SET2.MD", "Test gjpq\n---------\n", 2},
		{"H1.HTM", "<h1>Test <em>gjpq</em></h1>", 1},
		{"H2.HTM", "<h2>Test gjpq</h2>", 2},
		{"H3.MD", "### Test gjpq\n", 0},
		{"H3.HTM", "<h3>Test gjpq</h3>", 0},
		{"WRAP.MD", "# " + strings.Repeat("Test gjpq ", 13) + "\n", 3},
		{"BR1.HTM", "<h1>First line<br>Second line</h1>", 3},
		{"BR2.HTM", "<h2>First line<br>Second line</h2>", 3},
		{"BR3.HTM", "<h1>Last line<br></h1>", 1},
		{"BR4.HTM", "<h2>First line<br><!-- hidden -->Second line</h2>", 3},
	} {
		t.Run(file.name, func(t *testing.T) {
			h := viewed(t, spectrum, file.name, []byte(file.text))
			p := pixels(h)
			var rules []int
			for y := range 175 {
				matches := true
				for x := textLeft; x <= textRight; x++ {
					ink := p[y*32+x/8]&(0x80>>(x&7)) != 0
					matches = matches && ink == (x&1 == 0)
				}
				if matches {
					rules = append(rules, y)
				}
			}
			if file.level == 0 {
				require.Empty(t, rules)
				return
			}
			require.Len(t, rules, 1, "one dotted rule under the whole heading")
			font := "FontHeading1Height"
			if file.level == 2 {
				font = "FontHeading2Height"
			}
			height := int(testkit.Sym(t, "qreader.sym", "rd."+font))
			if strings.HasSuffix(file.name, ".HTM") {
				height += int(testkit.Sym(t, "qreader.sym", "rd.GapHeight"))
			}
			if file.level == 3 {
				require.Greater(t, rules[0], height+1, "after the last wrapped line")
			} else {
				require.Equal(t, height+1, rules[0])
			}
		})
	}
}

func TestReaderLinkSpaces(t *testing.T) {
	for _, format := range []struct {
		name, whole, separate, outside string
		wrap                           string
	}{
		{"T.MD", "[00 00](x)", "[00](x) [00](y)", "[00](x) 00", "[" + strings.Repeat("00 ", 30) + "00](x)"},
		{"T.HTM", "<a href='x'>00 00</a>", "<a href='x'>00 </a><a href='y'>00</a>", "<a href='x'>00 </a>00", "<a href='x'>" + strings.Repeat("00 ", 30) + "00</a>"},
	} {
		t.Run(format.name, func(t *testing.T) {
			h := viewed(t, spectrum, format.name, []byte(format.whole))
			advance := mem(t, h, "Advances")
			wordWidth, gap := 2*int(advance['0']), int(advance[' '])
			y := int(sym(t, "rd.BodyBase")) + 1
			ink := func(source string, x int) bool {
				p := pixels(viewed(t, spectrum, format.name, []byte(source)))
				return p[y*32+x/8]&(0x80>>(x&7)) != 0
			}
			for x := textLeft + wordWidth; x < textLeft+wordWidth+gap; x++ {
				require.True(t, ink(format.whole, x), "the gap inside one link at x=%d", x)
				require.False(t, ink(format.separate, x), "the gap between two links at x=%d", x)
				require.False(t, ink(format.outside, x), "the gap after a link at x=%d", x)
			}
			fits := (textRight + 1 - textLeft + gap) / (wordWidth + gap)
			end := textLeft + fits*wordWidth + (fits-1)*gap
			p := pixels(viewed(t, spectrum, format.name, []byte(format.wrap)))
			for x := textLeft; x <= textRight; x++ {
				require.Equal(t, x < end, p[y*32+x/8]&(0x80>>(x&7)) != 0, "wrapped line at x=%d", x)
			}
		})
	}
}

func TestReaderCodeWrap(t *testing.T) {
	long := strings.Repeat("x", 95)
	for _, sample := range []struct {
		name, text string
		places     []int
	}{
		{"fenced", "```\n" + long + "\n```\n", []int{40, 80}},
		{"indented", "    " + long + "\n", []int{40, 80}},
		{"html", "<pre>" + long + "</pre>", []int{40, 80}},
		{"spaces", "```\n" + long[:40] + strings.Repeat(" ", 65) + "\n```\n", nil},
	} {
		t.Run(sample.name, func(t *testing.T) {
			name := "CODE.MD"
			if sample.name == "html" {
				name = "CODE.HTM"
			}
			h := viewed(t, spectrum, name, []byte(sample.text))
			buffer := mem(t, h, "SlotStates")
			count := int(mem(t, h, "slotsLast")[0])
			var places []int
			for i := range count {
				state := buffer[i*stateSize:]
				offset := int(state[3]) | int(state[4]&3)<<8
				if offset != 0 {
					places = append(places, offset)
				}
			}
			require.Equal(t, sample.places, places)
		})
	}
}
