// The gigascreen plugin (13824) on the plugins' kit's host (testkit); its way with QC (the panels after it, page 7's
// launcher on a Scorpion, the files of other lengths, Enter's chain): QC's tests (testkit/pluginkit/giga).
package giga

import (
	"os"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// A gigascreen: its first screen on the main one, its second in page 7's (#C000-#DAFF), the screens shown in turn each
// frame (FnScreenMain, FnScreenSecond); a key (its own reading of the keyboard) ends it with the main screen shown,
// Space back to QC, Enter or 0 the next file (ReasonNext). The picture: One Man's (of Optical Brothers), testdata.
func TestKitGiga(tt *testing.T) {
	pic, err := os.ReadFile("testdata/One_Man_-_optical_brothers.img")
	require.NoError(tt, err)
	require.Len(tt, pic, 13824)
	for _, c := range []struct {
		key    string
		reason int
	}{{"space", testkit.ReasonEnd}, {"enter", testkit.ReasonNext}, {"0", testkit.ReasonNext}} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.IMG", pic, "SYS/QC/PLUGINS/13824",
			testkit.Plugin(tt, "13824"))
		frame := testkit.Sym(tt, "giga.sym", "giga.frame")
		var shown []bool
		var main, second []byte
		h.M.Trace = func(pc uint16) {
			if pc == frame {
				shown = append(shown, h.M.SecondScreen)
				switch len(shown) {
				case 5:
					main = h.M.Bytes(0x4000, 6912)
					second = slices.Clone(h.M.RAM[7][:6912])
				case 6:
					h.M.Hold(c.key)
				}
			}
		}
		require.NoError(tt, h.Run(100), c.key)
		assert.Equal(tt, c.reason, h.Reason, c.key)
		assert.Equal(tt, []bool{false, true, false, true, false, true}, shown, "%s: the screens in turn", c.key)
		assert.True(tt, slices.Equal(pic[:6912], main), "%s: the first screen on the main one", c.key)
		assert.True(tt, slices.Equal(pic[6912:], second), "%s: the second in page 7's", c.key)
		assert.False(tt, h.M.SecondScreen, "%s: the main screen shown", c.key)
		assert.Empty(tt, h.Broken, c.key)
	}
}

// L is a single toggle while held. Both screens receive the icon, and switching back restores both cells.
// The next-file reason is sent after 500 frames in once mode.
func TestKitGigaSlideshow(tt *testing.T) {
	pic, err := os.ReadFile("testdata/One_Man_-_optical_brothers.img")
	require.NoError(tt, err)
	h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.IMG", pic, "SYS/QC/PLUGINS/13824",
		testkit.Plugin(tt, "13824"))
	frame := testkit.Sym(tt, "giga.sym", "giga.frame")
	icon := []byte{0, 0x42, 0x62, 0x72, 0x62, 0x42, 0, 0, 0x45}
	var iterations int
	var timedAt int
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		iterations++
		switch iterations {
		case 3, 10, 520:
			h.M.Hold("l")
		case 8, 11, 521:
			h.M.Release()
		case 9:
			assert.Equal(tt, byte(testkit.MusicNoLoop), h.Music, "held L toggles once")
			for i, b := range icon[:8] {
				assert.Equal(tt, b, h.M.Peek(0x50FE+uint16(i*256)), "main row %d", i)
				assert.Equal(tt, b, h.M.RAM[7][0x10FE+i*256], "second row %d", i)
			}
			assert.Equal(tt, icon[8], h.M.Peek(0x5AFE), "main attribute")
			assert.Equal(tt, icon[8], h.M.RAM[7][0x1AFE], "second attribute")
		case 519:
			assert.Zero(tt, h.Music, "loop mode")
			assert.True(tt, slices.Equal(pic[:6912], h.M.Bytes(0x4000, 6912)), "main screen restored")
			assert.True(tt, slices.Equal(pic[6912:], h.M.RAM[7][:6912]), "second screen restored")
		case 522:
			timedAt = h.M.Frame
		}
	}
	require.NoError(tt, h.Run(1100))
	assert.Equal(tt, testkit.ReasonNext, h.Reason)
	assert.Equal(tt, byte(testkit.MusicNoLoop), h.Music)
	require.NotZero(tt, timedAt)
	assert.InDelta(tt, 500, h.M.Frame-timedAt, 2)
	assert.False(tt, h.M.SecondScreen, "main screen selected before returning")
	assert.Empty(tt, h.Broken)
}

// A file of another length sent here by its extension (the plugin as IMG too: .img is a disk image's as well; a
// link's target has 3 characters at most, 13824 is found by the length) is QC's (ReasonNotMine), no screen changed.
func TestKitGigaNotMine(tt *testing.T) {
	for _, n := range []int{6912, 13823, 13825, 819200} {
		testkit.Declined(tt, "DISK.IMG", make([]byte, n), "SYS/QC/PLUGINS/IMG", testkit.Plugin(tt, "13824"))
	}
}
