// The transparent unpacker UnHrust (Enter on a p_ file: its link P_) on the plugins' kit's host (testkit): a Hrust 1 or
// Hrust 2 block unpacked into the plugin's pages from #C000 and given on (ReasonAs) as a file of the type its extension
// names (SONG.P_M: "m"), FindTune and PlayPT3 playing a module so; not a block or a broken one, the file QC's, the
// window as given. The blocks of testdata are Eugene Larchenko's optimal packers', oh1c (Hrust 1.3, .hr1) and oh2c
// (Hrust 2.1, .hr2), of the One Man's module of PlayPT3's tests (noname), of 16K of the two One Man's modules changed a
// little each time with junk between them (mixed) and of the data past 16K the tests make again (pagesData).
package unhrust

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"math/rand/v2"
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// The tests' modules: PlayPT3's, One Man's (of Optical Brothers).
const (
	oneManPT3 = "../playpt3/testdata/One_Man_-_NONAME_(1999).pt3"
	oneManPT2 = "../playpt3/testdata/One_Man_-_RAVE.pt2"
)

// junk is n bytes of no order (the same for the same seed).
func junk(seed uint64, n int) []byte {
	r := rand.New(rand.NewPCG(seed, 1))
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(r.Uint32())
	}
	return b
}

// mixed is testdata's mix16k's data: n bytes of the two One Man's modules again and again, each time a few bytes
// changed, junk after each (near and far copies, runs of literals).
func mixed(t *testkit.T, n int) []byte {
	noname, rave := t.Read(oneManPT3), t.Read(oneManPT2)
	var b []byte
	for k := uint64(1); len(b) < n; k++ {
		for _, m := range [][]byte{noname, rave} {
			m = slices.Clone(m)
			for i := k; i < uint64(len(m)); i += 97 * k {
				m[i] ^= byte(k)
			}
			b = append(append(b, m...), junk(k, 1500*int(k))...)
		}
	}
	return b[:n]
}

// hruFiles supplies the format rules and bodies for the chain.
func hruFiles(t *testkit.T) []any {
	return []any{"SYS/QC/PLUGINS/MENU.INI", []byte("UNHRUST:p\r\nUNHRUST:p_\r\nFINDTUNE:c\r\nFINDTUNE:m\r\nPLAYPT3:pt3\r\nPLAYPT3:pt2\r\n"), "SYS/QC/PLUGINS/UNHRUST", t.File("UNHRUST"), "SYS/QC/PLUGINS/FINDTUNE", t.File("FINDTUNE"), "SYS/QC/PLUGINS/PLAYPT3", t.File("PLAYPT3")}
}

