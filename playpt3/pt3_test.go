// Tests for the player (player.asm, PTSPlay) on PT3 modules, its routines run alone on the tests' machine (testkit):
// One Man's module (testdata) and small modules built here (module) for the tables, the track commands, the samples and
// the ornaments.
package playpt3

import (
	"fmt"
	"math"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// window is where QC loads a file, and where init takes the module (player.defaultModule = memory.Window).
const window = 0xC000

// ay is the AY-3-8912 as the player uses it: port #FFFD selects a register (and reads it back, as the analyzer
// does), #BFFD (A14 = 0) writes it: as many bits as the register has (Bulba's later players write the noise with
// bit 7 set, as the AY takes it).
type ay struct {
	regs  [16]byte
	reg   byte
	wrote [16]bool // the registers written since clearWrites

	// TurboSound: second is the second AY (nil: one AY), chosen by #FE to the register port (#FF: the first), as
	// NedoPC's TurboSound has it. With one AY #FE and #FF choose registers 14 and 15.
	second   *ay
	onSecond bool
}

// varAt is the address of the player's variable name of the first AY's (PTSPlay's chipVars in vars1).
func varAt(t *testkit.T, name string) uint16 { return sym(t, "vars1") + sym(t, "chipVars."+name) }

// sym is the address of the PlayPT3 plugin's name (playpt3.sym; the player's names as player.asm has them).
func sym(t *testkit.T, name string) uint16 { return t.SymIn("playpt3.sym", "pts."+name) }

// call runs the PlayPT3 plugin's routine name on m.
func call(t *testkit.T, m *testkit.Machine, name string) {
	t.Helper()
	if err := m.Call(sym(t, name)); err != nil {
		t.Fatalf("%s: %v", name, err)
	}
}

// muted is what the AY's mixer and volumes (R7..R10) are after Mute: the volumes 0, the mixer #FF (tone and noise
// off, the I/O ports outputs, as 3.11's pt3.asm left them).
func muted() []byte { return []byte{0xFF, 0, 0, 0} }

func (a *ay) out(port uint16, value byte) {
	if a.second != nil && port&0xC002 == 0xC000 && value >= 0xFE {
		a.onSecond = value == 0xFE
		return
	}
	if a.onSecond {
		a.second.out(port, value)
		return
	}
	if port&0x8002 == 0x8000 && port&0x4000 != 0 {
		a.reg = value & 15
	} else if port&0x8002 == 0x8000 {
		a.regs[a.reg], a.wrote[a.reg] = value&ayBits[a.reg], true
	}
}

// ayBits are the bits of the AY's registers: the tones' high bytes 4, the noise 5, the volumes 5, the shape 4.
var ayBits = [16]byte{0xFF, 0x0F, 0xFF, 0x0F, 0xFF, 0x0F, 0x1F, 0xFF, 0x1F, 0x1F, 0x1F, 0xFF, 0xFF, 0x0F, 0xFF, 0xFF}

func (a *ay) in(port uint16) byte {
	if a.onSecond {
		return a.second.in(port)
	}
	if port&0xC002 == 0xC000 {
		return a.regs[a.reg]
	}
	return 0xFF
}

func (a *ay) clearWrites() { a.wrote = [16]bool{} }

// tone is the tone period of channel ch (0..2), volume its volume register; toneA and volumeA are channel A's.
func (a *ay) tone(ch int) int    { return int(a.regs[2*ch]) | int(a.regs[2*ch+1])<<8 }
func (a *ay) volume(ch int) byte { return a.regs[8+ch] }
func (a *ay) toneA() int         { return a.tone(0) }
func (a *ay) volumeA() byte      { return a.volume(0) }
func (a *ay) tones() [3]int      { return [3]int{a.tone(0), a.tone(1), a.tone(2)} }
func (a *ay) volumes() [3]byte   { return [3]byte{a.volume(0), a.volume(1), a.volume(2)} }
func (a *ay) noise() byte        { return a.regs[6] }
func (a *ay) mixer() byte        { return a.regs[7] }
func (a *ay) envelope() int      { return int(a.regs[11]) | int(a.regs[12])<<8 }
func (a *ay) shapeWritten() bool { return a.wrote[13] }

// player is QC's code with a module at #C000 after init, and the AY.
type player struct {
	t *testkit.T
	m *testkit.Machine
	ay
}

// plugged is a 128K with the PlayPT3 plugin at plugin.At (its player, PTSPlay) and the module at #C000, setup set (as
// the plugin's view sets it for Init).
func plugged(t *testkit.T, module []byte, setup byte) *testkit.Machine {
	m := t.Machine(testkit.Block{Addr: 0x8000, Data: t.File("PLUGINS/PLAYPT3")}, testkit.Block{Addr: window, Data: module})
	m.Poke(sym(t, "Setup"), setup)
	return m
}

// newPlayer inits the module at #C000 and sets setup.
func newPlayer(t *testkit.T, module []byte, setup byte) *player {
	p := &player{t: t, m: plugged(t, module, 0)}
	p.m.OnOut, p.m.In = p.out, p.in
	call(t, p.m, "Init")
	p.m.Poke(sym(t, "Setup"), setup)
	return p
}

// start inits One Man's PT3 module (testdata, oneManPT3).
func start(t *testkit.T, setup byte) *player {
	return newPlayer(t, t.Read(oneManPT3), setup)
}

// newPlayerAs inits the module at #C000 as setup tells Init (bit 1: PT2; bits 4-5: TurboSound, %10 Alone Coder's) with
// second the second AY (nil: one AY), then sets setup 0 (looping), as View sets it after Init.
func newPlayerAs(t *testkit.T, module []byte, setup byte, second *ay) *player {
	p := &player{t: t, m: plugged(t, module, setup)}
	p.second = second
	p.m.OnOut, p.m.In = p.out, p.in
	call(t, p.m, "Init")
	p.m.Poke(sym(t, "Setup"), 0)
	return p
}

// play plays a quark.
func (p *player) play() {
	p.clearWrites()
	call(p.t, p.m, "Play")
}

// quarks plays n quarks and returns what f takes from the AY after each.
func quarks[T any](p *player, n int, f func(a *ay) T) []T {
	out := make([]T, n)
	for i := range out {
		p.play()
		out[i] = f(&p.ay)
	}
	return out
}

// peek reads a variable of the player.
func (p *player) peek(name string) byte { return p.m.Peek(sym(p.t, name)) }

// noteTable is the note table init has made: the tone periods of the 96 notes.
func (p *player) noteTable() (table [96]int) {
	at := sym(p.t, "NoteTable")
	for i := range table {
		table[i] = int(p.m.Word(at + uint16(2*i)))
	}
	return table
}

// Mute: all volumes 0, tone and noise off in the mixer; the envelope's shape (R13) not written, so the envelope
// goes on (3.11 wrote R13 0: a channel on the envelope silent after the music view's keys).
func TestMute(tt *testing.T) {
	p := start(testkit.New(tt), 0)
	for range 50 {
		p.play()
	}
	require.NotEqual(tt, []byte{0, 0, 0}, p.regs[8:11], "nothing plays")
	shape := p.regs[13]
	p.clearWrites()
	call(p.t, p.m, "Mute")
	assert.Equal(tt, muted(), p.regs[7:11])
	assert.False(tt, p.wrote[13], "R13 not written")
	assert.Equal(tt, shape, p.regs[13])
}

// With setup bit 0 the player sets bit 7 when the loop point is passed.
func TestNoLooping(tt *testing.T) {
	p := start(testkit.New(tt), 1)
	for range 20000 {
		if p.play(); p.peek("Setup")&0x80 != 0 {
			return
		}
	}
	tt.Error("no loop point in 20000 frames")
}

// A run of commands (a cut module with zeros after its end, a spoilt one) puts maxCommands of them on the stack at
// most, the rest not done: each had put its address there, the stack going down over the loader, the settings and
// the page table under QC's stack.
func TestCommandsBounded(tt *testing.T) {
	t := testkit.New(tt)
	run := []any{hold, setSample(1)}
	for range 300 {
		run = append(run, command(6)) // a command doing nothing
	}
	p := newPlayer(t, newModule(append(run, note(36), endTrack)...).bytes(), 0)
	sp, low := uint16(0), uint16(0xFFFF)
	p.m.Trace = func(uint16) {
		if r := p.m.Regs(); sp == 0 {
			sp = r.SP
		} else {
			low = min(low, r.SP)
		}
	}
	p.play()
	assert.Less(tt, int(sp)-int(low), 2*16+24, "the stack's depth")
	assert.Equal(tt, p.noteTable()[36], p.toneA(), "the note played")
}

// module is a PT3 module built by a test. The tracks are the bytes of the format (the helpers below); samples and
// ornaments are by number. bytes lays it out: the header, the positions, the patterns, the tracks, the samples,
// the ornaments.
type module struct {
	signature string // "ProTracker 3." and the subversion, or another text of 14 characters
	table     byte   // the note table: 0 Pro Tracker, 1 Sound Tracker, 2 ASM, 3 Real Sound
	tempo     byte
	loop      byte  // the position to loop to
	positions []int // the patterns
	patterns  [][3][]byte
	samples   map[int]sample
	ornaments map[int]ornament
	name      string
	author    string
}

type sample struct {
	loop  byte
	lines []line
}

type ornament struct {
	loop    byte
	offsets []int // in semitones
}

// line is a line of a sample.
type line struct {
	volume     byte // 0..15
	tone       int  // the tone offset
	noTone     bool // the masks: Tm, Nm, Em
	noNoise    bool
	noEnvelope bool
	keepTone   bool // ts, ns: the offsets accumulate
	keepNoise  bool
	slide      int // the volume slide: 1 up, -1 down, 0 none (sv, +-)
	noise      int // N4..N0: the noise offset, or with noNoise the envelope offset (-16..15)
}

func (l line) bytes() []byte {
	c := byte(l.noise&31) << 1
	b := l.volume & 15
	for _, f := range []struct {
		on  bool
		bit *byte
		v   byte
	}{
		{l.noEnvelope, &c, 1}, {l.slide != 0, &c, 0x80}, {l.slide > 0, &c, 0x40},
		{l.noNoise, &b, 0x80}, {l.keepTone, &b, 0x40}, {l.keepNoise, &b, 0x20}, {l.noTone, &b, 0x10},
	} {
		if f.on {
			*f.bit |= f.v
		}
	}
	return []byte{c, b, byte(l.tone), byte(l.tone >> 8)}
}

// plain is a sample line of the tone alone at volume v.
func plain(v byte) line { return line{volume: v, noNoise: true, noEnvelope: true} }

// The bytes of the tracks.
const (
	endLine     = 0xD0 // the line's end
	release     = 0xC0 // the channel off
	envelopeOff = 0xB0
	endTrack    = 0x00 // the pattern's end (channel A's track)
)

func note(n int) byte                { return byte(0x50 + n) }                      // a note: 0 = C-1 .. 95 = B-8; ends the line
func setSample(n int) byte           { return byte(0xD0 + n) }                      // sample 1..31
func setVolume(v int) byte           { return byte(0xC0 + v) }                      // volume 1..15
func setOrnament(n int) byte         { return byte(0x40 + n) }                      // ornament 0..15, the envelope kept
func setNoise(n int) byte            { return byte(0x20 + n) }                      // the noise's base 0..31
func skip(lines int) []byte          { return []byte{0xB1, byte(lines)} }           // decode the channel every that many lines
func command(n int) byte             { return byte(n) }                             // a command 1..9: its parameters after the line's end
func ornamentSample(o, s int) []byte { return []byte{byte(0xF0 + o), byte(2 * s)} } // the envelope off

// envelopeSample sets shape x (1..15) and period p and sample s; x = 0: the envelope off.
func envelopeSample(x, p, s int) []byte {
	if x == 0 {
		return []byte{0x10, byte(2 * s)}
	}
	return []byte{byte(0x10 + x), byte(p >> 8), byte(p), byte(2 * s)}
}

// envelope sets shape x (1..14) and period p, the sample kept.
func envelope(x, p int) []byte { return []byte{byte(0xB1 + x), byte(p >> 8), byte(p)} }

// hold decodes the channel every 256 lines: the note of the line after it is held for the test's quarks.
var hold = skip(0)

// silent is a track of 256 empty lines (B and C where the test plays channel A).
var silent = track(hold, endLine)

// track joins bytes, ints (as bytes) and byte slices.
func track(parts ...any) []byte {
	var b []byte
	for _, p := range parts {
		switch p := p.(type) {
		case byte:
			b = append(b, p)
		case int:
			b = append(b, byte(p))
		case []byte:
			b = append(b, p...)
		default:
			panic(fmt.Sprintf("track: %T", p))
		}
	}
	return b
}

// newModule is a module of version 3.6 with the Sound Tracker table, tempo 1, one pattern with channel A's track
// (B and C silent), ornament 0 as the editor has it and sample 1: the tone at volume 15.
func newModule(a ...any) *module {
	return &module{
		signature: "ProTracker 3.6", table: 1, tempo: 1, positions: []int{0},
		patterns:  [][3][]byte{{track(a...), silent, silent}},
		samples:   map[int]sample{1: {0, []line{plain(15)}}},
		ornaments: map[int]ornament{0: {0, []int{0}}},
		name:      "Test", author: "QC",
	}
}

func put16(b []byte, at, v int) { b[at], b[at+1] = byte(v), byte(v>>8) }

func (s *module) bytes() []byte {
	b := make([]byte, 201)
	copy(b, fmt.Sprintf("%-14.14s compilation of %-32.32s by %-32.32s ", s.signature, s.name, s.author))
	b[99], b[100], b[101], b[102] = s.table, s.tempo, byte(len(s.positions)), s.loop
	for _, p := range s.positions {
		b = append(b, byte(3*p))
	}
	b = append(b, 0xFF)
	put16(b, 103, len(b))
	patterns := len(b)
	b = append(b, make([]byte, 6*len(s.patterns))...)
	for i, p := range s.patterns {
		for ch, t := range p {
			put16(b, patterns+6*i+2*ch, len(b))
			b = append(b, t...)
		}
	}
	for n := range 32 {
		if smp, ok := s.samples[n]; ok {
			put16(b, 105+2*n, len(b))
			b = append(b, smp.loop, byte(len(smp.lines)))
			for _, l := range smp.lines {
				b = append(b, l.bytes()...)
			}
		}
	}
	for n := range 16 {
		if orn, ok := s.ornaments[n]; ok {
			put16(b, 169+2*n, len(b))
			b = append(b, orn.loop, byte(len(orn.offsets)))
			for _, o := range orn.offsets {
				b = append(b, byte(o))
			}
		}
	}
	return b
}

// play inits the module with looping and returns the player.
func (s *module) play(t *testkit.T) *player { return newPlayer(t, s.bytes(), 0) }

// st is Vortex Tracker II's Sound Tracker table (PT3NoteTable_ST), with the table's own quirks: #3FD for note 23
// (#3F0 by the octaves) and #10A for note 46.
var st = [96]int{
	0xEF8, 0xE10, 0xD60, 0xC80, 0xBD8, 0xB28, 0xA88, 0x9F0, 0x960, 0x8E0, 0x858, 0x7E0,
	0x77C, 0x708, 0x6B0, 0x640, 0x5EC, 0x594, 0x544, 0x4F8, 0x4B0, 0x470, 0x42C, 0x3FD,
	0x3BE, 0x384, 0x358, 0x320, 0x2F6, 0x2CA, 0x2A2, 0x27C, 0x258, 0x238, 0x216, 0x1F8,
	0x1DF, 0x1C2, 0x1AC, 0x190, 0x17B, 0x165, 0x151, 0x13E, 0x12C, 0x11C, 0x10A, 0xFC,
	0xEF, 0xE1, 0xD6, 0xC8, 0xBD, 0xB2, 0xA8, 0x9F, 0x96, 0x8E, 0x85, 0x7E,
	0x77, 0x70, 0x6B, 0x64, 0x5E, 0x59, 0x54, 0x4F, 0x4B, 0x47, 0x42, 0x3F,
	0x3B, 0x38, 0x35, 0x32, 0x2F, 0x2C, 0x2A, 0x27, 0x25, 0x23, 0x21, 0x1F,
	0x1D, 0x1C, 0x1A, 0x19, 0x17, 0x16, 0x15, 0x13, 0x12, 0x11, 0x10, 0xF,
}

// init makes the note table of the module's table number (its low 2 bits) and version: the Sound Tracker one for
// 1 in all versions; each table falls from note to note and halves from octave to octave (within 1: rounded
// from 3.4 on, truncated before, then corrected note by note); 3.3's Pro Tracker table differs from 3.4's.
func TestNoteTables(tt *testing.T) {
	t := testkit.New(tt)
	tables := map[string][]int{}
	for _, version := range "36" {
		for _, number := range []byte{0, 1, 2, 3, 5} {
			s := newModule(note(0))
			s.signature, s.table = "ProTracker 3."+string(version), number
			table := s.play(t).noteTable()
			tables[fmt.Sprintf("3.%c %d", version, number)] = table[:]
			for n := 1; n < 96; n++ {
				require.Less(t, table[n], table[n-1], "3.%c table %d note %d", version, number, n)
				if n >= 12 && number&3 != 1 { // the Sound Tracker table is checked below, quirks and all
					require.InDelta(t, float64(table[n-12])/2, table[n], 1.5, "3.%c table %d note %d", version, number, n)
				}
			}
		}
	}
	for _, k := range []string{"3.3 1", "3.6 1", "3.3 5", "3.6 5"} {
		assert.Equal(t, st[:], tables[k], k)
	}
	assert.Equal(t, []int{0xC21, 0xB73, 0xACE}, tables["3.3 0"][:3], "3.3: truncated")
	assert.Equal(t, []int{0xC22, 0xB73, 0xACF}, tables["3.6 0"][:3], "3.4 on: rounded")
	assert.NotEqual(t, tables["3.3 2"], tables["3.6 2"])
}

// init makes the volume table (volume x amplitude, each 0..15): from 3.5 on it is round(v*a/15), before it the
// "asymmetric" one of ptdoc.txt, a*(v+1)/16 truncated; volume 0 plays nothing.
func TestVolumeTables(tt *testing.T) {
	t := testkit.New(tt)
	for _, version := range "0456789" {
		s := newModule(note(0))
		s.signature = "ProTracker 3." + string(version)
		p := s.play(t)
		table := p.m.Bytes(sym(t, "volumeTable"), 256)
		for v := range 16 {
			for a := range 16 {
				want := int(math.Round(float64(v*a) / 15))
				if version < '5' {
					want = a * (v + 1) / 16
				}
				if v == 0 {
					want = 0
				}
				require.Equal(t, byte(want), table[v*16+a], "3.%c volume %d amplitude %d", version, v, a)
			}
		}
	}
}

// The version is the digit after "ProTracker 3."; anything else there (as in "Vortex Tracker II 1.0") is 6.
func TestVersion(tt *testing.T) {
	t := testkit.New(tt)
	for signature, want := range map[string]byte{
		"ProTracker 3.0": 0, "ProTracker 3.4": 4, "ProTracker 3.9": 9, "ProTracker 3.x": 6, "ProTracker 3./": 6,
		"Vortex Tracker II 1.0 module": 6,
	} {
		s := newModule(note(0))
		s.signature = signature
		assert.Equal(t, want, s.play(t).peek("Version"), signature)
	}
}

// The three channels play their notes: the tones from the note table, volume 15, tone on and noise off in the
// mixer; the envelope's shape (R13) is written only when a note sets it.
func TestThreeChannels(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(1), note(36), endTrack)
	s.patterns[0][1] = track(skip(0), setSample(1), note(48))
	s.patterns[0][2] = track(skip(0), setSample(1), note(60))
	p := s.play(t)
	p.play()
	assert.Equal(t, [3]int{st[36], st[48], st[60]}, p.tones())
	assert.Equal(t, [3]byte{15, 15, 15}, p.volumes())
	assert.Equal(t, byte(0x38), p.mixer(), "noise A, B, C off")
	assert.False(t, p.shapeWritten())
}

