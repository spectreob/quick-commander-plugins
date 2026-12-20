// Sound Tracker Pro modules and their expected AY frames, format labels and rejected input.
package playstp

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

// played is the module played by the plugin for n quarks (SONG.STP on a card).
func played(tt *testing.T, module []byte, n int) []testkit.Frame {
	tt.Helper()
	return testkit.MusicPlayed(tt, "playstp.sym", "SONG.STP", module, n, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSTP:stp\r\n"), "SYS/QC/PLUGINS/PLAYSTP", testkit.Plugin(tt, "PLAYSTP"))
}

// stpSample is a sample of a module made here: its loop's place (the players take it x4 in a byte: bit 7, the editor's
// mark of no loop, dropped) and its rows (b0: bits 0-3 the volume, 4 no tone, 7 no noise; b1: bit 0 the envelope, 1-7
// the noise's period; the tone's addition).
type stpSample struct {
	loop int
	rows [][3]int
}

// stpOrnament is an ornament of a module made here: its loop's place and the notes' additions.
type stpOrnament struct {
	loop      int
	additions []int
}

// stpText is the editor's text before a module's name (25 characters past it).
const stpText = "KSA SOFTWARE COMPILATION OF "

// stpModule is a Sound Tracker Pro module made here as the editor saves it: the delay, the editor's text and the name
// (none: a compiled module's, its positions right past the header), the patterns' rows (channels A, B, C, each ending
// with 0), the ornaments (#70 on), the samples (#61 on), the positions (each its pattern and transposition) and the
// loop's; the tables' words offsets from the module's start, the patterns' table, the ornaments' and the samples' in
// a row (Init_Id their count: the original's init adds the module's address to them), the words past the ornaments
// and samples given the first's.
func stpModule(delay byte, name string, patterns [][3][]byte, ornaments []stpOrnament, samples []stpSample,
	positions [][2]int, loop byte) []byte {
	b := make([]byte, 10)
	b[0] = delay
	if name != "" {
		b = fmt.Appendf(b, "%s%-25.25s", stpText, name)
	}
	put := func(at, v int) { binary.LittleEndian.PutUint16(b[at:], uint16(v)) }
	var rows []int
	for _, p := range patterns {
		for _, r := range p {
			rows = append(rows, len(b))
			b = append(b, r...)
		}
	}
	ornamentAt := make([]int, len(ornaments))
	for i, o := range ornaments {
		ornamentAt[i] = len(b)
		b = append(b, byte(o.loop), byte(len(o.additions)))
		for _, a := range o.additions {
			b = append(b, byte(a))
		}
	}
	sampleAt := make([]int, len(samples))
	for i, s := range samples {
		sampleAt[i] = len(b)
		b = append(b, byte(s.loop), byte(len(s.rows)))
		for _, r := range s.rows {
			b = append(b, byte(r[0]), byte(r[1]), byte(r[2]), byte(r[2]>>8))
		}
	}
	put(1, len(b))
	b = append(b, byte(len(positions)), loop)
	for _, p := range positions {
		b = append(b, byte(6*p[0]), byte(p[1]))
	}
	given := func(at []int, n int) []int { // the words past those given the first's
		w := slices.Repeat(at[:1], n)
		copy(w, at)
		return w
	}
	words := slices.Concat(rows, given(ornamentAt, 16), given(sampleAt, 15))
	put(3, len(b))
	put(5, len(b)+2*3*len(patterns))
	put(7, len(b)+2*(3*len(patterns)+16))
	b[9] = byte(len(words))
	for _, at := range words {
		b = binary.LittleEndian.AppendUint16(b, uint16(at))
	}
	return b
}

// made is the modules made here, by their names: "made" saved by the editor (its text and name), delay 3, its
// positions' patterns 0, 1, 2 then again transposed up an octave, down 5 and up 7, looping to the third; "made-plain"
// as a compiled one's (no text), delay 4, pattern 3 (channel A's end first, the next position a row past B's last row)
// and the others transposed up 3, down 2 and not, looping to the second. Samples: a tone falling to a held volume (no
// loop: bit 7, its last row's place), a vibrato (the tone's additions up and down), a noise drum (no tone, the noise's
// period rising, then silent), the tone and the noise both with additions (looped mid-sample), the envelope with a
// tone, the envelope alone (no tone, no noise), a long one of 32 rows looped from its 17th (the noise in some), the
// envelope with the tone and the noise at a low volume; ornaments: none, a chord, one looped from its third, one down
// an octave and up, one held at its last, a long one looped mid-way. Rows: skips (#80-#8F), the volume taken off
// (#F1-#FF), the glide (#F0, up and down, ended by an envelope's row), the envelope's shapes and periods (#C2-#CE; #C0:
// none written, its period read but not written, a channel on the envelope), an envelope's sample under an
// ornament (no envelope), the sound off (#D0), rows of nothing (#E0).
func made() map[string][]byte {
	samples := []stpSample{
		{0x85, [][3]int{{0x8F, 0, 0}, {0x8E, 0, 0}, {0x8D, 0, 0}, {0x8C, 0, 0}, {0x8B, 0, 0}, {0x8A, 0, 0}}},
		{0, [][3]int{{0x8D, 0, 1}, {0x8D, 0, 2}, {0x8D, 0, 1}, {0x8D, 0, 0}, {0x8D, 0, -1}, {0x8D, 0, -2},
			{0x8D, 0, -1}, {0x8D, 0, 0}}},
		{5, [][3]int{{0x1F, 0x02, 0}, {0x1D, 0x06, 0}, {0x1B, 0x0C, 0}, {0x18, 0x12, 0}, {0x14, 0x1E, 0},
			{0x90, 0, 0}}},
		{2, [][3]int{{0x0E, 0x08, 0x10}, {0x0C, 0x0A, 0}, {0x0B, 0x0C, -4}, {0x0A, 0x0E, 4}}},
		{0, [][3]int{{0x8F, 0x01, 0}, {0x8F, 0x01, 8}}},
		{0, [][3]int{{0x9F, 0x01, 0}}},
		{16, nil},
		{0, [][3]int{{0x05, 0x15, 0}, {0x85, 0x01, 0x10}}},
	}
	for i := range 32 {
		b0 := 0x80 | (15 - i/4)
		if i%8 == 7 {
			b0 &^= 0x80
		}
		samples[6].rows = append(samples[6].rows, [3]int{b0, 2 * (i + 1), i%8 - 4})
	}
	ornaments := []stpOrnament{
		{0, []int{0}},
		{0, []int{0, 4, 7}},
		{2, []int{12, 0, 3, 7}},
		{1, []int{0, -12, 0, 12}},
		{3, []int{24, 12, 7, 0}},
		{6, []int{0, 0, 12, 12, 0, 0, 7, 7, 3, 3, -5, -5}},
	}
	patterns := [][3][]byte{
		{
			{0x61, 0x71, 0x81, 0x19, 0x62, 0x70, 0x1D, 0x80, 0xF3, 0x20, 0xF1, 0xE0, 0x83, 0x64, 0x72, 0x25, 0x81, 0x67,
				0x75, 0x19, 0xD0, 0x61, 0x73, 0x1E, 0},
			{0x63, 0x70, 0x83, 0x30, 0x63, 0x30, 0x81, 0x68, 0x74, 0x24, 0xF0, 0x02, 0xE0, 0x83, 0x66, 0xC8, 0x10, 0x18,
				0},
			{0x85, 0x65, 0xCE, 0x08, 0x0D, 0x81, 0x62, 0x71, 0xF2, 0x2C, 0x80, 0xF0, 0xFE, 0x2B, 0xF0, 0x01, 0xE0, 0x81,
				0xC0, 0x20, 0x31, 0x83, 0xD0, 0},
		},
		{
			{0x87, 0x65, 0xCA, 0x04, 0x19, 0x83, 0x64, 0x71, 0xF5, 0x1E, 0x81, 0xFA, 0x20, 0x80, 0x22, 0xFF, 0x22, 0},
			{0x8F, 0x67, 0x73, 0x1C, 0},
			{0x81, 0x63, 0x70, 0x2A, 0x2A, 0x64, 0x28, 0x63, 0x2A, 0xE0, 0x68, 0xC2, 0x30, 0x2A, 0xC0, 0x30, 0xD0, 0xE0,
				0},
		},
		{
			{0x83, 0x66, 0xCC, 0x02, 0x0D, 0x66, 0xC0, 0x03, 0x0D, 0x81, 0x66, 0xCE, 0x02, 0x0D, 0x61, 0x70, 0x19, 0x83,
				0x64, 0x74, 0x19, 0},
			{0x81, 0x63, 0x70, 0x30, 0x63, 0x30, 0x64, 0x75, 0x30, 0x63, 0x70, 0x30, 0x63, 0x30, 0x63, 0x30, 0x64, 0x30,
				0x63, 0x30, 0},
			{0x80, 0x62, 0x71, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x82, 0x67, 0x39, 0x84, 0xD0, 0},
		},
		{
			{0x80, 0x61, 0x70, 0x19, 0x1D, 0x20, 0x25, 0x83, 0x62, 0x24, 0},
			{0x83, 0x66, 0xC4, 0x40, 0x0D, 0x87, 0x63, 0x70, 0x30, 0x81, 0x30, 0},
			{0x81, 0x63, 0x70, 0x30, 0x30, 0x30, 0x30, 0x30, 0x30, 0},
		},
	}
	return map[string][]byte{
		"made": stpModule(3, "QC STP TEST", patterns[:3], ornaments, samples,
			[][2]int{{0, 0}, {1, 0}, {2, 0}, {0, 12}, {1, -5}, {2, 7}}, 2),
		"made-plain": stpModule(4, "", patterns, ornaments, samples, [][2]int{{3, 0}, {1, 3}, {2, -2}, {0, 0}}, 1),
	}
}

// envelope is a module made here of C0 (the envelope none: R13 not written, its period byte read, R11 kept) and C1-CF
// (its shape and period): ornament 0 none, sample 1 the tone at volume 15, sample 2 the tone on the envelope (a C0
// heard), pattern 0 played as it is and 2 up.
func envelope() []byte {
	a := []byte{0x61, 0x70, 0xF1, 0x25, 0xC8, 0x10, 0x27, 0xC0, 0x20, 0x29, 0xCE, 0x30, 0x2B, 0xE0, 0x62, 0xCC, 0x02,
		0x2D, 0xC0, 0x05, 0x2D, 0xE0, 0}
	b := []byte{0x61, 0x70, 0xF1, 0x30, 0xE0, 0xE0, 0xE0, 0xE0, 0}
	return stpModule(3, "", [][3][]byte{{a, b, b}}, []stpOrnament{{0, []int{0}}},
		[]stpSample{{0, [][3]int{{0x8F, 0, 0}}}, {0, [][3]int{{0x8F, 0x01, 0}}}}, [][2]int{{0, 0}, {0, 2}}, 0)
}

// quark is a module made here of envelopes set and dropped in the same quark: A's C8 and B's C0 (KSA's player keeps one
// envelope a quark, the last channel's: the C0 drops the shape and its period, R11 kept), A's C8 and C's C0, and A's
// C4, then A's C8 with B's C0 (R11 the C4's still); samples and ornaments as envelope's.
func quark() []byte {
	rest := []byte{0x61, 0x70, 0x30, 0xE0, 0xE0, 0}
	a8 := []byte{0x62, 0x70, 0xC8, 0x10, 0x25, 0xE0, 0xE0, 0}
	c0 := []byte{0x62, 0x70, 0xC0, 0x05, 0x30, 0xE0, 0xE0, 0}
	return stpModule(3, "", [][3][]byte{
		{a8, c0, rest},
		{a8, rest, c0},
		{{0x62, 0x70, 0xC4, 0x20, 0x25, 0xC8, 0x10, 0x25, 0xE0, 0}, {0x61, 0x70, 0x30, 0x62, 0xC0, 0x05, 0x30, 0xE0, 0},
			{0x61, 0x70, 0x30, 0x30, 0xE0, 0}},
	}, []stpOrnament{{0, []int{0}}}, []stpSample{{0, [][3]int{{0x8F, 0, 0}}}, {0, [][3]int{{0x8F, 0x01, 0}}}},
		[][2]int{{0, 0}, {1, 0}, {2, 0}}, 0)
}

// Check the made, envelope and quark modules past their loop points. Reference frames are in
// testdata/<name>.txt (testkit.Golden) and the modules in testdata/<name>.stp
// (testkit.GoldenFile), PLUGINS_GOLDEN=write to write them anew.
func TestKitStpGolden(tt *testing.T) {
	tt.Parallel()
	const quarks = 600
	modules := made()
	modules["envelope"] = envelope()
	modules["quark"] = quark()
	for name, m := range modules {
		testkit.GoldenFile(tt, filepath.Join("testdata", name+".stp"), m)
		testkit.Golden(tt, filepath.Join("testdata", name+".txt"), played(tt, m, quarks))
	}
}

// Enter on a module saved by the editor (its "KSA SOFTWARE COMPILATION OF " and name): line 22 "STP   : " and its
// name; on a compiled one's module (no text), the file's long name; a key back to the panels as they were.
func TestKitStp(tt *testing.T) {
	ms := made()
	named, plain := ms["made"], ms["made-plain"]
	require.Equal(tt, stpText, string(named[10:38]), "made: the editor's text")
	require.NotEqual(tt, stpText, string(plain[10:38]), "made-plain: no text")
	for _, c := range []struct {
		module       []byte
		long, line22 string
	}{
		{named, "Named tune.stp", "STP   : QC STP TEST"},
		{plain, "Plain tune.stp", "STP   : Plain tune.stp"},
	} {
		line22, _ := testkit.Shown(tt, "playstp.sym", testkit.Long{Path: "TUNE.STP", Name: c.long}, c.module,
			20, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSTP:stp\r\n"), "SYS/QC/PLUGINS/PLAYSTP", testkit.Plugin(tt, "PLAYSTP"))
		assert.True(tt, strings.HasPrefix(line22, c.line22), "line 22: %q", line22)
	}
}

// A file whose positions don't make sense (none, the loop's past them, past the file's 16K) the plugin leaves to QC
// at once, no AY written: a text to QC's text viewer.
func TestKitStpNotMine(tt *testing.T) {
	testkit.Declined(tt, "SONG.STP", []byte(strings.Repeat("not a module\r\n", 40)), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSTP:stp\r\n"), "SYS/QC/PLUGINS/PLAYSTP",
		testkit.Plugin(tt, "PLAYSTP"))
}

// A module cut short is QC's though the window past the file still holds it whole (QC's page as the whole module left
// it: QC loads a file alone): its tables are checked against the file's length, not the window's; a file of a byte or
// two too.
func TestKitStpCut(tt *testing.T) {
	m := made()["made"]
	for _, n := range []int{1, 2, len(m) / 2} {
		testkit.DeclinedOver(tt, "SONG.STP", m[:n], m, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSTP:stp\r\n"), "SYS/QC/PLUGINS/PLAYSTP", testkit.Plugin(tt, "PLAYSTP"))
	}
}

// A module as KSA's player leaves it past its init (the tables' words added to the module's place then, Init_Id 0: the
// words addresses; the place pattern 0's channel A's word less the header, the rows right past it) plays as the module
// does, whatever the place (#C000; #C768, #8768 as compiled players put them), with the editor's text or none: the
// AY's registers the same frame by frame.
func TestKitStpInited(tt *testing.T) {
	tt.Parallel()
	const n = 300
	for _, name := range []string{"made", "made-plain"} {
		m := made()[name]
		want := played(tt, m, n)
		for _, base := range []int{0xC000, 0xC768, 0x8768} {
			inited := slices.Clone(m)
			words := int(binary.LittleEndian.Uint16(m[3:]))
			for i := range int(m[9]) {
				at := words + 2*i
				binary.LittleEndian.PutUint16(inited[at:], binary.LittleEndian.Uint16(m[at:])+uint16(base))
			}
			inited[9] = 0
			got := played(tt, inited, n)
			for k := range n + 1 {
				if !assert.Equal(tt, want[k].Regs, got[k].Regs, "%s at #%04X, frame %d", name, base, k) {
					break
				}
			}
		}
	}
}

// A module of Init_Id 0 with no editor's text whose rows start with note #4B ("K", the text's first byte) plays as at
// Init_Id given: the base from the whole text (Ay_Emul's), not from its first byte.
func TestKitStpInitedK(tt *testing.T) {
	tt.Parallel()
	const n = 60
	samples := []stpSample{{0, [][3]int{{0x8C, 0, 0}}}}
	rest := []byte{0x61, 0x70, 0xD0, 0xE0, 0}
	m := stpModule(3, "", [][3][]byte{{{0x4B, 0x61, 0x70, 0xD0, 0x30, 0}, rest, rest}}, []stpOrnament{{0, []int{0}}},
		samples, [][2]int{{0, 0}}, 0)
	require.Equal(tt, byte('K'), m[10])
	want := played(tt, m, n)
	for _, base := range []int{0xC000, 0xC768} {
		inited := slices.Clone(m)
		words := int(binary.LittleEndian.Uint16(m[3:]))
		for i := range int(m[9]) {
			at := words + 2*i
			binary.LittleEndian.PutUint16(inited[at:], binary.LittleEndian.Uint16(m[at:])+uint16(base))
		}
		inited[9] = 0
		got := played(tt, inited, n)
		for k := range n + 1 {
			if !assert.Equal(tt, want[k].Regs, got[k].Regs, "at #%04X, frame %d", base, k) {
				break
			}
		}
	}
}

// A note before its channel's first sample plays sample #61's (KSA's player takes its own bytes there, Ay_Emul the
// first sample): as the module with #61 before it. A note past the table (an ornament's addition: 96-127) takes the
// module's word 2*(its index less 96) (the original's table right before the module): R0-R1 those bits.
func TestKitStpSampleFirst(tt *testing.T) {
	tt.Parallel()
	samples := []stpSample{{0, [][3]int{{0x8C, 0, 0}}}, {0, [][3]int{{0x8F, 0, 0}}}}
	module := func(a []byte, ornament []int) []byte {
		rest := []byte{0x62, 0x70, 0xD0, 0xE0, 0}
		return stpModule(3, "", [][3][]byte{{a, rest, rest}}, []stpOrnament{{0, []int{0}}, {0, ornament}}, samples,
			[][2]int{{0, 0}}, 0)
	}
	const n = 60
	want := played(tt, module([]byte{0x61, 0x70, 0xF1, 0x30, 0xE0, 0}, []int{0}), n)
	got := played(tt, module([]byte{0x70, 0xF1, 0x30, 0xE0, 0}, []int{0}), n)
	for k := range n + 1 {
		if !assert.Equal(tt, want[k].Regs, got[k].Regs, "frame %d", k) {
			break
		}
	}
	assert.Equal(tt, byte(0x0C), want[n].Regs[8], "A's volume: sample #61's")

	past := module([]byte{0x61, 0x71, 0xF1, 0x50, 0xE0, 0}, []int{101 - 0x4F}) // #50: note #4F; 101 the module's word 5
	frames := played(tt, past, n)
	tone := int(binary.LittleEndian.Uint16(past[2*5:])) & 0xFFF
	assert.Equal(tt, tone, int(frames[n].Regs[0])|int(frames[n].Regs[1]&0x0F)<<8, "A's tone: the module's word 5")
}
