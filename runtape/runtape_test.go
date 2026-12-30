// TAP and TZX data on the plugin host: the start block from ValEntry, pages from ValGate,
// and the return paths for Break and failed reads.
package runtape

import (
	"bytes"
	"encoding/binary"
	"math/rand/v2"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// tapBlock is a TAP's block: its length, the flag, the data, the sum.
func tapBlock(flag byte, data []byte) []byte {
	b := binary.LittleEndian.AppendUint16(nil, uint16(len(data)+2))
	b = append(b, flag)
	b = append(b, data...)
	sum := flag
	for _, c := range data {
		sum ^= c
	}
	return append(b, sum)
}

// body is a block's flag, data and sum (a TAP's block without its length).
func body(block []byte) []byte { return block[2:] }

// noise is n bytes of a seed's, under #80: no CALL or JP into the ROM's loader, no #7FFD (the plugin's to change).
func noise(seed uint64, n int) []byte {
	r := rand.New(rand.NewPCG(seed, 1))
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(r.Uint32()) & 0x7F
	}
	return b
}

// game is a TAP of a program's header and the blocks of data given (their sizes).
func game(sizes ...int) (tap []byte, blocks [][]byte) { return gameOf(0, "game      ", sizes...) }

// gameOf is a TAP of a header of the type and the name (10 characters), then the blocks of data given.
func gameOf(kind byte, name string, sizes ...int) (tap []byte, blocks [][]byte) {
	header := append([]byte{kind}, []byte(name)...)
	header = binary.LittleEndian.AppendUint16(header, 100)
	header = append(header, 10, 0, 100, 0)
	blocks = append(blocks, tapBlock(0, header))
	for i, n := range sizes {
		blocks = append(blocks, tapBlock(0xFF, noise(uint64(i), n)))
	}
	return bytes.Join(blocks, nil), blocks
}

// trPlugin is the plugin as built; trSym a label of its symbols.
func trPlugin(tt *testing.T) []byte { return testkit.Plugin(tt, "RUNTAPE") }

func trSym(tt *testing.T, label string) uint16 { return testkit.Sym(tt, "runtape.sym", label) }

// run starts the plugin on the file (name its 8.3 name) with pages pages and runs it to its leave or end.
func run(tt *testing.T, name string, file []byte, pages int, set func(h *testkit.Host)) *testkit.Host {
	tt.Helper()
	h := &testkit.Host{Plugin: trPlugin(tt), File: file, Name: name, Pages: pages, ROM: testkit.ROM()}
	if set != nil {
		set(h)
	}
	require.NoError(tt, h.Start())
	leaving(tt, h)
	require.NoError(tt, h.Run(3000))
	return h
}

// leaving stops the host at the plugin's leave (QC's last call a Put ValTurbo past it), h.Left then.
func leaving(tt *testing.T, h *testkit.Host) {
	at, trace := trSym(tt, "tr.leave"), h.M.Trace
	h.M.Trace = func(pc uint16) {
		if pc == at {
			h.Left = true
			h.M.Stop()
		}
		if trace != nil {
			trace(pc)
		}
	}
}

// tape is the blocks laid in the tape's pages (ValGate's: K pages from i0; the first one's from tapeFirst, the
// others' from tapeData, the plugin's): their bodies by their lengths, up to the length 0.
func tape(tt *testing.T, h *testkit.Host) [][]byte {
	tt.Helper()
	sym := func(label string) uint16 { return trSym(tt, label) }
	var b []byte
	for i := range int(h.M.Peek(sym("tr.pagesAll"))) {
		from := int(h.M.Word(sym("tr.tapeFirst")))
		if i > 0 {
			from = int(h.M.Word(sym("tr.tapeData")))
		}
		b = append(b, h.Page(int(h.M.Peek(sym("tr.tapeBase"))) + i)[from-0xC000:]...)
	}
	var blocks [][]byte
	for {
		require.GreaterOrEqual(tt, len(b), 2, "no end")
		n := int(binary.LittleEndian.Uint16(b))
		if n == 0 {
			return blocks
		}
		require.GreaterOrEqual(tt, len(b), 2+n, "a block past the pages")
		blocks = append(blocks, b[2:2+n])
		b = b[2+n:]
	}
}