// A sample plays a line a quark, from its loop after its end; its tone offsets add to the note's tone, and with
// ts they accumulate (the lines without ts add to the sum so far but don't keep it).
func TestSample(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(2), note(36), endTrack)
	s.samples[2] = sample{1, []line{
		{volume: 15, tone: 3, noNoise: true, noEnvelope: true},
		{volume: 7, tone: -2, noNoise: true, noEnvelope: true},
		{volume: 9, tone: 1, keepTone: true, noNoise: true, noEnvelope: true},
	}}
	p := s.play(t)
	type out struct {
		tone   int
		volume byte
	}
	got := quarks(p, 7, func(a *ay) out { return out{a.toneA(), a.volumeA()} })
	want := []out{}
	for i, d := range []int{3, -2, 1, -1, 2, 0, 3} {
		want = append(want, out{st[36] + d, []byte{15, 7, 9, 7, 9, 7, 9}[i]})
	}
	assert.Equal(t, want, got)
	assert.Equal(t, byte(0x08), p.mixer(), "noise A off")
}

// An ornament shifts the note a line a quark, from its loop after its end (#Fx: with a sample, #4x: the sample
// kept, ornament 0 for none).
func TestOrnament(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), ornamentSample(1, 1), note(36), endLine, endLine, endLine, endLine,
		setOrnament(0), note(40), endTrack)
	s.ornaments[1] = ornament{1, []int{0, 12, -1}}
	tones := quarks(s.play(t), 6, (*ay).toneA)
	assert.Equal(t, []int{st[36], st[48], st[35], st[48], st[35], st[40]}, tones)
}

