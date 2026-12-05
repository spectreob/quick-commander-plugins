// The FLS plugin on the plugins' kit's host (testkit): a Flash Tracker module made here played as it was when checked
// against the original players (testdata/), a module of another place, a file not Flash Tracker's. The agreement with
// the original players is checked in QC's tests (testkit/pluginkit/fls in QC's source repository), on the module kept
// here (testdata/made.fls).
package fls

import (
	"bytes"
	"encoding/binary"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// moved is the module m compiled at base in place of #C000 (Ay_Emul saves them at 0): its header's, patterns',
// ornaments' pointers and its samples' (each sample's third and fourth bytes) moved by base less #C000.
func moved(tt *testing.T, m []byte, base uint16) []byte {
	tt.Helper()
	m = slices.Clone(m)
	word := func(at int) uint16 { return binary.LittleEndian.Uint16(m[at:]) }
	shift := func(at int) { binary.LittleEndian.PutUint16(m[at:], word(at)-0xC000+base) }
	samples, positions := int(word(4)-0xC000), int(word(0)-0xC000)
	for at := 0; at < samples; at += 2 {
		shift(at)
	}
	for at := samples; at < positions; at += 4 {
		shift(at + 2)
	}
	return m
}

// A module compiled elsewhere (Ay_Emul's 0, another place) plays as at #C000: the plugin finds its place by its shape
// and moves its pointers (the module made here).
func TestKitFlsMoved(tt *testing.T) {
	tt.Parallel()
	const quarks = 300
	m := made()
	want := testkit.MusicPlayed(tt, "fls.sym", "SONG.FLS", m, quarks, "SYS/QC/PLUGINS/FLS", testkit.Plugin(tt, "FLS"))
	for _, base := range []uint16{0, 0x8000, 0xE123} {
		got := testkit.MusicPlayed(tt, "fls.sym", "SONG.FLS", moved(tt, m, base), quarks, "SYS/QC/PLUGINS/FLS",
			testkit.Plugin(tt, "FLS"))
		assert.Equal(tt, want, got, "compiled at #%04X", base)
	}
}

// The FLS plugin plays a file of a long name: line 22 "FLS   : " and the long name (plugin.ValLongName); x (QC's way:
// any key but the view's) its end, the reason ReasonEnd.
func TestKitFls(tt *testing.T) {
	h := testkit.Start(tt, testkit.Spectrum128, false, testkit.Long{Path: "AFLASH~1.FLS", Name: "A flash tune.fls"}, made(),
		"SYS/QC/PLUGINS/FLS", testkit.Plugin(tt, "FLS"))
	frame := testkit.Sym(tt, "fls.sym", "fls.playFrame")
	frames := 0
	var line22 string
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			if frames++; frames == 30 {
				line22 = h.Screen()[22]
				h.Key('x')
			}
		}
	}
	require.NoError(tt, h.Run(100))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, 30, frames, "x in the 30th frame")
	assert.True(tt, strings.HasPrefix(line22, "FLS   : A flash tune.fls"), "line 22: %q", line22)
	assert.Empty(tt, h.Broken)
}

// A file that isn't Flash Tracker's (no place of its pointers fits it: a text, a module with its positions' end
// spoilt; no positions: the player would take the patterns' bytes for them) the plugin leaves to QC at once
// (ReasonNotMine), no AY written, the window as given (a module at 0 too: its pointers not moved yet).
func TestKitFlsNotMine(tt *testing.T) {
	rows := bytes.Repeat([]byte{15, 0x80, 0}, 32)
	none := flsModule(1, nil, [][3][]byte{{{0x61, 0x71, 0x50, 0xFF}, {0x80}, {0x80}}}, bytes.Repeat([]byte{0x30}, 32),
		[2][]byte{rows, rows})
	spoilt := made()
	first := int(binary.LittleEndian.Uint16(spoilt[6:])) - 0xC000 // pattern 1's channel A
	require.Zero(tt, spoilt[first-1], "the positions' end")
	spoilt[first-1] = 1
	for _, c := range []struct {
		name string
		file []byte
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40))},
		{"spoilt", spoilt},
		{"no positions", none},
		{"no positions, at 0", moved(tt, none, 0)}, // the window as given (QC's next plugin's)
	} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.FLS", c.file, "SYS/QC/PLUGINS/FLS",
			testkit.Plugin(tt, "FLS"))
		require.NoError(tt, h.Run(10), c.name)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.name)
		assert.Empty(tt, h.M.AY[0].Writes, "%s: no AY", c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
}

