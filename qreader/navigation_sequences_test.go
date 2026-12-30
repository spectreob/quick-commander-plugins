package qreader

import (
	"bytes"
	"fmt"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func readerTableWindow() []byte {
	// Keep the table's header and delimiter before the seam and the body across it.
	// Use different lines on either side, with enough text for page history to wrap.
	const header = "| Name | Width | Note |\n| --- | ---: | --- |\n"
	const body = "| Winter | 12345 | snow at the boundary |\n| Summer | 5 | sun |\n\n"
	const prefix = "    ; строка кода до таблицы у границы окна\n"
	const suffix = "Another paragraph with a **different** layout.\n\n"
	const lead = 16*1024 - len(header) - 7
	return []byte(strings.Repeat(prefix, lead/len(prefix)) + strings.Repeat("\n", lead%len(prefix)) +
		header + body + strings.Repeat(suffix, 600))
}

func readerRedrawCheck(t *testing.T, h, fresh *testkit.Host, action string) {
	t.Helper()
	item, skip := screenPosition(t, h)
	if mem(t, h, "coding")[0] != mem(t, fresh, "coding")[0] {
		took(t, fresh, 'c')
	}
	runFromWait(t, fresh, "setPosition", byte(skip), item)
	wantItem, wantSkip := screenPosition(t, fresh)
	require.Equal(t, [2]int{wantItem, wantSkip}, [2]int{item, skip}, "%s: position", action)
	require.Equal(t, mem(t, fresh, "screenEnd")[0], mem(t, h, "screenEnd")[0], "%s: EOF", action)
	require.False(t, h.M.SecondScreen, "%s: curtain left visible", action)
	require.Empty(t, rowsDiffer(pixels(h), pixels(fresh)), "%s at %d+%d: raster", action, item, skip)
	require.Equal(t, positionRow(fresh), positionRow(h), "%s: status", action)
	// Compare the parser state at the viewport top, even if the band has
	// moved cur onward since the position was displayed.
	state := func(h *testkit.Host) []byte {
		if word(t, h, "curIndex") == item {
			return mem(t, h, "cur")[:stateSize]
		}
		slot := item - word(t, h, "slotsTop")
		require.GreaterOrEqual(t, slot, 0, "%s: top state", action)
		require.LessOrEqual(t, slot, int(mem(t, h, "slotsLast")[0]), "%s: top state", action)
		return mem(t, h, "SlotStates")[slot*stateSize : (slot+1)*stateSize]
	}
	require.Equal(t, state(fresh), state(h), "%s at %d+%d: parser", action, item, skip)
}

func TestReaderPageSequences(t *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(t, err)
	for _, file := range []struct {
		name string
		text []byte
	}{
		{"README.MD", readme},
		{"TABLE.MD", readerTableWindow()},
	} {
		t.Run(file.name, func(t *testing.T) {
			h, fresh := viewed(t, spectrum, file.name, file.text), viewed(t, spectrum, file.name, file.text)
			press := func(key byte, action string) {
				t.Helper()
				took(t, h, key)
				readerRedrawCheck(t, h, fresh, action)
			}
			var tops [18][2]int
			for i := range tops {
				item, skip := screenPosition(t, h)
				tops[i] = [2]int{item, skip}
				press(keyPageDown, fmt.Sprintf("PgDn %d", i+1))
				require.Zero(t, mem(t, h, "screenEnd")[0])
			}
			require.Equal(t, byte(16), mem(t, h, "pageTrailCount")[0])
			if file.name == "TABLE.MD" {
				require.NotZero(t, word(t, h, "window"), "the pages crossed the table at the window boundary")
			}
			for i := len(tops) - 1; i >= 0; i-- {
				press(keyPageUp, fmt.Sprintf("PgUp to page %d", i))
				item, skip := screenPosition(t, h)
				require.Equal(t, tops[i], [2]int{item, skip})
			}
			if file.name != "README.MD" {
				return
			}
			for i, key := range []byte{
				keyPageDown, keyPageDown, keyPageDown, keyDown, keyPageUp, keyPageDown, keyPageUp,
				keyPageDown, 'c', keyPageUp, keyPageDown, keyStart, keyPageUp,
			} {
				press(key, fmt.Sprintf("mixed sequence step %d, key %02x", i+1, key))
				if key == 'c' || key == keyStart {
					require.Zero(t, mem(t, h, "pageTrailCount")[0])
				}
			}
		})
	}
}

func TestReaderHeldSequences(t *testing.T) {
	text := bytes.Repeat([]byte("> **Снег** на строке, *ветер*, `код`.  \n"), 40)
	h := started(t, spectrum, "STEPS.MD", text)
	h.M.Mouse = &testkit.Mouse{Y: 0xff}
	h.Pointer = 150<<8 | 128
	waited(t, h)
	fresh := viewed(t, spectrum, "STEPS.MD", text)
	check := func(action string) {
		t.Helper()
		readerRedrawCheck(t, h, fresh, action)
	}
	press := func(key byte, action string) {
		t.Helper()
		took(t, h, key)
		check(action)
	}
	release := func() {
		t.Helper()
		h.M.Release()
		require.NoError(t, h.Run(2))
		waited(t, h)
		require.Zero(t, mem(t, h, "heldKey")[0])
	}
	advanceHold := func(action string, frames int) {
		t.Helper()
		for n := 0; n < frames && mem(t, h, "screenEnd")[0] == 0; n++ {
			item, skip := screenPosition(t, h)
			require.NoError(t, h.Run(1))
			waited(t, h)
			nextItem, nextSkip := screenPosition(t, h)
			if nextItem != item || nextSkip != skip {
				check(fmt.Sprintf("%s, frame %d", action, n+1))
			}
		}
	}
	h.M.Hold("6")
	press(keyDown, "Down pressed")
	advanceHold("Down repeat", 32)
	require.EqualValues(t, 8, mem(t, h, "holdStep")[0])
	item, skip := screenPosition(t, h)
	h.M.Hold("7")
	press(keyUp, "Up with Down still held")
	require.EqualValues(t, keyUp, mem(t, h, "heldKey")[0])
	top, row := screenPosition(t, h)
	require.Less(t, top*256+row, item*256+skip)
	advanceHold("Up repeat", 32)
	release()
	check("release Up")
	press(keyPageUp, "PgUp after reversing hold")

	h.M.Hold("6")
	press(keyDown, "hold Down to EOF")
	advanceHold("Down repeat towards EOF", 600)
	require.Equal(t, byte(1), mem(t, h, "screenEnd")[0])
	release()
	check("release Down at EOF")
	press(keyUp, "first Up from EOF")
	press(keyPageUp, "PgUp after first Up")

	for i := 0; mem(t, h, "screenEnd")[0] == 0; i++ {
		require.Less(t, i, 10)
		press(keyPageDown, fmt.Sprintf("PgDn to EOF %d", i))
	}
	for i := 0; i < 3; i++ {
		press(keyPageUp, fmt.Sprintf("PgUp from EOF %d", i))
	}
	for _, edge := range []struct {
		key, page, line byte
		y               byte
	}{{keyStart, keyPageDown, keyDown, 150}, {keyEnd, keyPageUp, keyUp, 40}} {
		press(edge.key, "jump to edge")
		h.M.Mouse.Y = ^(edge.y - 150)
		h.M.Mouse.Buttons = 2
		press(testkit.KeyMouse|2, "text click away from edge")
		require.Equal(t, edge.line, mem(t, h, "MouseHeld")[0])
		h.M.Mouse.Buttons = 0
		press(edge.page, "page after text click")
	}
}