// A note shifted below C-1 plays C-1, above B-8 plays B-8 (#5F); shifted past 127 it is negative and plays C-1
// ("undefined" in ptdoc.txt).
func TestNoteRange(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), ornamentSample(2, 1), note(2), setOrnament(3), note(90), setOrnament(4), note(95),
		endTrack)
	s.ornaments[2] = ornament{0, []int{-5}}
	s.ornaments[3] = ornament{0, []int{10}}
	s.ornaments[4] = ornament{0, []int{40}}
	assert.Equal(t, []int{st[0], st[95], st[0]}, quarks(s.play(t), 3, (*ay).toneA))
}

// The volume slide of a sample (sv) goes up or down by 1 a quark, as far as ±15; the volume is kept within 0..15.
func TestVolumeSlide(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(2), note(36), endTrack)
	s.samples[2] = sample{0, []line{{volume: 8, slide: 1, noNoise: true, noEnvelope: true}}}
	p := s.play(t)
	assert.Equal(t, []byte{9, 10, 11, 12, 13, 14, 15, 15, 15}, quarks(p, 9, (*ay).volumeA))
	quarks(p, 10, (*ay).volumeA)
	assert.Equal(t, byte(15), p.m.Peek(varAt(t, "channelA")+uint16(sym(t, "chAmplitudeSlide"))))

	s.samples[2] = sample{0, []line{{volume: 4, slide: -1, noNoise: true, noEnvelope: true}}}
	p = s.play(t)
	assert.Equal(t, []byte{3, 2, 1, 0, 0}, quarks(p, 5, (*ay).volumeA))
	quarks(p, 15, (*ay).volumeA)
	assert.Equal(t, byte(0x100-15), p.m.Peek(varAt(t, "channelA")+uint16(sym(t, "chAmplitudeSlide"))))
}

