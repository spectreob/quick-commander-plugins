// Fast Tracker modules against reference AY frames, including format labels and rejected input.
package playftc

import (
	"encoding/binary"
	"fmt"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// moduleAt is the module's place in Fast Tracker's compiled modules, past their player at #C000: the module made here
// has its words that place's addresses (addressed), as the player leaves them.
const moduleAt = 0xCB65

// addressed is the module with its words the addresses of its place at (as Fast Tracker's player leaves them): the
// samples', the ornaments', the patterns' table's.
func addressed(m []byte, at int) []byte {
	out := slices.Clone(m)
	move := func(i int) { binary.LittleEndian.PutUint16(out[i:], binary.LittleEndian.Uint16(m[i:])+uint16(at)) }
	for i := 0x52; i < 0xD4; i += 2 {
		move(i)
	}
	patterns := 0
	for i := 0xD4; m[i] != 0xFF; i += 2 {
		patterns = max(patterns, int(m[i])+1)
	}
	table := int(binary.LittleEndian.Uint16(m[0x4B:]))
	for i := range 3 * patterns {
		move(table + 2*i)
	}
	return out
}

// slots is the rows a channel's rows take: each one and the rows it skips (#40-#5F, its end).
func slots(rows [][]byte) int {
	n := 0
	for _, r := range rows {
		n++
		if last := r[len(r)-1]; last >= 0x40 && last < 0x60 {
			n += int(last) - 0x40
		}
	}
	return n
}

// synthetic is a module made for what few tunes have: the transposition (+5, -3), the default sample and ornament
// (the samples' table and ornament 0's header as their rows), the ornaments' sums, the noise (#EF), the volume's slide
// to its ends, the envelope's sums both ways, notes past the periods (the zeroes, the volumes' table, past 127), the
// patterns 43 and 64 (x6 in bytes: 64 the table's +128, channels B and C of pattern 21 and A of 22); delay 3, 16 rows
// a pattern, positions 0, 1, 43, 64 looping to the second, 4K (the default sample's rows in it).
func synthetic(tt *testing.T) []byte {
	tt.Helper()
	patterns := [2][3][][]byte{{
		{ // no sample, no ornament before the first note
			{0x60 + 40}, {0x42}, {0x01, 0xCD, 0x2F, 0xEF, 0x05, 0x31, 0x00, 0x04, 0x60 + 50}, {0x3F, 0x60 + 51},
			{0xED, 0x10, 0x00, 0x60 + 52}, {0xEE, 0x08, 0x60 + 60}, {0xEE, 0x04, 0x60 + 45}, {0x30},
			{0xF0, 0x04, 0x60 + 47}, {0xF0, 0x03, 0x3E, 0x34, 0x12, 0x60 + 95}, {0xCC, 0x60 + 20}, {0x42},
		},
		{{0x02, 0xCE, 0x28, 0x60 + 30}, {0x4E}},
		{{0x03, 0xCC, 0x2C, 0x60 + 10}, {0x46}, {0x33, 0x80, 0x00, 0x60 + 12}, {0x45}, {0x60 + 13}},
	}, {
		{{0x00, 0xCD, 0x2F, 0x60 + 30}, {0x4E}},
		{{0x03, 0xCF, 0x2D, 0x60 + 70}, {0x4E}},
		{{0x02, 0xCE, 0x29, 0xEF, 0x1F, 0x60}, {0x4E}},
	}}
	samples := [][]byte{
		{0, 0, 3, 0x40, 0x10, 0x00, 0x0F, 0, 0x05, 0x20, 0x00, 0x0E, 0, 0x85, 0xFF, 0x8F, 0x8D, 0x01,
			0xC0, 0x00, 0x40, 0x4C, 0xFF},
		{0, 1, 2, 0x00, 0x00, 0x00, 0xCF, 0x10, 0x41, 0x01, 0x80, 0xC8, 0xF0, 0x02, 0x00, 0x00, 0x4A, 0x05},
		{0, 0, 19},
		{0, 0, 1, 0x00, 0x00, 0x00, 0x3A, 0, 0x00, 0x00, 0x00, 0x31, 0},
	}
	for i := range 20 { // the volume up past its end, then down twice at volume 0
		b3 := byte(0x25)
		if i >= 18 {
			b3 = 0x30
		}
		samples[2] = append(samples[2], byte(i), byte(i*7), 0, b3, 0)
	}
	ornaments := [][]byte{
		{0x4C, 0, 1, 0x00, 0x0C, 0x00, 0x00}, // its first byte the default's noise
		{0, 0, 3, 0x40, 0x01, 0x85, 0x00, 0x00, 0x0C, 0xC0, 0xFF},
		{0, 0, 0, 0x00, 0x40},
		{0, 0, 1, 0x40, 0x20, 0x00, 0x00},
	}
	positions := []byte{0, 0, 1, 5, 43, 0xFD, 64, 0}
	m := []byte(fmt.Sprintf("Module: %-42s;Fast Tracker v1.00", "SYNTHETIC BY QC'S TEST"))
	m = append(m, 3, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
	m = append(m, make([]byte, 0xD4-len(m))...)
	m = append(append(m, positions...), 0xFF)
	put := func(at, v int) { binary.LittleEndian.PutUint16(m[at:], uint16(v)) }
	put(0x4B, len(m))
	table := len(m)
	m = append(m, make([]byte, 65*6)...)
	m = append(m, 0xFF, 0xFF)
	var rows [2][3]int
	for p, pattern := range patterns {
		for ch, r := range pattern {
			require.Equal(tt, 16, slots(r), "pattern %d channel %d: its rows", p, ch)
			rows[p][ch] = len(m)
			m = append(append(m, slices.Concat(r...)...), 0xFF) // A's end (B's and C's: the rows' end)
		}
	}
	for p := range 65 {
		for ch := range 3 {
			put(table+6*p+2*ch, rows[min(p, 1)][ch])
		}
	}
	for k, sm := range samples {
		put(0x52+2*k, len(m))
		m = append(m, sm...)
	}
	for k, o := range ornaments {
		put(0x92+2*k, len(m))
		m = append(m, o...)
	}
	return append(m, make([]byte, 4096-len(m))...)
}

// played is the module played by the plugin for n quarks (SONG.FTC on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playftc.sym", "SONG.FTC", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFTC:ftc\r\n"), "SYS/QC/PLUGINS/PLAYFTC", testkit.Plugin(tt, "PLAYFTC"))
}

// Compare the AY frames of testdata/synthetic.ftc with testdata/synthetic.txt.
func TestKitFtcGolden(tt *testing.T) {
	tt.Parallel()
	m := addressed(synthetic(tt), moduleAt)
	testkit.GoldenFile(tt, "testdata/synthetic.ftc", m)
	testkit.Golden(tt, "testdata/synthetic.txt", played(tt, m, 600))
}

// A module whose pattern 0 no position plays, its words addresses (the player's init adds the module's place to every
// word: pattern 0's the place itself) plays as the module whose pattern 0's words are its rows' (the displacement
// from the lowest of the positions' patterns' words, right past the table, not from the table's first), frame by frame.
func TestKitFtcPatternUnused(tt *testing.T) {
	tt.Parallel()
	m := synthetic(tt)
	table := int(binary.LittleEndian.Uint16(m[0x4B:]))
	copy(m[table+6*2:table+6*3], m[table:table+6]) // pattern 2 the old 0's rows
	m[0xD4] = 2
	unused := slices.Clone(m)
	for p := range 65 {
		if !slices.Contains([]int{1, 2, 21, 22, 43, 64}, p) { // 64's words: 21's B and C, 22's A (x6 in a byte)
			clear(unused[table+6*p : table+6*p+6])
		}
	}
	const n = 300
	want, got := played(tt, addressed(m, moduleAt), n), played(tt, addressed(unused, moduleAt), n)
	for k := range n + 1 {
		if !assert.Equal(tt, want[k].Regs, got[k].Regs, "frame %d", k) {
			break
		}
	}
	assert.NotZero(tt, want[n].Regs[8]|want[n].Regs[9]|want[n].Regs[10], "it plays")
}

// Enter on a module: line 22 "FTC   : " and its name; a name of spaces: the file's long name; a key back to the
// panels as they were.
func TestKitFtc(tt *testing.T) {
	named, blank := synthetic(tt), synthetic(tt)
	copy(blank[8:50], strings.Repeat(" ", 42))
	for _, c := range []struct {
		module       []byte
		long, line22 string
	}{
		{named, "Named tune.ftc", "FTC   : " + strings.TrimRight(string(named[8:50]), " ")},
		{blank, "A tune.ftc", "FTC   : A tune.ftc"},
	} {
		line22, _ := testkit.Shown(tt, "playftc.sym", testkit.Long{Path: "TUNE.FTC", Name: c.long}, c.module,
			20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFTC:ftc\r\n"), "SYS/QC/PLUGINS/PLAYFTC", testkit.Plugin(tt, "PLAYFTC"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
	}
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its positions' end and the highest pattern's entry in the patterns' table are checked
// against the file's length, not the window's (the cut here right at that entry's last byte); a file of a byte or two
// too.
func TestKitFtcCut(tt *testing.T) {
	m := synthetic(tt)
	highest := 0
	for at := 0xD4; m[at] != 0xFF; at += 2 {
		highest = max(highest, int(m[at]))
	}
	entryEnd := int(binary.LittleEndian.Uint16(m[0x4B:])) + 6*highest + 5
	for _, n := range []int{1, 2, entryEnd} {
		testkit.DeclinedOver(tt, "SONG.FTC", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFTC:ftc\r\n"), "SYS/QC/PLUGINS/PLAYFTC", testkit.Plugin(tt, "PLAYFTC"))
	}
}

// A file that isn't Fast Tracker's (its positions without #FF in 128, the loop past them, its patterns' table among
// them) the plugin leaves to QC at once, no AY written: a text to QC's text viewer, another file to nothing (back in
// the panels as they were: Enter on a file no viewer knows).
func TestKitFtcNotMine(tt *testing.T) {
	m := synthetic(tt)
	positions := slices.Index(m[0xD4:], 0xFF) / 2
	loopPast := slices.Clone(m)
	loopPast[0x46] = byte(positions)
	tableIn := slices.Clone(m)
	binary.LittleEndian.PutUint16(tableIn[0x4B:], uint16(0xD4+2*positions))
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"the loop past", loopPast, false},
		{"the table in the positions", tableIn, false},
	} {
		testkit.Declined(tt, "SONG.FTC", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYFTC:ftc\r\n"), "SYS/QC/PLUGINS/PLAYFTC", testkit.Plugin(tt, "PLAYFTC"))
	}
}
