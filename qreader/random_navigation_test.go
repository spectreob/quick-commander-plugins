package qreader

import (
	"fmt"
	"math/rand"
	"os"
	"strings"
	"testing"
	"unicode/utf8"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

type readerRandomFile struct {
	size       int
	dos        bool
	crlf       bool
	tableSeam  int
	wideTables bool
}

type readerRandomKey struct {
	name   string
	code   byte
	matrix string
}

func readerRandomText(random *rand.Rand, file readerRandomFile) []byte {
	words := []string{"ёж", "Узор", "ГЛАВА", "строка", "text", "MiXeD", "**снег**", "*wind*", "`код`"}
	var text strings.Builder
	target := file.size + 1024
	if file.dos {
		target *= 2
	}
	for text.Len() < target {
		var paragraph strings.Builder
		for range 4 + random.Intn(19) {
			paragraph.WriteString(words[random.Intn(len(words))])
			if random.Intn(6) == 0 {
				paragraph.WriteByte('\t')
			} else {
				paragraph.WriteByte(' ')
			}
		}
		line := strings.TrimSpace(paragraph.String())
		switch random.Intn(12) {
		case 0:
			fmt.Fprintf(&text, "- %s\n  %d. nested item\n    - %s\n\n", line, random.Intn(999)+1, line)
		case 1:
			fmt.Fprintf(&text, "> %s\n>> %s\n\n", line, line)
		case 2:
			fmt.Fprintf(&text, "~~~go\nx := 12\t// %s\n~~~\n\n", line)
		case 3:
			fmt.Fprintf(&text, "    if x == 12 {\n    \t%s\n    }\n\n", line)
		case 4:
			fmt.Fprintf(&text, "| A | Б |\n| --- | --- |\n| %s | lower |\n| x | %s |\n\n", line, line)
		case 5:
			text.WriteString(strings.Repeat("W", 1018+random.Intn(18)) + "\tend\n\n")
		case 6:
			fmt.Fprintf(&text, "# %s\n%s\n\n", words[random.Intn(6)], line)
		case 7:
			text.WriteString(strings.Repeat("\n", 2+random.Intn(32)))
		default:
			fmt.Fprintf(&text, "%s\n%s\n\n", line, line)
		}
	}
	if file.wideTables {
		text.Reset()
		for i := 1; text.Len() < target; i++ {
			fmt.Fprintf(&text, "| A | Notes | B | Status |\n| --- | --- | --- | --- |\n| %d | %s | %s | last |\n\n",
				i, strings.Repeat("words ", 4+random.Intn(19)), strings.Repeat("LongWord", 3+random.Intn(7)))
		}
	}

	source := text.String()
	if file.crlf {
		source = strings.ReplaceAll(source, "\n", "\r\n")
	}
	if file.dos {
		source = string(cp866(source))
	}
	if file.tableSeam != 0 {
		source = readerTableAtSeam(source, file)
	}
	// Keep EOF at the exact byte boundary and finish the file with a valid character.
	end := file.size
	for !file.dos && !utf8.RuneStart(source[end]) {
		end--
	}
	return []byte(source[:end] + strings.Repeat("\n", file.size-end))
}

// Put the first body row across a read-window boundary. Its header and
// delimiter start in the previous window, so layout has to retain the table.
func readerTableAtSeam(source string, file readerRandomFile) string {
	header := "| Имя | Width | Note |\n| --- | ---: | --- |\n"
	body := "| Зима | 12345 | snow at the boundary |\n| Лето | 5 | sun |\n\n"
	paragraphEnd := "\n\n"
	if file.crlf {
		header = strings.ReplaceAll(header, "\n", "\r\n")
		body = strings.ReplaceAll(body, "\n", "\r\n")
		paragraphEnd = "\r\n\r\n"
	}
	if file.dos {
		header = string(cp866(header))
		body = string(cp866(body))
	}
	table := header + body
	start := file.tableSeam - len(header) - len("| ") - 3
	// End the preceding block before inserting the table, even when the seam
	// happens to fall in fenced code.
	prefix := strings.LastIndex(source[:start], paragraphEnd) + len(paragraphEnd)
	suffix := start + len(table)
	if !file.dos {
		for !utf8.RuneStart(source[suffix]) {
			suffix++
		}
	}
	return source[:prefix] + strings.Repeat("\n", start-prefix) + table + source[suffix:]
}

func TestReaderReverseScroll(tt *testing.T) {
	file, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "README.MD", file)
	fresh := viewed(tt, spectrum, "README.MD", file)
	for step, key := range []byte{
		keyPageDown, keyUp, keyDown, keyDown, keyUp, keyUp,
		keyPageDown, keyPageUp, keyUp, keyEnd, keyUp, keyStart, keyUp,
	} {
		from, to := word(tt, h, "upCacheFrom"), word(tt, h, "upCacheTo")
		took(tt, h, key)
		if step == 1 || step == 4 {
			require.Equal(tt, from, word(tt, h, "upCacheFrom"), "step %d: heights are in the page slots", step)
			require.Equal(tt, to, word(tt, h, "upCacheTo"), "step %d: no backward layout", step)
		}
		index, skip := screenPosition(tt, h)
		runFromWait(tt, fresh, "setPosition", byte(skip), index)
		freshIndex, freshSkip := screenPosition(tt, fresh)
		require.Equal(tt, [2]int{index, skip}, [2]int{freshIndex, freshSkip}, "step %d: position", step)
		require.Empty(tt, rowsDiffer(pixels(h), pixels(fresh)), "step %d: viewport", step)
		require.Equal(tt, positionRow(h), positionRow(fresh), "step %d: status", step)
	}
}