// The noise (R6) is the base a track sets (#2x, in channel B as the editor puts it) plus the sample's offset
// (with ns accumulated); a sample line with Nm = 0 turns the channel's noise on in the mixer.
func TestNoise(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(2), note(36), endTrack)
	s.patterns[0][1] = track(hold, setNoise(5), endLine)
	s.samples[2] = sample{0, []line{{volume: 15, noise: 3, keepNoise: true, noEnvelope: true}}}
	p := s.play(t)
	assert.Equal(t, []byte{5 + 3, 5 + 6, 5 + 9}, quarks(p, 3, (*ay).noise))
	assert.Equal(t, byte(0), p.mixer(), "the noise and the tone of A on")

	s.samples[2] = sample{0, []line{{volume: 15, noise: 3, noEnvelope: true}}}
	assert.Equal(t, []byte{8, 8, 8}, quarks(s.play(t), 3, (*ay).noise))
}

// #1x sets envelope shape x, its period and a sample, #Bx shape x-1 and the period; R13 is written only then (a
// new shape restarts the envelope). The volume has bit 4 (the envelope) where the sample line has Em = 0. #B0
// and #10 turn the envelope off (#10 with a sample).
func TestEnvelope(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), envelopeSample(14, 0x123, 2), note(36), endLine, envelopeOff, endLine,
		envelope(4, 0x40), endLine, envelopeSample(0, 0, 2), endLine, endTrack)
	s.samples[2] = sample{0, []line{{volume: 12, noNoise: true}}}
	type out struct {
		volume  byte
		period  int
		shape   byte
		written bool
	}
	got := quarks(s.play(t), 5, func(a *ay) out { return out{a.volumeA(), a.envelope(), a.regs[13], a.wrote[13]} })
	assert.Equal(t, []out{
		{0x1C, 0x123, 14, true}, {0x1C, 0x123, 14, false}, {12, 0x123, 14, false}, {0x1C, 0x40, 4, true},
		{12, 0x40, 4, false},
	}, got)
}

