// SQ-Tracker modules and their expected AY frames, format labels and rejected input.
package playsqt

import (
	"encoding/binary"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// word is the module's word at.
func word(m []byte, at int) int { return int(binary.LittleEndian.Uint16(m[at:])) }

// played is the module played by the plugin for n quarks (SONG.SQT on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playsqt.sym", "SONG.SQT", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
}

// sameFrames tells if the plugin's frames got are the frames want: the registers, R13 written.
func sameFrames(tt *testing.T, want, got []testkit.Frame, what string) bool {
	tt.Helper()
	for k := range want {
		if !assert.Equal(tt, want[k].Regs, got[k].Regs, "%s frame %d: the registers", what, k) {
			return false
		}
		if k > 0 && !assert.Equal(tt, want[k].Shape, got[k].Shape, "%s frame %d: R13 written", what, k) {
			return false
		}
	}
	return true
}

// turboPair is Ay_Emul's TurboSound file of two modules: the tail "SQT!" size1 "SQT!" size2 "02TS".
func turboPair(first, second []byte) []byte {
	tail := []byte("SQT!..SQT!..02TS")
	binary.LittleEndian.PutUint16(tail[4:], uint16(len(first)))
	binary.LittleEndian.PutUint16(tail[10:], uint16(len(second)))
	return slices.Concat(first, second, tail)
}

// padded is the module with bytes past its end (its tables don't reach them) to n bytes.
func padded(m []byte, n int) []byte { return append(slices.Clone(m), make([]byte, n-len(m))...) }

// The modes' mark of line 23 (TurboSound): "TS2" a pair on two AYs, "TS1" a pair on one AY (the first module alone);
// none for a module alone, nor for a file whose second module isn't SQ-Tracker's (the first played alone). A key
// back to QC leaves the AYs silent, both with TurboSound.
func TestKitSqtTurboMark(tt *testing.T) {
	m := sqtTune()
	broken := slices.Clone(m)
	binary.LittleEndian.PutUint16(broken[4:], uint16(word(m, 2)-1)) // its ornaments below its samples
	for _, c := range []struct {
		name  string
		file  []byte
		turbo bool
		mark  string
	}{
		{"a pair, two AYs", turboPair(m, m), true, "TS2"},
		{"a pair, one AY", turboPair(m, m), false, "TS1"},
		{"a module alone, two AYs", m, true, ""},
		{"a pair's second not a module", turboPair(m, broken), true, ""},
	} {
		h := testkit.Start(tt, testkit.Spectrum128, c.turbo, "SONG.SQT", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT",
			testkit.Plugin(tt, "PLAYSQT"))
		frame := testkit.Sym(tt, "playsqt.sym", "sqt.playFrame")
		frames := 0
		var line23 string
		h.M.Trace = func(pc uint16) {
			if pc == frame {
				if frames++; frames == 5 {
					line23 = h.Screen()[23]
					h.Key('x')
				}
			}
		}
		require.NoError(tt, h.Run(100), c.name)
		require.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		for _, mark := range []string{"TS2", "TS1"} {
			assert.Equal(tt, mark == c.mark, strings.Contains(line23, mark), "%s: %q in line 23 %q", c.name, mark,
				line23)
		}
		assert.NotEmpty(tt, h.M.AY[0].Writes, "%s: the first AY played", c.name)
		assert.Equal(tt, c.mark == "TS2", len(h.M.AY[1].Writes) > 0, "%s: the second AY played", c.name)
		for chip := range 2 {
			assert.Equal(tt, []byte{0, 0, 0}, h.M.AY[chip].Regs[8:11], "%s: AY %d silent at the end (Mute)", c.name,
				chip+1)
		}
	}
}

// songFrames is the frames the plugin plays file for with the looping off (QC's setting), on two AYs as turbo tells:
// its playFrames till its exit (the song's end: the next file).
func songFrames(tt *testing.T, file []byte, turbo bool) int {
	tt.Helper()
	h := testkit.Start(tt, testkit.Spectrum128, turbo, "SONG.SQT", file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
	h.Music = testkit.MusicNoLoop
	frame := testkit.Sym(tt, "playsqt.sym", "sqt.playFrame")
	frames := 0
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			frames++
		}
	}
	require.NoError(tt, h.Run(0))
	require.Equal(tt, testkit.ReasonNext, h.Reason, "the song ended: the next file")
	return frames
}

