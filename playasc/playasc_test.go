// ASC Sound Master modules against the reference AY frames, including format labels and rejected input.
package playasc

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

// played is the module played by the plugin for n quarks (SONG.ASC on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playasc.sym", "SONG.ASC", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYASC:asc\r\n"), "SYS/QC/PLUGINS/PLAYASC", testkit.Plugin(tt, "PLAYASC"))
}

// ascSong is a module's parts for ascModule: the delay, the loop's position (ASC1's; ASC0 loops to the first), the
// title's name and author (20 characters each) when titled, the positions (the patterns' numbers), the patterns
// (channels A, B, C: their rows, each ending with #FF), the samples (rows of 3 bytes) and the ornaments (of 2).
type ascSong struct {
	delay, loop        byte
	asc0, titled       bool
	name, author       string
	positions          []byte
	patterns           [][3][]byte
	samples, ornaments [][]byte
}

// ascModule is the song s as ASC Sound Master's module (ASC1, or ASC0 without the loop's byte), laid out as the
// compiled modules' are: the header, the positions, the title ("ASM COMPILATION OF ", the name, " BY ", the author:
// 63 characters) or none, the patterns' table (6 bytes a pattern: its channels' rows' offsets) and the rows, the
// samples' table (32 offsets, the first its own size) and the samples, the ornaments' table and the ornaments; a
// table's offsets its own place's, the samples and ornaments past the song's the first's.
func ascModule(s ascSong) []byte {
	head := []byte{s.delay, s.loop}
	if s.asc0 {
		head = head[:1]
	}
	b := slices.Concat(head, make([]byte, 6), []byte{byte(len(s.positions))}, s.positions)
	if s.titled {
		b = fmt.Appendf(b, "ASM COMPILATION OF %-20.20s BY %-20.20s", s.name, s.author)
	}
	put := func(at, v int) { binary.LittleEndian.PutUint16(b[at:], uint16(v)) }
	patterns := len(b)
	put(len(head), patterns)
	b = append(b, make([]byte, 6*len(s.patterns))...)
	for i, p := range s.patterns {
		for ch, rows := range p {
			put(patterns+6*i+2*ch, len(b)-patterns)
			b = append(b, rows...)
		}
	}
	for k, items := range [][][]byte{s.samples, s.ornaments} {
		table := len(b)
		put(len(head)+2+2*k, table)
		b = append(b, make([]byte, 64)...)
		for i := range 32 {
			put(table+2*i, 64)
			if i < len(items) {
				put(table+2*i, len(b)-table)
				b = append(b, items[i]...)
			}
		}
	}
	return b
}

