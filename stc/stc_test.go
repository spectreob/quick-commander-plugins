// The STC plugin on the plugins' kit's host (testkit): Sound Tracker's modules as their own player plays them (the
// frames kept in testdata; the agreement with the original player is checked by QC's tests, testkit/pluginkit/stc in
// QC's source repository, on the modules made here and kept in testdata), the format's line.
package stc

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

// played is the module played by the plugin for n quarks (SONG.STC).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "stc.sym", "SONG.STC", module, n, "SYS/QC/PLUGINS/STC", testkit.Plugin(tt, "STC"))
}

// stcSong is a Sound Tracker module's parts: the delay (quarks a row), the name (18 characters at most), the samples,
// the ornaments (ornament 0 among them: Init's, #82's and an envelope's), the positions (a pattern's number and the
// transposition, a byte added to the notes, each), the patterns.
type stcSong struct {
	delay     byte
	name      string
	samples   []stcSample
	ornaments []stcOrnament
	positions [][2]byte
	patterns  []stcPattern
}

// stcSample is a sample: its number (0-15: #60+ in the rows), its rows (32 at most, the rest silent: stcRow's zero)
// and its repeat: a note plays rows 0-30, then loopRows rows from row loop round (31 then 0 on); none (loopRows 0): the
// channel off from its 32nd quark. In the module the repeat is loop+1 and loopRows-1 (0, 0 none).
type stcSample struct {
	n              byte
	rows           []stcRow
	loop, loopRows byte
}

// stcRow is a sample's row: the volume (0-15), the noise's period (0-31), the tone on (its period plus shift,
// -4095..4095: a shift up the note down), the noise on. The zero row: the volume 0, the tone and the noise off.
type stcRow struct {
	volume, period byte
	tone, noise    bool
	shift          int
}

// stcOrnament is an ornament: its number (0-15: #70+ in the rows) and the notes added to the channel's note at the
// sample's rows, repeated to 32 (none: zeros).
type stcOrnament struct {
	n     byte
	notes []int8
}

// stcPattern is a pattern: its number and the rows of channels A, B, C (A's ending with #FF: the next position; B's
// and C's as long in ticks, else read on past their end). Each row is its commands, then a note (#00-#5F; with its
// ornament's and the position's transposition 0-95, the period table's) or #81 (none) or #80 (the channel off); the
// commands: #60+ a sample, #70+ an ornament, #82 no envelope and ornament 0, #83-#8E and a byte the envelope's shape
// (3-14) and its period (R11; R12 0) with ornament 0, #A1+d the channel's rows d+1 ticks of the delay each from then on
// (d 0-93).
type stcPattern struct {
	n    byte
	rows [3][]byte
}

// bytes is the module: the header (the delay, the positions', ornaments' and patterns' offsets, the name at +7, the
// size at +25), the samples (a number, 32 rows of 3 bytes, the repeat's 2), the positions (their count less 1, then 2
// bytes each), the ornaments (a number, 32 notes), the patterns' table (a number, the channels' 3 offsets) and their
// rows.
func (s stcSong) bytes() []byte {
	b := make([]byte, 27)
	b[0] = s.delay
	copy(b[7:25], fmt.Sprintf("%-18s", s.name))
	put := func(at, v int) { binary.LittleEndian.PutUint16(b[at:], uint16(v)) }
	for _, sm := range s.samples {
		b = append(b, sm.n)
		for i := range 32 {
			var r stcRow
			if i < len(sm.rows) {
				r = sm.rows[i]
			}
			b = append(b, r.bytes()...)
		}
		if sm.loopRows == 0 {
			b = append(b, 0, 0)
		} else {
			b = append(b, sm.loop+1, sm.loopRows-1)
		}
	}
	put(1, len(b))
	b = append(b, byte(len(s.positions)-1))
	for _, p := range s.positions {
		b = append(b, p[0], p[1])
	}
	put(3, len(b))
	for _, o := range s.ornaments {
		b = append(b, o.n)
		for i := range 32 {
			if len(o.notes) == 0 {
				b = append(b, 0)
			} else {
				b = append(b, byte(o.notes[i%len(o.notes)]))
			}
		}
	}
	put(5, len(b))
	table := len(b)
	b = append(b, make([]byte, 7*len(s.patterns))...)
	for i, p := range s.patterns {
		b[table+7*i] = p.n
		for ch, rows := range p.rows {
			put(table+7*i+1+2*ch, len(b))
			b = append(b, rows...)
		}
	}
	put(25, len(b))
	return b
}

