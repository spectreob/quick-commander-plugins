// The music detector _MZ (Enter on a TR-DOS code file or type m file: the links C and M) on the plugins' kit's host
// (testkit): the module goes on at #C000 through ReasonAs to the player of its format. A file with no module is QC's.
package muz

import (
	"bytes"
	"encoding/binary"
	"math/rand/v2"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// The tests' modules: One Man's (of Optical Brothers), _PT's, a PT3 and a PT2.
const (
	oneManPT3 = "../pts/testdata/One_Man_-_NONAME_(1999).pt3"
	oneManPT2 = "../pts/testdata/One_Man_-_RAVE.pt2"
)

// junk is n bytes of code or data no module is in (the same for the same seed).
func junk(seed uint64, n int) []byte {
	r := rand.New(rand.NewPCG(seed, 1))
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(r.Uint32())
	}
	return b
}

// glued is a file of at bytes of junk, the module, after bytes of junk.
func glued(at int, module []byte, after int) []byte {
	return slices.Concat(junk(uint64(at), at), module, junk(uint64(at)+7, after))
}

// muzFiles are the plugins' files: _MZ and its links (muz/LINKS), _PT and its, as the kit has them.
func muzFiles(t *testkit.T) []any {
	return []any{"SYS/QC/PLUGINS/_MZ", t.File("_MZ"), "SYS/QC/PLUGINS/C!!._MZ", []byte{}, "SYS/QC/PLUGINS/M._MZ", []byte{},
		"SYS/QC/PLUGINS/_PT", t.File("_PT"), "SYS/QC/PLUGINS/PT3._PT", []byte{}, "SYS/QC/PLUGINS/PT2._PT", []byte{}}
}

// detected runs _MZ on the file name (GAME.C: its link C; TUNE.M: M) alone (ReasonAs then finds no plugin) and
// returns its host at the end, the contract kept.
func detected(tt *testing.T, name string, file []byte) *testkit.Host {
	tt.Helper()
	return detectedOn(tt, testkit.Spectrum128, name, file)
}

// detectedOn is detected on the machine c.
func detectedOn(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	t := testkit.New(tt)
	h := testkit.Start(tt, c, false, name, file, muzFiles(t)[:6]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// found checks that _MZ found the module of the kind (ext) at the file's offset at: ReasonAs with the extension and
// the length, the module's bytes at #C000.
func found(tt *testing.T, name string, file []byte, at int, ext string, length int, what string) {
	tt.Helper()
	h := detected(tt, name, file)
	require.Equal(tt, testkit.ReasonAs, h.Reason, what)
	assert.Equal(tt, ext, h.AsExt, what)
	assert.Equal(tt, length, h.AsLength, what)
	assert.Equal(tt, file[at:at+length], h.M.RAM[0][:length], "%s: the module at #C000", what)
}

// A PT3 module (by its text, in the whole window) and a PT2 one (by its structure, in its first 3K) in a code file: at
// its start, at odd offsets, after PT2's own player (#A1F), at the window's end (PT3: the module read from its block,
// FnRead), at the file's end; a type m file the module alone; the length the module's own (its samples' and
// ornaments' end).
func TestMuzFound(tt *testing.T) {
	t := testkit.New(tt)
	for _, c := range []struct {
		ext, path string
	}{{"PT3", oneManPT3}, {"PT2", oneManPT2}} {
		module := t.Read(c.path)
		ats := []int{0, 1, 0x123, 0xA1F, 0xBFF}
		if c.ext == "PT3" {
			ats = append(ats, 0x2ABC, 0x3FFF-len(module), 0x3D00)
		}
		for _, at := range ats {
			found(tt, "GAME.C", glued(at, module, 0x2000), at, c.ext, len(module), c.ext)
		}
		found(tt, "GAME.C", glued(0x555, module, 0), 0x555, c.ext, len(module), c.ext+" at the file's end")
		found(tt, "TUNE.M", module, 0, c.ext, len(module), c.ext+" as a type m file")
	}
}

// A module across the window's end reads its block's 16K (one read) or, past 16K from its block, the window's last
// bytes first (two). A module with data past 16K from its start is left to QC.
func TestMuzAcrossWindow(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT3)
	file := glued(0x3D00, module, 0x2000)
	h := detected(tt, "GAME.C", file)
	assert.Equal(tt, 1, reads(h), "the block's 16K")
	long := append(slices.Clone(module), junk(3, 0x4000-len(module)+0x100)...)
	long[0x69], long[0x6A] = 0xC0, 0x3F // sample 0 at #3FC0, its 32 lines past 16K
	long[0x3FC1] = 32
	file = glued(0x3E23, long, 0x1000)
	h = detected(tt, "GAME.C", file)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "past 16K")
	assert.True(tt, bytes.Equal(file[:0x4000], h.M.RAM[0][:0x4000]), "the original window for the next plugin")
	short := slices.Clone(file[:0x3E23+0x3FF0])
	short[0x3E23+0x69] = 0xC2
	short[0x3E23+0x3FC3] = 11 // the last sample ends exactly at the file's end
	found(tt, "GAME.C", short, 0x3E23, "PT3", 0x3FF0, "the file's end")

	h = testkit.Start(tt, testkit.Spectrum128, false, "GAME.C", file, muzFiles(testkit.New(tt))[:6]...)
	h.ReadFails = 1
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, testkit.ReasonError, h.Reason, "a read failed")
	assert.Empty(tt, h.ErrorText, "QC's text")
	assert.Empty(tt, h.Broken)
}