func TestKitSqtSecondModuleTooBig(tt *testing.T) {
	m := sqtTune()
	pair := turboPair(m, padded(m, 0x4100))
	h := testkit.Start(tt, testkit.Pentagon512, true, "SONG.SQT", pair, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
	frame := testkit.Sym(tt, "playsqt.sym", "sqt.playFrame")
	var line23 string
	h.M.Trace = func(pc uint16) {
		if pc == frame && line23 == "" {
			line23 = h.Screen()[23]
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(100))
	require.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Contains(tt, line23, "TS1")
	assert.Empty(tt, h.M.AY[1].Writes)
}

// With the looping off a TurboSound pair ends with its first module, as PlayPT3's pairs: a second module shorter plays
// on from its loop, a longer one stops with the first (its own end not the song's).
func TestKitSqtTurboEnd(tt *testing.T) {
	tt.Parallel()
	long := sqtTune()
	short := slices.Clone(long)
	short[word(long, 8)-(word(long, 2)-10)+7*2] = 0 // two positions
	longFrames, shortFrames := songFrames(tt, long, false), songFrames(tt, short, false)
	require.Less(tt, shortFrames, longFrames)
	assert.Equal(tt, longFrames, songFrames(tt, turboPair(long, short), true), "the second shorter")
	assert.Equal(tt, shortFrames, songFrames(tt, turboPair(short, long), true), "the second longer")
	tt.Logf("frames: %d, %d", longFrames, shortFrames)
}

// Enter on a module: line 22 "SQT   : " and the file's long name (the module has no name; its first 43 characters,
// the line's rest); a key back to the panels as they were.
func TestKitSqt(tt *testing.T) {
	m := sqtTune()
	long := "A tune of a name longer than line 22 has room for.sqt"
	for _, c := range []struct{ name, shown string }{{"A tune.sqt", "A tune.sqt"}, {long, long[:43]}} {
		line22, _ := testkit.Shown(tt, "playsqt.sym", testkit.Long{Path: "TUNE.SQT", Name: c.name}, m, 20,
			"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
		assert.Equal(tt, "SQT   : "+c.shown, strings.TrimRight(line22, " "), "line 22")
	}
}

// A file that isn't SQ-Tracker's (its tables out of order, its positions past the file's 16K) the plugin leaves to
// QC at once, no AY written: a text to QC's text viewer, another file to nothing (back in the panels as they were:
// Enter on a file no viewer knows).
func TestKitSqtNotMine(tt *testing.T) {
	m := sqtTune()
	far := slices.Clone(m)
	binary.LittleEndian.PutUint16(far[8:], uint16(word(m, 2)-10+0x4000))
	binary.LittleEndian.PutUint16(far[6:], uint16(word(m, 2)-10+0x3F00))
	for _, c := range []struct {
		name string
		file []byte
		text bool
	}{
		{"a text", []byte(strings.Repeat("not a module\r\n", 40)), true},
		{"positions far", far, false},
	} {
		testkit.Declined(tt, "SONG.SQT", c.file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
	}
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its tables are checked against the file's length, not the window's; a file of a byte or
// two too.
func TestKitSqtCut(tt *testing.T) {
	m := sqtTune()
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.SQT", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT"))
	}
}

// A TurboSound pair past the window (16K; its first module in it, its second within a page from its 256-byte block):
// on a machine with the plugin's pages (a Pentagon 512) its second module read into page 1 (at #C000 plus size1's low
// byte): both AYs as with the same modules' pair in the window (the bytes past the first padding it out), frame by
// frame; the second module is checked there too (one not SQ-Tracker's: the first alone, no second AY). On a 128K
// (page 0 alone) the first module alone, nothing on the second AY, no reading asked for (a file of an image plays).
func TestKitSqtTurboPages(tt *testing.T) {
	tt.Parallel()
	const quarks = 600
	first, second := sqtTune(), sqtCommands(0x10)
	big := turboPair(padded(first, 16300), second) // the second's own bytes up to the file's tail
	require.Greater(tt, len(big), 0x4000)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT")}
	silent := func(frames []testkit.Frame, what string) {
		tt.Helper()
		writes := 0
		for _, f := range frames {
			writes += f.Writes
		}
		assert.Zero(tt, writes, "%s: the second AY", what)
	}
	want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playsqt.sym", "SONG.SQT", turboPair(first, second), quarks,
		files...)
	got := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playsqt.sym", "SONG.SQT", big, quarks, files...)
	sameFrames(tt, want[0], got[0], "Pentagon 512, the first AY")
	sameFrames(tt, want[1], got[1], "Pentagon 512, the second AY")

	alone := played(tt, first, quarks)
	got = testkit.MusicPlayedTurboOn(tt, testkit.Spectrum128, "playsqt.sym", "SONG.SQT", big, quarks, files...)
	sameFrames(tt, alone, got[0], "128K, the first AY")
	silent(got[1], "128K")
	h := testkit.Start(tt, testkit.Spectrum128, true, "SONG.SQT", big, files...)
	h.ReadFails = 1 // an image's file, a tape's: no reading for plugins (and none needed: no tail read on one page)
	frame, frames := testkit.Sym(tt, "playsqt.sym", "sqt.playFrame"), 0
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			if frames++; frames == 50 {
				h.Key('x')
			}
		}
	}
	require.NoError(tt, h.Run(200))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "128K, no reading: the first module played")
	assert.NotEmpty(tt, h.M.AY[0].Writes, "128K, no reading: the first AY")

	broken := slices.Clone(second)
	binary.LittleEndian.PutUint16(broken[4:], uint16(word(second, 2)-1)) // its ornaments below its samples
	got = testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playsqt.sym", "SONG.SQT", turboPair(padded(first, 16300), broken),
		quarks, files...)
	sameFrames(tt, alone, got[0], "the second not a module: the first AY")
	silent(got[1], "the second not a module")
}