// bytes is the row's 3 bytes: the shift's bits 8-11 and the volume; the noise off (bit 7), the tone off (6), the shift
// added (5) and the noise's period; the shift's bits 0-7.
func (r stcRow) bytes() []byte {
	shift := max(r.shift, -r.shift)
	mixer := r.period & 0x1F
	if !r.noise {
		mixer |= 0x80
	}
	if !r.tone {
		mixer |= 0x40
	}
	if r.shift > 0 {
		mixer |= 0x20
	}
	return []byte{byte(shift>>8)<<4 | r.volume&0x0F, mixer, byte(shift)}
}

// stcModule is a Sound Tracker module made here: the delay, sample 1 the tone at volume 15 (its 32 rows repeated
// whole), ornament 0 zeros, the positions (a pattern's number and the transposition each), the patterns 1 on (the
// rows of channels A, B, C; A's ending with #FF).
func stcModule(delay byte, positions [][2]byte, patterns [][3][]byte) []byte {
	flat := make([]stcRow, 32)
	for i := range flat {
		flat[i] = stcRow{volume: 15, tone: true}
	}
	s := stcSong{delay: delay, name: "QC TEST", samples: []stcSample{{n: 1, rows: flat, loop: 0, loopRows: 32}},
		ornaments: []stcOrnament{{n: 0}}, positions: positions}
	for i, p := range patterns {
		s.patterns = append(s.patterns, stcPattern{n: byte(i + 1), rows: p})
	}
	return s.bytes()
}

// stcLoop is a module made here of two positions transposed apart (past the last the first again: the loop point),
// channel C's rows with #82 (no envelope nor ornament) and #81 (no note).
func stcLoop() []byte {
	a := []byte{0x61, 0x24, 0x24, 0x81, 0xFF}       // sample 1, C-3; C-3; none
	b := []byte{0x61, 0x30, 0x81, 0x30}             // sample 1, C-4; none; C-4
	c := []byte{0x82, 0x61, 0x3C, 0x82, 0x37, 0x81} // no envelope, sample 1, C-5; no envelope, G-4; none
	return stcModule(3, [][2]byte{{1, 0}, {1, 5}}, [][3][]byte{{a, b, c}})
}

// stcBelow is a module made here of notes below the table (0-3 transposed by -4: #FC-#FF): the original reads the
// table's entries 124-127 there, past it: its own code's tail, then the module's first bytes (+27..+34): the plugin
// lays the module's first 35 bytes there too.
func stcBelow() []byte {
	a := []byte{0x61, 0x00, 0x01, 0x02, 0x03, 0xFF} // sample 1, notes 0-3; the next position
	off := []byte{0x80, 0x81, 0x81, 0x81}           // the channel off, none
	return stcModule(3, [][2]byte{{1, 0xFC}}, [][3][]byte{{a, off, off}})
}

