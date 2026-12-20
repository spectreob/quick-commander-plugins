// Tests for the player (player.asm, PTSPlay) on PT2 modules (setup's bit 1, as Find tells by findStructure), built here
// (pt2Module) for the tables, the bytes of the tracks, the samples and the ornaments, the positions.
// The format: Docs/ProTracker/PT2Docs/PT2.TXT (PRO TRACKER 2.101 by GDC: the compiled module, the bytes of a channel,
// the player with its tables).
package playpt3

import (
	"fmt"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"

	"qc/plugins/testkit"
)

// pt2Module is a PT2 module built by a test: the header (the tempo, the number of positions, the loop position, the
// offsets of the 32 samples, sample 0's 0, and of the 16 ornaments, the patterns' offset, the name), the positions
// (pattern numbers, #FF after them), the patterns (6 bytes each: the offsets of the tracks of A, B and C), the tracks,
// the samples, the ornaments.
type pt2Module struct {
	tempo     byte
	loop      byte  // the position to loop to
	positions []int // the patterns
	patterns  [][3][]byte
	samples   map[int]pt2Sample
	ornaments map[int]ornament // a length, the loop, the offsets (in semitones, signed)
	name      string
}

// pt2Sample is a PT2 sample: its lines, a line a quark, from loop after the last.
type pt2Sample struct {
	loop  byte
	lines []pt2Line
}

// pt2Line is a line of a PT2 sample, 3 bytes: the noise (bits 7-3), the sign of the tone offset (bit 2: 1 adds it to
// the note's tone period, 0 takes it away), the masks (bit 1: no tone, bit 0: no noise); the amplitude (bits 7-4) and
// the offset's high 4 bits; the offset's low byte.
type pt2Line struct {
	volume  byte // the amplitude 0..15
	tone    int  // the offset added to the tone period, -#FFF..#FFF
	noise   byte // 0..31
	noTone  bool
	noNoise bool
}

func (l pt2Line) bytes() []byte {
	b0, offset := l.noise<<3, l.tone
	if offset >= 0 {
		b0 |= 4
	} else {
		offset = -offset
	}
	if l.noTone {
		b0 |= 2
	}
	if l.noNoise {
		b0 |= 1
	}
	return []byte{b0, l.volume<<4 | byte(offset>>8)&15, byte(offset)}
}

// pt2Plain is a sample line of the tone alone at volume v.
func pt2Plain(v byte) pt2Line { return pt2Line{volume: v, noNoise: true} }

// The bytes of a PT2 track (PT2.TXT, CHAN).
const (
	pt2EndLine     = 0x70 // the line's end, no note
	pt2Release     = 0xE0 // the channel off (sample 0); ends the line
	pt2EnvelopeOff = 0x7F
	pt2Stop        = 0x0C // the glissando or the portamento off
)

func pt2Note(n int) byte        { return byte(0x80 + n) }         // a note: 0 = C-1 .. 95 = B-8; ends the line
func pt2SetSample(n int) byte   { return byte(0xE0 + n) }         // sample 1..31
func pt2SetOrnament(n int) byte { return byte(0x60 + n) }         // ornament 0..15, 0 none
func pt2SetVolume(v int) byte   { return byte(0x10 + v) }         // volume 0..15
func pt2Skip(lines int) byte    { return byte(0x20 + lines - 1) } // decode the channel every that many lines, 1..64
func pt2Tempo(n int) []byte     { return []byte{0x0F, byte(n)} }  // the quarks a line

// pt2Glissando adds the step (signed) to the tone period a quark from its line on.
func pt2Glissando(step int) []byte { return []byte{0x0E, byte(step)} }

// pt2Envelope sets the envelope's shape (1..14) and period (its low byte first), the volume on the envelope.
func pt2Envelope(shape, period int) []byte {
	return []byte{byte(0x70 + shape), byte(period), byte(period >> 8)}
}

// pt2Portamento slides to the note of its line from the note before by the step a quark; distance is the tone
// periods' difference as PT2's compiler puts it after the step.
func pt2Portamento(step, distance int) []byte {
	return []byte{0x0D, byte(step), byte(distance), byte(distance >> 8)}
}

// pt2Noise is command code (#00..#0B) with n, added to the samples' noise.
func pt2Noise(code byte, n int) []byte { return []byte{code, byte(n)} }

// pt2Hold decodes the channel every 64 lines (PT2's most): the note of the line after it is held for the test's
// quarks.
var pt2Hold = pt2Skip(64)

// pt2Silent is a track of a line with no note held 64 lines (B and C where the test plays channel A).
var pt2Silent = track(pt2Hold, pt2EndLine)

