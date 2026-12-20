// The multicolour 8x1 viewer (ViewMC, the links 12288 and MC) on the plugins' kit's host (testkit).
package viewmc

import (
	"math/rand/v2"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// picture is a multicolour file made here: the pixels in the screen's order, then 192 lines' attributes. Its cells
// of each kind: random ones, one attribute on all 8 lines, black bright and not, two colours a pixel alike (ties),
// one colour alone (ink as paper), and bright mixed with its own colour.
func picture() []byte {
	r := rand.New(rand.NewPCG(1, 2))
	f := make([]byte, 12288)
	for i := range 6144 {
		f[i] = byte(r.Uint32())
	}
	for y := range 192 {
		for x := range 32 {
			a := byte(r.Uint32())
			switch (y/8*32 + x) % 6 {
			case 1:
				a = byte(y/8*7+x) & 0x7F
			case 2:
				a = byte(r.Uint32()) & 0x7F &^ 7 // black ink
				if y&1 != 0 {
					a |= 0x40
				}
			case 3:
				a = 0x0F // blue on blue: ink as paper
				f[testkit.PixelAt(y, x)] = 0xF0
			case 4:
				a = 0x17 | byte(y&1)<<6 // white on red, bright on odd lines
			}
			f[6144+y*32+x] = a &^ 0x80
		}
	}
	return f
}

// A multicolour picture shown on the screen as the model (testkit.Multicolour) makes it, then the key: Space back to
// QC, Enter or 0 the next file (ReasonNext), the Enter that started it let go first.
func TestKitMlt(tt *testing.T) {
	f := picture()
	want := testkit.Multicolour(f)
	for _, c := range []struct {
		key    string
		reason int
	}{{"space", testkit.ReasonEnd}, {"enter", testkit.ReasonNext}, {"0", testkit.ReasonNext}} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.MLT", f, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMC:12288\r\n"), "SYS/QC/PLUGINS/VIEWMC", testkit.Plugin(tt, "VIEWMC"))
		wait := testkit.Sym(tt, "viewmc.sym", "mlt.waitFrame")
		frames := 0
		var screen []byte
		h.M.Trace = func(pc uint16) {
			if pc == wait {
				frames++
				switch frames {
				case 3:
					screen = h.M.Bytes(0x4000, 6912)
				case 4:
					h.M.Hold(c.key)
				}
			}
		}
		require.NoError(tt, h.Run(400), c.key)
		assert.Equal(tt, c.reason, h.Reason, c.key)
		require.NotNil(tt, screen, c.key)
		for i := range 6912 {
			if screen[i] != want[i] {
				tt.Errorf("%s: the screen's #%04X: #%02X, want #%02X", c.key, 0x4000+i, screen[i], want[i])
				break
			}
		}
		assert.Empty(tt, h.Broken, c.key)
	}
	assert.False(tt, slices.Equal(want[6144:], make([]byte, 768)), "the model's attributes")
}

// A .mc (The Viewer's): the same picture with its pixels' lines in order, sent by its extension (the link MC), shown
// as the .mlt is; on a TR-DOS disk (type m, "c " past it) too.
func TestKitMltMc(tt *testing.T) {
	f := picture()
	mc := slices.Clone(f)
	for y := range 192 {
		copy(mc[y*32:y*32+32], f[testkit.PixelAt(y, 0):testkit.PixelAt(y, 0)+32])
	}
	want := testkit.Multicolour(f)
	for _, name := range []string{"PIC.MC", "PIC.mc"} {
		h := testkit.Start(tt, testkit.Spectrum128, false, name, mc, "SYS/QC/PLUGINS/MENU.INI", []byte("MC:mc\r\n"), "SYS/QC/PLUGINS/MC", testkit.Plugin(tt, "VIEWMC"))
		wait := testkit.Sym(tt, "viewmc.sym", "mlt.waitFrame")
		var screen []byte
		h.M.Trace = func(pc uint16) {
			if pc == wait && screen == nil {
				screen = h.M.Bytes(0x4000, 6912)
				h.M.Hold("space")
			}
		}
		require.NoError(tt, h.Run(400), name)
		require.NotNil(tt, screen, name)
		assert.True(tt, slices.Equal(want, screen), "%s: the .mlt's screen", name)
		assert.Empty(tt, h.Broken, name)
	}
}