// stcMade is a Sound Tracker module made here, delay 3, each pattern's channels 24 ticks long. Its samples: 1 the tone
// falling, then a vibrato (shifts ±3, ±6) its 8 rows repeated; 2 the tone with the noise for 2 rows (shifts -#80,
// +#9A5), then falling, no repeat; 3 the noise alone (the tone too in row 0) rising, falling, no repeat; 4 by turns the
// tone, the tone shifted, the tone and the noise, neither, its last 4 rows repeated; 0 the tone (shifted) and the noise
// by turns, rows 31, 0, 1 repeated; 15 its volume rising, the tone shifted up to -60, 4 rows silent, repeated whole.
// Its ornaments: 0 zeros, 1 a chord, 2 octaves up and down, 15 a chord's steps 2 rows each. Its patterns (2, 1, 3 in
// the table): notes, #81 and #80 with skips 0-15, samples and ornaments changed with a note and without, envelopes of
// each shape 3-14 written (periods 0-#FF) with a note and without, two channels' in one quark (the later channel's
// written), ended by #82 and by an ornament. Its positions: patterns 1, 3, 2, 1, 3 transposed 0, 0, 5, 12, -2; past
// the last the first again. Once (pattern 1, C's #8E while B's envelope goes on) an envelope's shape is zeroed in its
// own quark by another channel's envelope set before: the shape and its period not written, the old period heard on
// till the next shape.
func stcMade() []byte {
	rows := func(f func(i int) stcRow) []stcRow {
		r := make([]stcRow, 32)
		for i := range r {
			r[i] = f(i)
		}
		return r
	}
	vibrato := []int{0, 3, 6, 3, 0, -3, -6, -3}
	s := stcSong{delay: 3, name: "QC MADE"}
	s.samples = []stcSample{
		{n: 1, loop: 16, loopRows: 8, rows: rows(func(i int) stcRow {
			if i < 16 {
				return stcRow{volume: byte(15 - i/2), tone: true}
			}
			return stcRow{volume: 9, tone: true, shift: vibrato[i%8]}
		})},
		{n: 2, rows: rows(func(i int) stcRow {
			switch {
			case i == 0:
				return stcRow{volume: 15, tone: true, noise: true, period: 2, shift: -0x80}
			case i == 1:
				return stcRow{volume: 15, tone: true, noise: true, period: 6, shift: 0x9A5}
			case i < 16:
				return stcRow{volume: byte(16 - i), tone: true}
			}
			return stcRow{}
		})},
		{n: 3, rows: rows(func(i int) stcRow {
			switch {
			case i == 0:
				return stcRow{volume: 15, tone: true, noise: true, period: 1}
			case i < 12:
				return stcRow{volume: byte(15 - i), noise: true, period: byte(1 + 2*i)}
			}
			return stcRow{}
		})},
		{n: 4, loop: 28, loopRows: 4, rows: rows(func(i int) stcRow {
			return []stcRow{{volume: 15, tone: true}, {volume: 15, tone: true, shift: 0x0F},
				{volume: 13, tone: true, noise: true, period: 0x1F}, {volume: 12}}[i%4]
		})},
		{n: 0, loop: 31, loopRows: 3, rows: rows(func(i int) stcRow {
			switch {
			case i == 31:
				return stcRow{volume: 6, tone: true, noise: true, period: 16}
			case i%2 == 0:
				return stcRow{volume: 12, tone: true, shift: 5}
			}
			return stcRow{volume: 10, noise: true, period: 8}
		})},
		{n: 15, loop: 0, loopRows: 32, rows: rows(func(i int) stcRow {
			switch {
			case i < 16:
				return stcRow{volume: byte(i), tone: true, shift: -4 * i}
			case i >= 20 && i < 24:
				return stcRow{tone: true}
			}
			return stcRow{volume: 15, tone: true, shift: -60}
		})},
	}
	s.ornaments = []stcOrnament{{n: 0}, {n: 1, notes: []int8{0, 4, 7}}, {n: 2, notes: []int8{0, 12, 0, -12}},
		{n: 15, notes: []int8{0, 0, 3, 3, 7, 7, 12, 12}}}
	s.positions = [][2]byte{{1, 0}, {3, 0}, {2, 5}, {1, 12}, {3, 0xFE}}
	s.patterns = []stcPattern{
		{n: 2, rows: [3][]byte{
			{0xB0, 0x63, 36, 0xA4, 0x60, 0x7F, 41, 0xA1, 0x80, 0x82, 0x61, 45, 0x71, 0x81, 0x81, 0xFF},
			{0xA8, 0x62, 0x82, 24, 0xA2, 0x8A, 0x01, 0x6F, 29, 0x81, 0xA1, 0x64, 31, 0x81, 0x81, 0x82, 0x81, 0xA5, 0x8E,
				0xF0, 0x60, 33, 0xA2, 0x80, 0xA1, 0x81},
			{0xA4, 0x63, 36, 0x81, 0xA8, 0x88, 0x00, 0x64, 24, 0xA1, 0x80, 0x82, 0x60, 0x7F, 60, 0x81, 0xA5, 0x63, 36},
		}},
		{n: 1, rows: [3][]byte{
			{0xA2, 0x61, 48, 52, 55, 0x71, 60, 0x8D, 0xFF, 0x81, 0x7F, 0x60, 0xA4, 53, 0x82, 0xA2, 48, 0x80, 0xA1, 50,
				52, 0x85, 0xC0, 0x6F, 53, 55, 0xA2, 0x82, 0x64, 0x81, 0xFF},
			{0xA4, 0x62, 24, 0x8A, 0x40, 0x64, 24, 0x82, 0x62, 31, 0x8C, 0x20, 0x64, 0xA8, 29, 0xA2, 0x82, 0x62, 0x81,
				0x83, 0x01, 24},
			{0xA2, 0x63, 36, 0x81, 0x60, 0x7F, 40, 0x8E, 0x55, 0x81, 0x82, 0x63, 36, 0x80, 0xA1, 0x63, 36, 36, 0xA4,
				0x60, 45, 0xA1, 0x63, 36, 0x81, 0x81, 36, 0xA2, 0x80},
		}},
		{n: 3, rows: [3][]byte{
			{0xA2, 0x8A, 0x80, 0x64, 36, 0x8E, 0x30, 36, 0x88, 0x08, 0x61, 48, 0x72, 48, 0xA4, 0x8D, 0xFF, 43, 0xA2,
				0x71, 41, 0x80, 0xA1, 0x6F, 0x7F, 36, 38, 0xA4, 0x82, 40, 0xA1, 0x81, 0x81, 0xFF},
			{0xA1, 0x84, 0x10, 0x64, 24, 0x81, 0x89, 0x80, 0x81, 0x81, 0xA4, 0x62, 0x8B, 0x05, 26, 0xA8, 0x60, 0x71,
				31, 0xA4, 0x85, 0xC0, 0x64, 28, 0xA1, 0x81, 0x80, 0xA2, 0x81},
			{0xA8, 0x63, 36, 0xA4, 0x86, 0x01, 0x64, 48, 0xA2, 0x63, 0x82, 36, 36, 0xA1, 0x87, 0x02, 0x60, 52, 0x81, 0xA4,
				0x63, 36, 0xA2, 0x80},
		}},
	}
	return s.bytes()
}

