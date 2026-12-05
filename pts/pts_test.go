// The _PT plugin in QC: PT3, PT2, VT2.
package pts

import (
	"qc/plugins/testkit"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// The tests' music: One Man's (of Optical Brothers) modules, a PT3 and a PT2.
const (
	oneManPT3 = "testdata/One_Man_-_NONAME_(1999).pt3"
	oneManPT2 = "testdata/One_Man_-_RAVE.pt2"
)

// The PT3 and PT2 player (_PT, the link PT3 to it) plays SONG.PT3 (One Man's), the AY written each frame, line 22
// its format ("PT3.x : ") and name, line 23 its author; x in its 50th frame its end.
func TestKitPts(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT3)
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.PT3", module, "SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"),
		"SYS/QC/PLUGINS/PT3._PT", []byte{})
	frame := testkit.Sym(tt, "pts.sym", "pts.playFrame")
	frames := 0
	var line22, line23 string
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			frames++
			if frames == 50 {
				line22, line23 = h.Screen()[22], h.Screen()[23]
				h.Key('x')
			}
		}
	}
	require.NoError(tt, h.Run(100))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, 50, frames, "x in the 50th frame")
	assert.Regexp(tt, `^PT3\.\d : `, line22, "the format")
	assert.Contains(tt, line22, string(module[0x1E:0x1E+12]), "the name")
	assert.Contains(tt, line23, "Author: ONE MAN", "line 23")
	assert.Greater(tt, len(h.M.AY[0].Writes), 49*13, "the AY written each frame")
	assert.Empty(tt, h.Broken)
}

// ptsPlayed plays module (the file name, its extension sends it to _PT by the links PT3, PT2, VT2) with the _PT plugin
// for n frames and returns n+1 frames: frame 0 Init's (the view's first playFrame), frame k the quark k's (Frame's
// Play, the AY written in the frame it is computed in).
func ptsPlayed(tt *testing.T, name string, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "pts.sym", name, module, n, "SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"),
		"SYS/QC/PLUGINS/PT3._PT", []byte{}, "SYS/QC/PLUGINS/PT2._PT", []byte{}, "SYS/QC/PLUGINS/VT2._PT", []byte{})
}

// One Man's modules play as they played when the plugin was made (testdata/*.txt: 600 quarks, past their loops): the
// player (PTSPlay) kept as it is.
func TestKitPtsGolden(tt *testing.T) {
	tt.Parallel()
	t := testkit.New(tt)
	testkit.Golden(tt, "testdata/pt3.txt", ptsPlayed(tt, "SONG.PT3", t.Read(oneManPT3), 600))
	testkit.Golden(tt, "testdata/pt2.txt", ptsPlayed(tt, "SONG.PT2", t.Read(oneManPT2), 600))
}

// Vortex Tracker's text module (.vt2, "[Module]" its first line) isn't _PT's: the plugin answers "not mine" at once
// (no AY written; QC's text viewer shows it then: QC's tests).
func TestKitPtsVortexText(tt *testing.T) {
	tt.Parallel()
	text := "[Module]\r\nVortexTrackerII=1\r\nVersion=3.6\r\nTitle=Tears\r\nAuthor=\r\nNoteTable=2\r\nSpeed=3\r\n" +
		"PlayOrder=L0\r\n\r\n[Pattern0]\r\n....|..|--- .... ....|--- .... ....|--- .... ....\r\n"
	testkit.Declined(tt, "TEARS.VT2", []byte(text), "SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"),
		"SYS/QC/PLUGINS/VT2._PT", []byte{})
}

// A PT2 module of tempo 91 and 77 positions ("[M" its first bytes, as Vortex Tracker's text module's) plays: the text's
// The Vortex Tracker text signature is checked only for a .vt2 file.
func TestKitPtsPT2Bracket(tt *testing.T) {
	tt.Parallel()
	m := newPT2Module(pt2Hold, pt2SetSample(1), pt2Note(36), endTrack)
	m.tempo, m.positions = '[', make([]int, 'M')
	body := m.bytes()
	require.Equal(tt, "[M", string(body[:2]))
	writes := 0
	for _, f := range ptsPlayed(tt, "SONG.PT2", body, 50) {
		writes += f.Writes
	}
	assert.NotZero(tt, writes, "the AY written")
}

// turboPair is Vortex Tracker's TurboSound file: two PT3 modules and the tail "PT3!" size1 "PT3!" size2 "02TS".
func turboPair(first, second []byte) []byte {
	tail := []byte("PT3!..PT3!..02TS")
	tail[4], tail[5] = byte(len(first)), byte(len(first)>>8)
	tail[10], tail[11] = byte(len(second)), byte(len(second)>>8)
	return slices.Concat(first, second, tail)
}