// reads is the FnRead calls the plugin made.
func reads(h *testkit.Host) int {
	n := 0
	for _, d := range h.Done {
		if d.Point == testkit.Call && d.A == testkit.FnRead {
			n++
		}
	}
	return n
}

// A PT3 module without its text ("ProTracker 3.x compilation of" wiped) is found by its structure in the window's
// first 3K; one whose ornament 0 lies past the file's bytes in the window isn't (the file QC's).
func TestMuzPt3Structure(tt *testing.T) {
	module := slices.Clone(testkit.New(tt).Read(oneManPT3))
	copy(module, make([]byte, 0x1E))
	found(tt, "GAME.C", glued(0x345, module, 0x100), 0x345, "PT3", len(module), "PT3 without its text")
	module[0xA9], module[0xAA] = 0x00, 0x3F // ornament 0 at #3F00
	h := detected(tt, "GAME.C", glued(0x100, module, 0x1000))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "its ornament past the file")
}

// A module's structure with its ornament 0 not empty (UniSearch's last check) isn't one: the scan goes on past it to
// the module after it.
func TestMuzNotModule(tt *testing.T) {
	t := testkit.New(tt)
	pt2 := slices.Clone(t.Read(oneManPT2))
	orn := int(pt2[67]) | int(pt2[68])<<8 - (int(pt2[3]) | int(pt2[4])<<8)
	pt2[orn] = 5
	module := t.Read(oneManPT2)
	file := slices.Concat(junk(1, 0x101), pt2, junk(2, 0x100), module, junk(3, 100))
	found(tt, "GAME.C", file, 0x101+len(pt2)+0x100, "PT2", len(module), "past the PT2 of no empty ornament")
}

