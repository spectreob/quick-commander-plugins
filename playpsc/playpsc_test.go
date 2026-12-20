// Pro Sound Creator modules and their expected AY frames, format labels and rejected input.
package playpsc

import (
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"

	"qc/plugins/testkit"
)

// synthetic is a module made for the commands the others' modules checked lack (#7D the sample's loop's break, #71 the
// ornament's, #6F no ornament; #6A on channel A and #69 on C, commands of none: their byte passed over): a
// sample (a row louder: its flags' bit 1) and an ornament with a loop past their loops (a break takes the first alone)
// and a row past both (their sound off then), the channels' rows using them (C with no #71: 1.20's player reads its
// row on as A's past one), delay 3, n positions of 16 rows the same, looping; version '7' (the words from the tables)
// or '0' (from the module's start).
func synthetic(version byte, n int) []byte {
	m := []byte("PSC V1.07 COMPILATION OF SYNTHETIC            BY QC TEST             ")
	m[8] = version
	const samples, ornaments, sample, ornament, positions = 0x4C, 0x4E, 0x50, 0x68, 0x70
	patterns := positions + 8*n + 4
	word := func(v int) []byte { return []byte{byte(v), byte(v >> 8)} }
	m = slices.Concat(m, word(0), word(positions), []byte{3}, word(ornaments))
	if version >= '4' {
		m = slices.Concat(m, word(sample-samples), word(ornament-ornaments))
	} else {
		m = slices.Concat(m, word(sample), word(ornament))
	}
	m = append(m, // the sample: a row, a loop (its tone up), another (louder), a row past them (the sound off then)
		0, 0, 0, 0x0F, 0xE8, 0,
		1, 0, 0, 0x0E, 0x28, 0,
		3, 0, 0, 0x0D, 0x2A, 0,
		5, 0, 0, 0x0C, 0xC8, 0)
	m = append(m, 0xE0, 0, 0x20, 2, 0x20, 5, 0xC0, 7) // the ornament: a row, a loop (+2), another (+5), a row past
	a := []byte{0x66, 0x80, 0xA0, 0x6A, 0x33, 0x1E, 0xC2, 0x7D, 0xC2, 0x71, 0, 0xC2, 0xA0, 0x1E, 0xC2, 0x6F, 0, 0xC2,
		0x7C, 0xC2}
	b := []byte{0x66, 0x80, 0xA0, 0x24, 0xC1, 0x6F, 0, 0xC1, 0x24, 0xC1, 0x71, 0, 0xC1, 0x7D, 0xC1, 0x7D, 0x71, 0, 0xC5}
	c := []byte{0x66, 0x80, 0xA0, 0x69, 0x12, 0x2A, 0xC7, 0x7D, 0xCF}
	for range n {
		m = slices.Concat(m, []byte{0, 16}, word(patterns), word(patterns+len(a)), word(patterns+len(a)+len(b)))
	}
	return slices.Concat(m, []byte{0, 0xFF}, word(positions), a, b, c)
}

// played is the module played by the plugin for n quarks (SONG.PSC on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playpsc.sym", "SONG.PSC", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC", testkit.Plugin(tt, "PLAYPSC"))
}

// A module of more than 255 positions: their count 255 for the position bar (the view's PositionCountAt).
func TestKitPscPositions(tt *testing.T) {
	assert.Equal(tt, byte(255), testkit.PlayingByte(tt, "playpsc.sym", "psc.PositionCount", "SONG.PSC", synthetic('7', 300),
		"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC", testkit.Plugin(tt, "PLAYPSC")), "the positions' count")
}

// Past 255 positions (their count 255 for the bar) the position bar's mark stays at the bar's end: line 22 (the
// format and the name) as drawn.
func TestKitPscBarEnd(tt *testing.T) {
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.PSC", synthetic('7', 300), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC",
		testkit.Plugin(tt, "PLAYPSC"))
	h.Music = testkit.MusicFast
	cur, frame := testkit.Sym(tt, "playpsc.sym", "psc.CurrentPosition"), testkit.Sym(tt, "playpsc.sym", "psc.playFrame")
	var line22 []byte
	views := 0
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		if views++; views == 10 { // line 22 drawn
			for row := range 8 {
				line22 = append(line22, h.M.Bytes(0x50C0+uint16(row)<<8, 32)...)
			}
		}
		if h.M.Word(cur) >= 290 {
			h.Key('x')
		}
	}
	assert.NoError(tt, h.Run(30*48*300/3/10))
	assert.GreaterOrEqual(tt, int(h.M.Word(cur)), 290, "played past 255")
	for row := range 8 {
		assert.Equal(tt, line22[32*row:32*row+32], h.M.Bytes(0x50C0+uint16(row)<<8, 32), "line 22, row %d", row)
	}
}