// padded is the module with bytes past its end (a module's tables don't reach them) to n bytes.
func padded(m []byte, n int) []byte { return append(slices.Clone(m), make([]byte, n-len(m))...) }

// A TurboSound pair past the window (16K; its first module in it, its second within a page from its 256-byte block):
// on a machine with the plugin's pages (a Pentagon 512) its second module read into page 1 (at #C000 plus size1's low
// byte) and played on the second AY: both AYs as with the same modules' pair in the window (the bytes past the first
// padding it out), frame by frame (the second module plays with the first's note table and version: PTSPlay's
// pair). On a 128K (page 0 alone: the tail read over the window's start, then the start again) the first module
// alone, as a file of it, nothing on the second AY. A pair whose first module is past the window, a module past it,
// isn't played (its bytes past #FFFF would be the ROM's): the plugin's error "Module over 16K", either machine; a file
// shorter than a module's header and a position (PT3 #CA bytes, PT2 #84) is QC's.
func TestKitPtsTurboPages(tt *testing.T) {
	tt.Parallel()
	const quarks = 300
	first := testkit.New(tt).Read(oneManPT3)
	second := newModule(hold, setSample(1), note(40), endTrack).bytes()
	pair := turboPair(padded(first, 16300), second) // the second's own bytes up to the file's tail
	require.Greater(tt, len(pair), 0x4000)
	files := []any{"SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"), "SYS/QC/PLUGINS/PT3._PT", []byte{}}
	same := func(want, got []testkit.Frame, what string) {
		tt.Helper()
		for k := 1; k <= quarks; k++ {
			if !assert.Equal(tt, want[k].Regs, got[k].Regs, "%s, frame %d", what, k) {
				return
			}
		}
	}
	silent := func(frames []testkit.Frame, what string) {
		tt.Helper()
		writes := 0
		for _, f := range frames {
			writes += f.Writes
		}
		assert.Zero(tt, writes, "%s: the second AY", what)
	}
	want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "pts.sym", "SONG.PT3", turboPair(first, second), quarks,
		files...)
	got := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "pts.sym", "SONG.PT3", pair, quarks, files...)
	same(want[0], got[0], "Pentagon 512, the first AY")
	same(want[1], got[1], "Pentagon 512, the second AY")

	alone := ptsPlayed(tt, "SONG.PT3", first, quarks)
	got = testkit.MusicPlayedTurboOn(tt, testkit.Spectrum128, "pts.sym", "SONG.PT3", pair, quarks, files...)
	same(alone, got[0], "128K, the first AY")
	silent(got[1], "128K")

	for _, c := range []struct {
		name, file string
		body       []byte
	}{
		{"the first past the window", "SONG.PT3", turboPair(padded(first, 0x4100), second)},
		{"a module past the window", "SONG.PT3", padded(first, 0x4001)},
		{"a PT2 past the window", "SONG.PT2", padded(testkit.New(tt).Read(oneManPT2), 0x4001)},
	} {
		for _, machine := range []testkit.Clone{testkit.Pentagon512, testkit.Spectrum128} {
			h := testkit.Start(tt, machine, true, c.file, c.body, append(files, "SYS/QC/PLUGINS/PT2._PT", []byte{})...)
			require.NoError(tt, h.Run(50))
			assert.Equal(tt, testkit.ReasonError, h.Reason, "%s, %s", c.name, machine.Name)
			assert.Equal(tt, "Module over 16K", h.ErrorText, "%s, %s", c.name, machine.Name)
			assert.Empty(tt, h.Broken, "%s, %s", c.name, machine.Name)
		}
	}
	for _, c := range []struct {
		file string
		body []byte
	}{{"SONG.PT3", first[:0xC9]}, {"SONG.PT2", testkit.New(tt).Read(oneManPT2)[:0x83]}, {"SONG.PT3", []byte{1}}} {
		testkit.Declined(tt, c.file, c.body, append(files, "SYS/QC/PLUGINS/PT2._PT", []byte{})...)
	}
}