// A sample line with Nm = 1 shifts the envelope's period by its N4..N0 (-16..15), accumulated with ns.
func TestEnvelopeOffset(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, envelopeSample(8, 0x200, 2), note(36), endTrack)
	s.samples[2] = sample{0, []line{{volume: 15, noNoise: true, noise: -2, keepNoise: true}}}
	assert.Equal(t, []int{0x200 - 2, 0x200 - 4, 0x200 - 6}, quarks(s.play(t), 3, (*ay).envelope))

	s.samples[2] = sample{0, []line{{volume: 15, noNoise: true, noise: 5}}}
	assert.Equal(t, []int{0x205, 0x205, 0x205}, quarks(s.play(t), 3, (*ay).envelope))
}

// Command 8, delay and step: the envelope's period goes on by the step every delay quarks.
func TestEnvelopeSlide(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, envelopeSample(14, 0x100, 1), command(8), note(36), 2, 0x10, 0, endTrack)
	assert.Equal(t, []int{0x100, 0x100, 0x110, 0x110, 0x120, 0x120}, quarks(s.play(t), 6, (*ay).envelope))
}

// Command 1 (glissando), delay and step: the tone goes on by the step every delay quarks, with no end.
func TestGlissando(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(1), command(1), note(36), 1, 16, 0, endTrack)
	assert.Equal(t, []int{st[36], st[36] + 16, st[36] + 32, st[36] + 48}, quarks(s.play(t), 4, (*ay).toneA))

	s = newModule(hold, setSample(1), command(1), note(36), 3, 0xF0, 0xFF, endTrack)
	assert.Equal(t, []int{st[36], st[36], st[36], st[36] - 16, st[36] - 16, st[36] - 16, st[36] - 32},
		quarks(s.play(t), 7, (*ay).toneA))
}

