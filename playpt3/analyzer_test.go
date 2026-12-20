// The AY analyzer and the position bar of the music view (../common/analyzer.asm) in the PlayPT3 plugin: its Frame (the
// view's frame: the quarks played, then the AY's registers read back and drawn) on the modules of pt3_test.go at
// #C000.
package playpt3

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"qc/plugins/testkit"
)

// the analyzer's place: the 16 pixel rows of lines 19 and 20, columns 24..31 (analyzerCell), its bars from x 194
// (barsShown of them: x 192 and 193 a gap from the scroll box's side at 191, as the right panel's bands); bottom is
// its last row
const (
	analyzerCell        = 24
	barsShown           = 31
	analyzerTop, bottom = 152, 167
	positionRow         = 169 // the position bar: line 21's pixel row 1
)

// newAnalyzer is the player with the position bar's places as ShowFormat sets them for a PT3 module (its positions'
// count at +#65, their list at +#C9).
func newAnalyzer(t *testkit.T, module []byte, setup byte) *player {
	p := newPlayer(t, module, setup)
	assert.Equal(t, uint16(analyzerCell), sym(t, "AnalyzerCell"))
	assert.Equal(t, uint16(barsShown), sym(t, "BarsShown"))
	p.m.Load(sym(t, "PositionCountAt"), []byte{0x65, 0xC0})
	p.m.Load(sym(t, "PositionListAt"), []byte{0xC9, 0xC0})
	return p
}

// frame is a frame of the music view: Frame plays its quarks and draws the analyzer.
func (p *player) frame() {
	p.clearWrites()
	call(p.t, p.m, "Frame")
}

// bar is a bar of the analyzer: its height, peak and peak time.
func (p *player) bar(n int) [3]byte { return [3]byte(p.m.Bytes(sym(p.t, "Bars")+uint16(4*n), 3)) }

// column returns the rows above the bottom (0..15) where bar n (2 pixels wide at x 194+2n, 4 bars a byte from
// analyzerCell, the first byte's two left pixels the gap) is drawn; it fails the test if the bar's two pixels differ.
func (p *player) column(n int) (rows []int) {
	mask := byte(0xC0) >> (2 * ((n + 1) % 4))
	for y := bottom; y >= analyzerTop; y-- {
		switch p.m.Peek(testkit.PixelLine(y)+analyzerCell+uint16((n+1)/4)) & mask {
		case mask:
			rows = append(rows, bottom-y)
		case 0:
		default:
			p.t.Errorf("bar %d, row %d: one pixel of two", n, y)
		}
	}
	return rows
}

// drawn returns the bars that have pixels; it fails the test if the gap before the first (x 192, 193) has one.
func (p *player) drawn() (out []int) {
	for n := range barsShown {
		if len(p.column(n)) > 0 {
			out = append(out, n)
		}
	}
	for y := analyzerTop; y <= bottom; y++ {
		if p.m.Peek(testkit.PixelLine(y)+analyzerCell)&0xC0 != 0 {
			p.t.Errorf("row %d: a pixel in the gap from the scroll box", y)
		}
	}
	return out
}

// analyzed is what calcAnalyzer takes: the tones (6 bytes) and the volumes (3) read from the AY.
func (p *player) analyzed() []byte {
	return append(p.m.Bytes(sym(p.t, "analyzerTones"), 6), p.m.Bytes(sym(p.t, "analyzerVolumes"), 3)...)
}