// flsModule is a Flash Tracker module made here at #C000: the delay, the positions (patterns' numbers from 1), the
// patterns (channels A, B, C; A's ending with #FF), ornament 1 (32 notes) and samples 0 (no loop: 32 rows then
// silent) and 1 (looped from row 26, 8 rows: one past its end, row 0 again, as in Ay_Emul), each
// sample's rows given (32 of 3 bytes).
func flsModule(delay byte, positions []byte, patterns [][3][]byte, ornament []byte, samples [2][]byte) []byte {
	head := 6 + 6*len(patterns)
	ornaments := head
	sampleTable := ornaments + 2
	positionsAt := sampleTable + 2*4
	b := make([]byte, positionsAt)
	put := func(at, v int) { binary.LittleEndian.PutUint16(b[at:], uint16(0xC000+v)) }
	put(0, positionsAt)
	put(2, ornaments)
	put(4, sampleTable)
	b = append(b, delay)
	b = append(b, positions...)
	b = append(b, 0)
	for i, p := range patterns {
		for ch, rows := range p {
			put(6+6*i+2*ch, len(b))
			b = append(b, rows...)
		}
	}
	put(ornaments, len(b))
	b = append(b, ornament...)
	b[sampleTable], b[sampleTable+1] = 0, 1 // no loop
	put(sampleTable+2, len(b))
	b = append(b, samples[0]...)
	b[sampleTable+4], b[sampleTable+5] = 26, 8 // looped from row 26, 8 rows
	put(sampleTable+6, len(b))
	b = append(b, samples[1]...)
	return b
}

// The module made here (made) plays as it played when it was checked against the original players
// (testdata/made.txt): its player checked with no reference at hand. The module is kept beside (testdata/made.fls):
// QC's tests (testkit/pluginkit/fls in QC's source repository) check it against the original there.
func TestKitFlsGolden(tt *testing.T) {
	tt.Parallel()
	m := made()
	testkit.GoldenFile(tt, "testdata/made.fls", m)
	testkit.Golden(tt, "testdata/made.txt", testkit.MusicPlayed(tt, "fls.sym", "SONG.FLS", m, 400,
		"SYS/QC/PLUGINS/FLS", testkit.Plugin(tt, "FLS")))
}

// made is a module made here for the player's parts: past its last position the first (pattern 2, not the delay's
// number), the ornament up and down, a loop past the sample's end, #80 (silent), #70, #81, the envelope (#8A, #8C and
// their periods), a sample with no loop (silent past its 32 rows), rows skipped (#A3) and fewer than none (#A0, #9F:
// each quark's row), the tone's shift either way, the noise on and off, the tone off; no note past B-7 with its
// ornament (TestKitFlsTop's: the original players differ there).
func made() []byte {
	ornament := make([]byte, 32)
	for i := range ornament {
		ornament[i] = []byte{0, 0x0C, 0xF4, 7}[i%4]
	}
	var plain, looped []byte
	for i := range 32 {
		plain = append(plain, byte(15-i/2)|byte(i%3)<<4, []byte{0x05, 0x85, 0x45, 0x25}[i%4], byte(i*7))
		looped = append(looped, 12|byte(i%2)<<4, []byte{0x80, 0xA0, 0xC0, 0x23}[i%4], byte(i*5))
	}
	pad := func(rows ...byte) []byte { return append(rows, bytes.Repeat([]byte{0x81}, 64)...) }
	a1 := []byte{0x60, 0x71, 0x50, 0xA3, 0x52, 0x80, 0xA1, 0x10, 0x70, 0x5F, 0x81, 0x24, 0xFF}
	b1 := pad(0xA1, 0x61, 0x8A, 0x20, 0x30, 0x70, 0x31, 0x81, 0x60, 0x3C)
	c1 := pad(0xA0, 0x61, 0x20, 0x22, 0xA1, 0x9F, 0x24, 0xA1, 0x71, 0x2C, 0x80, 0x81)
	a2 := []byte{0x61, 0x70, 0x30, 0xAE, 0x32, 0xA1, 0x34, 0x71, 0x40, 0x50, 0xFF} // B's sample 0 to its end
	b2 := pad(0x60, 0x8C, 0x08, 0x18, 0x81, 0x70, 0x1A)
	c2 := pad(0x61, 0x80, 0x81, 0x40, 0x42)
	return flsModule(3, []byte{2, 1}, [][3][]byte{{a1, b1, c1}, {a2, b2, c2}}, ornament, [2][]byte{plain, looped})
}

// A note past B-7 with its ornament is B-7 (#5F: Sound Tracker's last period, #0F), as in Ay_Emul: note #50 and the
// ornament's #30 on a sample of no shift.
func TestKitFlsTop(tt *testing.T) {
	tt.Parallel()
	var rows []byte
	for range 32 {
		rows = append(rows, 15, 0x80, 0) // volume 15, no noise, the tone unshifted
	}
	m := flsModule(1, []byte{1}, [][3][]byte{{{0x61, 0x71, 0x50, 0xFF}, {0x80}, {0x80}}}, bytes.Repeat([]byte{0x30}, 32),
		[2][]byte{rows, rows})
	got := testkit.MusicPlayed(tt, "fls.sym", "SONG.FLS", m, 3, "SYS/QC/PLUGINS/FLS", testkit.Plugin(tt, "FLS"))
	assert.Equal(tt, []byte{0x0F, 0, 15}, []byte{got[1].Regs[0], got[1].Regs[1], got[1].Regs[8]}, "tone A, volume A")
}