func bodies(blocks [][]byte) [][]byte {
	var b [][]byte
	for _, x := range blocks {
		b = append(b, body(x))
	}
	return b
}

func TestTapeInPages(tt *testing.T) {
	file, blocks := game(6912, 40000, 30000, 1)
	h := run(tt, "GAME.TAP", file, testkit.Pentagon512.Pages, nil)
	require.True(tt, h.Left, "no leave: reason %d, %s", h.Reason, h.ErrorText)
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, bodies(blocks), tape(tt, h))
	assert.True(tt, strings.HasPrefix(h.Screen()[23], "Preparing game...."), h.Screen()[23])
}

func TestPreparingTurbo(tt *testing.T) {
	file, _ := game(6912, 40000)
	h := &testkit.Host{Plugin: trPlugin(tt), File: file, Name: "GAME.TAP", Pages: testkit.Pentagon512.Pages,
		ROM: testkit.ROM()}
	require.NoError(tt, h.Start())
	var requests []uint16
	var read bool
	h.M.Trace = func(pc uint16) {
		a := byte(h.M.Regs().AF >> 8)
		if pc == testkit.Put && a == testkit.ValTurbo {
			if len(requests) == 0 {
				require.True(tt, strings.HasPrefix(h.Screen()[23], "Preparing GAME.TAP"))
			}
			requests = append(requests, h.M.Regs().HL)
		}
		if pc == testkit.Call && a == testkit.FnRead && !read {
			read = true
			require.Equal(tt, []uint16{1}, requests, "first read while preparing")
			require.True(tt, h.Turbo)
		}
	}
	leaving(tt, h)
	require.NoError(tt, h.Run(3000))
	require.True(tt, h.Left)
	require.True(tt, read)
	require.Equal(tt, []uint16{1, 0}, requests)
	require.Equal(tt, testkit.Done{Point: testkit.Put, A: testkit.ValTurbo}, h.Done[len(h.Done)-1])
	assert.False(tt, h.Turbo)
	assert.Empty(tt, h.Broken)
}

// TestPreparingName: line 23's "Preparing NAME" (preparingShown) of a tape with no program first (a header of bytes):
// the long name (ValLongName: a FAT card's file) cut to tr.nameMost characters and "∼" (plugin.CharNameCut, as QC's
// own lines), the 8.3 one (a drive's file: no long name); a dot a page past it, none past the line's end (a tape of 14
// pages past a name cut).
func TestPreparingName(tt *testing.T) {
	most := int(trSym(tt, "tr.nameMost"))
	const cut = "\xfc" // QC's font's "∼"
	long := "A very long name of the game on the card, more.tap"
	small, _ := gameOf(3, "game      ", 6912, 40000, 30000, 1)
	big, _ := gameOf(3, "game      ", 16000, 16000, 16000, 16000, 16000, 16000, 16000, 16000, 16000, 16000, 16000,
		16000, 16000, 16000)
	for _, c := range []struct {
		name, long string
		file       []byte
		want       string
	}{
		{"a drive's", "", small, "Preparing GAME.TAP"},
		{"a long one", "Game of the tape.tap", small, "Preparing Game of the tape.tap"},
		{"a long one cut", long, small, "Preparing " + long[:most] + cut},
		{"a long one cut, many pages", long, big, "Preparing " + long[:most] + cut},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := run(tt, "GAME.TAP", c.file, testkit.Pentagon512.Pages, func(h *testkit.Host) { h.LongName = c.long })
			require.True(tt, h.Left, "no leave: reason %d, %s", h.Reason, h.ErrorText)
			line := h.Screen()[23]
			require.True(tt, strings.HasPrefix(line, c.want), "%q", line)
			dots := strings.TrimRight(line[len(c.want):], " ")
			assert.NotEmpty(tt, dots, "the pages' dots")
			assert.Equal(tt, strings.Repeat(".", len(dots)), dots, "%q", line)
			if len(c.file) > 200000 {
				assert.Len(tt, line, 51)
				assert.Equal(tt, 51-len(c.want), len(dots), "dots up to the line's end: %q", line)
			}
		})
	}
}

