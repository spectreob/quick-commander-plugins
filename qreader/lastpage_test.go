package qreader

import (
	"fmt"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// At the text's end, a few steps up, then Page Down: the last page as End shows it, printed once (its top kept
// since the end was shown).
func TestReaderLastPageOnce(tt *testing.T) {
	rus, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	draws := testkit.Sym(tt, "qreader.sym", "rd.drawScreen")
	ref := viewed(tt, spectrum, "R.MD", rus)
	took(tt, ref, keyEnd)
	ri, rk := screenPosition(tt, ref)
	for _, n := range []int{1, 100} {
		h := viewed(tt, spectrum, "R.MD", rus)
		for i := 0; i < 200 && mem(tt, h, "screenEnd")[0] == 0; i++ {
			took(tt, h, keyPageDown)
		}
		for range n {
			runFromWait(tt, h, "scrollUp", 1, 0)
		}
		prints := 0
		h.M.Trace = func(pc uint16) {
			if pc == draws {
				prints++
			}
		}
		h.Key(keyPageDown)
		require.NoError(tt, h.Run(100))
		waited(tt, h)
		require.Equal(tt, 1, prints, "%d steps up", n)
		hi, hk := screenPosition(tt, h)
		require.Equal(tt, [2]int{ri, rk}, [2]int{hi, hk}, "%d steps up: the place", n)
		require.Empty(tt, rowsDiffer(pixels(ref), pixels(h)), "%d steps up: the screen", n)
	}
}

// Page Down with pauses to the text's end: the last page's screen, place, status line and end mark those of End.
func TestReaderLastPageEnd(tt *testing.T) {
	rus, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	ref := viewed(tt, spectrum, "R.MD", rus)
	took(tt, ref, keyEnd)
	ri, rk := screenPosition(tt, ref)
	h := viewed(tt, spectrum, "R.MD", rus)
	for i := 0; i < 200 && mem(tt, h, "screenEnd")[0] == 0; i++ {
		require.NoError(tt, h.Run(120))
		waited(tt, h)
		took(tt, h, keyPageDown)
	}
	hi, hk := screenPosition(tt, h)
	require.Equal(tt, [2]int{ri, rk}, [2]int{hi, hk}, "the place")
	require.Empty(tt, rowsDiffer(pixels(ref), pixels(h)), "the screen")
	require.Equal(tt, positionRow(ref), positionRow(h), "the status line")
	require.Equal(tt, mem(tt, ref, "screenEnd")[0], mem(tt, h, "screenEnd")[0], "the end mark")
}

// Page Down at once to the text's end of several texts and places: the first arrival at the last page prints once
// (the old page's rows and the new ones glued, pageEnd) while the old page survives. A window read may lift the
// curtain and discard the old page. The final screen, place, status line and end mark must match End in both cases.
func TestReaderLastPageGlued(tt *testing.T) {
	rus, err := os.ReadFile("../README_rus.md")
	require.NoError(tt, err)
	eng, err := os.ReadFile("../README.md")
	require.NoError(tt, err)
	texts := map[string][]byte{"README_rus.md": rus, "README.md": eng}
	for n := 30; n <= 120; n += 7 {
		var b strings.Builder
		for i := range n {
			fmt.Fprintf(&b, "Строка %d: съешь же ещё этих мягких булок, да выпей чаю.\n", i)
			if i%9 == 4 {
				b.WriteString("\n## Заголовок\n\n")
			}
		}
		texts[fmt.Sprint(n, " lines")] = []byte(b.String())
	}
	draws := testkit.Sym(tt, "qreader.sym", "rd.drawScreen")
	lift := testkit.Sym(tt, "qreader.sym", "rd.screenLift")
	glued := 0
	for name, text := range texts {
		for _, shift := range []byte{0, 5} {
			ref := viewed(tt, spectrum, "R.MD", text)
			took(tt, ref, keyEnd)
			h := viewed(tt, spectrum, "R.MD", text)
			if shift != 0 {
				runFromWait(tt, h, "scrollDown", shift, 0)
			}
			prints := 0
			lostOldPage := false
			for i := 0; i < 200 && mem(tt, h, "screenEnd")[0] == 0; i++ {
				prints = 0
				lostOldPage = false
				h.M.Trace = func(pc uint16) {
					switch pc {
					case draws:
						prints++
					case lift:
						lostOldPage = lostOldPage || mem(tt, h, "pageOld")[0]&2 != 0
					}
				}
				h.Key(keyPageDown)
				require.NoError(tt, h.Run(100))
				waited(tt, h)
			}
			if lostOldPage {
				require.Contains(tt, []int{1, 2}, prints, "%s +%d: prints across a read", name, shift)
			} else {
				require.Equal(tt, 1, prints, "%s +%d: the last page's prints", name, shift)
				glued++
			}
			ri, rk := screenPosition(tt, ref)
			hi, hk := screenPosition(tt, h)
			require.Equal(tt, [2]int{ri, rk}, [2]int{hi, hk}, "%s +%d: the place", name, shift)
			require.Empty(tt, rowsDiffer(pixels(ref), pixels(h)), "%s +%d: the screen", name, shift)
			require.Equal(tt, positionRow(ref), positionRow(h), "%s +%d: the status line", name, shift)
			require.Equal(tt, mem(tt, ref, "screenEnd")[0], mem(tt, h, "screenEnd")[0], "%s +%d: the end mark", name, shift)
			// A text ending on the screen's last row needs no pageEnd: the last top stays unknown (0), End lays it out.
			if last := mem(tt, h, "lastIndex")[:2]; last[0]|last[1] != 0 {
				require.Equal(tt, mem(tt, ref, "lastIndex")[:2], last, "%s +%d: the last top", name, shift)
				require.Equal(tt, mem(tt, ref, "lastSkip")[0], mem(tt, h, "lastSkip")[0], "%s +%d: the last top", name, shift)
			}
		}
	}
	require.Positive(tt, glued, "glued final pages are exercised")
}
