// Global Tracker modules and their expected AY frames, format labels and rejected input.
package playgtr

import (
	"encoding/binary"
	"fmt"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// gtrSample is a sample of a module made here: its loop's row and its rows (the volume, the flags: bits 0-4 the
// noise, 5 no tone, 6 no noise, 7 the envelope; the tone's addition).
type gtrSample struct {
	loop int
	rows [][3]int
}

// gtrOrnament is an ornament of a module made here: its loop's place and the notes' additions.
type gtrOrnament struct {
	loop      int
	additions []int
}

// gtrModule is a Global Tracker module made here: the delay, the version byte (#10: 1.0), the address it is saved
// for, the samples (#60 on), the ornaments (#70 on), the patterns (the rows of channels A, B and C; A's ending with
// #FF), the positions (the patterns' numbers) and the loop's; the tables' words past those given the first's.
func gtrModule(delay, version byte, address uint16, name string, samples []gtrSample, ornaments []gtrOrnament,
	patterns [][3][]byte, positions []byte, loop byte) []byte {
	b := make([]byte, 295)
	b[0] = delay
	copy(b[1:], "GTR")
	b[4] = version
	binary.LittleEndian.PutUint16(b[5:], address)
	copy(b[7:39], fmt.Sprintf("%-32s", name))
	b[293], b[294] = byte(len(positions)), loop
	for _, p := range positions {
		b = append(b, 6*p)
	}
	here := func(at int) { binary.LittleEndian.PutUint16(b[at:], address+uint16(len(b))) }
	table := func(at, words, given int, add func(i int)) {
		for i := range words {
			if i < given {
				here(at + 2*i)
				add(i)
			} else {
				copy(b[at+2*i:], b[at:at+2])
			}
		}
	}
	table(39, 15, len(samples), func(i int) {
		s := samples[i]
		b = append(b, byte(4*s.loop), byte(4*len(s.rows)))
		for _, r := range s.rows {
			b = append(b, byte(r[0]), byte(r[1]), byte(r[2]), byte(r[2]>>8))
		}
	})
	table(69, 16, len(ornaments), func(i int) {
		o := ornaments[i]
		b = append(b, byte(o.loop), byte(len(o.additions)))
		for _, a := range o.additions {
			b = append(b, byte(a))
		}
	})
	table(101, 32*3, 3*len(patterns), func(i int) { b = append(b, patterns[i/3][i%3]...) })
	return b
}

// gtrRows is the rows a channel's rows of a pattern last (newer: 1.1's, the sound off ending its row), A's to its #FF.
func gtrRows(rows []byte, newer bool) int {
	n, start := 0, true
	for at := 0; at < len(rows); at++ {
		c := rows[at]
		switch {
		case start && c == 0xFF:
			return n
		case c >= 0x80 && c < 0xC0:
			n += int(c - 0x80)
		case c >= 0xC0 && c < 0xD0:
			at++ // the period
		}
		if start = c < 0x60 || c >= 0xD0 && c < 0xE0 || newer && c == 0xE0; start {
			n++
		}
	}
	return n
}

// made is the modules made here, a 1.0 one and a 1.1 one (their channels' patterns of the same rows), by their names:
// samples of a tone falling to a held volume, a vibrato (the tone's additions up and down), a noise drum (no tone, the
// noise rising, then nothing), the tone and the noise both, the envelope (a tone with it, another with its additions,
// looped mid-sample), a long one looped mid-way; ornaments: none, an arpeggio, one looped from its third, one up to
// the note table's last (#5F from a note of #5C); skips, the envelope's shapes (0 too: none written) and periods in
// all channels (two in one row), the volume taken off (0 to 13), the sound off (1.0: a row's end after it; 1.1: its
// end), notes from the table's first to its last, positions repeated past the first, the loop at the second (1.0) and
// the first (1.1); 1.1's ornament turning the envelope off. 1.1's player takes the byte past a sample's number for the
// note: its module's samples come right before their rows' notes.
func made(tt *testing.T) map[string][]byte {
	tt.Helper()
	samples := []gtrSample{
		{3, [][3]int{{15, 0x40, 0}, {14, 0x40, 0}, {13, 0x40, 0}, {12, 0x40, 0}}},
		{0, [][3]int{{13, 0x40, 1}, {13, 0x40, 0}, {13, 0x40, -1}, {13, 0x40, 0}}},
		{4, [][3]int{{15, 0x25, 0}, {12, 0x28, 0}, {9, 0x2C, 0}, {6, 0x30, 0}, {0, 0x60, 0}}},
		{0, [][3]int{{14, 0x03, 2}, {12, 0x06, -2}}},
		{0, [][3]int{{15, 0xC0, 0}}},
		{5, [][3]int{{15, 0x40, 0}, {14, 0x40, 3}, {13, 0x40, 6}, {12, 0x40, 9}, {11, 0x40, 12}, {10, 0x40, 15},
			{9, 0x40, 12}, {8, 0x40, 9}}},
		{1, [][3]int{{15, 0xC0, 0}, {15, 0xC0, 0x20}, {15, 0xC0, -0x20}}},
	}
	ornaments := []gtrOrnament{
		{0, []int{0}},
		{0, []int{0, 4, 7}},
		{2, []int{12, 7, 3, 0}},
		{3, []int{0, 1, 2, 3}},
	}
	v10 := [][3][]byte{
		{
			{0x60, 0x71, 36, 0x81, 43, 0xF8, 36, 0xFC, 0xD0, 0xE0, 0xD0, 0x81, 0x65, 0x70, 48, 0xFF},
			{0x62, 0x70, 24, 0x63, 30, 0x83, 0x62, 24, 0x61, 0x72, 0xFD, 48, 0xD0},
			{0x64, 0x70, 0xCA, 0x20, 12, 0x81, 0xD0, 0xC8, 0x40, 0x60, 24, 0x64, 0xC0, 0x10, 12, 0xE0, 0xD0, 0x81, 0x66,
				0x73, 0x5C},
		},
		{
			{0x63, 0x72, 60, 0x84, 0x60, 0x70, 0x5F, 0x66, 0xC4, 0x08, 0x71, 50, 0xEF, 0x61, 55, 0xFF},
			{0x87, 0x65, 0x70, 36},
			{0x62, 0x70, 24, 0x62, 24, 0x81, 0x63, 0xF9, 72, 0x60, 0x71, 0xFE, 60, 0x82, 0x62, 0xFF, 24},
		},
		{
			{0x85, 0x64, 0x70, 0xCE, 0x02, 0, 0xFF},
			{0x82, 0x61, 0x70, 0x5A, 0x82, 0x73, 0x5C},
			{0x63, 0x70, 36, 0x80, 37, 0xE0, 0xD0, 0x82, 0xD0},
		},
	}
	v11 := [][3][]byte{
		{
			{0xCC, 0x30, 0x64, 24, 0x71, 24, 0xC2, 0x10, 28, 0xE0, 0x81, 0x70, 0x60, 36, 0xFB, 0x62, 48, 0x80, 0x66,
				0x5D, 0xFF},
			{0x83, 0x72, 0x65, 48, 0xE0, 0x82, 0x70, 0x61, 64},
			{0x70, 0x60, 12, 0x73, 0x63, 0x5C, 0xC8, 0x60, 0x64, 0x5C, 0x84, 0xF2, 0x62, 24},
		},
		{
			{0x71, 0x60, 48, 0x82, 0x63, 60, 0xC0, 0x22, 0x64, 36, 0xE0, 0x81, 0xD0, 0xFF},
			{0x70, 0x62, 24, 0x86, 0x72, 0x66, 42},
			{0x87, 0x71, 0xCA, 0x08, 0xFF, 0x65, 48},
		},
	}
	for _, c := range []struct {
		patterns [][3][]byte
		newer    bool
	}{{v10, false}, {v11, true}} {
		for i, p := range c.patterns {
			a := gtrRows(p[0], c.newer)
			require.Equal(tt, byte(0xFF), p[0][len(p[0])-1], "pattern %d: A's end", i)
			for ch := 1; ch < 3; ch++ {
				require.Equal(tt, a, gtrRows(p[ch], c.newer), "pattern %d: channel %d's rows as A's", i, ch)
			}
		}
	}
	return map[string][]byte{
		"made10": gtrModule(3, 0x10, 0x9000, "QC GTR 1.0 TEST", samples, ornaments, v10, []byte{0, 1, 2, 1}, 1),
		"made11": gtrModule(4, 0x11, 0xC123, "QC GTR 1.1 TEST", samples, ornaments, v11, []byte{1, 0}, 0),
	}
}

// played is the module played by the plugin for n quarks (SONG.GTR on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playgtr.sym", "SONG.GTR", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYGTR:gtr\r\n"), "SYS/QC/PLUGINS/PLAYGTR", testkit.Plugin(tt, "PLAYGTR"))
}