// sqtPosition is a position of sqtModule: channels C's, B's and A's pattern (bit 7: the volume's commands on) and
// volume (bits 0-3) and transposition (bits 4-7) bytes; the delay.
type sqtPosition struct {
	channels [3][2]byte
	delay    byte
}

// sqtModule is a module made here (at 0: its samples' table at 10): sample 1 the tone at volume 15 (its 32 rows
// looped), ornament 1 zeros, the patterns 1 on (each its rows' count and its rows), the positions, the loop to the
// first.
func sqtModule(patterns [][]byte, positions []sqtPosition) []byte {
	b := make([]byte, 16+2*len(patterns)) // the header, the tables: sample 1 at 12, ornament 1 at 14, pattern 1 at 16
	put := func(at, v int) { binary.LittleEndian.PutUint16(b[at:], uint16(v)) }
	put(2, 10)
	put(4, 12)
	put(6, 14)
	put(8, len(b))
	put(10, len(b))
	for _, p := range positions {
		for _, c := range p.channels {
			b = append(b, c[0], c[1])
		}
		b = append(b, p.delay)
	}
	b = append(b, 0)
	put(12, len(b))
	b = append(b, 0, 32)
	for range 32 {
		b = append(b, 0x0F, 0x40, 0) // volume 15, the tone on, no change
	}
	put(14, len(b))
	b = append(b, 0, 32)
	b = append(b, make([]byte, 32)...)
	for i, p := range patterns {
		put(16+2*i, len(b))
		b = append(b, p...)
	}
	put(0, len(b))
	return b
}

// A note transposed past the table plays the table's last (95; the original reads its own bytes there).
func TestKitSqtHigh(tt *testing.T) {
	tt.Parallel()
	high := []byte{3, 0x5F, 0x82, 0xA1} // B-8 (95), a row skipped
	module := func(transposed byte) []byte {
		return sqtModule([][]byte{high, sqtBA}, []sqtPosition{{[3][2]byte{{0x81, transposed}, {2, 0}, {2, 0}}, 2}})
	}
	past, last := played(tt, module(0x10), 10), played(tt, module(0), 10)
	for k := range past {
		assert.Equal(tt, last[k].Regs, past[k].Regs, "B-8 transposed 1 up: B-8, frame %d", k)
	}
}

// sqtBA is channels B's and A's pattern of the commands' module: C-4 and 15 rows skipped.
var sqtBA = []byte{16, 48, 0x82, 0xAF}

