// The CHR$ viewer (CH$) on the plugins' kit's host (testkit).
package viewchr

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// picture is a .ch$ file of w x h cells, random, a gigascreen's or not.
func picture(w, h int, giga bool) []byte {
	r := rand.New(rand.NewPCG(uint64(w), uint64(h)))
	kind, size := 9, 9
	if giga {
		kind, size = 18, 18
	}
	f := []byte{'c', 'h', 'r', '$', byte(w), byte(h), byte(kind)}
	for range w * h * size {
		f = append(f, byte(r.Uint32()))
	}
	return f
}

// pixelAt is line y's byte x in the screen's order.
func pixelAt(y, x int) int { return y&0xC0<<5 | y&7<<8 | y&0x38<<2 | x }

// shown is the two screens (the second empty for a picture of one) the view of the file makes from cell top, left: 32 x
// 24 cells at most, a smaller picture in the middle, the rest blank.
func shown(f []byte, top, left int) (first, second []byte) {
	w, h, size := int(f[4]), int(f[5]), int(f[6])
	vw, vh := min(w, 32), min(h, 24)
	x0, y0 := (32-vw)/2, (24-vh)/2
	first, second = make([]byte, 6912), make([]byte, 6912)
	for r := range vh {
		for c := range vw {
			cell := f[7+((top+r)*w+left+c)*size:]
			for s, screen := range [][]byte{first, second}[:size/9] {
				for k := range 8 {
					screen[pixelAt((y0+r)*8+k, x0+c)] = cell[s*9+k]
				}
				screen[6144+(y0+r)*32+x0+c] = cell[s*9+8]
			}
		}
	}
	return first, second
}

// run shows the file on the machine c (in the pages as ReasonAs's data or not) and checks the screens: at first, then
// after each key of keys held for one frame (a cell's scroll: "8" right, "6" down, "o" left, "q" up), the views at
// the cells of at; Space ends it.
func run(tt *testing.T, c testkit.Clone, inPages bool, name string, f []byte, keys []string, at [][2]int) {
	tt.Helper()
	start := testkit.Start
	if inPages {
		start = func(tt *testing.T, c testkit.Clone, turbo bool, name any, file []byte, files ...any) *testkit.Host {
			return testkit.StartInPages(tt, c, turbo, name.(string), file, files...)
		}
	}
	h := start(tt, c, false, name, f, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWCHR:ch$\r\n"), "SYS/QC/PLUGINS/VIEWCHR", testkit.Plugin(tt, "VIEWCHR"))
	frame := testkit.Sym(tt, "viewchr.sym", "chr.frame")
	n, step := 0, 0
	var firsts, seconds [][]byte
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		n++
		switch {
		case n == 3+step*4:
			firsts = append(firsts, h.M.Bytes(0x4000, 6912))
			seconds = append(seconds, slices.Clone(h.M.RAM[7][:6912]))
			if step < len(keys) {
				h.M.Hold(keys[step])
			} else {
				h.M.Hold("space")
			}
		case n == 4+step*4:
			h.M.Release()
			step++
		}
	}
	require.NoError(tt, h.Run(2000), name)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, name)
	assert.Empty(tt, h.Broken, name)
	giga := f[6] == 18
	require.Len(tt, firsts, len(at), name)
	for i, place := range at {
		first, second := shown(f, place[0], place[1])
		assert.True(tt, slices.Equal(first, firsts[i]), "%s: the view at %v", name, place)
		if giga {
			assert.True(tt, slices.Equal(second, seconds[i]), "%s: the second screen at %v", name, place)
		}
	}
}

// A picture wider and taller than the screen: its first 32 x 24 cells, then scrolled a cell right, down, left and
// up, the keys past the edges doing nothing (left at 0 again: "o" twice); in the file's 16K alone.
func TestKitChr(tt *testing.T) {
	f := picture(40, 30, false)
	run(tt, testkit.Spectrum128, false, "PIC.CH$", f, []string{"8", "6", "o", "o", "q"},
		[][2]int{{0, 0}, {0, 1}, {1, 1}, {1, 0}, {1, 0}, {0, 0}})
}

// A picture smaller than the screen in its middle, the rest blank; the keys scroll nothing.
func TestKitChrSmall(tt *testing.T) {
	run(tt, testkit.Spectrum128, false, "PIC.CH$", picture(10, 5, false), []string{"8", "6"},
		[][2]int{{0, 0}, {0, 0}, {0, 0}})
}

// A gigascreen of 32 x 48 cells (27 655 bytes: past the file's 16K): on a 128K read a row at a time, on a Pentagon
// 512 laid in the plugin's pages, a file in the pages there already; its two screens, then a cell down.
func TestKitChrGiga(tt *testing.T) {
	f := picture(32, 48, true)
	for _, c := range []struct {
		clone   testkit.Clone
		inPages bool
	}{{testkit.Spectrum128, false}, {testkit.Pentagon512, false}, {testkit.Pentagon512, true}} {
		tt.Run(fmt.Sprintf("%s in pages %v", c.clone.Name, c.inPages), func(tt *testing.T) {
			run(tt, c.clone, c.inPages, "PIC.CH$", f, []string{"6", "6"}, [][2]int{{0, 0}, {1, 0}, {2, 0}})
		})
	}
}

// A picture cut short is told, whatever is left of it.
func TestKitChrIncomplete(tt *testing.T) {
	good := picture(4, 4, false)
	for _, n := range []int{1, 6, 7, len(good) - 1} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.CH$", good[:n], "SYS/QC/PLUGINS/MENU.INI",
			[]byte("VIEWCHR:ch$\r\n"), "SYS/QC/PLUGINS/VIEWCHR", testkit.Plugin(tt, "VIEWCHR"))
		require.NoError(tt, h.Run(10))
		assert.Equal(tt, testkit.ReasonError, h.Reason, "%d bytes", n)
		assert.Equal(tt, "Incomplete file.", h.ErrorText, "%d bytes", n)
		assert.Empty(tt, h.Broken)
	}
}

// Not a picture of the format: QC's (ReasonNotMine).
func TestKitChrNotMine(tt *testing.T) {
	good := picture(4, 4, false)
	for name, f := range map[string][]byte{
		"signature": append([]byte("chr!"), good[4:]...), "kind": append(append([]byte{}, good[:6]...), append([]byte{8},
			good[7:]...)...), "no width": append([]byte("chr$\x00\x04\x09"), good[7:]...),
	} {
		tt.Run(name, func(tt *testing.T) {
			testkit.Declined(tt, "PIC.CH$", f, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWCHR:ch$\r\n"), "SYS/QC/PLUGINS/VIEWCHR", testkit.Plugin(tt, "VIEWCHR"))
		})
	}
}
