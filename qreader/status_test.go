package qreader

import (
	"os"
	"strings"
	"testing"

	"qc/plugins/testkit"

	"github.com/stretchr/testify/require"
)

func TestReaderPositionNearEnd(tt *testing.T) {
	text, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "README.MD", text)
	require.Zero(tt, mem(tt, h, "shownPercent")[0])
	var previous byte
	for range 100 {
		took(tt, h, keyPageDown)
		percent := mem(tt, h, "shownPercent")[0]
		require.GreaterOrEqual(tt, percent, previous)
		previous = percent
		if percent == 100 {
			break
		}
	}
	require.Equal(tt, byte(100), previous)
	took(tt, h, keyUp)
	require.Equal(tt, byte(99), mem(tt, h, "shownPercent")[0])
	for range 8 {
		took(tt, h, keyUp)
		percent := mem(tt, h, "shownPercent")[0]
		require.LessOrEqual(tt, percent, previous)
		previous = percent
	}
	for range 9 {
		took(tt, h, keyDown)
		percent := mem(tt, h, "shownPercent")[0]
		require.GreaterOrEqual(tt, percent, previous)
		previous = percent
	}
	require.Equal(tt, byte(100), previous)

	h.M.Hold("7")
	took(tt, h, keyUp)
	require.NoError(tt, h.Run(55))
	waited(tt, h)
	during := positionRow(h)
	h.M.Release()
	require.NoError(tt, h.Run(6))
	waited(tt, h)
	require.Equal(tt, during, positionRow(h))
}

func TestReaderPositionAboveSlots(tt *testing.T) {
	text := []byte(strings.Repeat("Hello there.\n\n", 17))
	h := viewed(tt, spectrum, "R.MD", text)
	fresh := viewed(tt, spectrum, "R.MD", text)
	took(tt, h, keyEnd)
	for range 6 {
		took(tt, h, keyUp)
	}
	item, skip := screenPosition(tt, h)
	runFromWait(tt, fresh, "setPosition", byte(skip), item)
	require.Empty(tt, rowsDiffer(pixels(h), pixels(fresh)))
	require.Equal(tt, status(fresh), status(h))
	require.Equal(tt, positionRow(fresh), positionRow(h))
}

func TestReaderHeldPosition(tt *testing.T) {
	text := strings.Repeat("Paragraph for checking the position.\n\n", 140)
	for _, trial := range []struct {
		name  string
		text  string
		up    bool
		mouse bool
	}{
		{"down by key", text, false, false},
		{"up by key", text, true, false},
		{"down by mouse", text, false, true},
		{"up by mouse", text, true, true},
		{"one byte", "X", false, false},
		{"one screen", strings.Repeat("One screen.\n\n", 6), true, true},
	} {
		tt.Run(trial.name, func(tt *testing.T) {
			h := started(tt, spectrum, "POSITION.MD", []byte(trial.text))
			key, matrixKey, y := byte(keyDown), "6", 150
			if trial.up {
				key, matrixKey, y = keyUp, "7", 40
			}
			if trial.mouse {
				h.M.Mouse = &testkit.Mouse{Y: 0xFF}
				h.Pointer = uint16(y<<8 | 128)
			}
			waited(tt, h)
			if trial.text == text {
				for range 5 {
					took(tt, h, keyPageDown)
				}
			}
			before := positionRow(h)
			if trial.mouse {
				h.M.Mouse.Buttons = 2
				key = testkit.KeyMouse | 2
			} else {
				h.M.Hold(matrixKey)
			}
			took(tt, h, key)
			require.NoError(tt, h.Run(145))
			waited(tt, h)
			if trial.mouse {
				require.NotZero(tt, mem(tt, h, "MouseHeld")[0])
			} else {
				require.NotZero(tt, mem(tt, h, "heldKey")[0])
			}
			during := positionRow(h)

			// Call the full refresh at this same position while the input is still held.
			runStatusRoutine(tt, h, "showPosition")
			require.Equal(tt, positionRow(h), during)
			if trial.text == text {
				require.NotEqual(tt, before, during, "the position must change while held")
			} else {
				require.Zero(tt, mem(tt, h, "shownPercent")[0], "the beginning of a one-screen file")
			}
		})
	}
}

func TestReaderPositionAfterWaitNotice(tt *testing.T) {
	h := viewed(tt, spectrum, "POSITION.MD", []byte("Text"))
	before := positionRow(h)
	addr := func(label string) uint16 { return testkit.Sym(tt, "qreader.sym", "rd."+label) }

	// Reach the notice threshold on the last layout item without laying out a large file.
	h.M.Poke(addr("longSteps"), byte(addr("WaitItems")-1))
	wanted, current := addr("wanted"), addr("curIndex")
	h.M.Poke(wanted, h.M.Peek(current))
	h.M.Poke(wanted+1, h.M.Peek(current+1))
	runStatusRoutine(tt, h, "stateStepped")
	require.Contains(tt, status(h), "Loading...")

	runStatusRoutine(tt, h, "showScrollPosition")
	require.Equal(tt, before, positionRow(h))
}

func TestReaderPositionUsesEntireField(tt *testing.T) {
	// Use a short first page in a maximum-length file. Draw its 100% status
	// directly, without laying out the rest of the file.
	file := make([]byte, 0xFFFFFF)
	copy(file, strings.Repeat("Paragraph.\n\n", 0x4000/12+1)) // no zero in the first window
	h := viewed(tt, spectrum, "BIG.MD", file)
	require.Equal(tt, "BIG.MD UTF 0% of 16777215", status(h))

	tableWidths := mem(tt, h, "TableWidths")[:2]
	copy(tableWidths, []byte{12, 34})
	s := h.M.State()
	s.AF = 100 << 8
	h.M.SetState(s)
	runStatusRoutine(tt, h, "positionPercent")
	require.Equal(tt, "BIG.MD UTF 100% of 16777215", status(h))
	require.Equal(tt, []byte{12, 34}, tableWidths)

	s = h.M.State()
	s.AF = 9 << 8
	h.M.SetState(s)
	runStatusRoutine(tt, h, "positionPercent")
	require.Equal(tt, "BIG.MD UTF 9% of 16777215", status(h))
}

func runStatusRoutine(tt *testing.T, h *testkit.Host, label string) {
	tt.Helper()
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	s := h.M.State()
	s.SP -= 2
	h.M.Poke(s.SP, byte(wait))
	h.M.Poke(s.SP+1, byte(wait>>8))
	s.PC = testkit.Sym(tt, "qreader.sym", "rd."+label)
	h.M.SetState(s)
	waited(tt, h)
}

func positionRow(h *testkit.Host) []byte {
	row := h.M.Bytes(0x5800+23*32, 32)
	for y := 184; y < 192; y++ {
		row = append(row, h.M.Bytes(testkit.PixelLine(y), 32)...)
	}
	return row
}