// Play one quark before sampling the AY tones and volumes. Each sounding channel gets a bar at note/3
// with height volume-1 and a peak two pixels above it. Hold the peak for 15 frames. The bar falls a pixel
// per frame, then the peak falls a pixel every peak/4 frames.
func TestAnalyzerBars(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(1), note(36), release, skip(0), endLine, endTrack)
	p := newAnalyzer(t, s.bytes(), 0)
	p.frame()
	assert.Equal(t, append(p.regs[0:6:6], p.regs[8:11]...), p.analyzed(), "the AY's tones and volumes")
	assert.Equal(t, [3]byte{13, 16, 14}, p.bar(12))
	assert.Equal(t, []int{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15}, p.column(12))
	assert.Equal(t, []int{12}, p.drawn())
	for range 13 {
		p.frame() // A is silent from the second frame
	}
	assert.Equal(t, []int{0, 15}, p.column(12), "frame 14")
	p.frame()
	assert.Equal(t, [3]byte{0, 15, 4}, p.bar(12), "frame 15: the peak falls")
	assert.Equal(t, []int{15}, p.column(12), "frame 15")
	p.frame()
	assert.Equal(t, [3]byte{0, 15, 3}, p.bar(12), "frame 16")
	assert.Equal(t, []int{14}, p.column(12), "frame 16")
}

func TestAnalyzerLoudestAcrossAYs(tt *testing.T) {
	t := testkit.New(tt)
	for _, volumes := range [][3]byte{{15, 7, 3}, {3, 7, 15}} {
		p := newAnalyzer(t, newModule(hold, endTrack).bytes(), 0)
		p.second = &ay{}
		p.m.Poke(sym(t, "IsTurboSound"), 1)
		tone := st[36]
		for channel := range 3 {
			p.regs[2*channel], p.regs[2*channel+1] = byte(tone), byte(tone>>8)
			p.second.regs[2*channel], p.second.regs[2*channel+1] = byte(tone), byte(tone>>8)
		}
		p.regs[8], p.regs[9], p.second.regs[10] = volumes[0], volumes[1], volumes[2]
		call(t, p.m, "drawAnalyzer")
		assert.Equal(t, [3]byte{13, 16, 14}, p.bar(12), "volumes %v", volumes)
		assert.Equal(t, []int{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15}, p.column(12))
		p.regs[8], p.regs[9], p.second.regs[10] = 0, 0, 0
		call(t, p.m, "drawAnalyzer")
		assert.Equal(t, [3]byte{12, 16, 13}, p.bar(12), "one step after drawing a silent frame")
	}
}

// A low peak falls a pixel a frame once its 15 frames are over (peak/4 = 0: 1 frame), to the bottom and away.
func TestLowPeakFalls(tt *testing.T) {
	t := testkit.New(tt)
	s := newModule(skip(1), setSample(2), note(36), release, skip(0), endLine, endTrack)
	s.samples[2] = sample{0, []line{plain(2)}}
	p := newAnalyzer(t, s.bytes(), 0)
	p.frame()
	assert.Equal(t, [3]byte{0, 3, 14}, p.bar(12))
	assert.Equal(t, []int{0, 2}, p.column(12), "frame 1: the bar and the peak")
	for range 13 {
		p.frame()
	}
	var columns [][]int
	for range 4 {
		p.frame()
		columns = append(columns, p.column(12))
	}
	assert.Equal(t, [][]int{{2}, {1}, {0}, nil}, columns, "frames 15..18")
	assert.Equal(t, [3]byte{0, 0, 1}, p.bar(12))
}

