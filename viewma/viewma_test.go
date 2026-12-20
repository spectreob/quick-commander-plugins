// MultiArtist's and Stellar pictures (ViewMA, the links MG1, MG2, MG4, MG8, STL) on the plugins' kit's host (testkit).
package viewma

import (
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// random is n random bytes, the attributes' flash bit off.
func random(r *rand.Rand, n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(r.Uint32())
	}
	return b
}

// mlt is a .mlt's 12288 bytes: the pixels, then the attribute of line y, column x (attr).
func mlt(pixels []byte, attr func(y, x int) byte) []byte {
	f := append(slices.Clone(pixels), make([]byte, 6144)...)
	for y := range 192 {
		for x := range 32 {
			f[6144+y*32+x] = attr(y, x) &^ 0x80
		}
	}
	return f
}

// multiArtist is a MultiArtist's file of mode n and the two screens the plugin shows of it (the first, the second).
func multiArtist(n int) (file, first, second []byte) {
	r := rand.New(rand.NewPCG(uint64(n), 7))
	header := make([]byte, 256)
	copy(header, []byte{'M', 'G', 'H', 1, byte(n), 2, 5})
	pixels := [2][]byte{random(r, 6144), random(r, 6144)}
	length := map[int]int{1: 3072, 2: 3072, 4: 1536, 8: 768}[n]
	attrs := [2][]byte{random(r, length), random(r, length)}
	for _, a := range attrs {
		for i := range a {
			a[i] &^= 0x80
		}
	}
	file = append(append(append(append(header, pixels[0]...), pixels[1]...), attrs[0]...), attrs[1]...)
	var sides [2][]byte
	if n == 1 {
		sides = [2][]byte{random(r, 384), random(r, 384)}
		file = append(append(file, sides[0]...), sides[1]...)
	}
	screens := make([][]byte, 2)
	for s := range 2 {
		if n == 8 {
			screens[s] = append(slices.Clone(pixels[s]), attrs[s]...)
			continue
		}
		screens[s] = testkit.Multicolour(mlt(pixels[s], func(y, x int) byte {
			if n == 1 {
				if x >= 8 && x < 24 {
					return attrs[s][y*16+x-8]
				}
				if x >= 24 {
					x -= 16
				}
				return sides[s][y/8*16+x] &^ 0x80
			}
			return attrs[s][y/n*32+x]
		}))
	}
	return file, screens[0], screens[1]
}

// stellar is a Stellar file and the two screens the plugin shows of it.
func stellar() (file, first, second []byte) {
	r := rand.New(rand.NewPCG(3, 3))
	file = random(r, 3072)
	for i := range file {
		file[i] &^= 0x80
	}
	pixels := make([]byte, 6144)
	for i := range pixels {
		pixels[i] = 0x0F
	}
	screens := make([][]byte, 2)
	for s := range 2 {
		screens[s] = testkit.Multicolour(mlt(pixels, func(y, x int) byte {
			return file[y/4*64+x/2*4+x&1+2*s]
		}))
	}
	return file, screens[0], screens[1]
}

// run shows the file on the machine c (its ValMachine machine) and checks the screens (the main one, page 7's) the
// frame after they are made; Space ends it.
func run(tt *testing.T, c testkit.Clone, machine byte, name string, file, first, second []byte) {
	tt.Helper()
	ext := name[len(name)-3:]
	h := testkit.Start(tt, c, false, name, file, "SYS/QC/PLUGINS/VIEWMA", testkit.Plugin(tt, "VIEWMA"),
		"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMA:"+ext+"\r\n"))
	h.Machine = machine
	frame := testkit.Sym(tt, "viewma.sym", "mgh.frame")
	n := 0
	var main, page7 []byte
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		n++
		if n == 3 {
			main, page7 = h.M.Bytes(0x4000, 6912), slices.Clone(h.M.RAM[7][:6912])
			h.M.Hold("space")
		}
	}
	require.NoError(tt, h.Run(3000), name)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, name)
	assert.Empty(tt, h.Broken, name)
	require.NotNil(tt, main, name)
	assert.True(tt, slices.Equal(first, main), "%s: the first screen", name)
	assert.True(tt, slices.Equal(second, page7), "%s: the second screen", name)
}