// unpacked runs UnHrust alone on the file name (ReasonAs then finds no plugin) and returns its host at the end, the
// contract kept.
func unpacked(tt *testing.T, name string, file []byte) *testkit.Host {
	tt.Helper()
	t := testkit.New(tt)
	h := testkit.Start(tt, testkit.Spectrum128, false, name, file, hruFiles(t)[:4]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// given checks that UnHrust gave the data as a file of the type ext: ReasonAs, the data at #C000.
func given(tt *testing.T, name string, file, data []byte, ext, what string) *testkit.Host {
	tt.Helper()
	h := unpacked(tt, name, file)
	require.Equal(tt, testkit.ReasonAs, h.Reason, what)
	assert.Equal(tt, ext, h.AsExt, what)
	assert.Equal(tt, len(data), h.AsLength, what)
	assert.True(tt, bytes.Equal(data, h.M.RAM[0][:len(data)]), "%s: the data at #C000", what)
	return h
}

// declined checks that UnHrust left the file to QC: ReasonNotMine, the window as given (the host's check).
func declined(tt *testing.T, name string, file []byte, what string) {
	tt.Helper()
	h := unpacked(tt, name, file)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, what)
}

// Hrust 1's and Hrust 2's blocks of a module and of 16K (the window whole: Hrust 2's long offsets by a whole high
// byte, Hrust 1's widened); on FAT (P_M) and on a TR-DOS disk (type p, start "_m": "m  " given); a text (p_t); a file
// of type p alone (some disks' packed texts and pictures) given as code ("C  ").
func TestHruBlocks(tt *testing.T) {
	t := testkit.New(tt)
	noname, mix := t.Read(oneManPT3), mixed(t, 0x4000)
	for _, c := range []struct {
		block string
		data  []byte
	}{{"noname.hr1", noname}, {"noname.hr2", noname}, {"mix16k.hr1", mix}, {"mix16k.hr2", mix}} {
		block := t.Read("testdata/" + c.block)
		given(tt, "SONG.P_M", block, c.data, "M", c.block)
		given(tt, "SONG.p_m", block, c.data, "M", c.block+" on a disk")
		given(tt, "HELP.p", block, c.data, "C", c.block+" of type p alone")
	}
	given(tt, "README.P_T", t.Read("testdata/noname.hr2"), noname, "T", "a text")
}

func storedBlock(data []byte) []byte {
	n := len(data)
	return append([]byte{'h', 'r', '2', 0x80, byte(n), byte(n >> 8), byte(n), byte(n >> 8)}, data...)
}

// TestHruStored checks stored blocks both within the buffer and through FnRead.
func TestHruStored(tt *testing.T) {
	t := testkit.New(tt)
	most := int(testkit.Sym(tt, "unhrust.sym", "hru.BufferSize")) - 8
	data := mixed(t, 0xffff)
	for _, n := range []int{1, 300, most, most + 1, 0x4000} {
		given(tt, "DATA.P_C", storedBlock(data[:n]), data[:n], "C", "stored")
	}
	for _, n := range []int{0x4001, 0xC000, 65527, 65528, 65529, len(data)} {
		file := storedBlock(data[:n])
		h := unpackedOn(tt, testkit.Pentagon512, "DATA.P_C", file)
		require.Equal(tt, testkit.ReasonAs, h.Reason, n)
		assert.Equal(tt, n, h.AsLength)
		assert.True(tt, bytes.Equal(data[:n], h.Paged(n)), "stored length %d", n)
		declined(tt, "DATA.P_C", file, "past the available pages")
	}
	wrong := storedBlock(data[:300])
	binary.LittleEndian.PutUint16(wrong[6:], 299)
	declined(tt, "DATA.P_C", wrong, "the data past the block")
	declined(tt, "DATA.P_C", storedBlock(nil), "no data")
}

// Not the unpacker's: no type (P_), junk, a file of nothing, a text in "HR", a Hrip archive, a Hrust 1 block 256 bytes
// short of its file (255 the last sector's rest: taken), a block past its file, data past 16K or under the last 6
// bytes.
func TestHruNotMine(tt *testing.T) {
	t := testkit.New(tt)
	hr1, hr2 := t.Read("testdata/noname.hr1"), t.Read("testdata/noname.hr2")
	declined(tt, "SONG.P_", hr2, "no type")
	declined(tt, "TUNE.p", t.Read("../playpsc/testdata/synthetic.psc"), "type p alone: a module (FindTune's next)")
	declined(tt, "SONG.P_M", junk(1, 5000), "junk")
	declined(tt, "SONG.P_M", nil, "nothing")
	declined(tt, "SONG.P_M", append([]byte("HRUM, said the bear"), junk(2, 300)...), "a text")
	declined(tt, "SONG.P_M", []byte("hr1 and so on"), "not hr2")
	declined(tt, "SONG.P_M", []byte("hR2"), "not hr2 nor HR")
	hrip := append([]byte("HRi\x01\x20\x00\x00\x00Hrst2"), junk(3, 30)...)
	declined(tt, "SONG.P_M", hrip, "a Hrip archive")
	hrip[8] = 'h'
	declined(tt, "SONG.P_M", hrip, "HRi not Hrip's: a broken Hrust 1 block")
	given(tt, "SONG.P_M", append(slices.Clone(hr1), junk(4, 255)...), t.Read(oneManPT3), "M", "255 bytes past it")
	declined(tt, "SONG.P_M", append(slices.Clone(hr1), junk(4, 256)...), "256 bytes past it")
	declined(tt, "SONG.P_M", hr1[:len(hr1)-1], "Hrust 1: past the file")
	declined(tt, "SONG.P_M", hr2[:len(hr2)-1], "Hrust 2: past the file")
	big := t.Read("testdata/mix16k.hr2")
	declined(tt, "SONG.P_M", append(big, junk(5, 9000)...), "the file past the buffer")
	for _, n := range []int{0x4001, 0xFFFF, 5, 0} {
		b := slices.Clone(hr2)
		b[4], b[5] = byte(n), byte(n>>8)
		declined(tt, "SONG.P_M", b, "Hrust 2 data of a wrong length")
		b = slices.Clone(hr1)
		b[2], b[3] = byte(n), byte(n>>8)
		declined(tt, "SONG.P_M", b, "Hrust 1 data of a wrong length")
	}
}

// A broken stream (its header right) is the file QC's, the window as given: data shorter or longer than the header
// says; zeros or junk in its place, but in a run of literals (16K's junk: data of the header's length, wrong, Hrust
// has no sum).
func TestHruBroken(tt *testing.T) {
	t := testkit.New(tt)
	for _, name := range []string{"noname.hr1", "noname.hr2", "mix16k.hr1", "mix16k.hr2"} {
		block := t.Read("testdata/" + name)
		at := 2 // the length's place
		if block[0] == 'h' {
			at = 4
		}
		n := int(block[at]) | int(block[at+1])<<8
		for _, d := range []int{-1, 1, -300} {
			b := slices.Clone(block)
			b[at], b[at+1] = byte(n+d), byte((n+d)>>8)
			declined(tt, "SONG.P_M", b, name+": the length")
		}
		for i := range 16 {
			b := slices.Clone(block)
			at := 16 + i*(len(b)-48)/16
			for _, fill := range [][]byte{make([]byte, 32), junk(uint64(i), 32)} {
				copy(b[at:], fill)
				h := unpacked(tt, "SONG.P_M", b)
				if name[:6] == "noname" || h.Reason != testkit.ReasonAs {
					assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "%s: broken at %d", name, at)
				} else {
					assert.Equal(tt, n, h.AsLength, "%s: broken at %d, the header's length", name, at)
				}
			}
		}
	}
}