// The PT3.7 rule (Alone Coder's; VT II r7, PTxPlay, PTSPlay, each player of build.Player): a glissando of delay 0 in
// a module of 3.7 and later moves the tone by its step once; before 3.7 it doesn't move (as with QC 3.11's r6 always).
func TestGlissandoRule(tt *testing.T) {
	t := testkit.New(tt)
	for version, step := range map[string]int{"6": 0, "7": 16, "8": 16} {
		s := newModule(hold, setSample(1), command(1), note(36), 0, 16, 0, endTrack)
		s.signature = "ProTracker 3." + version
		assert.Equal(t, []int{st[36], st[36] + step, st[36] + step, st[36] + step}, quarks(s.play(t), 4, (*ay).toneA),
			"3."+version)
	}
}

// Command 2 (portamento), delay, the limit (skipped) and step: from the note before, the tone slides toward the
// new note (the step's sign is turned to go there), and when it gets there the new note plays.
func TestPortamento(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(1), note(36), skip(64), command(2), note(48), 1, 0, 0, 8, 0, endTrack)
	got := quarks(s.play(t), 33, (*ay).toneA)
	want := []int{st[36]}
	for k := 0; k < 32; k++ {
		if tone := st[36] - 8*k; tone > st[48] {
			want = append(want, tone)
		} else {
			want = append(want, st[48])
		}
	}
	assert.Equal(t, want, got)
}

