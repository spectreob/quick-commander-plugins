// MYM tunes and their expected AY frames, format labels and error handling.
package playmym

import (
	"fmt"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// word is the little-endian bytes of v.
func word(v int) []byte { return []byte{byte(v), byte(v >> 8)} }

// mymBits is the register's bits in the rows, R0-R13.
var mymBits = [14]int{8, 4, 8, 4, 8, 4, 5, 8, 5, 5, 5, 8, 8, 8}

// mymWays is the ways mymTune packed the rows: a register unchanged all through a fragment, rows unchanged, values,
// references (a run of rows each), those at an offset not 0 (not exactly 128 rows back) and those reaching into the
// fragment before.
type mymWays struct {
	Same, Unchanged, Values, Again, AgainOffset, AgainBefore int
}

// mymTune is an MYM file of the rows, as player.asm's header has the format: the rows' count, then the fragments,
// the last one's rest the last row again (played too); a fragment's register unchanged all through, else each row as
// costs fewest bits: unchanged, its value, or the longest run of the 128 rows before taken again (sixteen bits); if
// plain, every row's value written (a long file of few changes). The rows come out as played the first time; at the
// loop the first fragment's references into the one before and its unchanged rows take the last fragment's rows and
// values in place of the start's zeroes.
func mymTune(rows [][14]byte, plain bool) ([]byte, mymWays) {
	var (
		ways    mymWays
		current [14]byte      // each register's value
		before  [14][128]byte // the fragment before's rows (zeroes at the start)
	)
	file, bit := word(len(rows)), 16
	put := func(v, n int) {
		for i := n - 1; i >= 0; i-- {
			if bit%8 == 0 {
				file = append(file, 0)
			}
			if v>>i&1 != 0 {
				file[len(file)-1] |= 0x80 >> (bit % 8)
			}
			bit++
		}
	}
	padded := slices.Clone(rows)
	for len(padded)%128 != 0 {
		padded = append(padded, rows[len(rows)-1])
	}
	for f := 0; f < len(padded); f += 128 {
		for r, w := range mymBits {
			var v [128]byte
			for i := range v {
				v[i] = padded[f+i][r]
				if int(v[i])>>w != 0 {
					panic(fmt.Sprintf("row %d: R%d %#x past its %d bits", f+i, r, v[i], w))
				}
			}
			at := func(s int) byte { // the row s of this fragment's (before it: negative)
				if s < 0 {
					return before[r][128+s]
				}
				return v[s]
			}
			if !plain && v == [128]byte(slices.Repeat([]byte{current[r]}, 128)) {
				put(0, 1)
				ways.Same++
				before[r] = v
				continue
			}
			put(1, 1)
			for i := 0; i < 128; {
				run, offset := 0, 0
				for o := range 128 {
					n := 0
					for i+n < 128 && at(i-128+o+n) == v[i+n] {
						n++
					}
					if n > run {
						run, offset = n, o
					}
				}
				cost, last := 0, current[r] // the run's rows packed one by one
				for _, x := range v[i : i+run] {
					if cost++; x != last {
						cost += 1 + w
					}
					last = x
				}
				switch {
				case !plain && run > 1 && cost > 16:
					put(0b10, 2)
					put(offset, 7)
					put(run-1, 7)
					ways.Again++
					if offset != 0 {
						ways.AgainOffset++
					}
					if i-128+offset < 0 {
						ways.AgainBefore++
					}
					i += run
				case !plain && v[i] == current[r]:
					put(0, 1)
					ways.Unchanged++
					i++
				default:
					put(0b11, 2)
					put(int(v[i]), w)
					ways.Values++
					i++
				}
				current[r] = v[i-1]
			}
			before[r] = v
		}
	}
	return file, ways
}

// madeRows is a tune of 300 rows (three fragments, the last one's 44 rows and 84 of its last row again), every
// register in it: on A an arpeggio of three (a reference 3 rows back) of a note each 32 rows, decaying (each 32 rows
// the same); on B the envelope's bass (R13 written at each of its notes, else #FF), the second fragment's as the
// first's (references exactly 128 rows back); C noise drums each 8 rows, a melody on C's tone past the first fragment
// (R4 and R5 none in it: unchanged all through); R12 none (0) all through.
func madeRows() [][14]byte {
	notes := []int{0x358, 0x2F6, 0x2A0, 0x27C}
	bass := []int{0x6B0, 0x6B0, 0x5F2, 0x5F2, 0x500, 0x54C, 0x4F8, 0x4F8}
	melody := []int{0x1AC, 0x17D, 0x153, 0x140, 0x11D, 0x140, 0x153, 0x17D}
	rows := make([][14]byte, 300)
	seed := 1
	for t := range rows {
		r := &rows[t]
		a := notes[t/32%4] >> (t % 3)
		r[0], r[1] = byte(a), byte(a>>8)
		r[8] = byte(15 - t%32/4)
		b := bass[t%128/16]
		if t >= 256 {
			b = bass[t%128/16] * 3 / 4
		}
		r[2], r[3] = byte(b), byte(b>>8)
		r[9] = 16
		r[11] = byte(b >> 4)
		r[13] = 0xFF
		if t%16 == 0 {
			r[13] = 0x0A
		}
		seed = (seed*75 + 74) % 65537
		r[6] = byte(seed % 32)
		r[7] = 0x3C // A and B tones, C's noise in a drum
		if t >= 128 {
			c := melody[t/8%8]
			r[4], r[5] = byte(c), byte(c>>8)
			r[7] = 0x38
			r[10] = 10
		}
		switch t % 8 {
		case 0, 1:
			r[7] &^= 0x20
			r[10] = byte(15 - t%8*3)
		}
	}
	return rows
}

// longRows is a tune of 1200 rows (packed plain: past 16K) of a few changes: a note on A each 8 rows, B's volume each
// 64, the envelope's period and shape (C on it) each 96; a 16K read wrong garbles the bits.
func longRows() [][14]byte {
	rows := make([][14]byte, 1200)
	seed := 7
	for t := range rows {
		r := &rows[t]
		if t%8 == 0 {
			seed = (seed*75 + 74) % 65537
		}
		a := 0x100 + seed%0x300
		r[0], r[1] = byte(a), byte(a>>8)
		r[2], r[3] = 0x50, 0x02
		r[4], r[5] = 0x40, 0x01
		r[7] = 0x38
		r[8] = 13
		r[9] = byte(t / 64 % 16)
		r[10] = 16
		r[11] = byte(t / 96)
		r[13] = 0xFF
		if t%96 == 0 {
			r[13] = byte(8 + t/96%8)
		}
	}
	return rows
}

// madeTunes is the tunes made by mymTune: the fragments of madeRows and the long tune, by their names.
func madeTunes() map[string][]byte {
	fragments, _ := mymTune(madeRows(), false)
	long, _ := mymTune(longRows(), true)
	return map[string][]byte{"made fragments": fragments, "made long": long}
}

// reads is the FnRead calls the plugin makes while it plays the tune for n quarks on the machine c (past its start).
func reads(tt *testing.T, c testkit.Clone, tune []byte, n int) int {
	tt.Helper()
	h := testkit.Start(tt, c, false, "SONG.MYM", tune, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	frame := testkit.Sym(tt, "playmym.sym", "mym.playFrame")
	frames, calls := 0, 0
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == frame:
			if frames++; frames == n+1 {
				h.Key('x')
			}
		case pc == testkit.Call && frames > 0 && h.M.State().AF>>8 == testkit.FnRead:
			calls++
		}
	}
	require.NoError(tt, h.Run(n+100))
	require.Equal(tt, n+1, frames, "%s: still playing", c.Name)
	require.Equal(tt, testkit.ReasonEnd, h.Reason, c.Name)
	return calls
}