// stream1 is a Hrust 1 stream's writer: bits 16 a word (MSB first of the word's second byte, then the first's), the
// next word's place taken as soon as one is full (the depacker reads it then), whole bytes after.
type stream1 struct {
	b         []byte
	word, bit int
}

func (w *stream1) bits(s string) {
	for _, c := range s {
		if c == '1' {
			w.b[w.word+1-w.bit/8] |= 0x80 >> (w.bit % 8)
		}
		if w.bit++; w.bit == 16 {
			w.word, w.bit = len(w.b), 0
			w.b = append(w.b, 0, 0)
		}
	}
}

// literalBlock1 emits a Hrust 1 block and reports whether a bit word and a literal run straddle portion boundaries.
func literalBlock1(data []byte, prefix, run, split int) ([]byte, bool) {
	w := &stream1{b: []byte{0, 0, data[0]}}
	wordCrosses, literalsCross := false, false
	for i := 1; i < len(data)-6; {
		n := 1
		if i >= prefix && i+run <= len(data)-6 {
			n = run
			w.bits(fmt.Sprintf("0110001%04b", n/2-6))
		} else {
			w.bits("1")
		}
		wordCrosses = wordCrosses || 12+w.word == split-1
		at := 12 + len(w.b)
		literalsCross = literalsCross || at/split != (at+n-1)/split
		w.b = append(w.b, data[i:i+n]...)
		i += n
	}
	w.bits("01100000001111")
	block := slices.Concat([]byte{'H', 'R', 0, 0, 0, 0}, data[len(data)-6:], w.b)
	binary.LittleEndian.PutUint16(block[2:], uint16(len(data)))
	binary.LittleEndian.PutUint16(block[4:], uint16(len(block)))
	return block, wordCrosses && literalsCross
}