// A portamento of step 0 (Vortex Tracker II's trfuncs.pas: the step's sign turned, -0; the slide there when it is at
// least the distance, 0 >= a higher note's negative one): toward a higher note the new note a quark on, toward a lower
// one the note before goes on, not a step of #FF00 (PT2's step 0: TestPT2PortamentoStepZero).
func TestPortamentoStepZero(tt *testing.T) {
	t := testkit.New(tt)
	for _, c := range []struct {
		from, to int
		want     []int
	}{
		{36, 48, []int{st[36], st[36], st[48], st[48]}},
		{48, 36, []int{st[48], st[48], st[48], st[48]}},
	} {
		s := newModule(skip(1), setSample(1), note(c.from), skip(64), command(2), note(c.to), 1, 0, 0, 0, 0, endTrack)
		assert.Equal(t, c.want, quarks(s.play(t), 4, (*ay).toneA), "%d to %d", c.from, c.to)
	}
}

// A portamento from inside a portamento: from 3.6 on it goes on from the tone it has got to, before 3.6 from the
// first note's tone again.
func TestPortamentoVersions(tt *testing.T) {
	t := testkit.New(tt)
	for version, from := range map[string]int{"5": 0, "6": -40} {
		s := newModule(skip(1), setSample(1), note(36), skip(5), command(2), note(48), 1, 0, 0, 8, 0,
			command(2), note(60), 1, 0, 0, 8, 0, endTrack)
		s.signature = "ProTracker 3." + version
		got := quarks(s.play(t), 8, (*ay).toneA)
		assert.Equal(t, []int{st[36] - 32, st[36] + from, st[36] + from - 8}, got[5:], "3."+version)
	}
}

// Commands 3 and 4: the sample and the ornament start at that line.
func TestSampleAndOrnamentPosition(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(2), command(3), note(36), 2, endTrack)
	s.samples[2] = sample{0, []line{plain(1), plain(2), plain(3), plain(4)}}
	assert.Equal(t, []byte{3, 4, 1, 2, 3}, quarks(s.play(t), 5, (*ay).volumeA))

	s = newModule(hold, setSample(1), setOrnament(4), command(4), note(36), 1, endTrack)
	s.ornaments[4] = ornament{0, []int{0, 1, 2, 3}}
	assert.Equal(t, []int{st[37], st[38], st[39], st[36], st[37]}, quarks(s.play(t), 5, (*ay).toneA))
}

