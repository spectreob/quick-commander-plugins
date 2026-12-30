package qreader

import (
	"fmt"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

func TestReaderLongParagraphKeepsWords(t *testing.T) {
	part := strings.Repeat("Короткие слова and letters.\t", 29)
	want := []byte(strings.Repeat(strings.TrimSuffix(part, "\t")+"\n", 4) + "\nThe next paragraph.\n")
	for _, name := range []string{"LONG.MD", "LONG.TXT"} {
		t.Run(name, func(t *testing.T) {
			got := viewed(t, spectrum, name, []byte(strings.Repeat(part, 4)+"\n\nThe next paragraph.\n"))
			reference := viewed(t, spectrum, "LONG.MD", want)
			require.Empty(t, rowsDiffer(pixels(reference), pixels(got)), "the first page")
			for i := 1; i <= 2; i++ {
				took(t, got, keyPageDown)
				took(t, reference, keyPageDown)
				require.Empty(t, rowsDiffer(pixels(reference), pixels(got)), "page %d", i+1)
			}
			took(t, got, keyPageUp)
			took(t, reference, keyPageUp)
			require.Empty(t, rowsDiffer(pixels(reference), pixels(got)), "PgUp")
		})
	}
}

func TestReaderLongMarkupKeepsContext(t *testing.T) {
	prefix := strings.Repeat("Word ", 204)
	for _, marker := range []string{"# ", "- ", "1. ", "| ", "> ", "``` "} {
		t.Run(marker, func(t *testing.T) {
			got := viewed(t, spectrum, "QUOTE.MD", []byte("> - "+prefix+marker+"tail\n"))
			reference := viewed(t, spectrum, "QUOTE.MD", []byte("> - "+strings.Repeat("Word ", 102)+
				"\n> "+strings.Repeat("Word ", 102)+marker+"tail\n"))
			took(t, got, keyEnd)
			took(t, reference, keyEnd)
			require.Empty(t, rowsDiffer(pixels(reference), pixels(got)), "the marker and tail use the list's indent")
		})
	}
}

func TestReaderLongSpansKeepTheirFace(t *testing.T) {
	comment := "<!--" + strings.Repeat("x", 110) + "-->\n"
	for _, start := range []struct {
		name, prefix string
	}{
		{"in one window", ""},
		{"across a window", strings.Repeat(comment, 128)},
	} {
		t.Run(start.name, func(t *testing.T) {
			for _, mark := range []struct {
				open, close string
				style       byte
			}{
				{"**", "**", 1}, {"*", "*", 2}, {"`", "`", 4},
			} {
				t.Run(mark.open, func(t *testing.T) {
					body := strings.Repeat("Styled words ", 110) + "last"
					h := started(t, spectrum, "SPAN.MD", []byte(start.prefix+mark.open+body+mark.close+" continued\n"))
					parsed, wait := sym(t, "rd.rememberParsed"), sym(t, "rd.waitKey")
					taken := sym(t, "rd.keyFind")
					lineAt, styleAt := sym(t, "rd.Line"), sym(t, "rd.lineStyle")
					var opened, continued bool
					drawing := true
					watch := func(pc uint16) {
						if pc == taken {
							drawing = true
						}
						if pc == wait && drawing {
							drawing = false
							h.M.Stop()
						}
						if pc != parsed {
							return
						}
						line := h.M.RAM[2][lineAt-0x8000:][:1024]
						style := h.M.RAM[2][styleAt-0x8000]
						opened = opened || line[0] == 16+mark.style
						end := strings.IndexByte(string(line), 0)
						if end >= 0 && strings.Contains(string(line[:end]), "last") {
							continued = continued || style&mark.style != 0
						}
					}
					h.M.Trace = watch
					require.NoError(t, h.Run(500))
					h.M.Trace = nil
					h.Key(keyEnd)
					h.M.Trace = watch
					require.NoError(t, h.Run(500))
					h.M.Trace = nil
					require.True(t, opened, "style at the span's start")
					require.True(t, continued, "style at the start of the fragment that contains the tail")
				})
			}
		})
	}
}

func TestReaderLongTextCrossesWindows(t *testing.T) {
	const size = 40 * 1024
	text := strings.Repeat("X", size-len("ENDMARKER")) + "ENDMARKER"
	h := viewed(t, spectrum, "LONG.TXT", []byte(text))
	opening := pixels(h)
	took(t, h, keyEnd)
	require.Equal(t, fmt.Sprintf("LONG.TXT UTF 100%% of %d", size), status(h))
	line := mem(t, h, "Line")
	end := word(t, h, "lineEnd") - int(sym(t, "rd.Line"))
	require.Positive(t, end)
	require.True(t, strings.HasSuffix(string(line[:end]), "ENDMARKER"))
	require.Greater(t, word(t, h, "window"), 0x40)
	last := pixels(h)
	took(t, h, keyUp)
	took(t, h, keyDown)
	require.Empty(t, rowsDiffer(last, pixels(h)), "one dot up and back down at the end")
	took(t, h, keyStart)
	require.Empty(t, rowsDiffer(opening, pixels(h)), "Home restores the opening")
}

func TestReaderLongSplitAtWindow(t *testing.T) {
	const windowSize = 16 * 1024
	for _, test := range []struct {
		name       string
		start      int
		suffix     string
		wantOffset int
	}{
		// 2 bytes a letter: from before the window's last 1K, whose lines move it on, past its end.
		{"refill on End", windowSize - 1100, strings.Repeat("Ы", 700) + "ENDMARKER", windowSize - 499},
		{"end on boundary", windowSize - 1300, strings.Repeat("Y", 690) + "ENDMARKER", windowSize - 699},
	} {
		t.Run(test.name, func(t *testing.T) {
			prefix := strings.Repeat("Opening text.\n\n", 40)
			comment := "<!--" + strings.Repeat("x", 120) + "-->\n"
			prefix += strings.Repeat(comment, (test.start-len(prefix)-8)/len(comment))
			prefix += "<!--" + strings.Repeat("x", test.start-len(prefix)-8) + "-->\n"
			input := prefix + strings.Repeat("X", 600) + " " + test.suffix
			h := viewed(t, spectrum, "SEAM.MD", []byte(input))
			classify := sym(t, "rd.classify")
			line := sym(t, "rd.Line")
			next := sym(t, "rd.lineNext")
			refill := sym(t, "rd.refillAdvance")
			drawItem := sym(t, "rd.drawItem")
			loadWindow := sym(t, "rd.loadWindow")
			var split, tail, scannedWindow, reloaded bool
			h.M.Trace = func(pc uint16) {
				ram := h.M.RAM[2]
				if pc == refill && ram[drawItem-0x8000] == 0 {
					scannedWindow = true
				}
				if pc == loadWindow && scannedWindow && h.M.Regs().HL == uint16(test.start/512*2) {
					reloaded = true
				}
				if pc != classify {
					return
				}
				raw := ram[line-0x8000:][:1024]
				if end := strings.IndexByte(string(raw), 0); end >= 0 {
					raw = raw[:end]
				}
				if len(raw) != 0 && raw[0] == 'X' {
					offset := int(ram[next-0x8000]) | int(ram[next-0x8000+1])<<8
					split = split || len(raw) == 600 && offset == test.wantOffset
				}
				tail = tail || strings.HasSuffix(string(raw), "ENDMARKER")
			}
			h.Key(keyEnd)
			require.NoError(t, h.Run(500))
			h.M.Trace = nil
			if test.name == "refill on End" {
				require.True(t, scannedWindow && reloaded, "End refills while measuring and realigns the window for the split")
			}
			require.True(t, split, "the fragment ends at the original space")
			require.True(t, tail, "the final fragment is visible")
			require.Equal(t, fmt.Sprintf("SEAM.MD UTF 100%% of %d", len(input)), status(h))
		})
	}
}

func TestReaderLongEllipsisStaysWhole(t *testing.T) {
	for _, size := range []int{1021, 1022, 1023} {
		t.Run(fmt.Sprint(size), func(t *testing.T) {
			h := started(t, spectrum, "DOTS.TXT", []byte(strings.Repeat("x", size)+"…TAIL"))
			classify, line := sym(t, "rd.classify"), sym(t, "rd.Line")
			var dots, tail bool
			h.M.Trace = func(pc uint16) {
				if pc != classify {
					return
				}
				raw := h.M.RAM[2][line-0x8000:][:1032]
				if end := strings.IndexByte(string(raw), 0); end >= 0 {
					dots = dots || strings.HasSuffix(string(raw[:end]), "xxx...")
					tail = tail || string(raw[:end]) == "TAIL"
				}
			}
			require.NoError(t, h.Run(120))
			h.M.Trace = nil
			require.True(t, dots, "all three dots fit in the fragment")
			require.True(t, tail, "the next fragment starts after the ellipsis")
		})
	}
}

func TestReaderLongCodeBlockKeepsTail(t *testing.T) {
	const code = 1600
	h := viewed(t, spectrum, "CODE.MD", []byte("```\n"+strings.Repeat("X", code)+"ENDMARKER\n```\n"))
	var codeTail bool
	lineAt := sym(t, "rd.codeScan")
	h.M.Trace = func(pc uint16) {
		if pc != lineAt {
			return
		}
		line := mem(t, h, "Line")[:1024]
		end := strings.IndexByte(string(line), 0)
		codeTail = codeTail || (end >= 0 && strings.Contains(string(line[:end]), "ENDMARKER"))
	}
	h.Key(keyEnd)
	require.NoError(t, h.Run(120))
	h.M.Trace = nil
	require.True(t, codeTail, "the tail is laid out in the code block")
	columns := int(sym(t, "rd.RawColumns"))
	rows := 2 + (code+len("ENDMARKER")+columns-1)/columns
	require.GreaterOrEqual(t, word(t, h, "itemCount"), rows)
	require.LessOrEqual(t, word(t, h, "itemCount"), rows+1)
}

func TestReaderLongTableRowKeepsText(t *testing.T) {
	row := "| retained | " + strings.Repeat("Long cell text ", 90) + "| LASTCELL |\n"
	limitTail := " NEARLIMIT |"
	limit := "| aligned | "
	limit += strings.Repeat("X", 1023-len(limit)-len(limitTail)) + limitTail
	file := "| A | B |\n| --- | --- |\n| short | row |\n" + limit + "\n" + row
	h := viewed(t, spectrum, "TABLE.MD", []byte(file))
	var framedLimit, sawHead, framedHead, sawTail, framedTail bool
	next := sym(t, "rd.nextLine")
	lineAt := sym(t, "rd.Line")
	tableAt := sym(t, "rd.lineTable")
	h.M.Trace = func(pc uint16) {
		if pc != next {
			return
		}
		line := h.M.RAM[2][lineAt-0x8000:][:1024]
		end := strings.IndexByte(string(line), 0)
		if end >= 0 && strings.Contains(string(line[:end]), "NEARLIMIT") {
			framedLimit = framedLimit || h.M.RAM[2][tableAt-0x8000] != 0
		}
		if end >= 0 && strings.Contains(string(line[:end]), "retained") {
			sawHead = true
			framedHead = framedHead || h.M.RAM[2][tableAt-0x8000] != 0
		}
		if end >= 0 && strings.Contains(string(line[:end]), "| LASTCELL |") {
			sawTail = true
			framedTail = framedTail || h.M.RAM[2][tableAt-0x8000] != 0
		}
	}
	h.Key(keyEnd)
	require.NoError(t, h.Run(120))
	h.M.Trace = nil
	require.True(t, framedLimit, "all 1023 characters of a row remain within the table")
	require.True(t, sawHead && framedHead, "the first fragment is a table row")
	require.True(t, sawTail, "the long row's last cell is visible as text")
	require.False(t, framedTail, "the continuation does not create another table row")
}