// sqtCommands is a module made here for the commands the others' modules checked lack (the volumes of all channels
// and their addition, a channel's volume and its addition, the delay 0 and its addition, the slides, the envelope),
// its channel C transposed by the byte given.
func sqtCommands(transposed byte) []byte {
	c := []byte{10, // channel C: the volume's commands on, transposed 1 up
		36, 0x82, // C-3, sample 1
		0x63, 5, // the volumes of all 5
		0x64, 3, // their addition 3
		0x61, 2, // the channel's volume 2
		0x62, 4, // its addition 4
		0x65, 0, // the delay 0: 32
		0x66, 1, // its addition 1: 33, 1
		0x67, 3, // a slide down
		0x68, 5, // a slide up
		0x6A, 9, // the envelope's shape 9, its period 9
	}
	return sqtModule([][]byte{c, sqtBA}, []sqtPosition{{[3][2]byte{{0x81, transposed}, {2, 0}, {2, 0}}, 2}})
}

// sqtTune is a module made here of five positions (two patterns, each position transposed apart; delay 2): the song
// of the tests of the name, the plugin's refusals, TurboSound and the song's end.
func sqtTune() []byte {
	positions := make([]sqtPosition, 5)
	for i := range positions {
		v := byte(i*2) << 4
		positions[i] = sqtPosition{[3][2]byte{{1, v}, {2, v}, {1, v}}, 2}
	}
	return sqtModule([][]byte{{3, 36, 0x82, 0xA1}, {3, 43, 0x82, 0xA1}}, positions)
}

// Check AY frames for commands.sqt, positions.sqt and made.sqt against the reference files in testdata.
func TestKitSqtGolden(tt *testing.T) {
	tt.Parallel()
	commands, positions, made := sqtCommands(0x10), sqtPositions(), sqtMade()
	testkit.GoldenFile(tt, "testdata/commands.sqt", commands)
	testkit.GoldenFile(tt, "testdata/positions.sqt", positions)
	testkit.GoldenFile(tt, "testdata/made.sqt", made)
	testkit.Golden(tt, "testdata/commands.txt", played(tt, commands, 300))
	testkit.Golden(tt, "testdata/positions.txt", played(tt, positions, 400))
	testkit.Golden(tt, "testdata/made.txt", played(tt, made, 500))
}

// sqtSample is a sample of sqtSong: its rows (sqtRow's; the last given repeated to 32), then its loop's rows over and
// over (loop..loop+length-1; loop #20: the sound off past the 32 rows).
type sqtSample struct {
	loop, length byte
	rows         [][3]byte
}

// sqtRow is a sample's row: its volume (0: the envelope's with the channel's envelope on, else none; the channel's
// volume taken off the others), the noise (0-31, R6 with the noise on), the tone and the noise on (the mixer), the
// tone's change (12 bits, added to the period; negative: taken off).
func sqtRow(volume, noise int, tone, noiseOn bool, change int) [3]byte {
	b1 := byte(noise&1) << 7
	if tone {
		b1 |= 0x40
	}
	if noiseOn {
		b1 |= 0x20
	}
	if change > 0 {
		b1 |= 0x10
	}
	change = max(change, -change)
	return [3]byte{byte(volume) | byte(noise>>1)<<4, b1 | byte(change>>8)&0x0F, byte(change)}
}

// sqtOrnament is an ornament of sqtSong: its notes added to the row's (zeros to 32), then its loop's over and over
// (loop..loop+length-1; loop #20: the sample's loop and length as the sample reloads them in the same quark, so an
// ornament of loop #20 goes with its sample in the same row).
type sqtOrnament struct {
	loop, length byte
	notes        []int8
}

// sqtSong is a module made here: its samples, ornaments and patterns (sqtPattern's; each from 1 on), its positions
// (channel C's pattern of 3 rows at least, B's and A's as long), the loop's position; its own address at (its
// samples' table at at+10, the others after it).
type sqtSong struct {
	at        int
	samples   []sqtSample
	ornaments []sqtOrnament
	patterns  [][]byte
	positions []sqtPosition
	loop      int
}