// No module: the file is QC's (ReasonNotMine, the window as given): a file of nothing, "ProTracker 3." with no module
// after it, a PT2 module past the window's first 3K, a PT2 one across the window's end (its ornament 0, the last check,
// past it), 32K of junk, a PT3 module past the file's first 64K. Past 16K the pieces read: on a 128K into the window,
// then its 16K again (32K: the pieces from #3E00 and #7C00, then the window: 3 reads); on a Pentagon 512 into the
// plugin's page 1 (2 reads).
func TestMuzNone(tt *testing.T) {
	t := testkit.New(tt)
	text := append([]byte("ProTracker 3.5 compilation of "), junk(5, 0x300)...)
	pt2 := t.Read(oneManPT2)
	for i, file := range [][]byte{{}, text, glued(0xC00, pt2, 0), glued(0x3D00, pt2, 0)} {
		h := detected(tt, "GAME.C", file)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "file %d", i)
		if len(file) <= 0x4000 {
			assert.Zero(tt, reads(h), "file %d", i)
		}
	}
	for _, c := range []struct {
		machine testkit.Clone
		reads   int
	}{{testkit.Spectrum128, 3}, {testkit.Pentagon512, 2}} {
		h := detectedOn(tt, c.machine, "GAME.C", junk(4, 0x8000))
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.machine.Name)
		assert.Equal(tt, c.reads, reads(h), c.machine.Name)
		assert.Equal(tt, 0, h.M.Slot, "%s: page 0 at #C000", c.machine.Name)
	}
	h := detected(tt, "GAME.C", glued(0x10000, t.Read(oneManPT3), 0))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "past 64K")
	assert.Equal(tt, 5, reads(h), "past 64K: 4 pieces past the window up to 64K, the window again")
}

// A PT3 module past the window: its text in the file's next pieces (16K from #3E00 on, #3E00 a step), a header across
// the window's end and across a piece's, near 64K, on a 128K (the pieces into the window) and a Pentagon 512 (into
// page 1); read from its block to #C000.
func TestMuzWholeFile(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT3)
	for _, c := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
		for _, at := range []int{0x4000, 0x3FF0, 0x7BFD, 0x7C00 - 4, 0x9123, 0xFFF0 - len(module)/2} {
			file := glued(at, module, 0x1000)
			h := detectedOn(tt, c, "GAME.C", file)
			require.Equal(tt, testkit.ReasonAs, h.Reason, "%s, at #%X", c.Name, at)
			assert.Equal(tt, len(module), h.AsLength, "%s, at #%X", c.Name, at)
			assert.Equal(tt, module, h.M.RAM[0][:len(module)], "%s, at #%X", c.Name, at)
		}
	}
}

// The search's time on a 3.5 MHz Spectrum (the host's FnRead takes none: the medium's adds to it): a 16K window with
// none, with a module at its end; 40K with none (FnRead's count); logged (go test -v -run TestMuzTime).
func TestMuzTime(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT3)
	for _, c := range []struct {
		what string
		file []byte
		most float64
	}{{"16K, none", junk(4, 0x4000), 0.25}, {"16K, PT3 at its end", glued(0x4000-len(module), module, 0), 0.25},
		{"40K, none", junk(4, 40*1024), 0.4}} {
		for _, machine := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
			h := detectedOn(tt, machine, "GAME.C", c.file)
			tt.Logf("%s, %s: %.3f s, %d reads", c.what, machine.Name, float64(h.M.Ticks)/3.5e6, reads(h))
			assert.Less(tt, float64(h.M.Ticks)/3.5e6, c.most, c.what)
		}
	}
}

// Enter on a game's code (its link C) then _PT: the module found plays as the module's file itself plays (the AY's
// registers frame by frame; _PT's own: MusicPlayed).
func TestMuzThenPts(tt *testing.T) {
	t := testkit.New(tt)
	const quarks = 100
	files := muzFiles(t)
	frame := testkit.Sym(tt, "pts.sym", "pts.playFrame")
	for _, c := range []struct {
		name, path string
	}{{"SONG.PT3", oneManPT3}, {"SONG.PT2", oneManPT2}} {
		module := t.Read(c.path)
		want := testkit.MusicPlayed(tt, "pts.sym", c.name, module, quarks, files...)
		h := testkit.Start(tt, testkit.Spectrum128, false, "GAME.C", glued(0xA1F, module, 0x2000), files...)
		var got [][14]byte
		h.M.Trace = func(pc uint16) {
			if pc != frame || h.AsExt == "" { // _PT's, past _MZ's ReasonAs
				return
			}
			var regs [14]byte
			copy(regs[:], h.M.AY[0].Regs[:14])
			if got = append(got, regs); len(got) == quarks+1 {
				h.Key('x')
			}
		}
		require.NoError(tt, h.Run(quarks+200), c.name)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		assert.Empty(tt, h.Broken, c.name)
		require.Len(tt, got, quarks+1, c.name)
		for k := range got {
			if !assert.Equal(tt, want[k].Regs, got[k], "%s, frame %d", c.name, k) {
				break
			}
		}
	}
}