func TestHruWordAcrossPortions(tt *testing.T) {
	chunk := int(testkit.Sym(tt, "unhrust.sym", "hru.ChunkSize"))
	data := junk(44, 0xA000)
	for run := 42; run >= 12; run -= 2 {
		for prefix := range 48 {
			block, crosses := literalBlock1(data, prefix, run, chunk)
			if !crosses {
				continue
			}
			h := unpackedOn(tt, testkit.Pentagon512, "DATA.P_C", block)
			require.Equal(tt, testkit.ReasonAs, h.Reason)
			assert.Equal(tt, len(data), h.AsLength)
			assert.True(tt, bytes.Equal(data, h.Paged(len(data))))
			return
		}
	}
	tt.Fatal("no Hrust 1 block straddles portion boundaries with both a bit word and a literal run")
}

// stream2 writes Hrust 2's interleaved bit bytes and literal/offset bytes, with an implicit first literal.
type stream2 struct {
	b       []byte
	at, bit int
}

func (w *stream2) bits(bits string) {
	for _, bit := range bits {
		if w.bit == 0 {
			w.at = len(w.b)
			w.b = append(w.b, 0)
		}
		if bit == '1' {
			w.b[w.at] |= 0x80 >> w.bit
		}
		w.bit = (w.bit + 1) & 7
	}
}

func (w *stream2) copyFrom(length, back int) {
	w.bits("011001")
	if length >= 256 {
		w.b = append(w.b, byte(length>>8))
	}
	w.b = append(w.b, byte(length))
	w.bits("1")
	w.b = append(w.b, byte(-back))
}

// TestHruMatchAcrossPortions places an offset byte after the first portion and its match across output pages.
// Long matches then take the output to 65535 bytes without overflowing the packed length word.
func TestHruMatchAcrossPortions(tt *testing.T) {
	const out = 0x4010
	chunk := int(testkit.Sym(tt, "unhrust.sym", "hru.ChunkSize"))
	seed := junk(39, chunk)
	for prefix := chunk - 128; prefix >= chunk-1200; prefix-- {
		w := &stream2{b: []byte{seed[0]}}
		for i := 1; i < prefix; {
			n := 1
			if i+42 <= prefix {
				n = 42
				w.bits("0110001111")
			} else {
				w.bits("1")
			}
			w.b = append(w.b, seed[i:i+n]...)
			i += n
		}
		w.copyFrom(out-prefix, 128)
		w.copyFrom(128, 115)
		if 14+len(w.b)-1 != chunk {
			continue
		}
		data := slices.Clone(seed[:prefix])
		for len(data) < out {
			data = append(data, data[len(data)-128])
		}
		for range 128 {
			data = append(data, data[len(data)-115])
		}
		for len(data) < 0xffff-6 {
			n := min(0xF00, 0xffff-6-len(data))
			w.copyFrom(n, 128)
			for range n {
				data = append(data, data[len(data)-128])
			}
		}
		last := []byte(" hru2!")
		w.bits("011001")
		w.b = append(w.b, 0)
		file := slices.Concat([]byte{'h', 'r', '2', 0, 0xff, 0xff, 0, 0}, last, w.b)
		binary.LittleEndian.PutUint16(file[6:], uint16(len(file)-8))
		h := unpackedOn(tt, testkit.Pentagon512, "DATA.P_C", file)
		require.Equal(tt, testkit.ReasonAs, h.Reason)
		assert.Equal(tt, 0xffff, h.AsLength)
		assert.True(tt, bytes.Equal(append(data, last...), h.Paged(h.AsLength)))
		return
	}
	tt.Fatal("no Hrust 2 match has its offset byte in the next portion")
}