// Compare PSC 1.07 and 1.00 versions of the same tune, and a 1.07 module with 300 positions.
func TestKitPscGolden(tt *testing.T) {
	tt.Parallel()
	v107, v100 := synthetic('7', 1), synthetic('0', 1)
	testkit.GoldenFile(tt, "testdata/synthetic.psc", v107)
	testkit.GoldenFile(tt, "testdata/synthetic100.psc", v100)
	testkit.GoldenFile(tt, "testdata/positions.psc", synthetic('7', 300))
	testkit.Golden(tt, "testdata/synthetic.txt", played(tt, v107, 400))
	testkit.Golden(tt, "testdata/synthetic.txt", played(tt, v100, 400))
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its tables are checked against the file's length, not the window's; a file of a byte or
// two too.
func TestKitPscCut(tt *testing.T) {
	m := synthetic('7', 2)
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.PSC", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC", testkit.Plugin(tt, "PLAYPSC"))
	}
}

// Enter on a module: line 22 "PSC   : " and its name, line 23 "Author: " and its author (20 characters each, at +#19
// and +#31); with its name all spaces, line 22 the file's long name; a key back to the panels as they were.
func TestKitPsc(tt *testing.T) {
	m := synthetic('7', 1)
	blank := slices.Clone(m)
	copy(blank[0x19:0x2D], strings.Repeat(" ", 20))
	for _, c := range []struct {
		module               []byte
		long, line22, line23 string
	}{
		{m, "Named tune.psc", "PSC   : " + strings.TrimRight(string(m[0x19:0x2D]), " "),
			"Author: " + strings.TrimRight(string(m[0x31:0x45]), " ")},
		{blank, "Blank tune.psc", "PSC   : Blank tune.psc", ""},
	} {
		line22, line23 := testkit.Shown(tt, "playpsc.sym", testkit.Long{Path: "TUNE.PSC", Name: c.long}, c.module,
			20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC", testkit.Plugin(tt, "PLAYPSC"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
		if c.line23 != "" {
			assert.True(tt, strings.HasPrefix(line23, c.line23), "line 23: %q", line23)
		} else {
			assert.NotContains(tt, line23, "Author", "line 23")
		}
	}
}

// A file that isn't Pro Sound Creator's (no "PSC V1." at its start, its positions past the file's 16K, no position,
// the loop not onto one of the positions before the mark: the player would walk on past the list, another mark onto
// a mark for ever) the plugin leaves to QC at once, no
// AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were: Enter on a file
// no viewer knows).
func TestKitPscNotMine(tt *testing.T) {
	far := synthetic('7', 1)
	far[0x48] = 0x40
	ontoMark := synthetic('7', 1)
	ontoMark[0x7A] = 0x78 // the loop's offset: the mark's own
	offGrid := synthetic('7', 2)
	offGrid[0x80+2] = 0x74 // the loop into the first position, not at its start
	pastMark := synthetic('7', 2)
	pastMark[0x80+2] = 0x80 + 8 // past the mark: the player walks on from there (another mark onto a mark: for ever)
	wrap := synthetic('7', 1)
	wrap[0x47], wrap[0x48] = 0xFF, 0x3F // the positions at #3FFF: their count past #FFFF
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"positions far", far, false},
		{"no position", synthetic('7', 0), false},
		{"the loop onto the mark", ontoMark, false},
		{"the loop off the positions' grid", offGrid, false},
		{"the loop past the mark", pastMark, false},
		{"the positions at the window's end", wrap, false},
	} {
		testkit.Declined(tt, "SONG.PSC", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSC:psc\r\n"), "SYS/QC/PLUGINS/PLAYPSC", testkit.Plugin(tt, "PLAYPSC"))
	}
}
