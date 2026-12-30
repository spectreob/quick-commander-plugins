package qreader

import (
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// shown is the screen the machine shows: its pixels and attributes.
func shown(h *testkit.Host) string {
	p := 5
	if h.M.SecondScreen {
		p = 7
	}
	return string(h.M.RAM[p][:6912])
}

// Page Down, Page Up, End and Start draw behind the curtain: each frame shows the old text or the new one whole (the
// status line may change: Loading...), the old one from the second screen while the new one is drawn; the main screen
// shown after. Without the second screen the pages are those of the machine with it.
func TestReaderCurtain(tt *testing.T) {
	rus, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	keys := []byte{keyPageDown, keyPageDown, keyPageDown, keyPageUp, keyPageUp, keyEnd, keyPageUp, keyStart}
	h := viewed(tt, spectrum, "R.MD", rus)
	took(tt, h, keyEnd) // the text laid out: no turbo, no window read in the keys below (their main screen shown)
	took(tt, h, keyStart)
	var pages []string
	for i, key := range keys {
		old := shownText(h)
		var frames []string
		behind := 0
		h.OnFrame = func(h *testkit.Host) {
			s := shownText(h)
			if h.M.SecondScreen && s == old {
				behind++
			}
			frames = append(frames, s)
		}
		took(tt, h, key)
		h.OnFrame = nil
		require.False(tt, h.M.SecondScreen, "key %d: the main screen after", i)
		now := shownText(h)
		require.NotEqual(tt, old, now, "key %d: a new page", i)
		for f, s := range frames {
			require.True(tt, s == old || s == now, "key %d: frame %d of %d shows the screen part drawn", i, f, len(frames))
		}
		require.NotZero(tt, behind, "key %d: the old screen shown from the second while the new one is drawn", i)
		pages = append(pages, shown(h))
	}

	one := started(tt, spectrum, "R.MD", rus)
	one.SingleScreen, one.NoDirectPaging = true, true
	waited(tt, one)
	took(tt, one, keyEnd)
	took(tt, one, keyStart)
	for i, key := range keys {
		took(tt, one, key)
		require.False(tt, one.M.SecondScreen)
		require.Equal(tt, pages[i], shown(one), "key %d: one screen", i)
	}
}

// shownText is the text rows' pixels the machine shows.
func shownText(h *testkit.Host) string {
	p := 5
	if h.M.SecondScreen {
		p = 7
	}
	var b []byte
	for y := range 184 {
		a := testkit.PixelLine(y) - 0x4000
		b = append(b, h.M.RAM[p][a:a+32]...)
	}
	return string(b)
}

// The first page after QC's screen: the file's name asked while QC's screen stays (a slow call), then its pixels
// cleared (a clean sheet; a frame may show the clearing's line), then the page whole.
func TestReaderCurtainFirst(tt *testing.T) {
	rus, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := started(tt, spectrum, "R.MD", rus)
	for a := 0; a < 6144; a++ {
		h.M.RAM[5][a] = 0x55 // QC's panels
	}
	var frames []string
	h.OnFrame = func(h *testkit.Host) {
		frames = append(frames, shownText(h))
	}
	get := testkit.Sym(tt, "qreader.sym", "plugin.Get")
	asked := ""
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == get && byte(h.M.State().AF>>8) == testkit.ValLongName:
			asked = shownText(h)
		case pc == wait:
			h.M.Stop()
		}
	}
	require.NoError(tt, h.Run(5000))
	h.M.Trace = nil
	h.OnFrame = nil
	require.True(tt, asked == strings.Repeat("\x55", 184*32), "the name asked (a slow call) before the clearing")
	page := shownText(h)
	for f, s := range frames {
		if s == page {
			continue
		}
		for i, b := range []byte(s) {
			require.True(tt, b == 0x55 || b == 0, "frame %d of %d, line %d: the page part drawn", f, len(frames), i/32)
		}
	}
}