func TestHruStreamFailures(tt *testing.T) {
	t := testkit.New(tt)
	chunk := int(testkit.Sym(tt, "unhrust.sym", "hru.ChunkSize"))
	block, _ := literalBlock1(junk(10, chunk+2048), 0, 42, chunk)
	files := hruFiles(t)[:4]
	for _, c := range []struct{ fail, reason int }{{1, testkit.ReasonNotMine}, {2, testkit.ReasonError}} {
		h := testkit.Start(tt, testkit.Pentagon512, false, "DATA.P_C", block, files...)
		h.ReadFails = c.fail
		require.NoError(tt, h.Run(0))
		assert.Empty(tt, h.Broken)
		assert.Equal(tt, c.reason, h.Reason)
	}
	tooShort := slices.Clone(block)
	binary.LittleEndian.PutUint16(tooShort[4:], uint16(len(block)-3))
	h := unpackedOn(tt, testkit.Pentagon512, "DATA.P_C", tooShort)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "three bytes beyond the declared block")
	tooLong := slices.Clone(block)
	binary.LittleEndian.PutUint16(tooLong[4:], uint16(len(block)+1))
	h = unpackedOn(tt, testkit.Pentagon512, "DATA.P_C", tooLong)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "block longer than its file")

	h = &testkit.Host{Plugin: t.File("UNHRUST"), File: block, Name: "DATA.P_C", InPages: true, Pages: 4}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "larger block given through ReasonAs")
}

// widenings is a Hrust 1 stream of a byte, then n widenings of the long offsets (a match of length 4, its long offset
// #FF, its low byte #FD: Hrumer's sign, no data), as many ones for the high byte as the depacker's D takes (2 bits at
// first, one more each time, 8, then 1).
func widenings(n int) []byte {
	w := &stream1{b: []byte{0, 0}}
	w.b = append(w.b, 'x')
	for k := range n {
		w.bits("0" + "1101" + "11" + "11111111"[:1+(k+1)%8])
		w.b = append(w.b, 0xFD)
	}
	return w.b
}

// Widenings without end (a broken stream's: no data) are read no farther than the file: the file QC's; data past the
// header's length in a run of literals (16K's, its junk) end the stream there.
func TestHruPast(tt *testing.T) {
	t := testkit.New(tt)
	stream := widenings(2000)
	file := slices.Concat([]byte{'H', 'R', 0x00, 0x10, 0, 0}, junk(6, 6), stream[:300])
	file[4], file[5] = byte(len(file)), byte(len(file)>>8)
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.P_M", file, hruFiles(t)[:4]...)
	buffer := testkit.Sym(tt, "unhrust.sym", "hru.Buffer")
	h.M.Load(buffer+uint16(len(file)), stream[300:]) // the stream going on past the file (the buffer's last bytes)
	require.NoError(tt, h.Run(0))
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "widenings past the file")
	h = testkit.Start(tt, testkit.Spectrum128, false, "SONG.P_M", file, hruFiles(t)[:4]...)
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "widenings, then the buffer's zeros")

	for _, name := range []string{"mix16k.hr1", "mix16k.hr2"} {
		b := t.Read("testdata/" + name)
		at := 2
		if b[0] == 'h' {
			at = 4
		}
		n := 2488 + 100 + 6 // noname, its junk's 100 bytes, the last bytes
		b[at], b[at+1] = byte(n), byte(n>>8)
		declined(tt, "SONG.P_M", b, name+": past its length in literals")
	}
}

// The unpacking's time on a 3.5 MHz Spectrum: the module (2.5K), 16K; logged (go test -v -run TestHruTime).
func TestHruTime(tt *testing.T) {
	for _, name := range []string{"noname.hr1", "noname.hr2", "mix16k.hr1", "mix16k.hr2"} {
		h := unpacked(tt, "SONG.P_M", testkit.New(tt).Read("testdata/"+name))
		tt.Logf("%s: %.3f s", name, float64(h.M.Ticks)/3.5e6)
		assert.Less(tt, float64(h.M.Ticks)/3.5e6, 0.5, name)
	}
}

