// Fuxoft AY Language modules and their expected AY frames, format labels and rejected input.
package playfxm

import (
	"encoding/binary"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// fxmFile is an .fxm file: "FXSM", the module's address, the module.
func fxmFile(at int, module []byte) []byte {
	return slices.Concat([]byte("FXSM"), binary.LittleEndian.AppendUint16(nil, uint16(at)), module)
}

// played is the .fxm file played by the plugin for n quarks (SONG.FXM on a card).
func played(tt *testing.T, file []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playfxm.sym", "SONG.FXM", file, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
}

// fxmMade is an .fxm file made here, the module at #9200: each command of the rows but #8C (the original calls the
// code at its address) in its channels: the jump, the call and its return, the loop (3 times), the noise and its
// addition, the mixer's byte, the ornament, the sample, the transposition and its addition, the sample going on across
// notes and from its start again, rests; samples of volumes for quarks, of one quark's volumes (+#32), looping by
// their jumps; ornaments of the tone's additions, of the note's steps (#82, then #83 back to the tone's), of the
// mixer's bits flipped (#84).
func fxmMade() []byte {
	const at = 0x9200
	var m []byte
	labels := map[string]int{}
	refs := map[int]string{}
	label := func(name string) { labels[name] = at + len(m) }
	b := func(bytes ...byte) { m = append(m, bytes...) }
	w := func(name string) { refs[len(m)] = name; m = append(m, 0, 0) }
	w("a")
	w("b")
	w("c")
	label("a")
	b(0x87)
	w("s1")
	b(0x86)
	w("o1")
	b(0x85, 0x00, 0x84, 5)
	label("a loop")
	b(40, 2, 44, 1, 0x82, 3, 47, 1, 0x8D, 3, 49, 1, 0x83)
	b(0x81)
	w("sub")
	b(0x88, 2, 40, 2, 0x8E, 0xFF, 52, 2, 0, 2, 0x88, 0)
	b(0x80)
	w("a loop")
	label("sub")
	b(0x86)
	w("o2")
	b(36, 3, 0x8A, 38, 2, 40, 2, 0x8B, 41, 2, 0x86)
	w("o1")
	b(0x89)
	label("b")
	b(0x87)
	w("s2")
	b(0x86)
	w("o3")
	b(0x85, 0x08, 24, 3, 0, 1, 31, 2, 0x84, 12, 28, 4, 0x80)
	w("b")
	label("c")
	b(0x87)
	w("s3")
	b(0x86)
	w("o1")
	b(0x85, 0x09, 0x88, 12, 30, 8, 33, 8, 0x8E, 0xF4, 45, 4, 0x85, 0x01, 33, 6)
	b(0x80)
	w("c")
	label("s1")
	b(15, 2, 13, 2, 11, 3, 0x32+9, 0x32+7)
	label("s1 loop")
	b(6, 4, 5, 4, 0x80)
	w("s1 loop")
	label("s2")
	b(0x32+12, 0x32+10, 0x32+14, 0x80)
	w("s2")
	label("s3")
	b(12, 50, 0x80)
	w("s3")
	label("o1")
	b(0, 2, 0xFE, 0x80)
	w("o1")
	label("o2")
	b(0x82, 0, 4, 3, 0x83)
	label("o2 loop")
	b(1, 0xFF, 0x80)
	w("o2 loop")
	label("o3")
	b(0x84, 0, 0x84, 0, 0x80)
	w("o3")
	for i, name := range refs {
		binary.LittleEndian.PutUint16(m[i:], uint16(labels[name]))
	}
	return fxmFile(at, m)
}

// Compare the AY frames of the made and past-module fixtures in testdata.
func TestKitFxmGolden(tt *testing.T) {
	tt.Parallel()
	made := fxmMade()
	testkit.Golden(tt, "testdata/made.txt", played(tt, made, 600))
	testkit.GoldenFile(tt, "testdata/made.fxm", made)
	past, last, steps := pastModules()
	testkit.GoldenFile(tt, "testdata/past.fxm", past)
	testkit.GoldenFile(tt, "testdata/last.fxm", last)
	testkit.GoldenFile(tt, "testdata/steps.fxm", steps)
}

// Enter on a module: line 22 "FXM   : " and the file's long name (the module has none), its 8.3 name with no long one
// (the file's block in IX after the module's check); a key back to the panels as they were.
func TestKitFxm(tt *testing.T) {
	m := fxmMade()
	line22, _ := testkit.Shown(tt, "playfxm.sym", testkit.Long{Path: "TUNE.FXM", Name: "A tune.fxm"}, m, 20,
		"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
	assert.True(tt, strings.HasPrefix(line22, "FXM   : A tune.fxm"), "line 22: %q", line22)
	line22, _ = testkit.Shown(tt, "playfxm.sym", "TUNE.FXM", m, 20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
	assert.Equal(tt, "FXM   : TUNE.FXM", strings.TrimRight(line22, " "), "line 22, the 8.3 name")
}

// b starts the module again as from the file: the noise 0 too (Fuxoft's init clears it), though the module set it
// (#84) before the key. No position bar on line 21 (the module has no positions): its pixel line empty.
func TestKitFxmRestart(tt *testing.T) {
	m := []byte{
		0x0C, 0xC0, 0x1D, 0xC0, 0x1D, 0xC0, // #C006: A at #C00C, B and C at #C01D
		0x87, 0x23, 0xC0, // #C00C: sample #C023
		0x85, 0x00, // the mixer 0: the tone and the noise
		0x01, 0x0A, // note 1, 10 quarks
		0x84, 0x1F, // #C013: the noise 31
		0x01, 0x0A, // #C015: note 1, 10 quarks
		0x80, 0x15, 0xC0, // back to #C015
		0x00, 0x00, 0x00,
		0x00, 0xFF, 0x80, 0x1D, 0xC0, 0x00, // #C01D: B and C resting
		0x0F, 0xFF, 0x80, 0x23, 0xC0, // #C023: the sample
	}
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.FXM", fxmFile(0xC006, m), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM",
		testkit.Plugin(tt, "PLAYFXM"))
	frame := testkit.Sym(tt, "playfxm.sym", "fxm.playFrame")
	var regs [][14]byte
	var bar []byte
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		regs = append(regs, [14]byte(h.M.AY[0].Regs[:14]))
		switch len(regs) {
		case 100:
			bar = h.M.Bytes(0x51BA, 6) // line 21's second pixel line, cells 26..31
			h.Key('b')
		case 140:
			h.Key('x')
		}
	}
	assert.NoError(tt, h.Run(400))
	require.GreaterOrEqual(tt, len(regs), 140)
	assert.Equal(tt, byte(31), regs[99][6], "the noise before b")
	assert.Equal(tt, make([]byte, 6), bar, "no position bar")
	for k := range 30 {
		assert.Equal(tt, regs[k], regs[100+k], "frame %d from the start and after b", k)
	}
}

// fxmModule is an .fxm file made here (the module at #8000): a sample of volume 15 (2 quarks, again), an ornament (its
// tone's addition 0; or with steps its note's steps, +1 a quark), channel A's rows (after the sample's and the
// ornament's commands; again), B and C resting.
func fxmModule(steps bool, rows ...byte) []byte {
	const at = 0x8000
	word := func(v int) []byte { return binary.LittleEndian.AppendUint16(nil, uint16(v)) }
	const sample, ornament, a = at + 6, at + 11, at + 16
	ornamentBytes := slices.Concat([]byte{0, 0x80}, word(ornament), []byte{0})
	if steps {
		ornamentBytes = slices.Concat([]byte{0x82, 1, 0x80}, word(ornament+1))
	}
	rowsA := slices.Concat([]byte{0x87}, word(sample), []byte{0x86}, word(ornament), rows, []byte{0x80}, word(a+6))
	b := a + len(rowsA)
	rest := func(at int) []byte {
		return slices.Concat([]byte{0x87}, word(sample), []byte{0, 50, 0x80}, word(at+3))
	}
	m := slices.Concat(word(a), word(b), word(b+8), []byte{15, 2, 0x80}, word(sample), ornamentBytes, rowsA, rest(b),
		rest(b+8))
	return fxmFile(at, m)
}

// pastModules is fxmModule's modules of notes past the periods: past's by the row's note (85) and the transposition
// (+10 on 80), last's the note 84 in their places, steps' by the ornament's steps (+1 a quark from 60).
func pastModules() (past, last, steps []byte) {
	return fxmModule(false, 85, 3, 0x7F, 3, 0x88, 10, 80, 3, 0x88, 0),
		fxmModule(false, 84, 3, 84, 3, 0x88, 10, 74, 3, 0x88, 0), fxmModule(true, 60, 100)
}

// A note past the periods (84; by the row's note, the transposition, the ornament's steps) plays the last (Fuxoft's
// player reads its own code there): as the note 84 by the rows.
func TestKitFxmPast(tt *testing.T) {
	tt.Parallel()
	const quarks = 60
	past, last, _ := pastModules()
	got, want := played(tt, past, quarks), played(tt, last, quarks)
	for k := range quarks + 1 {
		if !assert.Equal(tt, want[k].Regs, got[k].Regs, "frame %d: the registers", k) {
			break
		}
	}
}

// A file cut short is QC's though the window past it still holds it whole (QC's page as the whole file left it: QC
// loads a file alone): the channels' rows are checked against the file's length, not the window's (the cut here right
// at channel C's rows); a file of a byte or two too.
func TestKitFxmCut(tt *testing.T) {
	m := fxmMade()
	c := int(binary.LittleEndian.Uint16(m[10:])) - int(binary.LittleEndian.Uint16(m[4:])) + 6
	for _, n := range []int{1, 2, c} {
		testkit.DeclinedOver(tt, "SONG.FXM", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
	}
}

// A file that isn't an .fxm (no "FXSM", a channel's rows outside the file's window) the plugin leaves to QC at once,
// no AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were: Enter on a file
// no viewer knows).
func TestKitFxmNotMine(tt *testing.T) {
	m := fxmMade()
	far := slices.Clone(m)
	binary.LittleEndian.PutUint16(far[10:], binary.LittleEndian.Uint16(m[4:])-0x100)
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"channel B's rows before the module", far, false},
	} {
		testkit.Declined(tt, "SONG.FXM", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
	}
}

// A damaged module whose jumps, calls or returns lead round with no note plays on and its view still ends.
func TestKitFxmRound(tt *testing.T) {
	const at = 0x9200
	word := func(v int) []byte { return binary.LittleEndian.AppendUint16(nil, uint16(v)) }
	module := func(rows ...byte) []byte { // the three channels at the rows given
		return fxmFile(at, slices.Concat(word(at+6), word(at+6), word(at+6), rows))
	}
	const row, tail = at + 6, at + 6 + 8 // past the rows of a note: its sample or ornament
	for _, c := range []struct {
		name string
		file []byte
	}{
		{"a jump", module(slices.Concat([]byte{0x80}, word(row))...)},
		{"a call", module(slices.Concat([]byte{0x81}, word(row))...)},
		{"a return", module(0x89, 0x89, 0x89, 0x89, 0x80, row&0xFF, row>>8)},
		{"a loop's end", module(0x83, 0x80, row&0xFF, row>>8)},
		{"a sample", module(slices.Concat([]byte{0x87}, word(tail), []byte{40, 9, 40, 9, 0},
			[]byte{15, 1, 0x80}, word(tail+2))...)},
		{"an ornament", module(slices.Concat([]byte{0x86}, word(tail), []byte{40, 9, 40, 9, 0}, []byte{0x80}, word(tail))...)},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.FXM", c.file, "SYS/QC/PLUGINS/MENU.INI",
				[]byte("PLAYFXM:fxm\r\n"), "SYS/QC/PLUGINS/PLAYFXM", testkit.Plugin(tt, "PLAYFXM"))
			require.NoError(tt, h.Run(100))
			for range 10 {
				if h.Reason >= 0 {
					break
				}
				h.Key(testkit.KeyEdit)
				require.NoError(tt, h.Run(50))
			}
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Empty(tt, h.Broken)
		})
	}
}