// madeSong is a song made here for the player's every part, its channels' rows each a pattern's time (a channel
// ended reads on past its #FF till all have): positions 0, 1, 2, 1 looping to the second, the delay 3 then 2 (F4).
// Samples: 0 the tone, its volume down to a loop of 2 rows (the tone's deviation up and down); 1 the noise alone, its
// additions either way, ended; 2 the tone and the noise, the deviation either way, the volume's additions up and
// down, looped whole with its end (past it when the loop is broken); 3 the envelope's rows, their additions to its
// period (the noise off) and to the noise (on); 4 the deviation in big steps, the volume's additions up past 15 (held
// there), a row with the tone and the noise off; 5 a row looping on itself, the additions down past 0 (held there).
// Ornaments: 0 none; 1 an arpeggio (the note past B-7 held there); 2 a loop past its first row with the noise's
// additions; 3 down an octave (a note below the first held there). The rows: notes, pauses, #5E (the loop broken),
// #5F (the sound off), skips 0, 1, 3 and 7, the samples, the ornaments, the volumes, #E0 (the envelope: a note's
// period byte), F0 (the noise's start), F1-F3 (keeping the sample, the ornament, both), F4, the slides (F5, F6), the
// glides (F7, F9, to a note and to a pause), the shapes (F8, FA, FC, FE), the fades (FB, down and up), FD (none).
func madeSong() ascSong {
	return ascSong{
		delay: 3, loop: 1, titled: true, name: "Made tune", author: "QC plugins",
		positions: []byte{0, 1, 2, 1},
		patterns: [][3][]byte{
			{
				{0xA0, 0xC1, 0xEF, 0x61, 0x30, 0x32, 0xC0, 0x34, 0x56, 0xFF},
				{0xF0, 0x08, 0xA1, 0xC0, 0xEC, 0x63, 0x24, 0x24, 0xFF},
				{0xA3, 0xC0, 0xE0, 0xFA, 0x67, 0x18, 0x20, 0xFF},
			},
			{
				{0xA2, 0xC2, 0xE9, 0x63, 0x28, 0xF5, 0x10, 0x2A, 0xFF},
				{0xA4, 0xC3, 0xEF, 0x61, 0x04, 0xF6, 0x20, 0x06, 0xC1, 0x52, 0x5F, 0xFF},
				{0xE0, 0x63, 0x1A, 0x30, 0xEA, 0x5E, 0xFF},
			},
			{
				{0xF4, 0x02, 0xA0, 0xC0, 0xEE, 0x61, 0x30, 0xF7, 0x04, 0x38, 0xF9, 0x03, 0x2C, 0xF9, 0x03, 0x56, 0xFB, 0x23,
					0x30, 0xFB, 0x02, 0xF3, 0x36, 0xF2, 0xC1, 0x38, 0x60, 0xF1, 0xA5, 0x3A, 0x3C, 0xFF},
				{0xA3, 0xE0, 0xFC, 0x67, 0x14, 0x10, 0xFE, 0x16, 0x08, 0xFF},
				{0xF0, 0x05, 0xA1, 0xED, 0x63, 0x20, 0xA2, 0xC2, 0x2C, 0xFD, 0xF8, 0xA5, 0x2E, 0x5F, 0xFF},
			},
		},
		samples: [][]byte{
			{0x00, 0x00, 0xF8, 0x00, 0x00, 0xE8, 0x00, 0x00, 0xD8, 0x80, 0x01, 0xC8, 0x60, 0xFF, 0xC8},
			{0x05, 0x00, 0xF1, 0x02, 0x00, 0xD1, 0x1F, 0x00, 0xB1, 0x01, 0x00, 0x91, 0x20, 0x00, 0x51},
			{0x80, 0x02, 0xA6, 0x00, 0xFE, 0xA6, 0x01, 0xFE, 0xA4, 0x7F, 0x02, 0xA4},
			{0x82, 0x00, 0xFA, 0x1F, 0x00, 0xFA, 0x03, 0x00, 0xF2, 0x61, 0x00, 0xFA},
			{0x80, 0x10, 0xC6, 0x00, 0x10, 0xCF, 0x60, 0xE0, 0xC6},
			{0xE0, 0x00, 0x34},
		},
		ornaments: [][]byte{
			{0xE0, 0x00},
			{0x80, 0x00, 0x00, 0x04, 0x00, 0x03, 0x40, 0xF9},
			{0x02, 0x00, 0x81, 0x0C, 0x00, 0xF4, 0x5F, 0x00},
			{0x80, 0xF4, 0x40, 0x0C},
		},
	}
}

// Compare AY frames beyond the loop across ASC0 and ASC1, including first- and second-position loops.
func TestKitAscGolden(tt *testing.T) {
	tt.Parallel()
	song := madeSong()
	plain, first, zero := song, song, song
	plain.titled = false
	first.loop = 0
	zero.asc0 = true
	for name, m := range map[string][]byte{"asc1": ascModule(song), "asc0": ascModule(zero)} {
		testkit.GoldenFile(tt, "testdata/"+name+".asc", m)
		testkit.Golden(tt, "testdata/"+name+".txt", played(tt, m, 300))
	}
	testkit.GoldenFile(tt, "testdata/asc1-untitled.asc", ascModule(plain))
	testkit.GoldenFile(tt, "testdata/asc1-loop0.asc", ascModule(first))
}

// untitled is an ASC1 module with its title (63 bytes past the positions) taken out: its tables' offsets 63 less.
func untitled(tt *testing.T, m []byte) []byte {
	tt.Helper()
	at := 9 + int(m[8])
	require.Equal(tt, 9+63, int(binary.LittleEndian.Uint16(m[2:]))-int(m[8]), "a title")
	out := slices.Concat(m[:at], m[at+63:])
	for _, k := range []int{2, 4, 6} {
		binary.LittleEndian.PutUint16(out[k:], binary.LittleEndian.Uint16(out[k:])-63)
	}
	return out
}