// module is the song's module: the header, the tables (sample k at the samples' table's +2k, the ornaments' and the
// patterns' alike), the positions, the samples (32 rows each), the ornaments (32 notes), the patterns.
func (s sqtSong) module() []byte {
	samples := 10
	ornaments := samples + 2*len(s.samples)
	patterns := ornaments + 2*len(s.ornaments)
	b := make([]byte, patterns+2+2*len(s.patterns))
	put := func(at int) { binary.LittleEndian.PutUint16(b[at:], uint16(s.at+len(b))) }
	binary.LittleEndian.PutUint16(b[2:], uint16(s.at+samples))
	binary.LittleEndian.PutUint16(b[4:], uint16(s.at+ornaments))
	binary.LittleEndian.PutUint16(b[6:], uint16(s.at+patterns))
	put(8)
	binary.LittleEndian.PutUint16(b[10:], uint16(s.at+len(b)+7*s.loop))
	for _, p := range s.positions {
		rows := s.patterns[p.channels[0][0]&0x7F-1][0]
		if rows < 3 || s.patterns[p.channels[1][0]&0x7F-1][0] < rows || s.patterns[p.channels[2][0]&0x7F-1][0] < rows {
			panic("sqtSong: a position's patterns too short")
		}
		for _, c := range p.channels {
			b = append(b, c[0], c[1])
		}
		b = append(b, p.delay)
	}
	b = append(b, 0)
	for i, sample := range s.samples {
		if sample.loop != 0x20 && int(sample.loop)+int(sample.length) > 32 || sample.length == 0 {
			panic("sqtSong: a sample's loop past its rows")
		}
		put(samples + 2 + 2*i)
		b = append(b, sample.loop, sample.length)
		for r := range 32 {
			b = append(b, sample.rows[min(r, len(sample.rows)-1)][:]...)
		}
	}
	for i, ornament := range s.ornaments {
		if ornament.loop != 0x20 && int(ornament.loop)+int(ornament.length) > 32 || ornament.length == 0 {
			panic("sqtSong: an ornament's loop past its notes")
		}
		put(ornaments + 2 + 2*i)
		b = append(b, ornament.loop, ornament.length)
		for _, n := range slices.Concat(ornament.notes, make([]int8, 32))[:32] {
			b = append(b, byte(n))
		}
	}
	for i, p := range s.patterns {
		put(patterns + 2 + 2*i)
		b = append(b, p...)
	}
	binary.LittleEndian.PutUint16(b, uint16(len(b)))
	return b
}

// sqtPattern is a pattern of its rows (sqtNote's and the others; a skip's row its rows skipped too), their count
// first.
func sqtPattern(rows ...[]byte) []byte {
	n := 0
	for _, r := range rows {
		n++
		if r[0]&0xE0 == 0xA0 {
			n += int(r[0] & 0x0F)
		}
	}
	return slices.Concat(append([][]byte{{byte(n)}}, rows...)...)
}

// The commands (n: a pattern's row #60+n and its byte, or a note's row's with its byte): the channel's volume and its
// addition, the volumes of all channels and their addition (these four with the position's volume's commands on for
// the channel), the delay (0: 32) and its addition, the slides (the period down, up: the step), the envelope
// (sqtEnvelope + shape - 8 for shapes 8-14; the byte its period).
const (
	sqtVolume byte = 1 + iota
	sqtVolumeAdd
	sqtVolumes
	sqtVolumesAdd
	sqtDelay
	sqtDelayAdd
	sqtSlideDown
	sqtSlideUp
	sqtEnvelope
)

// sqtNote is a pattern's row of a note (0-95) with a sample (0: the channel's going on), an ornament (0: none with a
// sample, else the channel's going on; with no sample it goes to the channel whose sample was set last) and a command
// (none, or the command and its byte).
func sqtNote(note, sample, ornament int, command ...byte) []byte {
	row := []byte{byte(note), 0x80 | byte(sample)<<1}
	if ornament == 0 && len(command) == 0 {
		return row
	}
	row[1] |= 0x40 | byte(ornament>>4)
	row = append(row, byte(ornament&15)<<4)
	if len(command) > 0 {
		row[2] |= command[0]
		row = append(row, command[1])
	}
	return row
}

// sqtNoteCommand is a pattern's row of a note and a command with no sample nor ornament (the channel's going on).
func sqtNoteCommand(note int, command, param byte) []byte { return []byte{byte(note), command, param} }

// sqtCommand is a pattern's row of a command alone (0: #60, the envelope's shape 15 and the byte its period); sqtOff
// the sound off (#6F), sqtOffCommand the sound off and a command.
func sqtCommand(command, param byte) []byte    { return []byte{0x60 + command, param} }
func sqtOffCommand(command, param byte) []byte { return []byte{0x6F + command, param} }