// Command 5 (vibrato), on and off: the channel sounds for on quarks, is silent for off, and so on; the tone
// register keeps the note meanwhile.
func TestVibrato(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(hold, setSample(1), command(5), note(36), 2, 1, endTrack)
	p := s.play(t)
	assert.Equal(t, []byte{15, 15, 0, 15, 15, 0, 15}, quarks(p, 7, (*ay).volumeA))
	assert.Equal(t, st[36], p.toneA())
}

// Command 9: the tempo, quarks a line.
func TestTempo(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(1), command(9), note(36), 3, note(40), note(44), endTrack)
	assert.Equal(t, []int{st[36], st[36], st[36], st[40], st[40], st[40], st[44]}, quarks(s.play(t), 7, (*ay).toneA))
}

// Alone Coder's TurboSound (PT 3.7 and on, Kind %10: byte 98 the number of patterns N, the second AY playing pattern
// N-1-p where the first plays p; ptdoc37x.txt) has one tempo: command 9 in either AY's track sets it for both, their
// lines going on together.
func TestTurboSoundTempo(tt *testing.T) {
	t := testkit.New(tt)
	for chip, name := range []string{"first", "second"} {
		var tracks [2][]byte
		for c := range tracks {
			tracks[c] = track(skip(1), setSample(1), note(36+12*c), note(40+12*c), note(44+12*c), endTrack)
		}
		tracks[chip] = track(skip(1), setSample(1), command(9), note(36+12*chip), 3, note(40+12*chip),
			note(44+12*chip), endTrack)
		s := newModule()
		s.signature = "ProTracker 3.7"
		s.positions = []int{1} // N = 2: the first AY's pattern 1, the second's 0
		s.patterns = [][3][]byte{{tracks[1], silent, silent}, {tracks[0], silent, silent}}
		module := s.bytes()
		module[98] = 2
		p := newPlayerAs(t, module, 0x20, &ay{})
		got := quarks(p, 7, func(a *ay) [2]int { return [2]int{a.toneA(), a.second.toneA()} })
		var want [][2]int
		for _, n := range []int{36, 36, 36, 40, 40, 40, 44} {
			want = append(want, [2]int{st[n], st[n+12]})
		}
		assert.Equal(t, want, got, "the tempo in the %s AY's track", name)
	}
}

// #Cx sets the volume (x/15 of the sample's), #C0 turns the channel off: silent, the tone register kept.
func TestVolumeAndRelease(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(1), note(36), setVolume(8), note(36), release, endTrack)
	p := s.play(t)
	assert.Equal(t, []byte{15, 8, 0}, quarks(p, 3, (*ay).volumeA))
	assert.Equal(t, st[36], p.toneA())
}

// loopModule has two positions of a line each, patterns 0 (C-4) and 1 (E-4), and loops to position 1.
func loopModule() *module {
	s := newModule(skip(1), setSample(1), note(36), endTrack)
	s.patterns = append(s.patterns, [3][]byte{track(skip(1), setSample(1), note(40), endTrack), silent, silent})
	s.positions, s.loop = []int{0, 1}, 1
	return s
}

// With looping, after the last position the module goes on from its loop position; CurrentPosition points to the
// position playing.
func TestLoop(tt *testing.T) {
	t := testkit.New(tt)
	p := loopModule().play(t)
	var positions []int
	tones := quarks(p, 5, func(a *ay) int {
		positions = append(positions, int(p.m.Word(sym(t, "CurrentPosition")))-window-201)
		return a.toneA()
	})
	assert.Equal(t, []int{st[36], st[40], st[40], st[40], st[40]}, tones)
	assert.Equal(t, []int{0, 1, 1, 1, 1}, positions)
	assert.Equal(t, byte(0x80), p.peek("Setup"), "the loop point passed")
}

// Without looping (setup bit 0) the end of the positions sets setup bit 7 and mutes the AY (R13, the envelope's
// shape, not written: 3.11 wrote it 0), and the player stays silent. PTSPlay's loop point silences the volumes
// alone (its checkLoop: the mixer as playChip cleared it); the music view's Mute then writes the mixer #FF.
func TestNoLoopingMutes(tt *testing.T) {
	t := testkit.New(tt)
	p := newPlayer(t, loopModule().bytes(), 1)
	assert.Equal(t, []byte{15, 15}, quarks(p, 2, (*ay).volumeA))
	want := muted()
	want[0] = 0
	for range 3 {
		p.play()
		assert.Equal(t, want, p.regs[7:11])
		assert.False(t, p.wrote[13])
		assert.Equal(t, byte(0x81), p.peek("Setup"))
	}
}
