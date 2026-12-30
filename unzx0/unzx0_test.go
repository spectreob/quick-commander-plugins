// The transparent unpacker UnZX0 (Enter on a z_ file: its link Z_) on the plugins' kit's host (testkit): a ZX0 stream
// unpacked into the plugin's pages from #C000 and given on (ReasonAs) as a file of the type its extension names
// (SONG.Z_M: "m"), FindTune and PlayPT3 playing a module so; not a stream or a broken one, the file QC's, the window as
// given. The streams of testdata are QC's packer's (zx0 v2.2's optimal packing, tools/zx0 in QC's repository) of the
// One Man's module of PlayPT3's tests (noname) and of 16K of the two One Man's modules changed a little each time with
// junk between them (mixed); the others the tests pack themselves (packed: greedily, the same format).
package unzx0

import (
	"bytes"
	"math/bits"
	"math/rand/v2"
	"os"
	"path/filepath"
	"slices"
	"strconv"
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

// stream is a ZX0 stream's writer: bits from the top down into a byte whose place is taken at its first bit (the
// depacker reads it then), whole bytes after.
type stream struct {
	b    []byte
	at   int
	mask byte
}

func (w *stream) bit(v int) {
	if w.mask == 0 {
		w.at, w.mask = len(w.b), 0x80
		w.b = append(w.b, 0)
	}
	if v != 0 {
		w.b[w.at] |= w.mask
	}
	w.mask >>= 1
}

// elias writes v (1 at least) in interlaced Elias gamma code: each bit past its highest after a 0, then a 1; the bits
// inverted for an offset's high part. first: its first 0 or 1 left out (an offset's low byte's bit 0 holds it).
func (w *stream) elias(v int, inverted, first bool) {
	for i := bits.Len(uint(v)) - 2; i >= 0; i-- {
		if first {
			w.bit(0)
		}
		first = true
		d := v >> i & 1
		if inverted {
			d ^= 1
		}
		w.bit(d)
	}
	if first {
		w.bit(1)
	}
}

// packed is data (1 byte at least) as a ZX0 stream, packed greedily: at each place the longest copy back (up to 32640,
// 2 at least; the last offset's after literals; a new offset's shorter than its literals' bits), else a literal; then
// the end marker.
func packed(data []byte) []byte {
	w := &stream{}
	last, lits, copied := 1, 0, false
	places := map[uint16][]int{}
	match := func(i, o int) int {
		n := 0
		for i+n < len(data) && data[i+n] == data[i+n-o] {
			n++
		}
		return n
	}
	for i := 0; i < len(data); {
		bestO, bestN := 0, 0
		if i > 0 && i+1 < len(data) {
			key := uint16(data[i]) | uint16(data[i+1])<<8
			ps := places[key]
			for k := len(ps) - 1; k >= 0 && k >= len(ps)-64; k-- {
				if o := i - ps[k]; o <= 32640 {
					if n := match(i, o); n > bestN {
						bestO, bestN = o, n
					}
				}
			}
		}
		lastN := 0
		if lits > 0 && i >= last {
			lastN = match(i, last)
		}
		if i+1 < len(data) {
			key := uint16(data[i]) | uint16(data[i+1])<<8
			places[key] = append(places[key], i)
		}
		if m := (bestO-1)>>7 + 1; bestN >= 2 && 2*bits.Len(uint(m))+2*bits.Len(uint(bestN-1))+6 >= 8*bestN {
			bestN = 0 // a new offset's copy longer than its literals
		}
		if lastN < 2 && bestN < 2 {
			lits++
			i++
			continue
		}
		if lits > 0 {
			if copied {
				w.bit(0)
			}
			w.elias(lits, false, true)
			w.b = append(w.b, data[i-lits:i]...)
		}
		if lastN >= 2 && lastN >= bestN {
			w.bit(0)
			w.elias(lastN, false, true)
			i += lastN
		} else {
			w.bit(1)
			w.elias((bestO-1)>>7+1, true, true)
			b0 := 0
			if bestN == 2 {
				b0 = 1
			}
			w.b = append(w.b, byte((((bestO-1)>>7+1)*128-bestO)<<1|b0))
			w.elias(bestN-1, false, false)
			last = bestO
			i += bestN
		}
		lits, copied = 0, true
	}
	if lits > 0 {
		if copied {
			w.bit(0)
		}
		w.elias(lits, false, true)
		w.b = append(w.b, data[len(data)-lits:]...)
	}
	w.bit(1)
	w.elias(256, true, true)
	return w.b
}

// zx0Files supplies the format rules and bodies for the chain.
func zx0Files(t *testkit.T) []any {
	return []any{"SYS/QC/PLUGINS/MENU.INI", []byte("UNZX0:z_\r\nFINDTUNE:c\r\nFINDTUNE:m\r\nPLAYPT3:pt3\r\nPLAYPT3:pt2\r\n"), "SYS/QC/PLUGINS/UNZX0", t.File("UNZX0"), "SYS/QC/PLUGINS/FINDTUNE", t.File("FINDTUNE"), "SYS/QC/PLUGINS/PLAYPT3", t.File("PLAYPT3")}
}

// unpacked runs UnZX0 alone on the file name (ReasonAs then finds no plugin) and returns its host at the end, the
// contract kept.
func unpacked(tt *testing.T, name string, file []byte) *testkit.Host {
	tt.Helper()
	t := testkit.New(tt)
	h := testkit.Start(tt, testkit.Spectrum128, false, name, file, zx0Files(t)[:4]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// given checks that UnZX0 gave the data as a file of the type ext: ReasonAs, the data at #C000.
func given(tt *testing.T, name string, file, data []byte, ext, what string) *testkit.Host {
	tt.Helper()
	h := unpacked(tt, name, file)
	require.Equal(tt, testkit.ReasonAs, h.Reason, what)
	assert.Equal(tt, ext, h.AsExt, what)
	assert.Equal(tt, len(data), h.AsLength, what)
	assert.True(tt, bytes.Equal(data, h.M.RAM[0][:len(data)]), "%s: the data at #C000", what)
	return h
}

// declined checks that UnZX0 left the file to QC: ReasonNotMine, the window as given (the host's check).
func declined(tt *testing.T, name string, file []byte, what string) {
	tt.Helper()
	h := unpacked(tt, name, file)
	assert.Equal(tt, testkit.ReasonNotMine, h.Reason, what)
}

// QC's streams (zx0's optimal packing) of a module and of 16K, on FAT (Z_M) and on a TR-DOS disk (type z, start
// "_m"); a text (z_t).
func TestZx0Streams(tt *testing.T) {
	t := testkit.New(tt)
	noname, mix := t.Read(oneManPT3), mixed(t, 0x4000)
	for _, c := range []struct {
		stream string
		data   []byte
	}{{"noname.zx0", noname}, {"mix16k.zx0", mix}} {
		s := t.Read("testdata/" + c.stream)
		given(tt, "SONG.Z_M", s, c.data, "M", c.stream)
		given(tt, "SONG.z_m", s, c.data, "M", c.stream+" on a disk")
	}
	given(tt, "README.Z_T", t.Read("testdata/noname.zx0"), noname, "T", "a text")
}

// Check a pack and unpack round trip of the optional PrObA_10.m fixture.
func TestZx0Proba(tt *testing.T) {
	dir := os.Getenv("PLUGINS_FIXTURES")
	if dir == "" {
		tt.Skip("set PLUGINS_FIXTURES to the directory containing PrObA_10.m")
	}
	proba, err := os.ReadFile(filepath.Join(dir, "PrObA_10.m"))
	require.NoError(tt, err)
	given(tt, "PROBA_10.z_m", packed(proba), proba, "M", "PrObA_10.m")
}

// Streams of several sizes up to 16K (the window whole), of junk (literals) and of a module's kind of data; 16K and
// a byte more, the file QC's.
func TestZx0Sizes(tt *testing.T) {
	t := testkit.New(tt)
	mix, noise := mixed(t, 0x4001), junk(7, 0x4000)
	for _, n := range []int{1, 2, 3, 255, 256, 257, 1000, 6912, 12345, 0x3FFF, 0x4000} {
		given(tt, "DATA.Z_C", packed(mix[:n]), mix[:n], "C", "mixed")
		if n < 15000 {
			given(tt, "DATA.Z_C", packed(noise[:n]), noise[:n], "C", "junk")
		}
	}
	given(tt, "DATA.Z_C", packed(make([]byte, 0x4000)), make([]byte, 0x4000), "C", "16K of zeros")
	declined(tt, "DATA.Z_C", packed(mix), "16K and a byte")
	declined(tt, "DATA.Z_C", packed(make([]byte, 0x4001)), "16K and a byte of zeros")
	declined(tt, "DATA.Z_C", packed(make([]byte, 0x8000)), "32K of zeros")
	most := int(testkit.Sym(tt, "unzx0.sym", "zx0.BufferSize"))
	lo, hi := 1, most // the most junk whose stream fits the buffer
	for lo < hi {
		if n := (lo + hi + 1) / 2; len(packed(noise[:n])) <= most {
			lo = n
		} else {
			hi = n - 1
		}
	}
	s := packed(noise[:lo])
	given(tt, "DATA.Z_C", s, noise[:lo], "C", "the buffer's whole")
	n := lo
	for len(s) <= most {
		n++
		s = packed(noise[:n])
	}
	given(tt, "DATA.Z_C", s, noise[:n], "C", "past the buffer, read in portions")
}

// literalStream packs the data in a single run, whose bytes can span several input portions and output pages.
func literalStream(data []byte) []byte {
	w := &stream{}
	w.elias(len(data), false, true)
	w.b = append(w.b, data...)
	w.bit(1)
	w.elias(256, true, true)
	return w.b
}

func TestZx0StreamInput(tt *testing.T) {
	const page = 0x4000
	three := testkit.Clone{Name: "three pages", Pages: 3}
	four := testkit.Pentagon512
	data := junk(32, 4*page)
	for _, c := range []struct {
		size    int
		machine testkit.Clone
	}{
		{page, testkit.Spectrum128}, {page + 1, testkit.Spectrum128},
		{2 * page, three}, {3 * page, three}, {3*page + 1, three}, {4*page - 1, four}, {4 * page, four},
	} {
		m := c.machine
		tt.Run(strconv.Itoa(c.size)+"/"+m.Name, func(tt *testing.T) {
			stream := literalStream(data[:c.size])
			require.Greater(tt, len(stream), page)
			h := unpackedOn(tt, m, "DATA.Z_C", stream)
			if c.size > min(m.Pages*page, 0xFFFF) {
				assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
				return
			}
			require.Equal(tt, testkit.ReasonAs, h.Reason)
			assert.Equal(tt, c.size, h.AsLength)
			assert.True(tt, bytes.Equal(data[:c.size], h.Paged(c.size)), "output differs")
		})
	}
	mixed := slices.Concat(data[:24000], data[:16000], data[40000:43000], data[41000:49000])
	s := packed(mixed)
	require.Greater(tt, len(s), page)
	h := unpackedOn(tt, four, "DATA.Z_C", s)
	require.Equal(tt, testkit.ReasonAs, h.Reason)
	assert.True(tt, bytes.Equal(mixed, h.Paged(len(mixed))), "matches after refills and across pages")
}

func TestZx0StreamEnd(tt *testing.T) {
	chunk := int(testkit.Sym(tt, "unzx0.sym", "zx0.ChunkSize"))
	data := junk(30, 4*chunk+1)
	// Covers a marker split across a sector and across two input portions, and exact sector/portion ends.
	for _, size := range []int{3*chunk + 0x100, 3*chunk + 0x101, 4 * chunk, 4*chunk + 1} {
		overhead := len(literalStream(data[:size])) - size
		n := size - overhead
		s := literalStream(data[:n])
		require.Equal(tt, size, len(s))
		h := unpackedOn(tt, testkit.Pentagon512, "DATA.Z_C", s)
		require.Equal(tt, testkit.ReasonAs, h.Reason, "packed size %d", size)
		assert.True(tt, bytes.Equal(data[:n], h.Paged(n)), "packed size %d", size)
	}
	s := literalStream(data)
	for _, broken := range [][]byte{
		append(slices.Clone(s), 0x55, 0xFF),            // the decoded end precedes the final marker
		append(slices.Clone(s[:len(s)-3]), 0x55, 0xF0), // a truncated stream with a possible marker
		append(slices.Clone(s[:len(s)-2]), 0x54, 0xF0), // no marker
	} {
		h := unpackedOn(tt, testkit.Pentagon512, "DATA.Z_C", broken)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
	}
}

func TestZx0StreamReadFailure(tt *testing.T) {
	s := literalStream(junk(32, 20000))
	for _, c := range []struct {
		fails, reason int
	}{{1, testkit.ReasonNotMine}, {2, testkit.ReasonError}} {
		h := testkit.Start(tt, testkit.Pentagon512, false, "DATA.Z_C", s, zx0Files(testkit.New(tt))[:4]...)
		h.ReadFails = c.fails
		require.NoError(tt, h.Run(0))
		assert.Empty(tt, h.Broken)
		assert.Equal(tt, c.reason, h.Reason)
	}
}

// Not the unpacker's: no type (Z_), nothing, a byte, junk (no end marker), junk with one, a stream with a byte more,
// a copy from before the data, a length of 64K.
func TestZx0NotMine(tt *testing.T) {
	t := testkit.New(tt)
	s := t.Read("testdata/noname.zx0")
	declined(tt, "SONG.Z_", s, "no type")
	declined(tt, "SONG.Z_M", nil, "nothing")
	declined(tt, "SONG.Z_M", []byte{0x55}, "a byte")
	declined(tt, "SONG.Z_M", s[:len(s)-1], "a byte short")
	declined(tt, "SONG.Z_M", append(slices.Clone(s), 0xFF), "a byte more")
	declined(tt, "SONG.Z_M", append(slices.Clone(s[:len(s)-2]), 0x56, 0x80), "not #55 nor #AA")
	for seed := range uint64(40) {
		b := junk(seed, 100+int(seed)*97)
		declined(tt, "SONG.Z_M", b, "junk")
		b[len(b)-2], b[len(b)-1] = []byte{0x55, 0xAA}[seed&1], 0xFF
		declined(tt, "SONG.Z_M", b, "junk with an end marker")
	}
	w := &stream{}
	w.elias(1, false, true)
	w.b = append(w.b, 'x')
	w.bit(1)
	w.elias(1, true, true)
	w.b = append(w.b, (128-2)<<1|1) // offset 2, length 2: before the data
	w.bit(1)
	w.elias(256, true, true)
	declined(tt, "SONG.Z_M", w.b, "a copy from before the data")
	w = &stream{}
	w.elias(1, false, true)
	w.b = append(w.b, 'x')
	w.bit(1)
	w.elias(257, true, true)
	w.b = append(w.b, 0xFF)
	w.bit(1)
	w.elias(256, true, true)
	declined(tt, "SONG.Z_M", w.b, "a new offset past the end marker")
	w = &stream{}
	w.elias(1, false, true)
	w.b = append(w.b, 'x')
	w.bit(1)
	w.elias(1, true, true)
	w.b = append(w.b, 0xFE)
	w.elias(0xFFFF, false, false)
	w.bit(1)
	w.elias(256, true, true)
	declined(tt, "SONG.Z_M", w.b, "a new offset's length of 64K")
	w = &stream{}
	w.elias(1<<16, false, true) // literals of 64K: BC 0 in the depacker's 16 bits
	w.b = append(w.b, 'x')
	w.bit(1)
	w.elias(256, true, true)
	declined(tt, "SONG.Z_M", w.b, "a length of 64K")
}

// A broken stream (its end marker right): junk in its place, the file QC's, the window as given, or data of a stream
// still (no sum).
func TestZx0Broken(tt *testing.T) {
	t := testkit.New(tt)
	for _, name := range []string{"noname.zx0", "mix16k.zx0"} {
		s := t.Read("testdata/" + name)
		notMine := 0
		for i := range 32 {
			b := slices.Clone(s)
			at := i * (len(b) - 40) / 32
			copy(b[at:], junk(uint64(i), 16))
			if h := unpacked(tt, "SONG.Z_M", b); h.Reason == testkit.ReasonNotMine {
				notMine++
			} else {
				assert.Equal(tt, testkit.ReasonAs, h.Reason, "%s: junk at %d", name, at)
			}
		}
		tt.Logf("%s: %d of 32 not taken", name, notMine)
		assert.Greater(tt, notMine, 8, name)
	}
}

// The unpacking's time on a 3.5 MHz Spectrum: the module (2.5K), 16K; logged (go test -v -run TestZx0Time).
func TestZx0Time(tt *testing.T) {
	for _, name := range []string{"noname.zx0", "mix16k.zx0"} {
		h := unpacked(tt, "SONG.Z_M", testkit.New(tt).Read("testdata/"+name))
		tt.Logf("%s: %.3f s", name, float64(h.M.Ticks)/3.5e6)
		assert.Less(tt, float64(h.M.Ticks)/3.5e6, 0.5, name)
	}
}

// Enter on a packed module (Z_M: UnZX0, then FindTune:m: FindTune, then PlayPT3:pt3: PlayPT3): it plays as the module's
// file itself plays (the AY's registers frame by frame).
func TestZx0ThenPts(tt *testing.T) {
	t := testkit.New(tt)
	const quarks = 100
	files := zx0Files(t)
	frame := testkit.Sym(tt, "playpt3.sym", "pts.playFrame")
	module := t.Read(oneManPT3)
	want := testkit.MusicPlayed(tt, "playpt3.sym", "SONG.PT3", module, quarks, files...)
	for _, s := range [][]byte{t.Read("testdata/noname.zx0"), packed(module)} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.Z_M", s, files...)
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
		require.NoError(tt, h.Run(quarks+200))
		assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		assert.Empty(tt, h.Broken)
		require.Len(tt, got, quarks+1)
		for k := range got {
			if !assert.Equal(tt, want[k].Regs, got[k], "frame %d", k) {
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

// unpackedOn is unpacked on the machine c.
func unpackedOn(tt *testing.T, c testkit.Clone, name string, file []byte) *testkit.Host {
	tt.Helper()
	h := testkit.Start(tt, c, false, name, file, zx0Files(testkit.New(tt))[:4]...)
	require.NoError(tt, h.Run(0))
	require.Empty(tt, h.Broken)
	return h
}

// Data past 16K in the plugin's pages, its 16K k in page k (a Pentagon 512: 4 pages, 64K less a byte; a machine of 2
// pages: 32K): matches from a page before and across a page's end, literals across one, the data's end at a page's
// end; past the pages (a 128K's window alone, 2 pages, 64K) the file QC's.
func TestZx0Pages(tt *testing.T) {
	t := testkit.New(tt)
	data, noise := repeated(t, 0x10000), junk(9, 0x4200)
	two := testkit.Clone{Name: "two pages", Pages: 2}
	for _, c := range []struct {
		what string
		data []byte
	}{
		{"16K and a byte", data[:0x4001]}, {"32K", data[:0x8000]}, {"32K and a byte", data[:0x8001]},
		{"40000", data[:40000]}, {"64K less a byte", data[:0xFFFF]}, {"64K", data},
		{"literals across 16K", slices.Concat(data[:0x3F00], noise[:0x300], data[:0x100])},
		{"a pair", turboPair(t, 9000, 18016)}, {"a pair's tail across 16K", turboPair(t, 8000, 0x4008)},
	} {
		s := packed(c.data)
		for _, m := range []testkit.Clone{testkit.Pentagon512, two, testkit.Spectrum128} {
			h := unpackedOn(tt, m, "DATA.Z_C", s)
			if len(c.data) > min(m.Pages*0x4000, 0xFFFF) {
				assert.Equal(tt, testkit.ReasonNotMine, h.Reason, "%s, %s", c.what, m.Name)
				continue
			}
			require.Equal(tt, testkit.ReasonAs, h.Reason, "%s, %s", c.what, m.Name)
			assert.Equal(tt, len(c.data), h.AsLength, "%s, %s", c.what, m.Name)
			assert.True(tt, bytes.Equal(c.data, h.Paged(len(c.data))), "%s, %s: the data in the pages", c.what, m.Name)
		}
	}
}

// A broken stream past 16K (its end marker right): junk in its place past its first half, the file QC's, the window
// as given, or data of a stream still.
func TestZx0PagesBroken(tt *testing.T) {
	t := testkit.New(tt)
	s := packed(repeated(t, 0xF000))
	notMine := 0
	for i := range 32 {
		b := slices.Clone(s)
		at := len(b)/2 + i*(len(b)/2-40)/32
		copy(b[at:], junk(uint64(i), 16))
		if h := unpackedOn(tt, testkit.Pentagon512, "SONG.Z_M", b); h.Reason == testkit.ReasonNotMine {
			notMine++
		} else {
			assert.Equal(tt, testkit.ReasonAs, h.Reason, "junk at %d", at)
		}
	}
	tt.Logf("%d of 32 not taken", notMine)
	assert.Greater(tt, notMine, 8)
}

// Enter on a packed TurboSound pair past 16K (Z_M: UnZX0, then FindTune:m: FindTune, then PlayPT3:pt3: PlayPT3) on a
// Pentagon 512 with TurboSound: both AYs play as the pair's file itself plays, frame by frame; its tail across a page's
// end too.
func TestZx0PairThenPts(tt *testing.T) {
	t := testkit.New(tt)
	const quarks = 100
	files := zx0Files(t)
	for _, c := range []struct {
		what   string
		pair   []byte
		encode func([]byte) []byte
	}{
		{"a pair", turboPair(t, 9000, 18016), packed},
		{"its tail across 16K", turboPair(t, 8000, 0x4008), packed},
		{"a pair read in portions", turboPair(t, 15000, 30016), literalStream},
	} {
		want := testkit.MusicPlayedTurboOn(tt, testkit.Pentagon512, "playpt3.sym", "SONG.PT3", c.pair, quarks, files...)
		got := testkit.MusicPlayedAs(tt, testkit.Pentagon512, true, "playpt3.sym", "PT3", "SONG.Z_M", c.encode(c.pair),
			quarks, files...)
		for chip := range 2 {
			for k := 1; k <= quarks; k++ {
				if !assert.Equal(tt, want[chip][k].Regs, got[chip][k].Regs, "%s, AY %d, frame %d", c.what, chip+1, k) {
					break
				}
			}
		}
	}
}

func TestZx0ThenTxt(tt *testing.T) {
	t := testkit.New(tt)
	text := bytes.Repeat([]byte("Длинная строка для текстового вьювера. "), 300)
	file := literalStream(text)
	require.Greater(tt, len(file), 0x4000)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("UNZX0:z_\r\nQVIEW:c\r\n"),
		"SYS/QC/PLUGINS/UNZX0", t.File("UNZX0"), "SYS/QC/PLUGINS/QVIEW", t.File("QVIEW")}
	h := testkit.Start(tt, testkit.Clone{Name: "three pages", Pages: 3}, false, "LONG.Z_C", file, files...)
	h.Key(7)
	require.NoError(tt, h.Run(200))
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, "C", h.AsExt)
	assert.True(tt, bytes.Equal(text, h.Paged(len(text))))
}

// The unpacking's time on a 3.5 MHz Spectrum of 64K less a byte (4 pages); logged.
func TestZx0PagesTime(tt *testing.T) {
	h := unpackedOn(tt, testkit.Pentagon512, "SONG.Z_M", packed(repeated(testkit.New(tt), 0xFFFF)))
	tt.Logf("64K less a byte: %.3f s", float64(h.M.Ticks)/3.5e6)
	assert.Less(tt, float64(h.M.Ticks)/3.5e6, 2.0)
}