var sqtOff = []byte{0x6F}

// sqtMove is a pattern's row moving the channel's note (-15..15) and playing its note's row again; sqtSkip a row and n
// rows more of nothing; sqtRepeat the same with the note's row played again in each; sqtSampleRow a sample alone (its
// row the note's row then).
func sqtMove(n int) []byte {
	if n < 0 {
		return []byte{0x90 | byte(-n)}
	}
	return []byte{0x80 | byte(n)}
}
func sqtSkip(n int) []byte      { return []byte{0xA0 | byte(n)} }
func sqtRepeat(n int) []byte    { return []byte{0xB0 | byte(n)} }
func sqtSampleRow(s int) []byte { return []byte{0xC0 | byte(s)} }

// sqtMade is a song made here to play the format broadly (at #6A00): samples with the tone, the noise (its lowest
// bit too), both and none, volumes falling, the envelope (volume 0), the tone's changes up and down (12 bits), loops
// of their own, to the last row and the sound off (#20); ornaments looped, held, the sample's loop (#20), one without
// its sample in its row (it goes to the channel whose sample was set last); every command, the volume's on and off by
// the positions; notes alone, a sample alone, notes moved, rows skipped and repeated, the sound off, notes held past
// their samples' and ornaments' 32 rows; five positions of patterns of 6 and 8 rows, transposed up and down, their
// volumes, the loop to the second.
func sqtMade() []byte {
	var lead, bass, pad, envelope [][3]byte
	for r := range 32 { // the lead's vibrato in its loop (24-31), the pad's tone off in rows 10 and 11
		lead = append(lead, sqtRow(max(15-r/2, 9), 0, true, false, []int{0, 2, 4, 2, 0, -2, -4, -2}[r%8]*min(r/24, 1)))
		bass = append(bass, sqtRow(max(13-r/3, 6), 0, true, false, r%4-1))
		pad = append(pad, sqtRow(9+r%3, 0, r < 10 || r > 11, false, r))
		envelope = append(envelope, sqtRow(0, 4, r%8 < 6, r%8 == 7, 0))
	}
	bass[0], bass[1] = sqtRow(15, 3, true, true, 0), sqtRow(14, 6, true, true, -0x10)
	pad[0] = sqtRow(11, 0, true, false, 0x105)
	drum := [][3]byte{sqtRow(15, 1, true, true, 0x40)}
	for i, noise := range []int{5, 9, 14, 20, 27, 31, 31} {
		drum = append(drum, sqtRow(14-2*i, noise, false, true, 0))
	}
	drum = append(drum, sqtRow(0, 0, false, false, 0))
	hat := [][3]byte{sqtRow(12, 1, false, true, 0), sqtRow(9, 2, false, true, 0), sqtRow(6, 1, false, true, 0),
		sqtRow(3, 1, false, true, 0), sqtRow(0, 0, false, false, 0)}
	shift := make([]int8, 32) // the sample's loop's (lead's, 24-31) notes
	copy(shift[24:], []int8{0, 3, 7, 12, 7, 3, 0, -1})
	song := sqtSong{
		at: 0x6A00,
		samples: []sqtSample{
			{24, 8, lead},     // 1: the tone, the volume falling, a vibrato
			{16, 16, bass},    // 2: the tone and the noise, then the tone
			{0x20, 1, drum},   // 3: the noise, the sound off past it
			{0, 32, envelope}, // 4: the envelope with the tone, alone, with the noise
			{31, 1, hat},      // 5: the noise, the last row none
			{4, 20, pad},      // 6: the tone's changes up
		},
		ornaments: []sqtOrnament{
			{0, 3, []int8{0, 4, 7}},           // 1: a chord
			{4, 1, []int8{12, 7, 0, -5, -12}}, // 2: down, the last held
			{0x20, 32, shift},                 // 3: the lead's loop's
			{0, 2, []int8{0, 1}},              // 4: a trill
		},
		patterns: [][]byte{
			sqtPattern( // 1: channel C's
				sqtNote(48, 1, 1),
				sqtSkip(1),
				sqtNote(52, 1, 3, sqtVolume, 3),
				sqtRepeat(1),
				sqtMove(-3),
				sqtNote(55, 6, 0, sqtSlideUp, 3)),
			sqtPattern( // 2: channel B's
				sqtNote(24, 2, 0),
				sqtSkip(1),
				sqtNote(29, 0, 0),
				sqtNote(31, 2, 4),
				sqtMove(5),
				sqtNote(26, 2, 0, sqtDelayAdd, 1),
				sqtRepeat(2)),
			sqtPattern( // 3: channel A's
				sqtNote(36, 3, 0),
				sqtNote(70, 5, 0),
				sqtNote(36, 3, 0, sqtDelay, 4),
				sqtNote(70, 5, 0),
				sqtNote(38, 3, 0),
				sqtCommand(sqtVolumes, 2),
				sqtNote(72, 5, 0),
				sqtCommand(0, 12)),
			sqtPattern( // 4: channel C's
				sqtNoteCommand(60, sqtVolumeAdd, 2),
				sqtSampleRow(2),
				sqtRepeat(0),
				sqtNote(57, 1, 2),
				sqtOff,
				sqtNote(62, 6, 4, sqtVolumesAdd, 1)),
			sqtPattern( // 5: channel B's
				sqtNote(36, 4, 0, sqtEnvelope+2, 20),
				sqtCommand(sqtEnvelope+4, 7),
				sqtNote(43, 4, 1),
				sqtCommand(sqtEnvelope, 30),
				sqtNote(38, 4, 0, sqtEnvelope+6, 3),
				sqtOffCommand(sqtVolume, 5),
				sqtNote(40, 4, 0),
				sqtSkip(1)),
			sqtPattern( // 6: channel A's
				sqtNote(60, 5, 0),
				sqtNote(62, 1, 2),
				sqtNote(64, 0, 1),
				sqtSkip(0),
				sqtNote(43, 6, 0, sqtSlideDown, 2),
				sqtRepeat(3)),
			// 7-9: notes held past their samples' and ornaments' 32 rows (C's ornament on the sample's loop, A's
			// sample to the sound off), B's sample's volumes less the channel's down to 0
			sqtPattern(sqtNote(52, 1, 3), sqtSkip(6)),
			sqtPattern(sqtNote(30, 2, 1), sqtSkip(6)),
			sqtPattern(sqtNote(36, 3, 2), sqtSkip(6)),
		},
		positions: []sqtPosition{
			{[3][2]byte{{0x81, 0x00}, {2, 0x01}, {0x83, 0x00}}, 3},
			{[3][2]byte{{0x84, 0x20}, {5, 0x00}, {3, 0x02}}, 2},
			{[3][2]byte{{7, 0x00}, {8, 0x0C}, {9, 0x00}}, 6},
			{[3][2]byte{{1, 0x53}, {2, 0xA0}, {0x86, 0x10}}, 4},
			{[3][2]byte{{0x84, 0x00}, {0x85, 0x10}, {6, 0x00}}, 3},
		},
		loop: 1,
	}
	return song.module()
}