// Enter on a packed module (P_M: UnHrust, then FindTune:m: FindTune, then PlayPT3:pt3: PlayPT3): it plays as the
// module's file itself plays (the AY's registers frame by frame).
func TestHruThenPts(tt *testing.T) {
	t := testkit.New(tt)
	const quarks = 100
	files := hruFiles(t)
	frame := testkit.Sym(tt, "playpt3.sym", "pts.playFrame")
	module := t.Read(oneManPT3)
	want := testkit.MusicPlayed(tt, "playpt3.sym", "SONG.PT3", module, quarks, files...)
	for _, name := range []string{"noname.hr1", "noname.hr2"} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.P_M", t.Read("testdata/"+name), files...)
		var got [][14]byte
		h.M.Trace = func(pc uint16) {
			if pc != frame || h.AsExt != "PT3" { // PlayPT3's, past FindTune's ReasonAs
				return
			}
			var regs [14]byte
			copy(regs[:], h.M.AY[0].Regs[:14])
			if got = append(got, regs); len(got) == quarks+1 {
				h.Key('x')
			}
		}
		require.NoError(tt, h.Run(quarks+200), name)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, name)
		assert.Empty(tt, h.Broken, name)
		require.Len(tt, got, quarks+1, name)
		for k := range got {
			if !assert.Equal(tt, want[k].Regs, got[k], "%s, frame %d", name, k) {
				break
			}
		}
	}
}

