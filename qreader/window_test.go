package qreader

import (
	"fmt"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// windowReads runs the viewer for frames (no key; or the key first, then till it waits again): the file's 16K window
// reads (FnRead) in that time.
func windowReads(tt *testing.T, h *testkit.Host, key byte, frames int) int {
	tt.Helper()
	call := testkit.Sym(tt, "qreader.sym", "plugin.Call")
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	reads, stop := 0, false
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == call && byte(h.M.State().AF>>8) == 20:
			reads++
		case pc == taken:
			stop = true
		case pc == wait && stop:
			h.M.Stop()
		}
	}
	if key != 0 {
		h.Key(key)
		frames = 5000
	}
	require.NoError(tt, h.Run(frames))
	if key == 0 {
		stop = true
		require.NoError(tt, h.Run(5000))
	}
	h.M.Trace = nil
	require.Empty(tt, h.Broken)
	require.Equal(tt, -1, h.Reason)
	return reads
}

// Page Down with pauses reads windows only for the page shown: the pauses read none, as a slow floppy's seconds would
// come at a key not pressed yet.
func TestReaderWindowReads(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	var b strings.Builder
	for i := 0; b.Len() < 10*16384; i++ {
		fmt.Fprintf(&b, "Строка %d, [ссылка](http://zxby.org/%s) и текст.\n", i, strings.Repeat("x", 200+i%50))
	}
	texts := []struct {
		name string
		text []byte
	}{{"README_rus.md", readme}, {"links", []byte(b.String())}}
	for _, pauses := range [][]int{{120}, {120, 30, 5, 120, 60, 1, 120}, {80, 40}} {
		for _, t := range texts {
			h := viewed(tt, spectrum, "R.MD", t.text)
			total, pages := 0, ""
			for i := 0; i < 18; i++ {
				p := windowReads(tt, h, 0, pauses[i%len(pauses)])
				require.Zero(tt, p, "%s %v: a pause before page %d read the file", t.name, pauses, i+1)
				n := windowReads(tt, h, keyPageDown, 0)
				total += n
				pages += fmt.Sprint(n)
			}
			tt.Logf("%s, pauses %v: %d window reads in 18 Page Downs (%s)", t.name, pauses, total, pages)
		}
	}
}

// A page back across a window boundary can use the heights measured during End.
func TestReaderPageUpAfterEnd(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "R.MD", readme)
	fresh := viewed(tt, spectrum, "R.MD", readme)
	first := append([]byte(nil), fresh.M.RAM[5][:6912]...)
	took(tt, h, keyEnd)
	for page := 0; page <= 200; page++ {
		item, skip := screenPosition(tt, h)
		runFromWait(tt, fresh, "setPosition", byte(skip), item)
		require.Empty(tt, rowsDiffer(h.M.RAM[5][:6912], fresh.M.RAM[5][:6912]), "page %d", page)
		if item == 0 && skip == 0 {
			require.Empty(tt, rowsDiffer(first, h.M.RAM[5][:6912]), "first page")
			require.Greater(tt, page, 5, "walk past the last window")
			return
		}
		reads := windowReads(tt, h, keyPageUp, 0)
		if page+1 == 5 {
			// Two when the README's lines put the page's start before the window's first block.
			require.LessOrEqual(tt, reads, 2, "PgUp across the former 64K window boundary")
		}
	}
	tt.Fatal("PgUp did not reach the first page")
}

// A window read shows "Loading..." in the place's field while it reads; the place comes back after. The reads, the turbo's
// switches and Loading... come with the main screen shown (the curtain lifted).
func TestReaderWindowWait(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "R.MD", readme)
	call := testkit.Sym(tt, "qreader.sym", "plugin.Call")
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	put := testkit.Sym(tt, "qreader.sym", "plugin.Put")
	shows := testkit.Sym(tt, "qreader.sym", "rd.showWait")
	for _, key := range []byte{keyEnd, keyStart, keyEnd, keyPageUp, keyPageUp, keyStart} {
		var during []string
		done := false
		hidden, turbo := 0, 0
		h.M.Trace = func(pc uint16) {
			a := byte(h.M.State().AF >> 8)
			slow := pc == call && a == 20 || pc == put && a == testkit.ValTurbo || pc == shows
			if slow && h.M.SecondScreen {
				hidden++
			}
			if pc == put && a == testkit.ValTurbo {
				turbo++
			}
			switch {
			case pc == call && a == 20:
				during = append(during, status(h))
			case pc == taken:
				done = true
			case pc == wait && done:
				h.M.Stop()
			}
		}
		h.Key(key)
		require.NoError(tt, h.Run(5000))
		h.M.Trace = nil
		require.Empty(tt, h.Broken)
		require.Zero(tt, hidden, "key %d: a read, the turbo or Loading... behind the curtain", key)
		require.False(tt, h.M.SecondScreen, "key %d: the main screen after", key)
		for _, s := range during {
			require.Contains(tt, s, "Loading...", "key %d: during a read", key)
		}
		require.Contains(tt, status(h), "%", "key %d: after", key)
		require.NotContains(tt, status(h), "Loading", "key %d: after", key)
		tt.Logf("key %d: %d reads, %d turbo switches, then %q", key, len(during), turbo, status(h))
	}
}

// A window read in the middle of a Page Down lifts the curtain: the screen shows the new page's rows drawn so far (the
// item being drawn maybe in part) and blank rows below them, none of the old page's; a read before the drawing, the old
// page whole.
func TestReaderWindowSeam(tt *testing.T) {
	readme, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	h := viewed(tt, spectrum, "R.MD", readme)
	call := testkit.Sym(tt, "qreader.sym", "plugin.Call")
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	blank := strings.Repeat("\x00", 32)
	middle := 0
	for i := 0; i < 60 && mem(tt, h, "screenEnd")[0] == 0; i++ {
		var shots []string
		old := shownText(h)
		done := false
		h.M.Trace = func(pc uint16) {
			switch {
			case pc == call && byte(h.M.State().AF>>8) == 20 && mem(tt, h, "curtain")[0] == 2:
				shots = append(shots, shownText(h))
			case pc == taken:
				done = true
			case pc == wait && done:
				h.M.Stop()
			}
		}
		h.Key(keyPageDown)
		require.NoError(tt, h.Run(5000))
		h.M.Trace = nil
		page := shownText(h)
		for _, s := range shots {
			if s == old {
				continue
			}
			drawn := 0
			for y := 0; y < len(s); y += 32 {
				l := s[y : y+32]
				part := strings.HasPrefix(page[y:y+32], strings.TrimRight(l, "\x00")) // the new row, whole, in part or blank
				require.True(tt, part || l != old[y:y+32],
					"Page Down %d: line %d at the read: the old page's", i+1, y/32)
				if l != blank {
					drawn++
				}
			}
			if drawn > 0 && drawn < len(s)/32 {
				middle++
			}
		}
	}
	require.NotZero(tt, middle, "no read in the middle of a page")
}
