package qreader

import (
	"os"
	"testing"

	"github.com/stretchr/testify/require"
)

// This prefix ends near the 64K seam, with a physical line crossing it.
func lineSeamFile(t *testing.T) []byte {
	t.Helper()
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(t, err)
	const size = 67128
	require.GreaterOrEqual(t, len(readme), size)
	return readme[:size]
}

func TestReaderLineWindowSeam(t *testing.T) {
	h := viewed(t, spectrum, "R.MD", lineSeamFile(t))
	took(t, h, keyEnd)
	endItem, endSkip := screenPosition(t, h)

	upReads := 0
	for i := 0; i < 400; i++ {
		upReads += windowReads(t, h, keyUp, 0)
	}
	upItem, _ := screenPosition(t, h)
	require.Less(t, upItem, endItem)

	downReads := 0
	for i := 0; i < 400; i++ {
		downReads += windowReads(t, h, keyDown, 0)
	}
	item, skip := screenPosition(t, h)
	require.Equal(t, endItem, item)
	require.Equal(t, endSkip, skip)

	first := windowReads(t, h, keyUp, 0)
	repeated := 0
	for i := 1; i < 60; i++ {
		key := byte(keyUp)
		if i%2 == 1 {
			key = keyDown
		}
		repeated += windowReads(t, h, key, 0)
	}
	t.Logf("Up ×400: %d reads; Down ×400: %d; Up/Down ×60: %d + %d", upReads, downReads, first, repeated)
	if upReads > 1 || downReads > 1 || first > 1 || repeated != 0 {
		t.Error("scrolling across a window reread text")
	}
}

func TestReaderLineWindowWalk(t *testing.T) {
	text := lineSeamFile(t)
	for _, direction := range []struct {
		name string
		key  byte
	}{
		{"down", keyDown},
		{"up", keyUp},
	} {
		t.Run(direction.name, func(t *testing.T) {
			t.Parallel()
			h := viewed(t, spectrum, "R.MD", text)
			if direction.key == keyUp {
				took(t, h, keyEnd)
			}
			reads, peak := 0, 0
			for step := 0; step < 10000; step++ {
				count := windowReads(t, h, direction.key, 0)
				reads += count
				peak = max(peak, count)
				done := mem(t, h, "screenEnd")[0] != 0
				if direction.key == keyUp {
					item, skip := screenPosition(t, h)
					done = item == 0 && skip == 0
				}
				if done {
					t.Logf("%d reads to the opposite end, at most %d per step", reads, peak)
					// the windows overlap: one more than the whole ones in the file
					require.LessOrEqual(t, reads, len(text)/0x4000+1)
					require.LessOrEqual(t, peak, 1)
					return
				}
			}
			t.Fatal("the opposite end was not reached")
		})
	}
}