// Enter on a module with its title ("ASM COMPILATION OF " or "ASM 1.13+ COMPILER:", the name, " BY ", the
// author): line 22 "ASC   : " and its name, line 23 "Author: " and its author (20 characters each); on one without a
// title, or with its name all spaces, line 22 the file's long name (plugin.ValLongName); the module plays the same
// (its quarks' registers); a key back to the panels as they were. The modules madeSong's: titled, untitled (the same
// as the titled one with its title taken out), its name blank.
func TestKitAsc(tt *testing.T) {
	song := madeSong()
	titled := ascModule(song)
	plain := untitled(tt, titled)
	bare, blank := song, song
	bare.titled = false
	blank.name = ""
	assert.Equal(tt, ascModule(bare), plain, "made untitled: the titled one without its title")
	assert.Equal(tt, played(tt, titled, 50), played(tt, plain, 50), "without its title the same")
	for _, c := range []struct {
		module               []byte
		long, line22, line23 string
	}{
		{titled, "Titled tune.asc", "ASC   : " + song.name, "Author: " + song.author},
		{plain, "Plain tune.asc", "ASC   : Plain tune.asc", ""},
		{ascModule(blank), "Blank tune.asc", "ASC   : Blank tune.asc", ""},
	} {
		line22, line23 := testkit.Shown(tt, "playasc.sym", testkit.Long{Path: "TUNE.ASC", Name: c.long}, c.module, 20,
			"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYASC:asc\r\n"), "SYS/QC/PLUGINS/PLAYASC", testkit.Plugin(tt, "PLAYASC"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
		if c.line23 != "" {
			assert.True(tt, strings.HasPrefix(line23, c.line23), "line 23: %q", line23)
		} else {
			assert.NotContains(tt, line23, "Author", "line 23")
		}
	}
}

// A file that isn't ASC Sound Master's (no header of ASC1 nor ASC0, or the samples' table not its own size first)
// the plugin leaves to QC at once (ReasonNotMine), no AY written.
func TestKitAscNotMine(tt *testing.T) {
	module := ascModule(madeSong())
	spoilt := slices.Clone(module)
	spoilt[binary.LittleEndian.Uint16(spoilt[4:])] = 0x42 // the samples' table's first offset
	for _, f := range [][]byte{[]byte(strings.Repeat("not a module\r\n", 40)), spoilt} {
		testkit.Declined(tt, "SONG.ASC", f, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYASC:asc\r\n"), "SYS/QC/PLUGINS/PLAYASC", testkit.Plugin(tt, "PLAYASC"))
	}
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its tables are checked against the file's length, not the window's; a file of a byte or
// two too.
func TestKitAscCut(tt *testing.T) {
	m := ascModule(madeSong())
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.ASC", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYASC:asc\r\n"), "SYS/QC/PLUGINS/PLAYASC", testkit.Plugin(tt, "PLAYASC"))
	}
}

// A loop past the positions (ASC1's loop byte not checked: the player plays on past the list, as the original does):
// the position bar's mark stays at the bar's end, line 22 (the format and the name) as drawn, and the bar costs no
// time (a view frame a machine frame, no division past the bar).
func TestKitAscLoopPast(tt *testing.T) {
	for _, loop := range []byte{2, 255} {
		song := madeSong()
		song.positions = []byte{0, 1}
		song.loop = loop
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.ASC", ascModule(song), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYASC:asc\r\n"), "SYS/QC/PLUGINS/PLAYASC",
			testkit.Plugin(tt, "PLAYASC"))
		frame := testkit.Sym(tt, "playasc.sym", "asc.playFrame")
		var line22 []byte
		views, start := 0, 0
		h.M.Trace = func(pc uint16) {
			if pc != frame {
				return
			}
			switch views++; views {
			case 10:
				start = h.M.Frame
				for row := range 8 {
					line22 = append(line22, h.M.Bytes(0x50C0+uint16(row)<<8, 32)...)
				}
			case 410:
				h.Key('x')
				assert.LessOrEqual(tt, h.M.Frame-start, 402, "loop %d: machine frames for 400 view frames", loop)
			}
		}
		require.NoError(tt, h.Run(20000))
		require.GreaterOrEqual(tt, views, 410)
		for row := range 8 {
			assert.Equal(tt, line22[32*row:32*row+32], h.M.Bytes(0x50C0+uint16(row)<<8, 32), "loop %d: line 22, row %d",
				loop, row)
		}
	}
}
