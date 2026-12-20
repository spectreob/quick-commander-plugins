// Pro Tracker 1 modules and their expected AY frames, format labels and rejected input.
package playpt1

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

// slots is the rows a channel's rows take: each one and the rows it skips (#B1-#FF: the skip from there on).
func slots(rows [][]byte) int {
	n, skip := 0, 0
	for _, r := range rows {
		for i := 0; i < len(r); i++ {
			switch b := r[i]; {
			case b >= 0x82 && b <= 0x8F:
				i += 2
			case b >= 0xB1:
				skip = int(b) - 0xB1
			}
		}
		n += 1 + skip
	}
	return n
}

// synthetic is a module made for the commands the others' modules checked lack (the envelope, #81 and an empty row's
// changes waiting for a note, the delay's change) and for the original's bytes: a note's index past the periods (the
// volumes' table) and past 127 (x2 in a byte), a sample longer than 85 rows (x3 in a byte), a pattern's number past
// 42 (x6 in a byte: 43 the table's +2, channels B and C of pattern 0 and A of 1), the tone past 12 bits, the period
// of its own (note 23); delay 3 (7 from pattern 1 on: a note long enough for the long sample), positions 0, 1, 43, 1
// looping to the second, 16 rows a pattern.
func synthetic(tt *testing.T) []byte {
	tt.Helper()
	patterns := [2][3][][]byte{{
		{ // the envelope with a note, kept by the next, dropped by the sound off; #81 and #8E waiting for notes
			{0x94, 0x60, 0x70, 0xB0, 0xB1, 0x82, 0x23, 0x01, 0x18}, {0x1E}, {0x80}, {0x81, 0x90}, {0x1A},
			{0x8E, 0x56, 0x04, 0x90}, {0x1C}, {0x61, 0x71, 0xAA, 0x90}, {0x28}, {0x95, 0x29}, {0xB3, 0x2A},
			{0xB1, 0x94, 0x81, 0x2B}, {0xA1, 0x2C}, {0xB0, 0x5F},
		},
		{
			{0x62, 0x70, 0xA8, 0xB1, 0x30}, {0xB2, 0x31}, {0xB1, 0x8A, 0x00, 0x10, 0x32}, {0x90}, {0x80}, {0x33},
			{0x84, 0xFF, 0x00, 0x90}, {0x5A}, {0x5F}, {0x81, 0x90}, {0x17}, {0xB4, 0x01},
		},
		{ // C's envelope over A's in the same row
			{0x60, 0x71, 0xB0, 0xB1, 0x8C, 0x78, 0x56, 0x24}, {0x25}, {0x80}, {0x26}, {0xB4, 0x27}, {0xB1, 0x28},
			{0x90}, {0xA1, 0x29}, {0xB0, 0x2A}, {0xB2, 0x2B}, {0xB1, 0x2C}, {0x2D},
		},
	}, {
		{{0x98, 0x61, 0x71, 0xAC, 0xBF, 0x5F}, {0xB1, 0x40}}, // delay 7: the long sample past its 85th row
		{{0x62, 0x71, 0xA5, 0xB1, 0x50}, {0xBD, 0x51}, {0xB1, 0x80}, {0x52}},
		{{0x60, 0x70, 0xB0, 0xB1, 0x0C}, {0x86, 0x00, 0x02, 0x0D}, {0xBD, 0x0E}, {0xB1, 0x0F}},
	}}
	samples := [][]byte{
		{4, 1, 0x0F, 0x25, 0x00, 0x1C, 0x20, 0x10, 0x0A, 0x80, 0x08, 0x2E, 0xE3, 0xFF},
		{90, 80},
		{3, 0, 0xF9, 0x1F, 0xFF, 0x05, 0x40, 0x00, 0x87, 0xA0, 0x00},
	}
	for i := range 90 {
		b1 := byte(i&0x1F) | byte(i&1)<<5
		if i%7 == 0 {
			b1 |= 0x80
		}
		if i%5 == 0 {
			b1 |= 0x40
		}
		samples[1] = append(samples[1], byte(i&0x0F)|byte(i%3)<<4, b1, byte(i*3))
	}
	ornaments := [][]byte{make([]byte, 64), nil}
	for i := range 90 {
		ornaments[1] = append(ornaments[1], []byte{0, 12, 0xF4, 50, 70, 100, 0x80, 5, 0xFB, 33}[i%10])
	}
	positions := []byte{0, 1, 43, 1}
	m := make([]byte, 0x63)
	m[0], m[1], m[2] = 3, byte(len(positions)), 1
	copy(m[0x45:0x63], fmt.Sprintf("%-30s", "SYNTHETIC BY QC'S TEST"))
	m = append(append(m, positions...), 0xFF)
	put := func(at, v int) { binary.LittleEndian.PutUint16(m[at:], uint16(v)) }
	put(0x43, len(m))
	table := len(m)
	m = append(m, make([]byte, 12)...)
	for p, pattern := range patterns {
		for ch, rows := range pattern {
			require.Equal(tt, 16, slots(rows), "pattern %d channel %d: its rows", p, ch)
			put(table+6*p+2*ch, len(m))
			m = append(append(m, slices.Concat(rows...)...), 0xFF) // A's end (B's and C's: the rows' end)
		}
	}
	for k, s := range samples {
		put(3+2*k, len(m))
		m = append(m, s...)
	}
	for k, o := range ornaments {
		put(0x23+2*k, len(m))
		m = append(m, o...)
	}
	return m
}