func TestReaderRandomNavigation(tt *testing.T) {
	files := []readerRandomFile{
		{size: 1024, dos: true, crlf: true},
		{size: 22 * 1024, tableSeam: 16 * 1024},
		{size: 100 * 1024, crlf: true},
		{size: 16 * 1024, dos: true},
		{size: 64 * 1024, dos: true, crlf: true, tableSeam: 16 * 1024},
		{size: 6 * 1024, wideTables: true},
	}
	seeds, rounds := 1, 1
	longRun := os.Getenv("QREADER_RANDOM_LONG") != ""
	if longRun {
		files = append(files,
			readerRandomFile{size: 17 * 1024, dos: true},
			readerRandomFile{size: 97 * 1024, dos: true, crlf: true},
			readerRandomFile{size: 64*1024 + 501, dos: true, tableSeam: 64 * 1024},
			readerRandomFile{size: 8 * 16 * 1024, crlf: true, tableSeam: 7 * 16 * 1024},
		)
		seeds, rounds = 4, 5
	}
	pageDown := readerRandomKey{"PgDn", keyPageDown, ""}
	pageUp := readerRandomKey{"PgUp", keyPageUp, ""}
	down := readerRandomKey{"Down", keyDown, ""}
	up := readerRandomKey{"Up", keyUp, ""}
	end := readerRandomKey{"End", keyEnd, ""}
	home := readerRandomKey{"Home", keyStart, ""}
	coding := readerRandomKey{"C", 'c', ""}
	holdDown := readerRandomKey{"hold Down", keyDown, "6"}
	holdUp := readerRandomKey{"hold Up", keyUp, "7"}
	clickUp := readerRandomKey{"click Up", testkit.KeyMouse | 2, ""}
	keys := []readerRandomKey{pageDown, pageUp, down, up, end, home, coding, holdDown, holdUp}
	for i := range seeds {
		seed := int64(23001 + i)
		for j, file := range files {
			tt.Run(fmt.Sprintf("%d/%d", seed, file.size), func(tt *testing.T) {
				tt.Parallel()
				random := rand.New(rand.NewSource(seed + int64(j)))
				name := "RANDOM.MD"
				source := readerRandomText(random, file)
				require.Len(tt, source, file.size)
				exerciseEdges := i == 0 && file.size == 16*1024
				h := started(tt, spectrum, name, source)
				if exerciseEdges {
					h.M.Mouse = &testkit.Mouse{Y: 0xFF}
					h.Pointer = 40<<8 | 128
				}
				waited(tt, h)
				fresh := viewed(tt, spectrum, name, source)
				var history []string
				var maxTicks uint64
				pressFor := func(key readerRandomKey, frames int) int {
					tt.Helper()
					previousCoding := mem(tt, h, "coding")[0]
					label, ticks, repeats := readerRandomPress(tt, h, key, frames, file.size)
					if key == coding {
						require.Equal(tt, previousCoding^1, mem(tt, h, "coding")[0], "%v", history)
						item, skip := screenPosition(tt, h)
						require.Zero(tt, item, "coding change returns to the start")
						require.Zero(tt, skip, "coding change returns to the first row")
					}
					maxTicks = max(maxTicks, ticks)
					history = append(history, label)
					item, skip := screenPosition(tt, h)
					if key == coding {
						took(tt, fresh, 'c') // Changing coding already redraws the first page.
					} else {
						runFromWait(tt, fresh, "setPosition", byte(skip), item)
					}
					freshItem, freshSkip := screenPosition(tt, fresh)
					require.False(tt, h.M.SecondScreen, "%v: the main screen must be visible", history)
					require.False(tt, fresh.M.SecondScreen, "the full redraw must show the main screen")
					rows := rowsDiffer(pixels(h), pixels(fresh))
					statusEqual := string(positionRow(h)) == string(positionRow(fresh))
					if item != freshItem || skip != freshSkip || len(rows) != 0 || !statusEqual {
						tt.Errorf("%v at %d+%d vs %d+%d: differing rows %v, status %q vs %q (equal pixels %t)",
							history, item, skip, freshItem, freshSkip, rows, status(h), status(fresh), statusEqual)
					}
					return repeats
				}
				press := func(key readerRandomKey) int {
					tt.Helper()
					return pressFor(key, 29+random.Intn(24))
				}
				if exerciseEdges {
					// Exceed the 16 entries in the page history and verify the
					// return through both the history and the backward search.
					var positions [18][2]int
					for j := range positions {
						item, skip := screenPosition(tt, h)
						positions[j] = [2]int{item, skip}
						press(pageDown)
						require.Zero(tt, mem(tt, h, "screenEnd")[0], "Page Down %d reached EOF", j+1)
					}
					for j := len(positions) - 1; j >= 0; j-- {
						press(pageUp)
						item, skip := screenPosition(tt, h)
						require.Equal(tt, positions[j], [2]int{item, skip}, "return to page %d", j)
					}
					if longRun {
						require.Greater(tt, pressFor(holdDown, 1500), 100)
						press(home)
					}
					press(end)
					require.Equal(tt, byte(1), mem(tt, h, "screenEnd")[0])
					press(coding) // C from the last page
					press(end)
					h.M.Mouse.Buttons = 2
					press(clickUp)
					h.M.Mouse.Buttons = 0
					require.Equal(tt, byte(11), mem(tt, h, "MouseHeld")[0])
					require.Zero(tt, mem(tt, h, "screenEnd")[0], "click moves away from EOF")
					press(pageUp)
					from, to := word(tt, h, "upCacheFrom"), word(tt, h, "upCacheTo")
					if from == to {
						// A checkpoint supplies the first item's state without walking any of its block.
						item, skip := screenPosition(tt, h)
						require.Equal(tt, item, from, "empty cache starts at the top item")
						require.Zero(tt, item%16, "empty cache at a checkpoint")
						// Cross the checkpoint so the coding change has cached states to clear.
						for range skip + 1 {
							press(up)
						}
					}
					require.Less(tt, word(tt, h, "upCacheFrom"), word(tt, h, "upCacheTo"), "upward cache is warm")
					press(coding)
					require.Zero(tt, word(tt, h, "upCacheTo"), "coding change clears the upward cache")

					press(pageDown)
					h.M.Hold("7")
					press(up)
					require.NoError(tt, h.Run(50))
					waited(tt, h)
					require.NotZero(tt, mem(tt, h, "heldKey")[0], "Up is still held")
					require.Equal(tt, byte(8), mem(tt, h, "holdStep")[0], "Up has accelerated")
					press(coding)
					require.Zero(tt, mem(tt, h, "heldKey")[0], "C ends the hold")
					h.M.Release()
				}

				if file.tableSeam == 16*1024 {
					// Walk across the first seam in both directions with the table on screen.
					for n := 0; n < 100 && word(tt, h, "window") == 0; n++ {
						press(pageDown)
					}
					require.NotZero(tt, word(tt, h, "window"), "Page Down did not reach the next window")
					press(pageDown)
					for n := 0; n < 12 && word(tt, h, "window") != 0; n++ {
						press(pageUp)
					}
					require.Zero(tt, word(tt, h, "window"), "Page Up did not return to the first window")
					press(home)
				}
				if file.tableSeam > 16*1024 {
					const blocksPerWindow = 16 * 1024 / 256
					seam := file.tableSeam / 256
					beforeSeam := func() bool {
						return word(tt, h, "window")+blocksPerWindow <= seam
					}
					press(end)
					for n := 0; n < 100 && !beforeSeam(); n++ {
						press(pageUp)
					}
					require.True(tt, beforeSeam(), "Page Up did not reach a window before the table seam")
					for n := 0; n < 100 && beforeSeam(); n++ {
						press(pageDown)
					}
					window := word(tt, h, "window")
					require.LessOrEqual(tt, window, seam, "Page Down skipped the table seam")
					require.Greater(tt, window+blocksPerWindow, seam, "Page Down did not reach the table seam")
				}
				if file.size >= 16*1024 {
					for _, key := range []readerRandomKey{end, up, holdUp, pageUp, down, holdDown, end,
						home, down, pageDown, coding, pageDown, down, coding} {
						if key == coding {
							item, skip := screenPosition(tt, h)
							require.True(tt, item != 0 || skip != 0, "change coding away from the start")
						}
						repeats := press(key)
						if key.matrix != "" {
							require.Positive(tt, repeats, "%s did not repeat", key.name)
						}
					}
				}
				for range rounds {
					for _, k := range random.Perm(len(keys)) {
						press(keys[k])
					}
				}
				tt.Logf("%d bytes, %d actions, slowest %d T-states", len(source), len(history), maxTicks)
			})
		}
	}
}