// sqtPositions is a module made here of 300 positions, each transposed apart (0-8 up), 3 rows a position (the
// original's least: player.asm).
func sqtPositions() []byte {
	positions := make([]sqtPosition, 300)
	for i := range positions {
		v := byte(i%9) << 4
		positions[i] = sqtPosition{[3][2]byte{{1, v}, {1, v}, {1, v}}, 1}
	}
	return sqtModule([][]byte{{3, 36, 0x82, 0xA1}}, positions)
}

// A module of more than 255 positions: their count 255 for the position bar (the view's PositionCountAt).
func TestKitSqtPositionCount(tt *testing.T) {
	assert.Equal(tt, byte(255), testkit.PlayingByte(tt, "playsqt.sym", "sqt.PositionCount", "SONG.SQT", sqtPositions(),
		"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT")), "the positions' count")
}

// A pair past the window plays on two AYs (Pentagon 512) while its first module is in the window (16K at most) and
// its second fits a page from its 256-byte block on (its size and size1's low byte 16K at most), each module as it
// plays alone; else the first alone. Modules made here (C-3 and C-4), padded to the sizes.
func TestKitSqtTurboSizes(tt *testing.T) {
	tt.Parallel()
	const quarks = 30
	module := func(note byte) []byte {
		return sqtModule([][]byte{{3, note, 0x82, 0xA1}}, []sqtPosition{{[3][2]byte{{1, 0}, {1, 0}, {1, 0}}, 1}})
	}
	a, b := module(36), module(48)
	aloneA, aloneB := played(tt, a, quarks), played(tt, b, quarks)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT")}
	for _, c := range []struct {
		name         string
		size1, size2 int
		both         bool
	}{
		{"size1 #4000", 0x4000, 0x200, true},
		{"size1 #4010", 0x4010, 0x200, false},
		{"#80 and #3F80: the page's end", 0x3F80, 0x3F80, true},
		{"#80 and #3F81", 0x3F80, 0x3F81, false},
		{"#80 and #4080", 0x3F80, 0x4080, false},
	} {
		got := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playsqt.sym", "SONG.SQT",
			turboPair(padded(a, c.size1), padded(b, c.size2)), quarks, files...)
		sameFrames(tt, aloneA, got[0], c.name+": the first AY")
		if c.both {
			sameFrames(tt, aloneB, got[1], c.name+": the second AY")
		} else {
			writes := 0
			for _, f := range got[1] {
				writes += f.Writes
			}
			assert.Zero(tt, writes, "%s: the second AY", c.name)
		}
	}
}