// calcAnalyzer puts each channel with a volume above 1 on its bar (the tone's note/3: 0 above C-1's tone, 30 below
// F-8's, bar 31's notes A-8..B-8 on bar 30: barsShown bars drawn; any envelope bit and the tone's bits above the
// AY's 12 ignored) at height volume-1; a peak below the height moves 2 above it for 15 frames, a higher one stays.
// Bar 31 is left alone.
func TestCalcAnalyzer(tt *testing.T) {
	t := testkit.New(tt)
	p := newAnalyzer(t, newModule(hold, endTrack).bytes(), 0)
	tones, volumes, bars := sym(t, "analyzerTones"), sym(t, "analyzerVolumes"), sym(t, "Bars")
	calc := func(channels [3][2]int) {
		for i, c := range channels {
			p.m.Load(tones+uint16(2*i), []byte{byte(c[0]), byte(c[0] >> 8)})
			p.m.Poke(volumes+uint16(i), byte(c[1]))
		}
		call(t, p.m, "calcAnalyzer")
	}
	p.m.Load(bars+4*13, []byte{0, 20, 7})
	calc([3][2]int{{st[40], 15}, {st[95], 0x1F}, {0xFFF, 1}})
	assert.Equal(t, [][3]byte{{0, 0, 0}, {14, 20, 7}, {14, 16, 15}, {0, 0, 0}},
		[][3]byte{p.bar(0), p.bar(13), p.bar(barsShown - 1), p.bar(31)})
	calc([3][2]int{{st[0], 0}, {1, 3}, {0xFFF, 2}})
	assert.Equal(t, [][3]byte{{1, 3, 15}, {14, 20, 7}, {14, 16, 15}, {0, 0, 0}},
		[][3]byte{p.bar(0), p.bar(13), p.bar(barsShown - 1), p.bar(31)})
	calc([3][2]int{{st[40] | 0x7000, 15}, {0, 0}, {0, 0}}) // the bits a YM2149 reads back (PTSPlay's PT2: #70BD)
	assert.Equal(t, byte(14), p.bar(13)[0], "the AY's 12 bits")
}

// Each tone's bar is the first bar g whose last note (the note table's 3g+2: the periods going down) is not lower
// than it, 31 past them all, but 30 at most (barsShown-1: bar 31, A-8..B-8, isn't drawn, its notes on bar 30; bar
// 31 left alone): the note table's every period, one less and one more.
func TestCalcAnalyzerEveryNote(tt *testing.T) {
	t := testkit.New(tt)
	p := newAnalyzer(t, newModule(hold, endTrack).bytes(), 0)
	tones, volumes, bars := sym(t, "analyzerTones"), sym(t, "analyzerVolumes"), sym(t, "Bars")
	notes := p.noteTable()
	linear := func(tone int) int {
		for g := range 31 {
			if notes[3*g+2] <= tone {
				return g
			}
		}
		return 31
	}
	want := func(tone int) int { return min(linear(tone), barsShown-1) }
	for _, n := range notes {
		for _, tone := range []int{n - 1, n, n + 1} {
			p.m.Load(bars, make([]byte, 128))
			p.m.Load(tones, []byte{byte(tone), byte(tone >> 8), 0, 0, 0, 0})
			p.m.Load(volumes, []byte{15, 0, 0})
			call(t, p.m, "calcAnalyzer")
			assert.Equal(t, byte(14), p.bar(want(tone))[0], "tone #%03X: bar %d", tone, want(tone))
			assert.Zero(t, p.bar(31), "tone #%03X: bar 31", tone)
		}
	}
}

// positionModule has n positions of a line each (pattern 0: C-4).
func positionModule(n int) []byte {
	s := newModule(skip(1), setSample(1), note(36), endTrack)
	s.positions = make([]int, n)
	return s.bytes()
}

// positionBar is the position bar's line as the analyzer draws it: dots (#AA) but the first byte's two left pixels
// (x 192, 193: a gap from the scroll box), with the mark, 6 pixels at pixel at of the 64.
func positionBar(at int) []byte {
	bar := []byte{0x2A, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA}
	for x := at; x < at+6 && x < 64; x++ {
		bar[x/8] |= 0x80 >> (x % 8)
	}
	return bar
}

// The position bar marks position p of n at pixel p*56/(n-1)+2 (2 for a module of one position): x 194..199 for the
// first, 250..255 for the last.
func TestPositionBar(tt *testing.T) {
	t := testkit.New(tt)
	for n, marks := range map[int][]int{5: {2, 16, 30, 44, 58, 2}, 2: {2, 58, 2}, 1: {2, 2}} {
		p := newAnalyzer(t, positionModule(n), 0)
		for k, at := range marks {
			p.frame()
			assert.Equal(t, positionBar(at), p.m.Bytes(testkit.PixelLine(positionRow)+analyzerCell, 8),
				"%d positions, frame %d", n, k)
		}
	}
}