func readerRandomPress(tt *testing.T, h *testkit.Host, key readerRandomKey, frames, fileSize int) (string, uint64, int) {
	tt.Helper()
	if key.matrix == "" {
		frames := 250
		if key.code == keyEnd {
			// The first End may lay out the entire file.
			frames = max(500, 2000*fileSize/(100*1024))
		}
		ticks := tookWithin(tt, h, key.code, frames+1)
		require.LessOrEqual(tt, ticks, uint64(frames*testkit.Spectrum128Ticks), "%s exceeded its T-state budget", key.name)
		return key.name, ticks, 0
	}
	from := h.M.Ticks
	h.M.Hold(key.matrix)
	tookWithin(tt, h, key.code, 150)
	copyRows := sym(tt, "rd.scrollCopy")
	repeats := 0
	h.M.Trace = func(pc uint16) {
		if pc == copyRows {
			repeats++
		}
	}
	require.NoError(tt, h.Run(frames))
	h.M.Trace = nil
	waited(tt, h)
	h.M.Release()
	require.NoError(tt, h.Run(2))
	waited(tt, h)
	require.Zero(tt, mem(tt, h, "heldKey")[0], "%s released", key.name)
	ticks := h.M.Ticks - from
	require.LessOrEqual(tt, ticks, uint64((frames+150)*testkit.Spectrum128Ticks), "%s took over its frame budget", key.name)
	return fmt.Sprintf("%s %d (%d repeats)", key.name, frames, repeats), ticks, repeats
}
