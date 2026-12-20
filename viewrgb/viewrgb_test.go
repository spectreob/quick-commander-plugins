// The tricolor viewer (ViewRGB, the links 18432-, RGB, BRG, 3, 888) on the plugins' kit's host (testkit).
package viewrgb

import (
	"fmt"
	"math/bits"
	"math/rand/v2"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// picture is a tricolor file: three screens' pixels, random, a few cells of two colours alone.
func picture() []byte {
	r := rand.New(rand.NewPCG(5, 6))
	f := make([]byte, 18432)
	for i := range f {
		f[i] = byte(r.Uint32())
	}
	for i := 0; i < 6144; i += 7 { // red and black alone there
		f[6144+i], f[12288+i] = 0, 0
	}
	return f
}

// shown is the screen the plugin makes of f, its screens' order the colours' bits (red's, green's, blue's: 2, 4, 1):
// in each cell its two colours most used ink and paper, bright, a pixel of another the nearer (bits differing; a tie
// the first's).
func shown(f []byte, order [3]int) []byte {
	s := make([]byte, 6912)
	for cy := range 24 {
		for cx := range 32 {
			mask := func(y, c int) byte {
				m := byte(0xFF)
				for layer, bit := range order {
					b := f[layer*6144+testkit.PixelAt(y, cx)]
					if c&bit == 0 {
						b = ^b
					}
					m &= b
				}
				return m
			}
			n := make([]int, 8)
			for r := range 8 {
				for c := range 8 {
					n[c] += bits.OnesCount8(mask(cy*8+r, c))
				}
			}
			most := func() int {
				best := 0
				for c := range n {
					if n[c] > n[best] {
						best = c
					}
				}
				return best
			}
			first := most()
			n[first] = 0
			second := most()
			if n[second] == 0 {
				second = first
			}
			for r := range 8 {
				y := cy*8 + r
				var b byte
				for c := range 8 {
					if bits.OnesCount8(uint8(c^first)) <= bits.OnesCount8(uint8(c^second)) {
						b |= mask(y, c)
					}
				}
				s[testkit.PixelAt(y, cx)] = b
			}
			s[6144+cy*32+cx] = byte(0x40 | second<<3 | first)
		}
	}
	return testkit.ApproxSign(s)
}

// The picture in each order (RGB, BRG; .3 as RGB, any file of its length too) on a 128K (the third screen read into
// the plugin's memory) and a Pentagon 512, a file in the pages there; Space back to QC.
func TestKitTri(tt *testing.T) {
	f := picture()
	rgb, brg := [3]int{2, 4, 1}, [3]int{1, 2, 4}
	for _, c := range []struct {
		clone   testkit.Clone
		name    string
		link    string
		order   [3]int
		inPages bool
	}{
		{testkit.Spectrum128, "PIC.RGB", "RGB", rgb, false}, {testkit.Spectrum128, "PIC.BRG", "BRG", brg, false},
		{testkit.Pentagon512, "PIC.3", ".3", rgb, false}, {testkit.Pentagon512, "PIC.BIN", "18432", rgb, false},
		{testkit.Pentagon512, "PIC.RGB", "RGB", rgb, true},
	} {
		tt.Run(fmt.Sprintf("%s %s in pages %v", c.clone.Name, c.name, c.inPages), func(tt *testing.T) {
			files := []any{"SYS/QC/PLUGINS/VIEWRGB", testkit.Plugin(tt, "VIEWRGB"), "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWRGB:" + c.link + "\r\n")}
			var h *testkit.Host
			if c.inPages {
				h = testkit.StartInPages(tt, c.clone, false, c.name, f, files...)
			} else {
				h = testkit.Start(tt, c.clone, false, c.name, f, files...)
			}
			wait := testkit.Sym(tt, "viewrgb.sym", "tri.waitFrame")
			n := 0
			var screen []byte
			h.M.Trace = func(pc uint16) {
				if pc == wait {
					if n++; n == 3 {
						screen = h.M.Bytes(0x4000, 6912)
						h.M.Hold("space")
					}
				}
			}
			require.NoError(tt, h.Run(2000))
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Empty(tt, h.Broken)
			require.NotNil(tt, screen)
			assert.True(tt, slices.Equal(shown(f, c.order), screen), "the screen")
		})
	}
}

// A file of another length: QC's (ReasonNotMine).
func TestKitTriNotMine(tt *testing.T) {
	for _, n := range []int{18431, 18433, 6912} {
		testkit.Declined(tt, "PIC.RGB", make([]byte, n), "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWRGB:rgb\r\n"), "SYS/QC/PLUGINS/VIEWRGB", testkit.Plugin(tt, "VIEWRGB"))
	}
}