// newPT2Module is a PT2 module of tempo 1, one pattern with channel A's track (B and C silent), sample 1 (the tone at
// volume 15) and ornament 0, none.
func newPT2Module(a ...any) *pt2Module {
	return &pt2Module{
		tempo: 1, positions: []int{0},
		patterns:  [][3][]byte{{track(a...), pt2Silent, pt2Silent}},
		samples:   map[int]pt2Sample{1: {0, []pt2Line{pt2Plain(15)}}},
		ornaments: map[int]ornament{0: {0, []int{0}}},
		name:      "PT2 test",
	}
}

func (s *pt2Module) bytes() []byte {
	b := make([]byte, 131)
	b[0], b[1], b[2] = s.tempo, byte(len(s.positions)), s.loop
	copy(b[101:], fmt.Sprintf("%-30.30s", s.name))
	for _, p := range s.positions {
		b = append(b, byte(p))
	}
	b = append(b, 0xFF)
	put16(b, 99, len(b))
	patterns := len(b)
	b = append(b, make([]byte, 6*len(s.patterns))...)
	for i, p := range s.patterns {
		for ch, t := range p {
			put16(b, patterns+6*i+2*ch, len(b))
			b = append(b, t...)
		}
	}
	for n := 1; n < 32; n++ {
		if smp, ok := s.samples[n]; ok {
			put16(b, 3+2*n, len(b))
			b = append(b, byte(len(smp.lines)), smp.loop)
			for _, l := range smp.lines {
				b = append(b, l.bytes()...)
			}
		}
	}
	for n := range 16 {
		if orn, ok := s.ornaments[n]; ok {
			put16(b, 67+2*n, len(b))
			b = append(b, byte(len(orn.offsets)), orn.loop)
			for _, o := range orn.offsets {
				b = append(b, byte(o))
			}
		}
	}
	return b
}

// play inits the module with looping and returns the player.
func (s *pt2Module) play(t *testkit.T) *player { return newPlayerAs(t, s.bytes(), 2, nil) }

// pt2Volumes is the volume table of ProTracker 2's player (PT2.TXT's INITVOL): volume v's row steps by 17v (by
// 17v+1 from 8 on, 256 at 15), amplitude a's value a*step/256 rounded.
func pt2Volumes() (table [256]byte) {
	step := 0
	for v := range 16 {
		for a := range 16 {
			x := a * step
			table[16*v+a] = byte(x>>8 + x>>7&1)
		}
		if step == 119 {
			step++
		}
		step += 17
	}
	return table
}

// A PT2 module plays with the tables of ProTracker 2's player: the note table TONE_TB (Vortex Tracker's Sound
// Tracker one) and the volume table INITVOL makes.
func TestPT2Tables(tt *testing.T) {
	t := testkit.New(tt)
	p := newPT2Module(pt2Hold, pt2SetSample(1), pt2Note(36), endTrack).play(t)
	assert.Equal(t, st, p.noteTable())
	assert.Equal(t, pt2Volumes(), [256]byte(p.m.Bytes(sym(t, "volumeTable"), 256)))
}

// The three channels play their notes with their samples (#E1..#FF) at volume 15, tone on and noise off in the
// mixer; #10+v sets the volume (v/15 of the sample's) from its line on, #E0 turns the channel off: silent, the tone
// register kept.
func TestPT2Channels(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2Note(36), pt2SetVolume(8), pt2EndLine, pt2Release, endTrack)
	s.patterns[0][1] = track(pt2Hold, pt2SetSample(1), pt2Note(48))
	s.patterns[0][2] = track(pt2Hold, pt2SetSample(1), pt2Note(60))
	p := s.play(t)
	p.play()
	assert.Equal(t, [3]int{st[36], st[48], st[60]}, p.tones())
	assert.Equal(t, [3]byte{15, 15, 15}, p.volumes())
	assert.Equal(t, byte(0x38), p.mixer(), "noise A, B, C off")
	assert.False(t, p.shapeWritten())
	assert.Equal(t, []byte{8, 0}, quarks(p, 2, (*ay).volumeA))
	assert.Equal(t, st[36], p.toneA())
	assert.Equal(t, [2]int{st[48], st[60]}, [2]int{p.tone(1), p.tone(2)})
}

// #20+n-1 decodes the channel every n lines.
func TestPT2Skip(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(3), pt2SetSample(1), pt2Note(36), pt2Skip(1), pt2Note(40), pt2Note(44), endTrack)
	assert.Equal(t, []int{st[36], st[36], st[36], st[40], st[44]}, quarks(s.play(t), 5, (*ay).toneA))
}

