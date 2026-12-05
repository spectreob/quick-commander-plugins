// The multicolour 8x1 viewer (12288) on the plugins' kit's host (testkit).
package mlt

import (
	"math/bits"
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
				f[pixelAt(y, x)] = 0xF0
			case 4:
				a = 0x17 | byte(y&1)<<6 // white on red, bright on odd lines
			}
			f[6144+y*32+x] = a &^ 0x80
		}
	}
	return f
}

// pixelAt is line y's byte x in the screen's order.
func pixelAt(y, x int) int { return y&0xC0<<5 | y&7<<8 | y&0x38<<2 | x }

// colour is an attribute's ink (or paper) colour: 0..7 and bright in bit 3; black 0, bright or not.
func colour(a byte, ink bool) int {
	c := int(a & 7)
	if !ink {
		c = int(a >> 3 & 7)
	}
	if c == 0 {
		return 0
	}
	return c | int(a>>3&8)
}

// shown is the screen the plugin makes of f: in each cell its two colours most of its pixels have (the first of equal
// ones), a pixel of another colour the nearer by bits differing (a tie the first's): pixels set the first's.
func shown(f []byte) []byte {
	s := make([]byte, 6912)
	most := func(n []int) int {
		best := 0
		for c := range n {
			if n[c] > n[best] {
				best = c
			}
		}
		return best
	}
	for cy := range 24 {
		for cx := range 32 {
			n := make([]int, 16)
			for r := range 8 {
				y := cy*8 + r
				p, a := f[pixelAt(y, cx)], f[6144+y*32+cx]
				n[colour(a, true)] += bits.OnesCount8(p)
				n[colour(a, false)] += 8 - bits.OnesCount8(p)
			}
			first := most(n)
			n[first] = 0
			second := most(n)
			if n[second] == 0 {
				second = first
			}
			near := func(c int) bool {
				return bits.OnesCount8(uint8(c^first)) <= bits.OnesCount8(uint8(c^second))
			}
			for r := range 8 {
				y := cy*8 + r
				p, a := f[pixelAt(y, cx)], f[6144+y*32+cx]
				var b byte
				if near(colour(a, true)) {
					b |= p
				}
				if near(colour(a, false)) {
					b |= ^p
				}
				s[pixelAt(y, cx)] = b
			}
			bright := first
			if first&7 == 0 {
				bright = second
			}
			s[6144+cy*32+cx] = byte(first&7 | second&7<<3 | bright&8<<3)
		}
	}
	return s
}

// A multicolour picture shown on the screen as the model (shown) makes it, then the key: Space back to QC, Enter or 0
// the next file (ReasonNext), the Enter that started it let go first.
func TestKitMlt(tt *testing.T) {
	f := picture()
	want := shown(f)
	for _, c := range []struct {
		key    string
		reason int
	}{{"space", testkit.ReasonEnd}, {"enter", testkit.ReasonNext}, {"0", testkit.ReasonNext}} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.MLT", f, "SYS/QC/PLUGINS/12288", testkit.Plugin(tt, "12288"))
		wait := testkit.Sym(tt, "mlt.sym", "mlt.waitFrame")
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

// L shows the icon, then restores the original cell. Once advances to the next file after 500 frames.
func TestKitMltSlideshow(tt *testing.T) {
	file := picture()
	h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.MLT", file, "SYS/QC/PLUGINS/12288", testkit.Plugin(tt, "12288"))
	wait := testkit.Sym(tt, "mlt.sym", "mlt.waitFrame")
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
			assert.True(tt, slices.Equal(shown(file), h.M.Bytes(0x4000, 6912)), "screen restored")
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

// A file of another length sent here by its extension is QC's (ReasonNotMine), no screen changed.
func TestKitMltNotMine(tt *testing.T) {
	for _, n := range []int{6912, 12287, 12289, 77824} {
		testkit.Declined(tt, "PIC.MLT", make([]byte, n), "SYS/QC/PLUGINS/MLT", testkit.Plugin(tt, "12288"))
	}
}