// cellsPicture is a tricolor file (red, green, blue screens) whose cells have 1 to 8 colours in turn, each second cell
// of 1..6 with the colours of the one before: every way a .888 keeps a cell.
func cellsPicture() []byte {
	r := rand.New(rand.NewPCG(8, 8))
	f := make([]byte, 18432)
	var colours []int
	for c := range 768 {
		k := c/2%8 + 1
		if c%2 == 0 || k > 6 {
			colours = r.Perm(8)[:k]
		}
		at := c/256*2048 + c%256
		for line := range 8 {
			for x := range 8 {
				colour := colours[r.IntN(len(colours))]
				for layer, bit := range []int{2, 4, 1} { // red, green, blue
					if colour&bit != 0 {
						f[layer*6144+at+line*256] |= 0x80 >> x
					}
				}
			}
		}
	}
	return f
}

// pack888 is f (red, green, blue screens) as a .888 (Alone Coder's 8 Color Editor; tri.asm's depack888): per cell 3
// bits N, 0 and the 8 lines' red, green and blue bytes past the stream's byte in use (more than 6 colours), 1 the cell
// before's colours, else N-1 colours (3 bits each, the last one's first) and each pixel's colour number in their code.
func pack888(f []byte) []byte {
	var out []byte
	slot, used := -1, 8
	bit := func(b int) {
		if slot < 0 || used == 8 {
			out, slot, used = append(out, 0), len(out), 0
		}
		if b != 0 {
			out[slot] |= 0x80 >> used
		}
		used++
	}
	put := func(v, n int) {
		for i := n - 1; i >= 0; i-- {
			bit(v >> i & 1)
		}
	}
	codes := map[int][]string{1: {""}, 2: {"0", "1"}, 3: {"0", "10", "11"}, 4: {"00", "01", "10", "11"},
		5: {"00", "01", "10", "110", "111"}, 6: {"00", "01", "100", "101", "110", "111"}}
	var before []int
	for c := range 768 {
		at := c/256*2048 + c%256
		var pixels []int
		var seen []int
		for line := range 8 {
			for x := range 8 {
				colour := 0
				for layer, b := range []int{2, 4, 1} {
					if f[layer*6144+at+line*256]&(0x80>>x) != 0 {
						colour |= b
					}
				}
				pixels = append(pixels, colour)
				if !slices.Contains(seen, colour) {
					seen = append(seen, colour)
				}
			}
		}
		if len(seen) > 6 {
			put(0, 3)
			for line := range 8 {
				for layer := range 3 {
					out = append(out, f[layer*6144+at+line*256])
				}
			}
			continue
		}
		slices.Sort(seen)
		if slices.Equal(seen, before) {
			put(1, 3)
		} else {
			put(len(seen)+1, 3)
			for i := len(seen) - 1; i >= 0; i-- {
				put(seen[i], 3)
			}
			before = seen
		}
		for _, p := range pixels {
			for _, ch := range codes[len(seen)][slices.Index(seen, p)] {
				bit(int(ch - '0'))
			}
		}
	}
	return out
}

// A packed .888 (by its extension, the link 888) on a 128K and a Pentagon 512 shows as its 18432 bytes do; a file cut
// short shows what it has, no fault.
func TestKitTri888(tt *testing.T) {
	f := cellsPicture()
	packed := pack888(f)
	require.NotEqual(tt, 18432, len(packed))
	for _, c := range []struct {
		clone testkit.Clone
		file  []byte
	}{{testkit.Spectrum128, packed}, {testkit.Pentagon512, packed}, {testkit.Spectrum128, packed[:len(packed)/2]}} {
		tt.Run(fmt.Sprintf("%s %d bytes", c.clone.Name, len(c.file)), func(tt *testing.T) {
			h := testkit.Start(tt, c.clone, false, "PIC.888", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWRGB:.888\r\n"), "SYS/QC/PLUGINS/VIEWRGB", testkit.Plugin(tt, "VIEWRGB"))
			wait := testkit.Sym(tt, "viewrgb.sym", "tri.waitFrame")
			n := 0
			var screen []byte
			h.M.Trace = func(pc uint16) {
				if pc == wait {
					if n++; n == 3 {
						screen = h.M.Bytes(0x4000, 6912)
						h.M.Hold("space")
					}
				}
			}
			require.NoError(tt, h.Run(2000))
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Empty(tt, h.Broken)
			require.NotNil(tt, screen)
			if len(c.file) == len(packed) {
				assert.True(tt, slices.Equal(shown(f, [3]int{2, 4, 1}), screen), "the screen")
			}
		})
	}
}