// Alone Coder's TurboSound (PT 3.7 on, byte 98 the number of patterns N, not a space; the second AY plays pattern
// N-1-p where the first plays p): on two AYs both play ("TS2" in line 23), on one AY the first alone ("TS1"); a 3.7
// module with the space there, or a version past 9, is a module alone (no mark, the second AY silent). A key back to
// QC leaves the AYs silent.
func TestKitPtsAloneTurbo(tt *testing.T) {
	tt.Parallel()
	alCo := func(signature string, n byte) []byte {
		s := newModule()
		s.signature = signature
		s.positions = []int{1} // N = 2: the first AY's pattern 1 (C-3), the second's 0 (C-4)
		s.patterns = [][3][]byte{{track(hold, setSample(1), note(48), endTrack), silent, silent},
			{track(hold, setSample(1), note(36), endTrack), silent, silent}}
		m := s.bytes()
		m[98] = n
		return m
	}
	for _, c := range []struct {
		name  string
		file  []byte
		turbo bool
		mark  string
	}{
		{"3.7, two AYs", alCo("ProTracker 3.7", 2), true, "TS2"},
		{"3.7, one AY", alCo("ProTracker 3.7", 2), false, "TS1"},
		{"3.9, two AYs", alCo("ProTracker 3.9", 2), true, "TS2"},
		{"3.7 with a space, two AYs", alCo("ProTracker 3.7", ' '), true, ""},
		{"3.: (past 9), two AYs", alCo("ProTracker 3.:", 2), true, ""},
	} {
		h := testkit.Start(tt, testkit.Spectrum128, c.turbo, "SONG.PT3", c.file, "SYS/QC/PLUGINS/_PT",
			testkit.Plugin(tt, "_PT"), "SYS/QC/PLUGINS/PT3._PT", []byte{})
		frame := testkit.Sym(tt, "pts.sym", "pts.playFrame")
		frames := 0
		secondSelections := 0
		var line23 string
		h.M.OnOut = func(port uint16, value byte) {
			if port == 0xFFFD && value == 0xFE {
				secondSelections++
			}
		}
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
		var regs [2][16]byte
		for chip := range 2 {
			regs[chip] = h.M.AY[chip].Regs
			assert.Equal(tt, []byte{0, 0, 0}, regs[chip][8:11], "%s: AY %d silent at the end (Mute)", c.name, chip+1)
		}
		tone := func(chip int) int { return int(regs[chip][0]) | int(regs[chip][1])<<8 }
		assert.Equal(tt, st[36], tone(0), "%s: the first AY's pattern 1", c.name)
		if c.mark == "TS2" {
			assert.Equal(tt, st[48], tone(1), "%s: the second AY's pattern 0", c.name)
		} else {
			assert.Empty(tt, h.M.AY[1].Writes, "%s: the second AY", c.name)
		}
		if !c.turbo {
			assert.Equal(tt, 1, secondSelections, "%s: select the second AY only during detection", c.name)
		}
	}
}

// The second part's tempo commands time the first part even on a machine with just one chip.
func TestKitPtsAloneTurboTempo(tt *testing.T) {
	tt.Parallel()
	s := newModule()
	s.signature = "ProTracker 3.7"
	s.positions = []int{1}
	s.patterns = [][3][]byte{
		{track(skip(1), setSample(1), command(9), note(48), 3, note(52), note(56), endTrack), silent, silent},
		{track(skip(1), setSample(1), note(36), note(40), note(44), endTrack), silent, silent},
	}
	body := s.bytes()
	body[98] = 2
	files := []any{"SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"), "SYS/QC/PLUGINS/PT3._PT", []byte{}}
	single := testkit.MusicPlayed(tt, "pts.sym", "SONG.PT3", body, 16, files...)
	turbo := testkit.MusicPlayedTurbo(tt, "pts.sym", "SONG.PT3", body, 16, files...)
	assert.Equal(tt, turbo[0][1:], single[1:], "first AY after initialization")
	var tones []int
	for _, frame := range single[1:8] {
		tones = append(tones, int(frame.Regs[0])|int(frame.Regs[1]&15)<<8)
	}
	assert.Equal(tt, []int{st[36], st[36], st[36], st[40], st[40], st[40], st[44]}, tones)
}