// scl is the file name (8 characters, its type) of the SCL image's sectors (none: nil).
func scl(image []byte, name string) []byte {
	if len(image) < 9 || string(image[:8]) != "SINCLAIR" {
		return nil
	}
	at := 9 + 14*int(image[8])
	for i := range int(image[8]) {
		e := image[9+14*i:]
		if string(e[:9]) == name {
			return image[at : at+256*int(e[13])] // its sectors (a type m file's length field isn't its)
		}
		at += 256 * int(e[13])
	}
	return nil
}

// QC's own tests' music as type m files (QC's source repository's; none: skipped): PrObA_10.m (PT3) and MINIRAVE.M
// (PT2, in QC's tests' files.scl), each a module alone.
func TestMuzTypeM(tt *testing.T) {
	t := testkit.New(tt)
	proba := t.Read(testkit.Folder("..", "src", "plugins", "testdata", "PrObA_10.m"))
	found(tt, "PROBA_10.M", proba, 0, "PT3", len(proba), "PrObA_10.m")
	minirave := scl(t.Read(testkit.Folder("..", "testkit", "testdata", "files.scl")), "MINIRAVEM")
	require.NotNil(tt, minirave, "MINIRAVE.M in files.scl")
	h := detected(tt, "MINIRAVE.M", minirave)
	require.Equal(tt, testkit.ReasonAs, h.Reason)
	assert.Equal(tt, "PT2", h.AsExt)
	assert.Equal(tt, minirave[:h.AsLength], h.M.RAM[0][:h.AsLength])
	assert.True(tt, len(minirave)-h.AsLength < 256, "its length: %d of %d", h.AsLength, len(minirave))
}

// A standalone tracker module in a type m file goes to the same player and plays the same AY frames as the
// module under its own extension. The detector also recognizes untitled ASC and STP and relocated SQT headers.
func TestMuzTrackerModules(tt *testing.T) {
	for _, path := range []string{
		"../asc/testdata/asc0.asc", "../asc/testdata/asc1-untitled.asc",
		"../stc/testdata/made.stc", "../stp/testdata/made-plain.stp",
		"../psc/testdata/synthetic100.psc", "../psc/testdata/synthetic.psc",
		"../pt1/testdata/synthetic.pt1", "../sqt/testdata/made.sqt",
	} {
		tt.Run(filepath.Base(path), func(tt *testing.T) {
			t := testkit.New(tt)
			module := t.Read(path)
			ext := filepath.Ext(path)[1:]
			key := strings.ToUpper(ext)
			files := append(muzFiles(t), "SYS/QC/PLUGINS/"+key, t.File(key))
			found(tt, "TUNE.M", module, 0, key, len(module), path)
			const frames = 20
			want := testkit.MusicPlayed(tt, ext+".sym", "TUNE."+key, module, frames, files...)
			got := testkit.MusicPlayedAs(tt, testkit.Spectrum128, false, ext+".sym", key, "TUNE.M", module, frames, files...)
			assert.Equal(tt, want, got[0])

			paged := pagedOn(tt, testkit.Pentagon512, "TUNE.M", module)
			require.Equal(tt, testkit.ReasonAs, paged.Reason)
			assert.Equal(tt, key, paged.AsExt)
			assert.Equal(tt, len(module), paged.AsLength)
			assert.Equal(tt, module, paged.Paged(paged.AsLength))
			assert.Zero(tt, reads(paged))

			// A header by itself must not take over a truncated file.
			h := detected(tt, "TUNE.M", module[:12])
			assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
			assert.Equal(tt, module[:12], h.M.RAM[0][:12])
		})
	}
}

// Even if the detector's header check matches, the STC player must find every pattern used by the positions.
func TestMuzRejectsSt3(tt *testing.T) {
	t := testkit.New(tt)
	module := t.Read(filepath.Join(musicBase(), "ZX-Art formats/ST3/Stever_-_Cosmozone2_(1995).st3"))
	h := detected(tt, "TUNE.M", module)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
	assert.Equal(tt, module, h.M.RAM[0][:len(module)])
}

