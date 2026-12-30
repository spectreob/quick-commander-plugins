package qreader

import (
	"bytes"
	"fmt"
	"math/rand"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

func TestReaderFenceSlots(t *testing.T) {
	for _, file := range []struct {
		name, block string
	}{
		{"FENCES.MD", "```\n"},
		{"EMPTY.MD", "```\n\n```\n"},
		{"EMPTY.HTM", "<pre>\n\n</pre>\n"},
	} {
		t.Run(file.name, func(t *testing.T) {
			data := []byte(strings.Repeat(file.block, 393))
			h := viewed(t, spectrum, file.name, data)
			fresh := viewed(t, spectrum, file.name, data)
			require.EqualValues(t, 3, mem(t, h, "SlotHeights")[0], "the opening fence's height")
			for _, key := range []byte{keyPageDown, keyPageDown, keyPageDown, keyPageUp, keyDown, keyUp, keyEnd, keyUp, keyPageUp} {
				took(t, h, key)
				item, skip := screenPosition(t, h)
				runFromWait(t, fresh, "setPosition", byte(skip), item)
				require.Empty(t, rowsDiffer(pixels(h), pixels(fresh)), "key %d at %d+%d", key, item, skip)
			}
		})
	}
}

func TestReaderHeldUpPositionAfterEnd(t *testing.T) {
	file := bytes.Repeat(long(), 4)
	h := viewed(t, spectrum, "LONG.MD", file)
	fresh := viewed(t, spectrum, "LONG.MD", file)
	took(t, h, keyEnd)
	h.M.Hold("7")
	took(t, h, keyUp)
	require.NoError(t, h.Run(40))
	waited(t, h)
	require.GreaterOrEqual(t, mem(t, h, "holdStep")[0], byte(4))
	h.M.Release()
	require.NoError(t, h.Run(2))
	waited(t, h)
	item, skip := screenPosition(t, h)
	runFromWait(t, fresh, "setPosition", byte(skip), item)
	require.Equal(t, mem(t, fresh, "shownPercent")[0], mem(t, h, "shownPercent")[0])
	require.NotZero(t, mem(t, h, "shownPercent")[0])
	require.Equal(t, positionRow(fresh), positionRow(h))
	require.Empty(t, rowsDiffer(pixels(h), pixels(fresh)))
}

func TestReaderNavigation(tt *testing.T) {
	read := func(path string) []byte {
		data, err := os.ReadFile(path)
		require.NoError(tt, err)
		return data
	}
	lines := strings.Repeat("Line of text with letters and spaces.\n\n", 900)
	mixed := "| " + strings.Repeat("wide cell ", 20) + "| end |\n| --- | --- |\n| First | Second |\n\n" +
		"| No delimiter | Second cell |\n| First | Second |\n\n" +
		"- First\n  - Second\n    - Third\n      > Quote in a list\n\n      `code in a list`\n\n" +
		"A [" + strings.Repeat("link text ", 35) + "](https://example.org/" + strings.Repeat("a", 300) + ").\n" +
		"A [link across\ntwo source lines](https://example.org/).\n\n" + strings.Repeat("W", 350) + "\n" +
		strings.Repeat("\n", 1000) + "After the blank lines.\n\n"
	files := []struct {
		name string
		text []byte
	}{
		{"QCREADME.MD", read("../README_rus.md")},
		{"PLUGINS.MD", read("../README.md")},
		{"LONG.MD", long()},
		{"SOFT.TXT", bytes.Repeat(read("testdata/soft-utf8.txt"), 8)},
		{"HARD.TXT", bytes.Repeat(read("testdata/hard-64.txt"), 3)},
		{"BLOCKS.MD", []byte(mixed + "```\n" + lines[:16400] + "\n```\n\nAfter code.\n\n```\nStill in code.")},
		{"CRLF.MD", []byte(strings.ReplaceAll(mixed, "\n", "\r\n"))},
		{"CR.MD", []byte(strings.ReplaceAll(mixed, "\n", "\r"))},
		{"DOS.TXT", bytes.Repeat(read("testdata/soft-866.txt"), 12)},
	}
	for _, size := range []int{0, 1, 16383, 16384, 16385, 32768} {
		files = append(files, struct {
			name string
			text []byte
		}{fmt.Sprintf("N%d.MD", size), []byte(lines[:size])})
	}
	for _, file := range files {
		tt.Run(file.name, func(tt *testing.T) {
			h := viewed(tt, spectrum, file.name, file.text)
			fresh := viewed(tt, spectrum, file.name, file.text)
			first, firstStatus := pixels(h), positionRow(h)
			compare := func(action string) {
				tt.Helper()
				if mem(tt, h, "coding")[0] != mem(tt, fresh, "coding")[0] {
					took(tt, fresh, 'c')
				}
				item, skip := screenPosition(tt, h)
				runFromWait(tt, fresh, "setPosition", byte(skip), item)
				freshItem, freshSkip := screenPosition(tt, fresh)
				require.Equal(tt, [2]int{item, skip}, [2]int{freshItem, freshSkip}, "%s", action)
				require.Empty(tt, rowsDiffer(pixels(h), pixels(fresh)), "%s at %d+%d", action, item, skip)
				require.Equal(tt, mem(tt, fresh, "shownPercent")[0], mem(tt, h, "shownPercent")[0], "%s at %d+%d", action, item, skip)
				require.Equal(tt, positionRow(fresh), positionRow(h), "%s at %d+%d: %s vs %s", action, item, skip, status(h), status(fresh))
			}
			press := func(key byte) {
				took(tt, h, key)
				compare(fmt.Sprintf("key %d", key))
			}
			pages := 0
			for pages < 3 && mem(tt, h, "screenEnd")[0] == 0 {
				press(keyPageDown)
				pages++
			}
			if mem(tt, h, "screenEnd")[0] == 0 {
				for range pages {
					press(keyPageUp)
				}
				item, skip := screenPosition(tt, h)
				require.Zero(tt, item)
				require.Zero(tt, skip)
			}
			press(keyEnd)
			press(keyStart)
			require.Empty(tt, rowsDiffer(first, pixels(h)))
			require.Equal(tt, firstStatus, positionRow(h))

			random := rand.New(rand.NewSource(20))
			keys := []struct {
				code   byte
				matrix string
			}{
				{keyDown, ""}, {keyUp, ""}, {keyPageDown, ""}, {keyPageUp, ""},
				{keyEnd, ""}, {keyStart, ""}, {'c', ""}, {keyDown, "6"}, {keyUp, "7"},
			}
			random.Shuffle(len(keys), func(i, j int) { keys[i], keys[j] = keys[j], keys[i] })
			for _, key := range keys {
				if key.matrix == "" {
					press(key.code)
					continue
				}
				h.M.Hold(key.matrix)
				took(tt, h, key.code)
				require.NoError(tt, h.Run(35))
				waited(tt, h)
				require.GreaterOrEqual(tt, mem(tt, h, "holdStep")[0], byte(4), "key %d repeated", key.code)
				h.M.Release()
				require.NoError(tt, h.Run(2))
				waited(tt, h)
				require.Zero(tt, mem(tt, h, "heldKey")[0], "key %d released", key.code)
				compare(fmt.Sprintf("held key %d", key.code))
			}
		})
	}
}