// TestPreparingProgram: the first block of data from the tape's start (ValEntry's) a program's header, the one LOAD
// "" takes: line 23's "Preparing NAME" its name (the spaces at its end dropped) in place of the file's, the pages'
// dots past it, the line clear past them (its pixels: the host's text keeps what was printed); Enter on a program
// inside the tape (ValEntry its header) so too. A name of spaces, a block of data first: the file's name.
func TestPreparingProgram(tt *testing.T) {
	long := "A very long name of the game on the card, more.tap"
	cut := "Preparing " + long[:int(trSym(tt, "tr.nameMost"))]
	tape, _ := game(6912, 40000)
	first, _ := gameOf(0, "first     ", 300)
	second, _ := gameOf(0, "Second one", 16000, 20000)
	blank, _ := gameOf(0, "          ", 6912, 40000)
	for _, c := range []struct {
		name  string
		file  []byte
		entry uint16
		want  string
	}{
		{"its first", tape, 0, "Preparing game"},
		{"Enter on the second", append(first, second...), 2, "Preparing Second one"},
		{"a name of spaces", blank, 0, cut},
		{"data first", tape, 1, cut},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := run(tt, "GAME.TAP", c.file, testkit.Pentagon512.Pages, func(h *testkit.Host) {
				h.LongName = long
				h.Entry = c.entry
			})
			require.True(tt, h.Left, "no leave: reason %d, %s", h.Reason, h.ErrorText)
			line := h.Screen()[23]
			require.True(tt, strings.HasPrefix(line, c.want), "%q", line)
			if c.want == cut {
				return
			}
			dots := len(line[len(c.want):]) - len(strings.TrimLeft(line[len(c.want):], "."))
			assert.NotZero(tt, dots, "the pages' dots: %q", line)
			past := ((len(c.want)+dots)*5 + 7) / 8 // (5 pixels a character)
			for row := range 8 {
				pixels := h.M.Bytes(uint16(0x50E0+row*0x100), 32)
				assert.Equal(tt, make([]byte, 32-past), pixels[past:], "row %d past the dots: clear", row)
			}
		})
	}
}

// TestTapeInWindow: a 128K's one page (the file's window): the tape there, the file read into the plugin's memory.
// A block the page has no room for: "Too long.", no leave.
func TestTapeInWindow(tt *testing.T) {
	file, blocks := game(6912, 2000)
	h := run(tt, "GAME.TAP", file, 1, nil)
	require.True(tt, h.Left, "no leave: reason %d, %s", h.Reason, h.ErrorText)
	assert.Equal(tt, bodies(blocks), tape(tt, h))
	file, _ = game(6912, 9600) // (past 16K: no room in the page, its tape from #C000)
	h = run(tt, "GAME.TAP", file, 1, nil)
	assert.False(tt, h.Left)
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Equal(tt, "Too long.", h.ErrorText)
}

// TestTapeLong: the pages full (ValGate's K).
func TestTapeLong(tt *testing.T) {
	sizes := make([]int, 40)
	for i := range sizes {
		sizes[i] = 12000
	}
	file, blocks := game(sizes...)
	h := run(tt, "LONG.TAP", file, testkit.Pentagon512.Pages, nil)
	require.True(tt, h.Left)
	got := tape(tt, h)
	pages := int(h.M.Peek(trSym(tt, "tr.pagesAll")))
	assert.Equal(tt, int(h.M.Peek(trSym(tt, "tr.gate"))), pages, "ValGate's K")
	assert.Less(tt, len(got), len(blocks))
	assert.Greater(tt, len(got), (pages-1)*16384/12000)
	assert.Equal(tt, bodies(blocks[:len(got)]), got)
}