// played is the module played by the plugin for n quarks (SONG.PT1 on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playpt1.sym", "SONG.PT1", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPT1:pt1\r\n"), "SYS/QC/PLUGINS/PLAYPT1", testkit.Plugin(tt, "PLAYPT1"))
}

// Compare the AY frames for testdata/synthetic.pt1 with testdata/synthetic.txt.
func TestKitPt1Golden(tt *testing.T) {
	tt.Parallel()
	m := synthetic(tt)
	testkit.GoldenFile(tt, "testdata/synthetic.pt1", m)
	testkit.Golden(tt, "testdata/synthetic.txt", played(tt, m, 600))
}

// Enter on a module: line 22 "PT1   : " and its name; a name of spaces: the file's long name; a key back to the
// panels as they were.
func TestKitPt1(tt *testing.T) {
	named := synthetic(tt)
	blank := slices.Clone(named)
	copy(blank[0x45:0x63], strings.Repeat(" ", 30))
	for _, c := range []struct {
		module       []byte
		long, line22 string
	}{
		{named, "Named tune.pt1", "PT1   : " + strings.TrimRight(string(named[0x45:0x63]), " ")},
		{blank, "A tune.pt1", "PT1   : A tune.pt1"},
	} {
		line22, _ := testkit.Shown(tt, "playpt1.sym", testkit.Long{Path: "TUNE.PT1", Name: c.long}, c.module,
			20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPT1:pt1\r\n"), "SYS/QC/PLUGINS/PLAYPT1", testkit.Plugin(tt, "PLAYPT1"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
	}
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its tables are checked against the file's length, not the window's; a file of a byte or
// two too.
func TestKitPt1Cut(tt *testing.T) {
	m := synthetic(tt)
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.PT1", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPT1:pt1\r\n"), "SYS/QC/PLUGINS/PLAYPT1", testkit.Plugin(tt, "PLAYPT1"))
	}
}

// A file that isn't Pro Tracker 1's (no #FF right past its positions, the loop's past them) the plugin leaves to QC
// at once, no AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were: Enter
// on a file no viewer knows).
func TestKitPt1NotMine(tt *testing.T) {
	m := synthetic(tt)
	positions := int(binary.LittleEndian.Uint16(m[0x43:])) - 0x64
	noEnd := slices.Clone(m)
	noEnd[0x63+positions] = 0
	loopPast := slices.Clone(m)
	loopPast[2] = byte(positions)
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"no end", noEnd, false},
		{"the loop past", loopPast, false},
	} {
		testkit.Declined(tt, "SONG.PT1", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPT1:pt1\r\n"), "SYS/QC/PLUGINS/PLAYPT1", testkit.Plugin(tt, "PLAYPT1"))
	}
}