// The modules made here (made) play as they did, their AY's registers frame by frame (testkit.Golden: testdata/<the
// module's name>.txt, PLUGINS_GOLDEN=write to write it anew), past their loops: the plugin's sound checked with no
// reference player in the test. The modules are kept beside them as testdata/<name>.gtr.
func TestKitGtrGolden(tt *testing.T) {
	tt.Parallel()
	const quarks = 300
	for name, m := range made(tt) {
		testkit.Golden(tt, filepath.Join("testdata", name+".txt"), played(tt, m, quarks))
		testkit.GoldenFile(tt, filepath.Join("testdata", name+".gtr"), m)
	}
}

// Enter on a module with its name (32 characters at +7): line 22 "GTR   : " and its name; on one with its name all
// spaces, the file's long name; a key back to the panels as they were.
func TestKitGtr(tt *testing.T) {
	named := made(tt)["made10"]
	blank := slices.Clone(named)
	copy(blank[7:39], strings.Repeat(" ", 32))
	for _, c := range []struct {
		module       []byte
		long, line22 string
	}{
		{named, "Named tune.gtr", "GTR   : " + strings.TrimRight(string(named[7:39]), " ")},
		{blank, "Blank tune.gtr", "GTR   : Blank tune.gtr"},
	} {
		line22, _ := testkit.Shown(tt, "playgtr.sym", testkit.Long{Path: "TUNE.GTR", Name: c.long}, c.module,
			20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYGTR:gtr\r\n"), "SYS/QC/PLUGINS/PLAYGTR", testkit.Plugin(tt, "PLAYGTR"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
	}
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its positions and the rows of the patterns they name are checked against the file's
// length; a file of a byte or two too.
func TestKitGtrCut(tt *testing.T) {
	m := made(tt)["made10"]
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.GTR", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYGTR:gtr\r\n"), "SYS/QC/PLUGINS/PLAYGTR", testkit.Plugin(tt, "PLAYGTR"))
	}
}

// A file that isn't Global Tracker's (no "GTR" at +1, no positions, the loop's past them) the plugin leaves to QC at
// once, no AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were: Enter on
// a file no viewer knows).
func TestKitGtrNotMine(tt *testing.T) {
	m := made(tt)["made10"]
	noPositions := slices.Clone(m)
	noPositions[293] = 0
	loopPast := slices.Clone(m)
	loopPast[294] = loopPast[293]
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"no positions", noPositions, false},
		{"the loop past them", loopPast, false},
	} {
		testkit.Declined(tt, "SONG.GTR", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYGTR:gtr\r\n"), "SYS/QC/PLUGINS/PLAYGTR", testkit.Plugin(tt, "PLAYGTR"))
	}
}