// repeated is n bytes of the two One Man's modules again and again, each time a few bytes changed, no junk: copies
// from as far back as the two modules (from the page before past each 16K), packed small.
func repeated(t *testkit.T, n int) []byte {
	noname, rave := t.Read(oneManPT3), t.Read(oneManPT2)
	var b []byte
	for k := uint64(1); len(b) < n; k++ {
		for _, m := range [][]byte{noname, rave} {
			m = slices.Clone(m)
			for i := k; i < uint64(len(m)); i += 97 * k {
				m[i] ^= byte(k)
			}
			b = append(b, m...)
		}
	}
	return b[:n]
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

// pagesData are testdata's blocks past 16K (oh1c's .hr1, oh2c's .hr2) and their data: 16K and a byte, 32K (the second
// page's end the data's), 32K and 6 bytes (the last bytes at the third page's start), 64K less a byte (4 pages), a
// TurboSound pair of 18K, one whose tail is across the first page's end, 16 bytes of junk at the first page's end and
// a byte between two of them right past it (Hrust 1: a pair from the page before).
func pagesData(t *testkit.T) map[string][]byte {
	r := junk(11, 16)
	return map[string][]byte{"r16k1": repeated(t, 0x4001), "r32k": repeated(t, 0x8000), "r32k6": repeated(t, 0x8006),
		"r64k": repeated(t, 0xFFFF), "pair18k": turboPair(t, 9000, 18016), "pairtail": turboPair(t, 8000, 0x4008),
		"pairpage": slices.Concat(repeated(t, 0x4000-16), r, []byte{r[0], 0x77, r[2]}, repeated(t, 0x200))}
}

// unpackedOn is unpacked on the machine c.
func unpackedOn(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	h := testkit.Start(tt, c, false, name, file, hruFiles(testkit.New(tt))[:4]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// Data past 16K in the plugin's pages, its 16K k in page k (a Pentagon 512: 4 pages, 64K less a byte; a machine of 2
// pages: 32K): matches from a page before and across a page's end, the data's end at a page's end, its last bytes
// past one; past the pages (a 128K's window alone, 2 pages) the file QC's.
func TestHruPages(tt *testing.T) {
	t := testkit.New(tt)
	two := testkit.Clone{Name: "two pages", Pages: 2}
	for name, data := range pagesData(t) {
		for _, ext := range []string{".hr1", ".hr2"} {
			what := name + ext
			block := t.Read("testdata/" + what)
			for _, c := range []testkit.Clone{testkit.Pentagon512, two, testkit.Spectrum128} {
				h := unpackedOn(tt, c, "DATA.P_C", block)
				if len(data) > c.Pages*0x4000 {
					assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "%s, %s", what, c.Name)
					continue
				}
				require.Equal(tt, testkit.ReasonAs, h.Reason, "%s, %s", what, c.Name)
				assert.Equal(tt, "C", h.AsExt, what)
				assert.Equal(tt, len(data), h.AsLength, what)
				assert.True(tt, bytes.Equal(data, h.Paged(len(data))), "%s, %s: the data in the pages", what, c.Name)
			}
		}
	}
}

// A broken stream past 16K (its header right): the file QC's, the window as given, or data of the header's length.
func TestHruPagesBroken(tt *testing.T) {
	t := testkit.New(tt)
	for _, name := range []string{"r64k.hr1", "r64k.hr2"} {
		block := t.Read("testdata/" + name)
		at := 2
		if block[0] == 'h' {
			at = 4
		}
		for _, d := range []int{-1, 1, -300} {
			b := slices.Clone(block)
			n := 0xFFFF + d
			b[at], b[at+1] = byte(n), byte(n>>8)
			assert.Equal(tt, testkit.ReasonNotMine, unpackedOn(tt, testkit.Pentagon512, "SONG.P_M", b).Reason,
				"%s: the length", name)
		}
		for i := range 16 {
			b := slices.Clone(block)
			at := len(b)/2 + i*(len(b)/2-48)/16
			copy(b[at:], junk(uint64(i), 32))
			if h := unpackedOn(tt, testkit.Pentagon512, "SONG.P_M", b); h.Reason == testkit.ReasonAs {
				assert.Equal(tt, 0xFFFF, h.AsLength, "%s: broken at %d, the header's length", name, at)
			} else {
				assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "%s: broken at %d", name, at)
			}
		}
	}
}

// Enter on a packed TurboSound pair past 16K (P_M: UnHrust, then FindTune:m: FindTune, then PlayPT3:pt3: PlayPT3) on a
// Pentagon 512 with TurboSound: both AYs play as the pair's file itself plays, frame by frame; its tail across a page's
// end too.
func TestHruPairThenPts(tt *testing.T) {
	t := testkit.New(tt)
	const quarks = 100
	files := hruFiles(t)
	for _, c := range []struct {
		name string
		pair []byte
	}{{"pair18k", turboPair(t, 9000, 18016)}, {"pairtail", turboPair(t, 8000, 0x4008)}} {
		want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playpt3.sym", "SONG.PT3", c.pair, quarks, files...)
		for _, ext := range []string{".hr1", ".hr2"} {
			got := testkit.MusicPlayedAs(tt, testkit.Pentagon512, true, "playpt3.sym", "PT3", "SONG.P_M",
				t.Read("testdata/"+c.name+ext), quarks, files...)
			for chip := range 2 {
				for k := 1; k <= quarks; k++ {
					if !assert.Equal(tt, want[chip][k].Regs, got[chip][k].Regs, "%s%s, AY %d, frame %d", c.name, ext,
						chip+1, k) {
						break
					}
				}
			}
		}
	}
}

// The unpacking's time on a 3.5 MHz Spectrum of 64K less a byte (4 pages); logged.
func TestHruPagesTime(tt *testing.T) {
	for _, name := range []string{"r64k.hr1", "r64k.hr2"} {
		h := unpackedOn(tt, testkit.Pentagon512, "SONG.P_M", testkit.New(tt).Read("testdata/"+name))
		tt.Logf("%s: %.3f s", name, float64(h.M.Ticks)/3.5e6)
		assert.Less(tt, float64(h.M.Ticks)/3.5e6, 2.0, name)
	}
}
