package testkit

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

// A frame's record of the AY's writes: a channel's tone written 0 (both registers), then R13, then the tone not 0 is
// its retrigger, in either register's order (Fast Tracker 1.15's player's: the high one first; the plugin's: the low
// one); R13 before the zeroes, a tone left 0 or a register not 0 between the zeroes is none.
func TestFrameRetrigger(tt *testing.T) {
	frame := func(writes ...[2]byte) Frame {
		var l frameLog
		for _, w := range writes {
			l.write(AYWrite{Reg: w[0], Value: w[1]})
		}
		return l.frame()
	}
	for _, c := range []struct {
		name   string
		writes [][2]byte
		want   byte
	}{
		{"high first", [][2]byte{{2, 0}, {3, 0}, {13, 8}, {3, 0}, {2, 0x50}}, 2},
		{"low first", [][2]byte{{0, 0}, {1, 0}, {4, 1}, {13, 8}, {0, 0x50}, {1, 1}}, 1},
		{"two channels", [][2]byte{{0, 0}, {1, 0}, {4, 0}, {5, 0}, {13, 8}, {0, 1}, {5, 2}}, 5},
		{"R13 first", [][2]byte{{13, 8}, {0, 0}, {1, 0}, {0, 5}}, 0},
		{"tone left 0", [][2]byte{{0, 0}, {1, 0}, {13, 8}, {0, 0}, {1, 0}}, 0},
		{"not 0 between", [][2]byte{{0, 0}, {1, 1}, {13, 8}, {0, 5}}, 0},
	} {
		f := frame(c.writes...)
		assert.Equal(tt, c.want, f.Retrigger, c.name)
		assert.True(tt, f.Shape, c.name)
		assert.Equal(tt, len(c.writes), f.Writes, c.name)
	}
	f := frame([2]byte{0, 0}, [2]byte{1, 0}, [2]byte{7, 0x38}, [2]byte{0, 0x50}, [2]byte{14, 1})
	assert.Equal(tt, Frame{Regs: [14]byte{0x50, 7: 0x38}, Writes: 4}, f, "no R13: no retrigger; R14 not counted")
}