// A sample plays a line a quark, from its loop after its end: its amplitudes, its tone offsets (bit 2 set: added to
// the note's period, clear: taken away), its masks in the mixer (bit 1 the tone off, bit 0 the noise off).
func TestPT2Sample(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Hold, pt2SetSample(2), pt2Note(36), endTrack)
	s.samples[2] = pt2Sample{1, []pt2Line{
		{volume: 15, tone: 3, noNoise: true},
		{volume: 7, tone: -2, noNoise: true},
		{volume: 9, tone: 0x123, noNoise: true},
	}}
	p := s.play(t)
	type out struct {
		tone   int
		volume byte
	}
	got := quarks(p, 7, func(a *ay) out { return out{a.toneA(), a.volumeA()} })
	want := []out{}
	for i, d := range []int{3, -2, 0x123, -2, 0x123, -2, 0x123} {
		want = append(want, out{st[36] + d, []byte{15, 7, 9, 7, 9, 7, 9}[i]})
	}
	assert.Equal(t, want, got)
	assert.Equal(t, byte(0x08), p.mixer(), "the tone of A on, its noise off")

	s.samples[2] = pt2Sample{0, []pt2Line{{volume: 15, noTone: true}}}
	p = s.play(t)
	p.play()
	assert.Equal(t, byte(0x01), p.mixer(), "the noise of A on, its tone off")
	assert.Equal(t, byte(15), p.volumeA())
}

// An ornament (#60+n, 0 for none) shifts the note a line a quark, from its loop after its end; a note starts it again.
func TestPT2Ornament(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2SetOrnament(1), pt2Note(36), pt2EndLine, pt2EndLine, pt2EndLine,
		pt2Note(38), pt2SetOrnament(0), pt2Note(40), endTrack)
	s.ornaments[1] = ornament{1, []int{0, 12, -1}}
	tones := quarks(s.play(t), 6, (*ay).toneA)
	assert.Equal(t, []int{st[36], st[48], st[35], st[48], st[38], st[40]}, tones)
}

// #71..#7E sets envelope shape 1..14 and its period (the low byte first); the volume has bit 4 (the envelope) on every
// line of the sample (PT2's have no envelope mask), R13 is written only then (a new shape restarts the envelope). #7F
// turns the envelope off.
func TestPT2Envelope(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(1), pt2Envelope(14, 0x123), pt2SetSample(2), pt2Note(36), pt2EndLine, pt2EnvelopeOff,
		pt2EndLine, pt2Envelope(4, 0x40), pt2EndLine, endTrack)
	s.samples[2] = pt2Sample{0, []pt2Line{pt2Plain(12), pt2Plain(10)}}
	type out struct {
		volume  byte
		period  int
		shape   byte
		written bool
	}
	got := quarks(s.play(t), 4, func(a *ay) out { return out{a.volumeA(), a.envelope(), a.regs[13], a.wrote[13]} })
	assert.Equal(t, []out{{0x1C, 0x123, 14, true}, {0x1A, 0x123, 14, false}, {12, 0x123, 14, false},
		{0x1A, 0x40, 4, true}}, got)
}

// #0F and n: the tempo, n quarks a line from its line on.
func TestPT2Tempo(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2Tempo(3), pt2Note(36), pt2Note(40), pt2Note(44), endTrack)
	assert.Equal(t, []int{st[36], st[36], st[36], st[40], st[40], st[40], st[44]}, quarks(s.play(t), 7, (*ay).toneA))
}

// #0E and a step (signed): from the note of its line, the tone period goes on by the step every quark, through the
// lines with no note, till a note without it; in a line with no note, from the tone the channel has.
func TestPT2Glissando(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(3), pt2SetSample(1), pt2Glissando(16), pt2Note(36), pt2EndLine, pt2Note(40), endTrack)
	assert.Equal(t, []int{st[36], st[36] + 16, st[36] + 32, st[36] + 48, st[36] + 64, st[36] + 80, st[40], st[40]},
		quarks(s.play(t), 8, (*ay).toneA))

	s = newPT2Module(pt2Hold, pt2SetSample(1), pt2Glissando(-16), pt2Note(36), endTrack)
	assert.Equal(t, []int{st[36], st[36] - 16, st[36] - 32, st[36] - 48}, quarks(s.play(t), 4, (*ay).toneA))

	s = newPT2Module(pt2Skip(2), pt2SetSample(1), pt2Note(36), pt2Glissando(5), pt2EndLine, endTrack)
	assert.Equal(t, []int{st[36], st[36], st[36], st[36] + 5}, quarks(s.play(t), 4, (*ay).toneA))
}