// quarksPerFrame = 3 (the view's f): a frame plays 3 quarks.
func TestFast(tt *testing.T) {
	t := testkit.New(tt)
	p := newAnalyzer(t, positionModule(5), 0)
	p.m.Poke(sym(t, "quarksPerFrame"), 3)
	p.frame()
	assert.Equal(t, window+0xC9+2, int(p.m.Word(sym(t, "CurrentPosition"))), "position 2")
	assert.Equal(t, positionBar(30), p.m.Bytes(testkit.PixelLine(positionRow)+analyzerCell, 8))
}

// Without looping, the frame that passes the loop point ends with CF (the view's next file); with looping it plays on.
func TestLoopPointEnd(tt *testing.T) {
	t := testkit.New(tt)
	for _, setup := range []byte{1, 0} {
		p := newAnalyzer(t, loopModule().bytes(), setup)
		var ends []bool
		for range 3 {
			p.frame()
			ends = append(ends, p.m.F()&1 != 0)
		}
		assert.Equal(t, []bool{false, false, setup == 1}, ends, "setup %d", setup)
	}
}

// errHang stops a routine that doesn't end (a Trace hook panics with it).
type errHang struct{}

// A module whose header says 0 positions (byte #65, which the player itself doesn't use): the position bar divides
// by #FF then, and the view's frame ends (3.11 divided by 0, the subtraction loop never ended: the view hung). A
// broken or converted module may have it; modules made by PT3 editors have the count.
func TestNoPositions(tt *testing.T) {
	t := testkit.New(tt)
	module := positionModule(3)
	module[sym(t, "ModulePositions")] = 0
	p := newAnalyzer(t, module, 0)
	step, steps, prev := sym(t, "positionDivideStep"), 0, p.m.Trace
	p.m.Trace = func(pc uint16) {
		if prev != nil {
			prev(pc)
		}
		if pc == step {
			if steps++; steps > 0x10000 { // more than any divisor from 1 up takes (56*255 at most)
				panic(errHang{})
			}
		}
	}
	defer func() {
		r := recover()
		_, hung := r.(errHang)
		assert.False(t, hung, "the view doesn't hang")
		if r != nil && !hung {
			panic(r)
		}
	}()
	p.frame()
}

// silenceModule sounds a line (position 0: C-4) and then is silent for good: its loop position is its last, a pattern
// whose track turns channel A off (as modules that stop at their end have it). With quiet, a silent pattern of 256
// lines comes first.
func silenceModule(quiet bool) *module {
	s := newModule(skip(1), setSample(1), note(36), endTrack)
	s.patterns = append(s.patterns, [3][]byte{track(skip(1), release, endTrack), silent, silent},
		[3][]byte{track(hold, release, endTrack), silent, silent})
	s.positions, s.loop = []int{0, 1}, 1
	if quiet {
		s.positions, s.loop = []int{2, 0, 1}, 2
	}
	return s
}

// The song's end by silence: SilenceFrames (250, 5 s) frames in a row with every volume 0 after a sound end a frame
// with CF, with looping too (the view then starts the song again); a quiet start (256 frames) doesn't count.
func TestSilenceEnd(tt *testing.T) {
	t := testkit.New(tt)
	assert.Equal(t, uint16(250), sym(t, "SilenceFrames"))
	for _, c := range []struct {
		quiet bool
		end   int // the frame (from 1) that ends
	}{{false, 1 + 250}, {true, 256 + 1 + 250}} {
		p := newAnalyzer(t, silenceModule(c.quiet).bytes(), 0)
		end := 0
		for f := 1; f <= c.end+5 && end == 0; f++ {
			p.frame()
			if p.m.F()&1 != 0 {
				end = f
			}
		}
		assert.Equal(t, c.end, end, "quiet start %t", c.quiet)
	}
}