// The STC plugin plays a file of a long name: line 22 "STC   : " and the long name (plugin.ValLongName); x its end.
func TestKitStc(tt *testing.T) {
	line22, _ := testkit.Shown(tt, "stc.sym", testkit.Long{Path: "SOUNDT~1.STC", Name: "Sound Tracker tune.stc"},
		stcMade(), 30, "SYS/QC/PLUGINS/STC", testkit.Plugin(tt, "STC"))
	assert.True(tt, strings.HasPrefix(line22, "STC   : Sound Tracker tune.stc"), "line 22: %q", line22)
}

// The modules made here play as they played when they were checked against Sound Tracker's own player (QC's tests,
// testkit/pluginkit/stc in QC's source repository, play the modules kept here by it): stcMade (testdata/made.txt)
// its positions once and 280 quarks past the loop, stcLoop (testdata/loop.txt) past its loop, stcBelow
// (testdata/below.txt); each module kept as
// testdata/<its name>.stc (testkit.GoldenFile), PLUGINS_GOLDEN=write to write them anew.
func TestKitStcGolden(tt *testing.T) {
	tt.Parallel()
	for _, m := range []struct {
		name   string
		module []byte
		quarks int
	}{{"made", stcMade(), 640}, {"loop", stcLoop(), 200}, {"below", stcBelow(), 100}} {
		testkit.GoldenFile(tt, "testdata/"+m.name+".stc", m.module)
		testkit.Golden(tt, "testdata/"+m.name+".txt", played(tt, m.module, m.quarks))
	}
}

// A file that isn't Sound Tracker's (no delay; an offset in the header or past the file; ornament 0 or a position's
// pattern not in its list within the file: the player would look for it through the whole memory) the plugin leaves
// to QC at once, no AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were).
func TestKitStcNotMine(tt *testing.T) {
	made := stcMade()
	at := func(i int) int { return int(made[i]) | int(made[i+1])<<8 }
	change := func(f func(m []byte)) []byte { m := slices.Clone(made); f(m); return m }
	for _, c := range []struct {
		name string
		file []byte
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40))},
		{"a byte", []byte{3}},
		{"zeros", make([]byte, 300)},
		{"no delay", change(func(m []byte) { m[0] = 0 })},
		{"cut", made[:at(5)]},
		{"positions in the header", change(func(m []byte) { m[1], m[2] = 20, 0 })},
		{"a pattern none", change(func(m []byte) { m[at(1)+1] = 99 })},
		{"ornament 0 none", change(func(m []byte) { m[at(3)] = 99 })},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			testkit.Declined(tt, "SONG.STC", c.file, "SYS/QC/PLUGINS/STC", testkit.Plugin(tt, "STC"))
		})
	}
}

// Notes past the table's 96 (0-3 transposed by -32: entries 96-99) play its 29 bytes past it as zeros (the original's
// code there: its own), whatever the plugin's memory held before (QC loads the file alone, not the memory past it):
// channel A's tone 0 from the first quark, as with the memory zeros.
func TestKitStcPastTable(tt *testing.T) {
	tt.Parallel()
	a := []byte{0x61, 0x00, 0x01, 0x02, 0x03, 0xFF}
	off := []byte{0x80, 0x81, 0x81, 0x81}
	m := stcModule(3, [][2]byte{{1, 0xE0}}, [][3][]byte{{a, off, off}})
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.STC", m, "SYS/QC/PLUGINS/STC", testkit.Plugin(tt, "STC"))
	at := testkit.Sym(tt, "stc.sym", "stc.pastTable")
	for i := range 29 {
		h.M.Poke(at+uint16(i), 0xAA)
	}
	frame := testkit.Sym(tt, "stc.sym", "stc.playFrame")
	frames := 0
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			if frames++; frames == 20 {
				h.Key('x')
			}
		}
	}
	require.NoError(tt, h.Run(80))
	writes := 0
	for _, w := range h.M.AY[0].Writes {
		if w.Reg == 0 || w.Reg == 1 {
			writes++
			assert.Zero(tt, w.Value, "A's tone (R%d)", w.Reg)
		}
	}
	assert.Positive(tt, writes)
}