// Each mode of MultiArtist's (N = 8 as it is) and Stellar's on a 128K (the file's window alone: its parts read into
// it), N = 8 on a Pentagon 512 too (its others: TestKitMghExact).
func TestKitMgh(tt *testing.T) {
	for _, c := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
		for _, n := range []int{1, 2, 4, 8} {
			if c.Frame == testkit.FrameTicks && n != 8 {
				continue
			}
			tt.Run(fmt.Sprintf("%s MG%d", c.Name, n), func(tt *testing.T) {
				file, first, second := multiArtist(n)
				run(tt, c, 0, fmt.Sprintf("PIC.MG%d", n), file, first, second)
			})
		}
		if c.Frame != testkit.FrameTicks {
			tt.Run(c.Name+" STL", func(tt *testing.T) {
				file, first, second := stellar()
				run(tt, c, 0, "PIC.STL", file, first, second)
			})
		}
	}
	tt.Run("a Pentagon's frame, no ValScreens (a Scorpion's QC) MG2", func(tt *testing.T) {
		file, first, second := multiArtist(2)
		run(tt, testkit.Pentagon512, 4, "PIC.MG2", file, first, second)
	})
}

// On a Pentagon N = 1, 2, 4 and Stellar's are exact: the beam reads each line's attributes as the file has them, the
// first screen's on the main screen, the second's on page 7's, the two in turn from frame to frame; the screens'
// switches (#7FFD) between two lines' paper, the hidden screen's writes not while the beam reads its cells. The
// slideshow's icon keeps its colours in the timed mode.
func TestKitMghExact(tt *testing.T) {
	for _, c := range []struct {
		name  string
		timed bool
	}{{"PIC.MG1", false}, {"PIC.MG1", true}, {"PIC.MG2", false}, {"PIC.MG4", true}, {"PIC.STL", false}, {"PIC.STL", true}} {
		var file []byte
		var pixels [2][]byte
		var attr func(p, y, x int) byte
		ext := c.name[len(c.name)-3:]
		if ext == "STL" {
			file, _, _ = stellar()
			px := slices.Repeat([]byte{0x0F}, 6144)
			pixels = [2][]byte{px, px}
			attr = func(p, y, x int) byte { return file[y/4*64+x/2*4+x&1+2*p] }
		} else {
			n := int(ext[2] - '0')
			file, _, _ = multiArtist(n)
			pixels = [2][]byte{file[256:6400], file[6400:12544]}
			length := 6144 / n
			attr = func(p, y, x int) byte { return file[12544+p*length+y/n*32+x] }
			if n == 1 {
				attr = func(p, y, x int) byte {
					switch {
					case x < 8:
						return file[12544+6144+p*384+y/8*16+x]
					case x >= 24:
						return file[12544+6144+p*384+y/8*16+x-16]
					default:
						return file[12544+p*3072+y*16+x-8]
					}
				}
			}
		}
		h := testkit.Start(tt, testkit.Pentagon512, false, c.name, file, "SYS/QC/PLUGINS/VIEWMA", testkit.Plugin(tt, "VIEWMA"),
			"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMA:"+ext+"\r\n"))
		if c.timed {
			h.Music = testkit.MusicNoLoop
		}
		frameLoop := "mgh.gigaFrameNext"
		if ext == "MG1" {
			frameLoop = "mgh.mg1FrameNext"
		}
		next := testkit.Sym(tt, "viewma.sym", frameLoop)
		type event struct {
			at        uint64
			page, off int // a write's: the page, its offset (the out's: page -1, v the value)
			v         byte
		}
		var events []event
		const from = 4 // the frames checked: from, from+1
		var start [2]uint64
		var attrs [2][2][]byte // each frame's start: pages 5's and 7's attributes
		var second [2]bool
		frames := 0
		onOut, onWrite := h.M.OnOut, h.M.OnWrite
		h.M.OnOut = func(port uint16, v byte) {
			onOut(port, v)
			if port&0x8002 == 0 {
				events = append(events, event{h.M.Ticks, -1, 0, v})
			}
		}
		h.M.OnWrite = func(addr uint16, v byte) {
			onWrite(addr, v)
			switch {
			case addr >= 0x5800 && addr < 0x5B00:
				events = append(events, event{h.M.Ticks, 5, int(addr) - 0x4000, v})
			case addr >= 0xD800 && addr < 0xDB00:
				events = append(events, event{h.M.Ticks, h.M.Slot, int(addr) - 0xC000, v})
			}
		}
		h.OnFrame = func(h *testkit.Host) {
			if f := h.M.Frame - frames; frames != 0 && f >= from && f < from+2 {
				start[f-from] = h.M.Ticks - h.M.Ticks%testkit.FrameTicks
				attrs[f-from] = [2][]byte{slices.Clone(h.M.RAM[5][0x1800:0x1B00]), slices.Clone(h.M.RAM[7][0x1800:0x1B00])}
				second[f-from] = h.M.SecondScreen
			}
		}
		h.M.Trace = func(pc uint16) {
			if pc == next {
				if frames == 0 {
					frames = h.M.Frame
				}
				if h.M.Frame-frames == from+3 {
					h.M.Hold("space")
				}
			}
		}
		require.NoError(tt, h.Run(3000), c.name)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		assert.Empty(tt, h.Broken, c.name)
		require.NotZero(tt, start[1], c.name)
		for p, page := range []int{5, 7} {
			want := slices.Clone(pixels[p])
			if c.timed { // the icon: slideGlyph's lines in row 23, column 30
				for i, b := range []byte{0x00, 0x42, 0x62, 0x72, 0x62, 0x42, 0x00, 0x00} {
					want[testkit.PixelAt(184+i, 30)] = b
				}
			}
			assert.True(tt, slices.Equal(want, h.M.RAM[page][:6144]), "%s: screen %d's pixels", c.name, p)
		}
		const paper = 17988
		outAfter, outBefore := uint64(1<<20), uint64(1<<20)
		var shownBy [2][192]int
		for f := range 2 {
			s := start[f]
			type write struct {
				at uint64
				v  byte
			}
			writes := map[[2]int][]write{} // by page (0: 5, 1: 7) and offset in the attributes
			shown := second[f]
			outs := []event{}
			for _, ev := range events {
				switch {
				case ev.at < s || ev.at >= s+testkit.FrameTicks:
				case ev.page < 0:
					outs = append(outs, ev)
				default:
					k := [2]int{ev.page / 7, ev.off - 0x1800}
					writes[k] = append(writes[k], write{ev.at, ev.v})
				}
			}
			o := 0
			for y := range 192 {
				line := s + paper + uint64(y)*224
				for ; o < len(outs) && outs[o].at+12 <= line; o++ {
					shown = outs[o].v&8 != 0
					if y > 0 {
						outAfter = min(outAfter, outs[o].at-(line-224+128))
					}
					outBefore = min(outBefore, line-(outs[o].at+12))
				}
				if o < len(outs) {
					require.GreaterOrEqual(tt, outs[o].at, line+128, "%s: frame %d, line %d: #7FFD written during the paper",
						c.name, f, y)
				}
				p := 0
				if shown {
					p = 1
				}
				shownBy[f][y] = p
				for x := range 32 {
					read := line + uint64(x)*4
					off := y/8*32 + x
					v := attrs[f][p][off]
					for _, w := range writes[[2]int{p, off}] {
						if w.at+16 <= read {
							v = w.v
						} else {
							require.GreaterOrEqual(tt, w.at, read+4, "%s: frame %d, line %d, column %d: written while read", c.name, f, y, x)
						}
					}
					want := attr(p, y, x)
					if c.timed && y >= 184 && x == 30 {
						want = 0x45
					}
					require.Equal(tt, want, v, "%s: frame %d, line %d, column %d (screen %d)", c.name, f, y, x, p)
				}
			}
		}
		for y := range 192 {
			require.NotEqual(tt, shownBy[0][y], shownBy[1][y], "%s: line %d the same screen in both frames", c.name, y)
		}
		if ext == "MG1" {
			for f, lines := range shownBy {
				for y, screen := range lines {
					require.Equal(tt, lines[0], screen, "%s: frame %d, line %d switches the screen", c.name, f, y)
				}
			}
		} else {
			tt.Logf("%s: #7FFD's margins: %d T-states after a line's paper, %d before the next", c.name, outAfter, outBefore)
		}
	}
}

// Not a picture of the formats: QC's (ReasonNotMine).
func TestKitMghNotMine(tt *testing.T) {
	good, _, _ := multiArtist(2)
	for name, c := range map[string]struct {
		file []byte
		ext  string
	}{
		"signature": {append([]byte("MGX"), good[3:]...), "MG2"}, "version": {append([]byte("MGH\x02"), good[4:]...), "MG2"},
		"mode": {append(append([]byte("MGH\x01\x03"), good[5:]...)), "MG2"}, "short": {good[:len(good)-1], "MG2"},
		"stellar's length": {make([]byte, 3071), "STL"},
	} {
		tt.Run(name, func(tt *testing.T) {
			testkit.Declined(tt, "PIC."+c.ext, c.file, "SYS/QC/PLUGINS/VIEWMA", testkit.Plugin(tt, "VIEWMA"),
				"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMA:"+c.ext+"\r\n"))
		})
	}
}