func TestMuzBadHeader(tt *testing.T) {
	t := testkit.New(tt)
	for _, c := range []struct {
		name string
		path string
		edit func([]byte)
	}{
		{"ASC reversed tables", "../asc/testdata/asc1.asc", func(module []byte) {
			samples := binary.LittleEndian.Uint16(module[4:])
			copy(module[4:6], module[6:8])
			binary.LittleEndian.PutUint16(module[6:], samples)
		}},
		{"STC reversed tables", "../stc/testdata/made.stc", func(module []byte) {
			binary.LittleEndian.PutUint16(module[5:], 30)
		}},
		{"STC missing pattern", "../stc/testdata/made.stc", func(module []byte) {
			positions := binary.LittleEndian.Uint16(module[1:])
			module[positions+1] = 0xFE
		}},
		{"STP reversed tables", "../stp/testdata/made-plain.stp", func(module []byte) {
			patterns := binary.LittleEndian.Uint16(module[3:])
			binary.LittleEndian.PutUint16(module[5:], patterns-1)
		}},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			module := t.Read(c.path)
			c.edit(module)
			h := detected(tt, "TUNE.M", module)
			assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
			assert.Equal(tt, module, h.M.RAM[0][:len(module)])
		})
	}
}

func TestMuzSqtPair(tt *testing.T) {
	t := testkit.New(tt)
	module := t.Read("../sqt/testdata/made.sqt")
	second := t.Read("../sqt/testdata/commands.sqt")
	pair := func(first, second []byte) []byte {
		tail := []byte("SQT!..SQT!..02TS")
		binary.LittleEndian.PutUint16(tail[4:], uint16(len(first)))
		binary.LittleEndian.PutUint16(tail[10:], uint16(len(second)))
		return slices.Concat(first, second, tail)
	}
	padded := func(m []byte, n int) []byte {
		b := make([]byte, n)
		copy(b, m)
		binary.LittleEndian.PutUint16(b, uint16(n))
		return b
	}
	files := append(muzFiles(t), "SYS/QC/PLUGINS/SQT", t.File("SQT"))
	const frames = 20
	small := pair(module, second)
	large := pair(padded(module, 0x3FF0), second)
	for _, c := range []struct {
		name  string
		clone testkit.Clone
		file  []byte
		want  []byte
	}{
		{"one page", testkit.Spectrum128, small, small},
		{"disk padding", testkit.Spectrum128, slices.Concat(small, make([]byte, -len(small)&255)), small},
		{"two pages", testkit.Pentagon512, large, large},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := detectedOn(tt, c.clone, "TUNE.M", c.file)
			require.Equal(tt, testkit.ReasonAs, h.Reason)
			require.Equal(tt, "SQT", h.AsExt)
			assert.Equal(tt, len(c.want), h.AsLength)
			assert.Equal(tt, c.want, h.Paged(h.AsLength))
			want := testkit.MusicPlayedTurboOn(tt, c.clone, "sqt.sym", "TUNE.SQT", c.want, frames, files...)
			got := testkit.MusicPlayedAs(tt, c.clone, true, "sqt.sym", "SQT", "TUNE.M", c.file, frames, files...)
			assert.Equal(tt, want, got)
		})
	}

	h := detectedOn(tt, testkit.Spectrum128, "TUNE.M", large)
	require.Equal(tt, "SQT", h.AsExt)
	assert.Equal(tt, 0x3FF0, h.AsLength, "the first module fits 128K")
	damaged := slices.Clone(small)
	damaged[len(damaged)-16] = 'P'
	found(tt, "TUNE.M", damaged, 0, "SQT", len(module), "a bad pair footer")

	paged := pagedOn(tt, testkit.Pentagon512, "TUNE.M", large)
	require.Equal(tt, testkit.ReasonAs, paged.Reason)
	assert.Equal(tt, "SQT", paged.AsExt)
	assert.Equal(tt, len(large), paged.AsLength)
	assert.Equal(tt, large, paged.Paged(paged.AsLength))
	assert.Zero(tt, reads(paged))
}