// #0C turns the glissando (or the portamento) off: the tone stays where it has got to.
func TestPT2Stop(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(2), pt2SetSample(1), pt2Glissando(16), pt2Note(36), pt2Stop, pt2EndLine, endTrack)
	assert.Equal(t, []int{st[36], st[36] + 16, st[36] + 32, st[36] + 32}, quarks(s.play(t), 4, (*ay).toneA))
}

// #0D, a step and the distance (2 bytes, the tone periods' difference, skipped: PT2's compiler gets it wrong for a
// note at a pattern's start, PT2.TXT): from the note before, the tone slides by the step's size every quark toward
// the note of its line (the step's sign as it goes there, as Ay_Emul's PT2 player has it), and when it gets there
// that note plays.
func TestPT2Portamento(tt *testing.T) {
	t := testkit.New(tt)
	for _, c := range []struct {
		name           string
		from, to       int
		step, distance int
	}{
		{"up", 36, 48, -8, st[36] - st[48]},
		{"up, the step's sign the other's", 36, 48, 8, st[36] - st[48]},
		{"up, no distance", 36, 48, -8, 0},
		{"down", 48, 36, 8, st[36] - st[48]},
	} {
		s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2Note(c.from), pt2Hold, pt2Portamento(c.step, c.distance),
			pt2Note(c.to), endTrack)
		got := quarks(s.play(t), 33, (*ay).toneA)
		from, to, step := st[c.from], st[c.to], 8
		if to < from {
			step = -8
		}
		want := []int{from}
		for k := range 32 {
			tone := from + step*k
			if step < 0 && tone <= to || step > 0 && tone >= to {
				tone = to
			}
			want = append(want, tone)
		}
		assert.Equal(t, want, got, c.name)
	}
}

// A portamento of step 0 doesn't move the tone, toward a higher note or a lower one: the note before goes on (PT2.TXT's
// player takes the step's size off the distance a quark till it is past: with 0, never), not a step of #FF00.
func TestPT2PortamentoStepZero(tt *testing.T) {
	t := testkit.New(tt)
	for _, c := range []struct{ from, to int }{{24, 60}, {60, 24}} {
		distance := max(st[c.from]-st[c.to], st[c.to]-st[c.from])
		s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2Note(c.from), pt2Hold, pt2Portamento(0, distance),
			pt2Note(c.to), endTrack)
		assert.Equal(t, slices.Repeat([]int{st[c.from]}, 8), quarks(s.play(t), 8, (*ay).toneA), "%d to %d", c.from,
			c.to)
	}
}

// #00..#0B and n: n is added to the noise of the sample's lines (R6) from its line on.
func TestPT2Noise(tt *testing.T) {
	t := testkit.New(tt)
	for _, code := range []byte{0x00, 0x05, 0x0B} {
		s := newPT2Module(pt2Hold, pt2SetSample(2), pt2Noise(code, 5), pt2Note(36), endTrack)
		s.samples[2] = pt2Sample{0, []pt2Line{{volume: 15, noise: 3}, {volume: 15, noise: 7}}}
		p := s.play(t)
		assert.Equal(t, []byte{3 + 5, 7 + 5, 3 + 5}, quarks(p, 3, (*ay).noise), "#%02X", code)
		assert.Equal(t, byte(0), p.mixer(), "#%02X: the noise and the tone of A on", code)
	}
}

// The positions are pattern numbers (from +131, #FF after the last); after the last position the module goes on from
// its loop position, setting setup's bit 7; CurrentPosition points to the position playing.
func TestPT2Loop(tt *testing.T) {
	t := testkit.New(tt)
	s := newPT2Module(pt2Skip(1), pt2SetSample(1), pt2Note(36), endTrack)
	for _, n := range []int{40, 44} {
		s.patterns = append(s.patterns, [3][]byte{track(pt2Skip(1), pt2SetSample(1), pt2Note(n), endTrack), pt2Silent,
			pt2Silent})
	}
	s.positions, s.loop = []int{2, 0, 1}, 1
	p := s.play(t)
	var positions []int
	tones := quarks(p, 6, func(a *ay) int {
		positions = append(positions, int(p.m.Word(sym(t, "CurrentPosition")))-window-131)
		return a.toneA()
	})
	assert.Equal(t, []int{st[44], st[36], st[40], st[36], st[40], st[36]}, tones)
	assert.Equal(t, []int{0, 1, 2, 1, 2, 1}, positions)
	assert.Equal(t, byte(0x80), p.peek("Setup"), "the loop point passed")
}