// A 12288-byte .scr (Timex's hi-colour): the same picture with its attributes as the screen has its pixels, sent by
// its length (the link 12288), shown as the .mlt is.
func TestKitMltTimex(tt *testing.T) {
	f := picture()
	timex := slices.Clone(f)
	for y := range 192 {
		copy(timex[6144+testkit.PixelAt(y, 0):], f[6144+y*32:6144+y*32+32])
	}
	h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCR", timex, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMC:12288\r\n"), "SYS/QC/PLUGINS/VIEWMC", testkit.Plugin(tt, "VIEWMC"))
	wait := testkit.Sym(tt, "viewmc.sym", "mlt.waitFrame")
	var screen []byte
	h.M.Trace = func(pc uint16) {
		if pc == wait && screen == nil {
			screen = h.M.Bytes(0x4000, 6912)
			h.M.Hold("space")
		}
	}
	require.NoError(tt, h.Run(400))
	require.NotNil(tt, screen)
	assert.True(tt, slices.Equal(testkit.Multicolour(f), screen), "the .mlt's screen")
	assert.Empty(tt, h.Broken)
}

// L shows the icon, then restores the original cell. Once advances to the next file after 500 frames.
func TestKitMltSlideshow(tt *testing.T) {
	file := picture()
	h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.MLT", file, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMC:12288\r\n"), "SYS/QC/PLUGINS/VIEWMC", testkit.Plugin(tt, "VIEWMC"))
	wait := testkit.Sym(tt, "viewmc.sym", "mlt.waitFrame")
	icon := []byte{0, 0x42, 0x62, 0x72, 0x62, 0x42, 0, 0}
	iterations, timedAt := 0, 0
	h.M.Trace = func(pc uint16) {
		if pc != wait {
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
			for i, b := range icon {
				assert.Equal(tt, b, h.M.Peek(0x50FE+uint16(i*256)), "icon row %d", i)
			}
			assert.Equal(tt, byte(0x45), h.M.Peek(0x5AFE), "icon attribute")
		case 519:
			assert.Zero(tt, h.Music, "loop mode")
			assert.True(tt, slices.Equal(testkit.Multicolour(file), h.M.Bytes(0x4000, 6912)), "screen restored")
		case 522:
			timedAt = h.M.Frame
		}
	}
	require.NoError(tt, h.Run(1500))
	assert.Equal(tt, testkit.ReasonNext, h.Reason)
	assert.Equal(tt, byte(testkit.MusicNoLoop), h.Music)
	require.NotZero(tt, timedAt)
	assert.InDelta(tt, 500, h.M.Frame-timedAt, 2)
	assert.Empty(tt, h.Broken)
}

// exactPicture is a multicolour file whose attributes change from line to line in the 16 columns from w alone (and,
// outside, in column 25, or 2 for a window past it): the other cells one random attribute on their 8 lines.
func exactPicture(w int, outside bool) []byte {
	r := rand.New(rand.NewPCG(5, 6))
	other := 25
	if w+16 > other {
		other = 2
	}
	f := make([]byte, 12288)
	for i := range 6144 {
		f[i] = byte(r.Uint32())
	}
	for y := range 192 {
		for x := range 32 {
			a := byte(r.Uint32())
			if y%8 != 0 && (x < w || x >= w+16) && (x != other || !outside) {
				a = f[6144+(y-1)*32+x]
			}
			f[6144+y*32+x] = a &^ 0x80
		}
	}
	return f
}