// musicBase locates the sample collection from PLUGINS_MUSIC or the Music folder beside the repository.
func musicBase() string {
	if d := os.Getenv("PLUGINS_MUSIC"); d != "" {
		return d
	}
	return testkit.Folder("..", "..", "Music")
}

// Modules of the music base in code: the short one at #C000, the long one left to QC.
func TestMuzBase(tt *testing.T) {
	t := testkit.New(tt)
	long := t.Read(filepath.Join(musicBase(), "Tests/KUVO_-_Freedom_is_nothing_(6ch)_(2022).pt3"))
	h := detected(tt, "GAME.C", glued(0x345, long, 0x100))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
	short := t.Read(filepath.Join(musicBase(), "ZX-Art formats/PT2/Jaan_-_Back_2_Reality_(1997).pt2"))
	found(tt, "GAME.C", glued(0x345, short, 0x100), 0x345, "PT2", len(short), "PT2 in a code file")
}

func TestMuzPT2AfterFF(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT2)
	const at = 0x123
	for _, before := range []int{1, 101} {
		file := glued(at, module, 0x100)
		file[at-before] = 0xFF
		found(tt, "GAME.C", file, at, "PT2", len(module), "PT2 after #FF")
	}
}

func TestMuzOrnamentAcrossWindow(tt *testing.T) {
	module := testkit.New(tt).Read(oneManPT3)
	for _, c := range []struct{ at, size int }{
		{0x364A, 0x8000}, {0x3E00 + 0x364A, 0x10000}, {0xBA00 + 0x364A, 0xFF00},
	} {
		file := junk(9, c.size)
		copy(file[c.at:], module)
		for _, machine := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
			h := detectedOn(tt, machine, "GAME.C", file)
			require.Equal(tt, testkit.ReasonAs, h.Reason, "%s at #%04X", machine.Name, c.at)
			assert.Equal(tt, "PT3", h.AsExt)
			assert.Equal(tt, len(module), h.AsLength)
			assert.Equal(tt, module, h.M.RAM[0][:len(module)])
		}
	}
}

// turboPair is Vortex Tracker's TurboSound file of n bytes: the One Man's PT3 module padded to size1 bytes, again to
// the rest, the tail "PT3!" size1 "PT3!" size2 "02TS".
func turboPair(t *testkit.T, size1, n int) []byte {
	noname := t.Read(oneManPT3)
	padded := func(n int) []byte { return append(slices.Clone(noname), make([]byte, n-len(noname))...) }
	size2 := n - 16 - size1
	tail := []byte("PT3!..PT3!..02TS")
	tail[4], tail[5] = byte(size1), byte(size1>>8)
	tail[10], tail[11] = byte(size2), byte(size2>>8)
	return slices.Concat(padded(size1), padded(size2), tail)
}