// TestTzx: a TZX's blocks of data (standard, turbo, pure data) laid as a TAP's, the others passed.
func TestTzx(tt *testing.T) {
	_, blocks := game(300, 500, 700)
	file := []byte("ZXTape!\x1A\x01\x14")
	file = append(file, 0x30, 4, 'n', 'o', 't', 'e')
	file = append(append(file, 0x10, 0xE8, 0x03), blocks[0]...)
	file = append(file, 0x20, 0, 0)
	turbo := []byte{0x11, 0x78, 0x08, 0x9B, 0x02, 0xDF, 0x02, 0x57, 0x03, 0xAE, 0x06, 0x7F, 0x0F, 8, 0xE8, 0x03}
	n := len(body(blocks[1]))
	file = append(append(file, turbo...), byte(n), byte(n>>8), 0)
	file = append(file, body(blocks[1])...)
	file = append(file, 0x12, 1, 2, 3, 4)
	n = len(body(blocks[2]))
	file = append(file, 0x14, 0x57, 0x03, 0xAE, 0x06, 8, 0xE8, 0x03, byte(n), byte(n>>8), 0)
	file = append(file, body(blocks[2])...)
	h := run(tt, "GAME.TZX", file, testkit.Pentagon512.Pages, nil)
	require.True(tt, h.Left)
	assert.Equal(tt, bodies(blocks[:3]), tape(tt, h))
}

// TestEntry: ValEntry's block of data the tape's first.
func TestEntry(tt *testing.T) {
	file, blocks := game(300, 500, 700)
	h := run(tt, "GAME.TAP", file, testkit.Pentagon512.Pages, func(h *testkit.Host) { h.Entry = 2 })
	require.True(tt, h.Left)
	assert.Equal(tt, bodies(blocks[2:]), tape(tt, h))
}

// TestBeforeLeave: Break and a failed read: back to QC, no leave.
func TestBeforeLeave(tt *testing.T) {
	file, _ := game(40000, 40000)
	h := &testkit.Host{Plugin: trPlugin(tt), File: file, Name: "GAME.TAP", Pages: 22, ROM: testkit.ROM()}
	require.NoError(tt, h.Start())
	leaving(tt, h)
	h.Key(testkit.KeyEdit)
	require.NoError(tt, h.Run(3000))
	assert.False(tt, h.Left)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken)

	h = run(tt, "GAME.TAP", file, 22, func(h *testkit.Host) { h.ReadFails = 2 })
	assert.False(tt, h.Left)
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Empty(tt, h.Broken)
}

// TestSigns: what of a tape asks for BASIC 128: the code's paging, BASIC's SAVE !"; not the bytes alike.
func TestSigns(tt *testing.T) {
	for _, c := range []struct {
		name string
		data []byte
		is   bool
	}{
		{"none", []byte{0x3E, 0x10, 0xF8, 0x21, 0x00, 0x40}, false},
		{"LD BC", []byte{0x01, 0xFD, 0x7F}, true},
		{"OUT", []byte{0xD3, 0xFD}, true},
		{"SAVE to the disk in memory", []byte("\xF8!\"hi\""), true},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			data := append(make([]byte, 300), c.data...)
			file := append(tapBlock(0, make([]byte, 17)), tapBlock(0xFF, append(data, 0, 0, 0, 0))...)
			h := run(tt, "GAME.TAP", file, testkit.Pentagon512.Pages, nil)
			require.True(tt, h.Left)
			assert.Equal(tt, c.is, h.M.Peek(trSym(tt, "tr.want128")) != 0)
		})
	}
}