// A pair past the window whose read fails ends with QC's text (ValError 0). On a 128K only the tail is read:
// after its successful read a failure configured for the second read must leave the first module playable.
func TestKitPtsPairReadFails(tt *testing.T) {
	tt.Parallel()
	first := testkit.New(tt).Read(oneManPT3)
	second := newModule(hold, setSample(1), note(40), endTrack).bytes()
	const firstSize = 16300
	secondSize := ((firstSize + len(second) + 256) &^ 255) - firstSize - 1 // the footer starts at a block's last byte
	pair := turboPair(padded(first, firstSize), padded(second, secondSize))
	for _, machine := range []testkit.Clone{testkit.Pentagon512, testkit.Spectrum128} {
		for _, fails := range []int{1, 2} {
			h := testkit.Start(tt, machine, true, "SONG.PT3", pair, "SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"),
				"SYS/QC/PLUGINS/PT3._PT", []byte{})
			h.ReadFails = fails
			require.NoError(tt, h.Run(100))
			if machine.Pages == 1 && fails == 2 {
				assert.NotEqual(tt, testkit.ReasonError, h.Reason, "no second read on a 128K")
				assert.NotEmpty(tt, h.M.AY[0].Writes)
				continue
			}
			assert.Equal(tt, testkit.ReasonError, h.Reason, "%s, read %d failed", machine.Name, fails)
			assert.Empty(tt, h.ErrorText, "%s, read %d failed: QC's text", machine.Name, fails)
			assert.Empty(tt, h.Broken, "%s, read %d failed", machine.Name, fails)
		}
	}
}

// A PT2 channel at volume 0 (its volume table's row 0) stays silent after a pause (p, p: Mute, then Play): Mute writes
// the second AY's registers only with TurboSound (with one AY they are the row, which must stay 0).
func TestKitPtsVolume0Pause(tt *testing.T) {
	s := newPT2Module(pt2Hold, pt2SetSample(2), pt2SetVolume(0), pt2Note(36), endTrack)
	s.samples[2] = pt2Sample{0, []pt2Line{{volume: 9, noNoise: true}}}
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.PT2", s.bytes(), "SYS/QC/PLUGINS/_PT",
		testkit.Plugin(tt, "_PT"), "SYS/QC/PLUGINS/PT2._PT", []byte{})
	frame := testkit.Sym(tt, "pts.sym", "pts.playFrame")
	var volumes []byte
	h.M.Trace = func(pc uint16) {
		if pc != frame {
			return
		}
		volumes = append(volumes, h.M.AY[0].Regs[8])
		switch len(volumes) {
		case 5:
			h.Key('p')
			h.Key('p')
		case 15:
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(200))
	require.Len(tt, volumes, 15)
	for k, v := range volumes {
		assert.Zero(tt, v&0x1F, "volume A at frame %d", k)
	}
	assert.Empty(tt, h.Broken)
}

// A file in the plugin's pages (ReasonAs's: an unpacker's, a detector's) past 16K on a Pentagon 512: a TurboSound pair
// plays as the same file read by FnRead, frame by frame on both AYs (its tail taken from the pages, its second module
// moved up into page 1: from the window's end, from page 1's start), its tail across a page's end too; a pair whose
// first module is past the window, a module past it: "Module over 16K".
func TestKitPtsInPages(tt *testing.T) {
	tt.Parallel()
	const quarks = 300
	first := testkit.New(tt).Read(oneManPT3)
	second := newModule(hold, setSample(1), note(40), endTrack).bytes()
	files := []any{"SYS/QC/PLUGINS/_PT", testkit.Plugin(tt, "_PT"), "SYS/QC/PLUGINS/PT3._PT", []byte{}}
	for _, c := range []struct {
		what string
		pair []byte
	}{
		{"the second from page 1", turboPair(padded(first, 16300), second)},
		{"the second across the window's end", turboPair(padded(first, 9000), padded(second, 9000))},
		{"the tail across the window's end", turboPair(padded(first, 8000), padded(second, 0x4008-16-8000))},
		{"the first 16K", turboPair(padded(first, 0x4000), second)},
	} {
		want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "pts.sym", "SONG.PT3", c.pair, quarks, files...)
		got := testkit.MusicPlayedInPages(tt, testkit.Pentagon512, true, "pts.sym", "SONG.PT3", c.pair, quarks,
			files...)
		for chip := range 2 {
			for k := 1; k <= quarks; k++ {
				if !assert.Equal(tt, want[chip][k].Regs, got[chip][k].Regs, "%s, AY %d, frame %d", c.what, chip+1, k) {
					break
				}
			}
		}
	}
	for _, c := range []struct {
		what string
		body []byte
	}{
		{"the first past the window", turboPair(padded(first, 0x4100), second)},
		{"a module past the window", padded(first, 0x4001)},
	} {
		h := testkit.StartInPages(tt, testkit.Pentagon512, true, "SONG.PT3", c.body, files...)
		require.NoError(tt, h.Run(50))
		assert.Equal(tt, testkit.ReasonError, h.Reason, c.what)
		assert.Equal(tt, "Module over 16K", h.ErrorText, c.what)
		assert.Empty(tt, h.Broken, c.what)
	}
}
