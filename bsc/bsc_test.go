// The .bsc plugin (11136) on the plugins' kit's host (testkit); its border's timings on each machine and its way with
// QC: QC's tests (testkit/pluginkit/bsc: a frame's video modelled T-state by T-state).
package bsc

import (
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// A .bsc: its screen on the main one; a key (its own reading of the keyboard, once its border's loop runs: some 55
// frames of making its code first, then all keys up) ends it, Space back to QC, Enter or 0 the next file
// (ReasonNext), on a picture made here.
func TestKitBsc(tt *testing.T) {
	bsc := picture()
	for _, c := range []struct {
		key    string
		reason int
	}{{"space", testkit.ReasonEnd}, {"enter", testkit.ReasonNext}, {"0", testkit.ReasonNext}} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "SKEW.BSC", bsc, "SYS/QC/PLUGINS/11136",
			testkit.Plugin(tt, "11136"))
		var shown []byte
		h.OnFrame = func(h *testkit.Host) {
			if h.M.Frame == 100 {
				shown = h.M.Bytes(0x4000, 6912)
				h.M.Hold(c.key)
			}
		}
		require.NoError(tt, h.Run(200), c.key)
		assert.Equal(tt, c.reason, h.Reason, c.key)
		assert.True(tt, slices.Equal(bsc[:6912], shown), "%s: the picture's screen", c.key)
		assert.Empty(tt, h.Broken, c.key)
	}
}

// picture is a .bsc made here: the screen (6 144 bytes of pixels in slanting strokes, 768 of attributes in all the
// colours, some bright, some flashing) and its border's picture (4 224 bytes: two colours a byte; bands of 16 lines, a
// block of another colour across each).
func picture() []byte {
	b := make([]byte, 11136)
	for i := range 6144 {
		b[i] = 0xC0 >> (i % 7) // two dots, a column on each line
	}
	for i := range 768 {
		b[6144+i] = byte(i%8) | byte(7-i/32%8)<<3 | byte(i%5/4)<<6 | byte(i%37/36)<<7
	}
	for i := range 4224 {
		c := byte(i / 24 / 16 % 8) // a band of 16 lines
		if x := i % 24; x >= 10 && x < 14 {
			c = 7 - c // and a block across it
		}
		b[6912+i] = c | c<<3
	}
	return b
}

// A file of another length sent here by its extension (the plugin as BSC too: a link's target has 3 characters at
// most, 11136 is found by the length) is QC's (ReasonNotMine).
func TestKitBscNotMine(tt *testing.T) {
	for _, n := range []int{6912, 11135, 11137, 76672} {
		testkit.Declined(tt, "PIC.BSC", make([]byte, n), "SYS/QC/PLUGINS/BSC", testkit.Plugin(tt, "11136"))
	}
}
