package testkit

import "math/bits"

// PixelAt is line y's byte x in the screen's order.
func PixelAt(y, x int) int { return y&0xC0<<5 | y&7<<8 | y&0x38<<2 | x }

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

// Multicolour is the screen the multicolour viewers (../common/multicolour.asm) make of f, a .mlt's 12288 bytes (the
// pixels as the screen has them, then an attribute for each 8 pixels of each line): a cell of one attribute in its 8
// lines as it is (the flash off); in another its two colours most of its pixels have (the first of equal ones), a pixel
// of another colour the nearer by bits differing (a tie the first's): pixels set the first's; the "approximately
// equal" sign in the bottom right cell (ApproxSign).
func Multicolour(f []byte) []byte {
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
			same := true
			for r := 1; r < 8; r++ {
				same = same && f[6144+(cy*8+r)*32+cx] == f[6144+cy*8*32+cx]
			}
			if same {
				for r := range 8 {
					s[PixelAt(cy*8+r, cx)] = f[PixelAt(cy*8+r, cx)]
				}
				s[6144+cy*32+cx] = f[6144+cy*8*32+cx] & 0x7F
				continue
			}
			n := make([]int, 16)
			for r := range 8 {
				y := cy*8 + r
				p, a := f[PixelAt(y, cx)], f[6144+y*32+cx]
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
				p, a := f[PixelAt(y, cx)], f[6144+y*32+cx]
				var b byte
				if near(colour(a, true)) {
					b |= p
				}
				if near(colour(a, false)) {
					b |= ^p
				}
				s[PixelAt(y, cx)] = b
			}
			bright := first
			if first&7 == 0 {
				bright = second
			}
			s[6144+cy*32+cx] = byte(first&7 | second&7<<3 | bright&8<<3)
		}
	}
	return ApproxSign(s)
}

// ApproxSign is the screen s with the "approximately equal" sign in its bottom right cell, bright white on black
// (../common/approx.asm).
func ApproxSign(s []byte) []byte {
	for r, b := range []byte{0x00, 0x32, 0x4C, 0x00, 0x32, 0x4C, 0x00, 0x00} {
		s[PixelAt(184+r, 31)] = b
	}
	s[6911] = 0x47
	return s
}