// A TurboSound pair whose second module gives an ornament before any sample (its row's ornament with sample 0) writes
// the ornament's place nowhere: the second module's variables (past the plugin's code, not loaded) start with no place
// whatever QC left there (#6000 planted: QC's memory, #4800: the screen).
func TestKitSqtOrnamentFirst(tt *testing.T) {
	plain := sqtModule([][]byte{{3, 36, 0x82, 0xA1}}, []sqtPosition{{[3][2]byte{{1, 0}, {1, 0}, {1, 0}}, 2}})
	ornament := sqtModule([][]byte{{3, 48, 0xC0, 0x10, 0xA1}, {3, 36, 0x82, 0xA1}},
		[]sqtPosition{{[3][2]byte{{1, 0}, {2, 0}, {2, 0}}, 2}})
	for _, planted := range []uint16{0x6000, 0x4800} {
		h := testkit.Start(tt, testkit.Spectrum128, true, "SONG.SQT", turboPair(plain, ornament), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT",
			testkit.Plugin(tt, "PLAYSQT"))
		at := testkit.Sym(tt, "playsqt.sym", "sqt.other") + testkit.Sym(tt, "playsqt.sym", "sqt.ornamentTo") -
			testkit.Sym(tt, "playsqt.sym", "sqt.swapped")
		h.M.Poke(at, byte(planted))
		h.M.Poke(at+1, byte(planted>>8))
		before := h.M.Bytes(planted, 5)
		frame, n := testkit.Sym(tt, "playsqt.sym", "sqt.playFrame"), 0
		h.M.Trace = func(pc uint16) {
			if pc == frame {
				if n++; n == 20 {
					h.Key('x')
				}
			}
		}
		require.NoError(tt, h.Run(200))
		assert.Empty(tt, h.Broken, "#%04X planted", planted)
		assert.Equal(tt, before, h.M.Bytes(planted, 5), "#%04X planted: its bytes", planted)
	}
}

// A file in the plugin's pages (ReasonAs's: an unpacker's) past 16K on a Pentagon 512: a TurboSound pair plays as the
// same file read by FnRead, frame by frame on both AYs (its tail from the pages, its second module moved up into page
// 1).
func TestKitSqtInPages(tt *testing.T) {
	tt.Parallel()
	const quarks = 600
	first, second := sqtTune(), sqtCommands(0x10)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSQT:sqt\r\n"), "SYS/QC/PLUGINS/PLAYSQT", testkit.Plugin(tt, "PLAYSQT")}
	for _, pair := range [][]byte{turboPair(padded(first, 16300), second), turboPair(padded(first, 9000), padded(second,
		9000))} {
		want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playsqt.sym", "SONG.SQT", pair, quarks, files...)
		got := testkit.MusicPlayedInPages(tt, testkit.Pentagon512, true, "playsqt.sym", "SONG.SQT", pair, quarks, files...)
		sameFrames(tt, want[0], got[0], "the first AY")
		sameFrames(tt, want[1], got[1], "the second AY")
	}
}