// pagedOn runs _MZ alone on a file laid in the plugin's pages (ReasonAs's: an unpacker's) on the machine c and returns
// its host at the end, the contract kept.
func pagedOn(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	h := testkit.StartInPages(tt, c, false, name, file, muzFiles(testkit.New(tt))[:6]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// A file in the plugin's pages (an unpacker's type m, a Pentagon 512's pages): looked at in the window alone, no
// FnRead; the module and all past it moved to #C000 on through the pages; a TurboSound pair right to the file's end
// given whole, its tail across a page's end too; else the module's own length (a PT2, a pair's tail not its: its
// signs, its sizes); no module in the window, the file QC's.
func TestMuzInPages(tt *testing.T) {
	t := testkit.New(tt)
	noname, rave := t.Read(oneManPT3), t.Read(oneManPT2)
	pair, across := turboPair(t, 9000, 18016), turboPair(t, 8000, 0x4008)
	for _, c := range []struct {
		what   string
		file   []byte
		at     int
		ext    string
		length int
	}{
		{"a pair", pair, 0, "PT3", len(pair)},
		{"a pair past bytes", slices.Concat(junk(1, 0x123), pair), 0x123, "PT3", len(pair)},
		{"a pair past 16K's bytes", slices.Concat(junk(2, 0x3E00), pair), 0x3E00, "PT3", len(pair)},
		{"a pair's tail across 16K", across, 0, "PT3", len(across)},
		{"a pair of 16K", turboPair(t, 8000, 0x4000), 0, "PT3", 0x4000},
		{"a module, junk", glued(0x400, noname, 0x5000), 0x400, "PT3", len(noname)},
		{"a PT2, junk", glued(0x400, rave, 0x5000), 0x400, "PT2", len(rave)},
	} {
		h := pagedOn(tt, testkit.Pentagon512, "TUNE.M", c.file)
		require.Equal(tt, testkit.ReasonAs, h.Reason, c.what)
		assert.Equal(tt, c.ext, h.AsExt, c.what)
		assert.Equal(tt, c.length, h.AsLength, c.what)
		assert.Equal(tt, 0, reads(h), "%s: no FnRead", c.what)
		assert.True(tt, bytes.Equal(c.file[c.at:c.at+c.length], h.Paged(c.length)), "%s: at #C000 on", c.what)
	}
	for i, what := range []string{"its first sign", "its second sign", "its last sign", "its sizes"} {
		b := slices.Clone(pair)
		b[len(b)-16+[]int{0, 6, 12, 4}[i]]++
		h := pagedOn(tt, testkit.Pentagon512, "TUNE.M", b)
		assert.Equal(tt, len(noname), h.AsLength, "a pair's tail not its: %s", what)
	}
	h := pagedOn(tt, testkit.Pentagon512, "TUNE.M", slices.Concat(junk(3, 0x4100), pair))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "the module past the window")
	assert.Equal(tt, 0, reads(h), "no FnRead")
}

// If a second PT3 header appears in the window of a drive's .m or .C file, use FnRead to load the
// rest in 16K chunks. Pass the complete TurboSound pair when its tail identifies it and the available
// pages hold the file (64K on Pentagon 512, 16K on Spectrum 128). With a second module and no pair tail,
// read the pages and pass the first module's length. A single module needs only the initial window.
func TestMuzPairFromDrive(tt *testing.T) {
	t := testkit.New(tt)
	noname := t.Read(oneManPT3)
	pair, small := turboPair(t, 9000, 18016), turboPair(t, 6000, 12016)
	big := turboPair(t, 9000, 0xC000+0x123)
	for _, c := range []struct {
		what   string
		clone  testkit.Clone
		file   []byte
		at     int
		length int
		reads  int
	}{
		{"a pair of 18K", testkit.Pentagon512, pair, 0, len(pair), 1},
		{"a pair past bytes", testkit.Pentagon512, slices.Concat(junk(1, 0x123), pair), 0x123, len(pair), 1},
		{"a pair of 48K and more", testkit.Pentagon512, big, 0, len(big), 3},
		{"a pair within 16K", testkit.Pentagon512, small, 0, len(small), 0},
		{"a pair within 16K, a 128K", testkit.Spectrum128, small, 0, len(small), 0},
		{"a pair of 18K, a 128K", testkit.Spectrum128, pair, 0, len(noname), 0},
		{"two modules, no tail", testkit.Pentagon512, pair[:len(pair)-16], 0, len(noname), 1},
		{"a module alone", testkit.Pentagon512, glued(0, noname, 0x5000), 0, len(noname), 0},
	} {
		h := detectedOn(tt, c.clone, "TUNE.M", c.file)
		require.Equal(tt, testkit.ReasonAs, h.Reason, c.what)
		assert.Equal(tt, "PT3", h.AsExt, c.what)
		assert.Equal(tt, c.length, h.AsLength, c.what)
		assert.Equal(tt, c.reads, reads(h), "%s: FnRead", c.what)
		assert.True(tt, bytes.Equal(c.file[c.at:c.at+c.length], h.Paged(c.length)), "%s: at #C000 on", c.what)
	}
}