// On a Pentagon the 16 columns where the attributes change are exact (from column 0, 5 and 14, the last): in a frame each line's attribute of a cell there
// is the file's when the beam reads it (17 988 T-states past the interrupt, 224 a line, 4 a cell), written before it
// (line 0's in the frame before) and kept till the beam leaves the cell; the pixels there the file's. The other cells as the model (testkit.
// Multicolour) has them; the sign in the corner only with changes outside the window.
func TestKitMltExact(tt *testing.T) {
	for _, run := range []struct {
		w       int
		outside bool
	}{{5, false}, {5, true}, {0, false}, {14, true}} {
		w, outside := run.w, run.outside
		f := exactPicture(w, outside)
		want := testkit.Multicolour(f)
		h := testkit.Start(tt, testkit.Pentagon512, false, "PIC.MLT", f, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWMC:12288\r\n"), "SYS/QC/PLUGINS/VIEWMC", testkit.Plugin(tt, "VIEWMC"))
		wait := testkit.Sym(tt, "viewmc.sym", "mlt.waitFrame")
		type write struct {
			at uint64
			v  byte
		}
		writes := map[uint16][]write{}
		var screen, attrs []byte
		var from uint64
		frames := 0
		h.M.OnWrite = func(addr uint16, v byte) {
			if from != 0 && addr >= 0x5800 && addr < 0x5B00 {
				writes[addr] = append(writes[addr], write{h.M.Ticks, v})
			}
		}
		h.M.OnFrame = func(m *testkit.Machine) {
			if frames == 3 && from == 0 {
				from = m.Ticks - m.Ticks%testkit.FrameTicks
				screen, attrs = m.Bytes(0x4000, 6912), m.Bytes(0x5800, 768)
			}
		}
		h.M.Trace = func(pc uint16) {
			if pc == wait {
				frames++
				if frames == 6 {
					h.M.Hold("space")
				}
			}
		}
		require.NoError(tt, h.Run(400))
		require.NotNil(tt, screen)
		before, after := uint64(1<<20), uint64(1<<20)
		for y := range 192 {
			for x := w; x < w+16; x++ {
				addr := uint16(0x5800 + y/8*32 + x)
				read := from + 17988 + uint64(y)*224 + uint64(x)*4
				v, last, next := attrs[addr-0x5800], uint64(0), uint64(1<<40)
				for _, w := range writes[addr] {
					if w.at+11 <= read {
						v, last = w.v, w.at+11
					} else if w.at < next {
						next = w.at
					}
				}
				require.Equal(tt, f[6144+y*32+x], v, "window %d, outside %v: line %d, column %d", w, outside, y, x)
				require.GreaterOrEqual(tt, next, read+4, "line %d, column %d: kept while the beam reads it", y, x)
				after = min(after, next-read-4)
				if y > 0 { // line 0's by the frame before's last line
					require.NotZero(tt, last, "line %d, column %d: written in the frame", y, x)
					before = min(before, read-last)
				}
			}
		}
		tt.Logf("window %d, outside %v: the margins: %d T-states before the beam, %d after", w, outside, before, after)
		for y := range 192 {
			for x := range 32 {
				i := testkit.PixelAt(y, x)
				switch {
				case x >= w && x < w+16:
					require.Equal(tt, f[i], screen[i], "the window's pixels: line %d, column %d", y, x)
				case y < 184 || x != 31:
					require.Equal(tt, want[i], screen[i], "line %d, column %d", y, x)
				}
			}
		}
		for row := range 24 {
			for x := range 32 {
				if (x < w || x >= w+16) && (row != 23 || x != 31) {
					require.Equal(tt, want[6144+row*32+x], screen[6144+row*32+x], "row %d, column %d", row, x)
				}
			}
		}
		assert.Equal(tt, outside, screen[6911] == 0x47 && screen[testkit.PixelAt(185, 31)] == 0x32, "the sign")
		assert.Empty(tt, h.Broken)
	}
}

// A file of another length sent here by its extension is QC's (ReasonNotMine), no screen changed.
func TestKitMltNotMine(tt *testing.T) {
	for _, n := range []int{6912, 12287, 12289, 77824} {
		testkit.Declined(tt, "PIC.MLT", make([]byte, n), "SYS/QC/PLUGINS/MENU.INI", []byte("MLT:mlt\r\n"), "SYS/QC/PLUGINS/MLT", testkit.Plugin(tt, "VIEWMC"))
	}
}
