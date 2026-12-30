package qreader

import (
	"fmt"
	"math/rand"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestReaderHeldRedraw(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	markdown := readerRandomText(rand.New(rand.NewSource(35)), readerRandomFile{size: 96 << 10})
	for _, file := range []struct {
		name string
		text []byte
	}{
		{"README.MD", readme},
		{"LONG.MD", markdown},
	} {
		for _, direction := range []struct {
			name, matrix string
			key          byte
			repeats      int
		}{
			{"Down", "6", keyDown, 120},
			{"Up", "7", keyUp, 20},
		} {
			tt.Run(file.name+"/"+direction.name, func(tt *testing.T) {
				h := viewed(tt, spectrum, file.name, file.text)
				fresh := viewed(tt, spectrum, file.name, file.text)
				took(tt, h, keyPageDown)
				firstSlot := word(tt, h, "slotsTop")
				h.M.Hold(direction.matrix)
				took(tt, h, direction.key)
				wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
				copyRows := testkit.Sym(tt, "qreader.sym", "rd.scrollCopy")
				width := testkit.Sym(tt, "qreader.sym", "rd.scrollWidth")

				var first, last uint64
				fullSteps, checked := 0, 0
				h.M.Trace = func(pc uint16) {
					if pc == copyRows && h.M.Peek(width) == 8 {
						fullSteps++
						if fullSteps == 1 {
							first = h.M.Ticks
						}
						if fullSteps == 20 {
							last = h.M.Ticks
						}
					}
					if pc == wait && fullSteps != checked &&
						(fullSteps%5 == 0 || fullSteps == direction.repeats) {
						h.M.Stop()
					}
				}
				for checked < direction.repeats {
					require.NoError(tt, h.Run(250))
					require.Greater(tt, fullSteps, checked)
					checked = fullSteps
					index, skip := screenPosition(tt, h)
					runFromWait(tt, fresh, "setPosition", byte(skip), index)
					at := fmt.Sprintf("repeat %d at %d+%d", checked, index, skip)
					item, row := screenPosition(tt, fresh)
					require.Equal(tt, [2]int{index, skip}, [2]int{item, row}, "%s", at)
					require.Empty(tt, rowsDiffer(pixels(h), pixels(fresh)), "%s", at)
					require.Equal(tt, positionRow(h), positionRow(fresh), "%s", at)
				}
				h.M.Trace = nil
				require.Equal(tt, direction.repeats, checked)
				require.Greater(tt, last, first)
				tt.Logf("19 full-step intervals: %d T", last-first)
				if file.name == "README.MD" {
					require.Less(tt, last-first, uint64(19*9*testkit.Spectrum128Ticks/2),
						"the average interval must be less than four and a half frames")
				}
				if direction.key == keyDown {
					require.Greater(tt, word(tt, h, "slotsTop"), firstSlot, "the slots follow the viewport")
				}
				h.M.Release()
				require.NoError(tt, h.Run(3))
				require.Zero(tt, mem(tt, h, "heldKey")[0])
			})
		}
	}
}

func TestReaderHoldRamp(t *testing.T) {
	for _, input := range []string{"keyboard", "mouse"} {
		t.Run(input, func(t *testing.T) {
			h := started(t, spectrum, "RAMP.TXT", []byte(strings.Repeat("Short text row.\n", 100)))
			if input == "mouse" {
				h.M.Mouse = &testkit.Mouse{Y: 0xff}
				h.Pointer = 150<<8 | 128
			}
			waited(t, h)
			addr := func(label string) uint16 { return testkit.Sym(t, "qreader.sym", "rd."+label) }
			step, copyRows := addr("scrollKeyStep"), addr("scrollCopy")
			clock, width := addr("FrameLow"), addr("scrollWidth")
			var frames, widths []byte
			var ticks []uint64
			h.M.Trace = func(pc uint16) {
				switch pc {
				case step:
					frames = append(frames, h.M.Peek(clock))
					ticks = append(ticks, h.M.Ticks)
				case copyRows:
					widths = append(widths, h.M.Peek(width))
					if len(widths) == 6 {
						h.M.Stop()
					}
				}
			}
			if input == "mouse" {
				h.M.Mouse.Buttons = 2
				h.Key(testkit.KeyMouse | 2)
			} else {
				h.M.Hold("6")
				h.Key(keyDown)
			}
			require.NoError(t, h.Run(80))
			require.Len(t, frames, 6)
			for i := len(frames) - 1; i >= 0; i-- {
				frames[i] -= frames[0]
			}
			t.Logf("step frames %v, widths %v, first full step after %d T", frames, widths, ticks[3]-ticks[0])
			require.Equal(t, []byte{1, 2, 4, 8, 8, 8}, widths)
			require.Equal(t, []byte{0, 10, 14, 18, 22, 26}, frames)
		})
	}
}