// The two ways of a tune past 16K: on a 128K its 16Ks read as the playing comes to them (the made long tune: its
// second as the playing reaches it, its first again at its loop, 1280 quarks), on a Pentagon 512 none read while it
// plays (in the pages from the start).
func TestKitMymReads(tt *testing.T) {
	tt.Parallel()
	made := madeTunes()["made long"]
	assert.Equal(tt, 2, reads(tt, testkit.Spectrum128, made, 1280+128), "128K, the made long tune: 16K at a time")
	assert.Zero(tt, reads(tt, testkit.Pentagon512, made, 1280+128), "Pentagon 512, the made long tune: the pages")
}

// Enter on a tune (a made one): line 22 "MYM   : " and the file's long name (the tune has none); a key back to the
// panels as they were.
func TestKitMym(tt *testing.T) {
	m := madeTunes()["made fragments"]
	line22, _ := testkit.Shown(tt, "playmym.sym", testkit.Long{Path: "TUNE.MYM", Name: "A tune.mym"}, m, 20,
		"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	assert.True(tt, strings.HasPrefix(line22, "MYM   : A tune.mym"), "line 22: %q", line22)
}

// The made tunes played (no reference player needed): the rows as given the first time through, then each frame as
// testdata/<name>.txt has it past the loop (the last fragment whole, then the first again: its references into the
// one before and its unchanged rows the last fragment's); the fragments' tune packed every way. The tunes kept beside
// (testdata/<name>.mym).
func TestKitMymGolden(tt *testing.T) {
	tt.Parallel()
	fragments, ways := mymTune(madeRows(), false)
	tt.Logf("the fragments' tune: %d bytes, %+v", len(fragments), ways)
	assert.Positive(tt, ways.Same, "a register unchanged all through")
	assert.Positive(tt, ways.Unchanged, "rows unchanged")
	assert.Positive(tt, ways.Values, "values")
	assert.Positive(tt, ways.Again-ways.AgainOffset, "references exactly 128 rows back")
	assert.Positive(tt, ways.AgainOffset, "references at an offset")
	long, _ := mymTune(longRows(), true)
	assert.Greater(tt, len(long), 0x4000, "the long tune past 16K")
	for _, t := range []struct {
		name string
		rows [][14]byte
		tune []byte
	}{{"fragments", madeRows(), fragments}, {"long", longRows(), long}} {
		played := (len(t.rows) + 127) / 128 * 128
		frames := testkit.MusicPlayed(tt, "playmym.sym", "SONG.MYM", t.tune, played+128, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM",
			testkit.Plugin(tt, "PLAYMYM"))
		for k := 1; k <= played; k++ {
			row := t.rows[min(k, len(t.rows))-1]
			f := frames[k]
			if !assert.Equal(tt, row[:13], f.Regs[:13], "%s frame %d: R0-R12", t.name, k) ||
				!assert.Equal(tt, row[13] != 0xFF, f.Shape, "%s frame %d: R13 written", t.name, k) ||
				f.Shape && !assert.Equal(tt, row[13], f.Regs[13], "%s frame %d: R13", t.name, k) {
				break
			}
		}
		testkit.Golden(tt, "testdata/"+t.name+".txt", frames)
		testkit.GoldenFile(tt, "testdata/"+t.name+".mym", t.tune)
	}
}

// R13's bit 7 (a YM dump's #8A, #C0: the AY keeps the low 4 bits) is a shape as its low bits, written as the tune
// of them alone plays (OutputChip takes #80 on for none: MYMPlay writes all but #FF); #FF none.
func TestKitMymShapeHigh(tt *testing.T) {
	tt.Parallel()
	high := madeRows()
	for t := range high {
		if high[t][13] != 0xFF {
			high[t][13] |= 0x80
		}
	}
	plain, _ := mymTune(madeRows(), false)
	tune, _ := mymTune(high, false)
	want := testkit.MusicPlayed(tt, "playmym.sym", "SONG.MYM", plain, 300, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	got := testkit.MusicPlayed(tt, "playmym.sym", "SONG.MYM", tune, 300, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	shapes := 0
	for k := 1; k <= 300; k++ {
		if want[k].Shape {
			shapes++
		}
		if !assert.Equal(tt, want[k].Shape, got[k].Shape, "frame %d: R13 written", k) ||
			!assert.Equal(tt, want[k].Regs, got[k].Regs, "frame %d", k) {
			break
		}
	}
	assert.Positive(tt, shapes)
}

// A file of no rows, or too short for its rows, the plugin leaves to QC at once, no AY written (Enter on a file no
// viewer knows: the panels as they were); one past 64K (no MYM's) it refuses, its error shown.
func TestKitMymNotMine(tt *testing.T) {
	long := slices.Concat([]byte{0x10, 0x27}, make([]byte, 0x10000))
	testkit.Declined(tt, "SONG.MYM", make([]byte, 100), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	// too short for its rows (14 bits a fragment at least), the whole tune past it in the window (QC's page as it was)
	tune, _ := mymTune(madeRows(), false)
	least := 2 + (14*3+7)/8 // 300 rows: 3 fragments
	for _, n := range []int{1, 2, least - 1} {
		testkit.DeclinedOver(tt, "SONG.MYM", tune[:n], tune, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	}
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", long, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	require.NoError(tt, h.Run(10))
	assert.Equal(tt, testkit.ReasonError, h.Reason, "too long")
	assert.Equal(tt, "Too long for an MYM tune", h.ErrorText)
	assert.Empty(tt, h.M.AY[0].Writes, "no AY")
}

// With the looping off the tune ends at its loop point, the next file (plugin.ReasonNext): its fragments played whole
// (a tune of one fragment, 128 rows or fewer, too: its next unpack marks the loop before it's played), the position
// bar's count back at 0 there with the looping on.
func TestKitMymEnd(tt *testing.T) {
	for _, n := range []int{100, 128, 129, 300} {
		tune, _ := mymTune(madeRows()[:n], false)
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", tune, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM",
			testkit.Plugin(tt, "PLAYMYM"))
		h.Music = testkit.MusicNoLoop
		require.NoError(tt, h.Run(1500))
		assert.Equal(tt, testkit.ReasonNext, h.Reason, "%d rows: the next file", n)
		fragments := (n + 127) / 128
		assert.InDelta(tt, 128*fragments, h.M.Frame, 12, "%d rows: the frames played", n)
	}
	tune, _ := mymTune(madeRows()[:100], false)
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", tune, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	positions := 0
	frame, position := testkit.Sym(tt, "playmym.sym", "mym.playFrame"), testkit.Sym(tt, "playmym.sym", "mym.CurrentPosition")
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			positions = max(positions, int(h.M.Peek(position)))
			if h.M.Frame > 1200 {
				h.Key('x')
			}
		}
	}
	require.NoError(tt, h.Run(1500))
	assert.Zero(tt, positions, "100 rows looping: the position 0 all through")
}

// A tune of 65409 rows and more ends too: the rows counted a fragment (128) at a time pass 65535 there, and the end is
// that, not a count below the rows'. The count is set near its end once the tune plays (its fragments all alike: every
// register unchanged), so that the end comes in a few fragments.
func TestKitMymEndPastWord(tt *testing.T) {
	unpacked, frame := testkit.Sym(tt, "playmym.sym", "mym.unpacked"), testkit.Sym(tt, "playmym.sym", "mym.playFrame")
	for _, n := range []int{65409, 65535} {
		tune, _ := mymTune(make([][14]byte, n), false)
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", tune, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM",
			testkit.Plugin(tt, "PLAYMYM"))
		h.Music = testkit.MusicNoLoop
		set := false
		h.M.Trace = func(pc uint16) {
			if pc == frame && !set {
				set = true
				h.M.Poke(unpacked, 0x00)
				h.M.Poke(unpacked+1, 0xFF) // 510 fragments counted: 65280 rows
			}
		}
		require.NoError(tt, h.Run(1500))
		assert.True(tt, set, "%d rows: played", n)
		assert.Equal(tt, testkit.ReasonNext, h.Reason, "%d rows: the next file", n)
	}
}

// On a 128K the tune's 16Ks read as the playing comes to them: the AY silent while one is read (no chord held through
// the read: a drive's read takes seconds), the music on after it; a read failing (the medium, a drive's Abort) ends
// the plugin with QC's text of the error (ReasonError, no text of its own), not playing the old 16K's bits on. The
// start reads two 16Ks (the second, a check, then the first, played from).
func TestKitMymStreamRead(tt *testing.T) {
	tt.Parallel()
	made := madeTunes()["made long"]
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", made, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	frame := testkit.Sym(tt, "playmym.sym", "mym.playFrame")
	frames, calls, starts := 0, 0, 0
	var volumes [][3]byte
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == frame:
			if frames++; frames == 1280+128+1 {
				h.Key('x')
			}
		case pc == testkit.Call && h.M.State().AF>>8 == testkit.FnRead && frames == 0:
			starts++
		case pc == testkit.Call && h.M.State().AF>>8 == testkit.FnRead:
			calls++
			r := h.M.AY[0].Regs
			volumes = append(volumes, [3]byte{r[8], r[9], r[10]})
		}
	}
	require.NoError(tt, h.Run(1280+128+100))
	assert.Equal(tt, 2, starts, "the start's reads: the second 16K, the first back (kept for Init)")
	require.Equal(tt, 2, calls, "the reads")
	for i, v := range volumes {
		assert.Equal(tt, [3]byte{}, v, "read %d: the AY silent", i+1)
	}
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)

	h = testkit.Start(tt, testkit.Spectrum128, false, "SONG.MYM", made, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM"))
	h.ReadFails = 3 // the start's two (the second 16K, the first again), then the one past the first 16K
	require.NoError(tt, h.Run(3000))
	assert.Equal(tt, testkit.ReasonError, h.Reason, "the read failed while it played")
	assert.Greater(tt, h.M.Frame, 900, "it played up to the read")
	assert.Empty(tt, h.ErrorText, "QC's text")
}

// A tune past 16K in the plugin's pages (ReasonAs's data: an unpacker's) on a Pentagon 512: played as the same file
// read by FnRead, frame by frame (its 16Ks where they lie, no reading).
func TestKitMymInPages(tt *testing.T) {
	tt.Parallel()
	long := madeTunes()["made long"]
	require.Greater(tt, len(long), 0x4000)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYMYM:mym\r\n"), "SYS/QC/PLUGINS/PLAYMYM", testkit.Plugin(tt, "PLAYMYM")}
	const n = 1280 + 128
	want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playmym.sym", "SONG.MYM", long, n, files...)
	got := testkit.MusicPlayedInPages(tt, testkit.Pentagon512, true, "playmym.sym", "SONG.MYM", long, n, files...)
	for k := 1; k <= n; k++ {
		if !assert.Equal(tt, want[0][k].Regs, got[0][k].Regs, "frame %d", k) {
			break
		}
	}
}
