package testkit

import (
	"bytes"
	"errors"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// plug is a plugin's file: its header (size: its memory), then code at Entry.
func plug(size int, code ...byte) []byte {
	return append([]byte{'Q', 'C', 'P', Version, 0, byte(size), byte(size >> 8), 0, 0, 0, 0, 0}, code...)
}

// fileOf is a file of n bytes, its bytes told apart.
func fileOf(n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(i*13 + i>>8)
	}
	return b
}

// started is a host of the plugin and the file, started.
func started(tt *testing.T, plugin, file []byte) *Host {
	tt.Helper()
	h := &Host{Plugin: plugin, File: file, Name: "TEST.PRB"}
	require.NoError(tt, h.Start())
	return h
}

// Check the interface's expected register results and flags for each probe step.
func TestHostProbe(tt *testing.T) {
	file := fileOf(1000)
	plugin, steps := Probe(len(file))
	h := &Host{Plugin: plugin, File: file, Name: "TEST.PRB", LongName: "Long name.prb", Folder: "/",
		Music: MusicNoLoop, Controls: 5, Pointer: 0x8c1c}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken)
	ok := func(hl uint16) ProbeResult { return ProbeResult{HL: hl} }
	read := func(bc, hl uint16) ProbeResult { return ProbeResult{BC: bc, HL: hl} }
	err := func(e byte) ProbeResult { return ProbeResult{AF: uint16(e)<<8 | 1} }
	word := func(b []byte, i int) uint16 { return uint16(b[i]) | uint16(b[i+1])<<8 }
	kept := ProbeResult{BC: 0x1111, DE: 0x2222, HL: 0x3333}
	want := map[string]ProbeResult{
		"ValVersion": {BC: 0x1111, DE: 0x2222, HL: Version}, "ValPages": ok(1), "ValMusic": ok(MusicNoLoop),
		"ValMusic put all": {BC: 0x1111, DE: 0x2222, HL: 0xFFFF}, "ValMusic as kept": ok(0x72),
		"ValMusic none": ok(0), "Get 3": err(ErrUnknown), "Get ValMachine": ok(0), "ValLook": ok(0), "Put ValView": ok(0), "ValView": ok(9),
		"ValPointer": ok(0x8c1c), "Put ValPointer": err(ErrUnknown),
		"Put ValVersion": err(ErrUnknown), "Put ValPages": err(ErrUnknown), "Put ValLongName": err(ErrUnknown),
		"Put ValControls": ok(0), "ValLaunchKey": ok(0), "Put ValLaunchKey": ok(0),
		"Put non-byte launch key": err(ErrParameter), "Put ValError": ok(ProbeText), "Get ValError": err(ErrUnknown),
		"FnMouse": ok(0), "Call 40": err(ErrUnknown), "FnPage past the pages": err(ErrParameter),
		"FnPage 0": {BC: 0x1111, DE: 0x2222, HL: 0}, "FnRead 300": read(300, 2), "its bytes": ok(word(file, 298)),
		"FnRead past the end": err(ErrEnd), "FnRead 0": err(ErrParameter), "FnRead past the only page": err(ErrParameter),
		"FnRead past the pages": err(ErrParameter), "FnRead the last block": read(1000-768, 4),
		"its last bytes": ok(word(file, 998)), "FnRead into plugin memory": read(16, 1),
		"the bytes in plugin memory": ok(word(file, 16)), "FnRead beyond plugin size": err(ErrParameter),
		"FnRead into the resident": err(ErrParameter), "FnRead into plugin memory at EOF": err(ErrEnd),
		"ValLongName": ok(13), "its characters": ok(word([]byte("Lo"), 0)),
		"ValFolder": ok(1), "the folder": ok(word([]byte("/\x00"), 0)), "ValFolder past the memory": err(ErrParameter),
		"its end": ok(word([]byte(" n"), 0)), "FnKey none": {AF: 0x0040},
		"FnPrint": {DE: 0x1600, HL: ProbeText + 3}, "FnScreenSecond": kept, "FnScreenMain": kept, "FnPage7": kept,
	}
	got := ProbeResults(steps, func(a uint16, n int) []byte { return h.M.Bytes(a, n) })
	for i, s := range steps {
		w, ok := want[s.Name]
		if !ok {
			continue
		}
		assert.True(tt, s.Same(w, got[i]), "%s: %+v, want %+v", s.Name, got[i], w)
	}
	assert.True(tt, strings.HasPrefix(h.Screen()[22], "Pro "), "FnPrint's 3 characters at x 0: %q", h.Screen()[22])
	assert.Zero(tt, h.Music, "the music's settings put last: none")
	assert.Equal(tt, byte(1), h.Controls, "only the click setting can change")
	assert.Equal(tt, byte('j'), h.NextKey, "Put leaves the original launch key alone")
}

// The fast and slow paths have different shadow register guarantees, including when a selector fails.
func TestHostShadowRegisters(tt *testing.T) {
	saved := [4]uint16{0x1234, 0x2345, 0x3456, 0x4567}
	printed := [4]uint16{saved[0], spoilt, spoilt, saved[3]}
	slow := [4]uint16{spoilt, spoilt, spoilt, spoilt}
	for _, c := range []struct {
		name     string
		point    uint16
		selector byte
		err      byte
		want     [4]uint16
	}{
		{"FnPage", Call, FnPage, 0, saved},
		{"FnPage7", Call, FnPage7, 0, saved},
		{"FnScreenMain", Call, FnScreenMain, 0, saved},
		{"FnScreenSecond", Call, FnScreenSecond, 0, saved},
		{"FnKey", Call, FnKey, 0, saved},
		{"FnPrint", Call, FnPrint, 0, printed},
		{"FnRead", Call, FnRead, 0, slow},
		{"unknown Call", Call, 63, ErrUnknown, slow},
		{"Get ValVersion", Get, ValVersion, 0, saved},
		{"Get ValPages", Get, ValPages, 0, saved},
		{"Get ValMusic", Get, ValMusic, 0, saved},
		{"Get ValPointer without a mouse", Get, ValPointer, ErrNoDevice, saved},
		{"Get ValControls", Get, ValControls, 0, saved},
		{"Get ValLongName", Get, ValLongName, 0, slow},
		{"Get ValFolder of a drive's file", Get, ValFolder, ErrParameter, slow},
		{"Get ValError", Get, ValError, ErrUnknown, saved},
		{"Get ValMachine", Get, ValMachine, 0, saved},
		{"Put ValError", Put, ValError, 0, saved},
		{"Put ValMusic", Put, ValMusic, 0, saved},
		{"Put ValVersion", Put, ValVersion, ErrUnknown, slow},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			// DI; LD A,selector; CALL point; RET.
			code := []byte{0xF3, 0x3E, c.selector, 0xCD, byte(c.point), byte(c.point >> 8), 0xC9}
			h := started(tt, plug(0x300, code...), fileOf(100))
			s := h.M.State()
			s.BC = 0x0100 // one character for FnPrint or one block for FnRead
			if c.point == Get && (c.selector == ValLongName || c.selector == ValFolder) {
				s.HL = 0x8100
			}
			s.AF2, s.BC2, s.DE2, s.HL2 = saved[0], saved[1], saved[2], saved[3]
			h.M.SetState(s)
			require.NoError(tt, h.Run(0))
			require.Equal(tt, []Done{{c.point, c.selector, c.err}}, h.Done)
			s = h.M.State()
			assert.Equal(tt, c.want, [4]uint16{s.AF2, s.BC2, s.DE2, s.HL2})
		})
	}
}

// FnLoadAsset reads a file from beside the plugin into a page and gives its length; a name out of the plugin's first
// piece, a page or a limit out of range and a file over the limit are ErrParameter, a missing file is ErrRead.
func TestHostLoadAsset(tt *testing.T) {
	font := bytes.Repeat([]byte("font"), 100)
	const name = 0x8080
	for _, c := range []struct {
		name  string
		asset string
		at    uint16
		page  int
		most  uint16
		err   byte
	}{
		{"whole", "TEST    FNT", name, 1, 400, 0},
		{"any case", "test    fnt", name, 1, 0x4000, 0},
		{"the first piece's last bytes", "TEST    FNT", 0xA300 - 11, 1, 400, 0},
		{"past the first piece", "TEST    FNT", 0xA300 - 10, 1, 400, ErrParameter},
		{"over the limit", "TEST    FNT", name, 1, 399, ErrParameter},
		{"no limit", "TEST    FNT", name, 1, 0, ErrParameter},
		{"no such page", "TEST    FNT", name, 3, 400, ErrParameter},
		{"a path", "../TEST FNT", name, 1, 400, ErrParameter},
		{"no name", "        FNT", name, 1, 400, ErrParameter},
		{"missing", "OTHER   FNT", name, 1, 400, ErrRead},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			// LD A,FnLoadAsset; CALL Call; RET.
			code := []byte{0x3E, FnLoadAsset, 0xCD, byte(Call & 0xFF), byte(Call >> 8), 0xC9}
			h := started(tt, plug(0x2800, code...), fileOf(100))
			h.Pages = 3
			h.Files = []any{"SYS/QC/PLUGINS/TEST.FNT", font}
			h.M.Load(c.at, []byte(c.asset))
			s := h.M.State()
			s.HL, s.BC, s.DE = c.at, c.most, uint16(c.page)<<8
			h.M.SetState(s)
			require.NoError(tt, h.Run(0))
			require.Empty(tt, h.Broken)
			require.Equal(tt, []Done{{Call, FnLoadAsset, c.err}}, h.Done)
			if c.err == 0 {
				s = h.M.State()
				assert.Equal(tt, [2]uint16{400, 400}, [2]uint16{s.HL, s.BC}, "the length")
				assert.Equal(tt, font, h.Page(1)[:len(font)])
			}
		})
	}
}

// The plugin's ends: RET (End), Exit with a reason, ReasonError with ValError's text (to a 0 or a character with bit
// 7) or none.
func TestHostEnd(tt *testing.T) {
	text := []byte("Not a module.")
	text[len(text)-1] |= 0x80
	for _, c := range []struct {
		name   string
		code   []byte
		reason int
		text   string
	}{
		{"RET", []byte{0xC9}, ReasonEnd, ""},
		{"not mine", []byte{0x3E, ReasonNotMine, 0xC3, Exit & 0xFF, Exit >> 8}, ReasonNotMine, ""},
		{"next", []byte{0x3E, ReasonNext, 0xC3, Exit & 0xFF, Exit >> 8}, ReasonNext, ""},
		{"an error", []byte{0x21, 0x00, 0x90, 0x3E, ValError, 0xCD, Put & 0xFF, Put >> 8, // LD HL,#9000: Put ValError
			0x3E, ReasonError, 0xC3, Exit & 0xFF, Exit >> 8}, ReasonError, "Not a module."},
		{"an error of no text", []byte{0x3E, ReasonError, 0xC3, Exit & 0xFF, Exit >> 8}, ReasonError, ""},
	} {
		p := plug(0x1100, c.code...)
		p = append(append(p, make([]byte, 0x1000-len(p))...), text...)
		h := started(tt, p, fileOf(10))
		require.NoError(tt, h.Run(0), c.name)
		assert.Equal(tt, c.reason, h.Reason, c.name)
		assert.Equal(tt, c.text, h.ErrorText, c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
}

// The plugin's entry as the contract gives it: IX the file's block (its name, extension, length, BlockEsx, a
// reserved 0), the file's first 16K at #C000, SP its memory's end with End on it, IY #5C3A, IM 1, the interrupts on.
func TestHostEntry(tt *testing.T) {
	code := []byte{0xDD, 0x22, 0x00, 0x90, // LD (#9000),IX
		0xED, 0x73, 0x02, 0x90, // LD (#9002),SP
		0xFD, 0x22, 0x04, 0x90, // LD (#9004),IY
		0xED, 0x57, 0xF5, 0xE1, 0x22, 0x06, 0x90, // LD A,I: PUSH AF: POP HL: LD (#9006),HL (P/V: IFF2)
		0xC9}
	file := fileOf(20000)
	h := &Host{Plugin: plug(0x1200, code...), File: file, Name: "TUNE.PT3", Esx: true}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	m := h.M
	assert.Equal(tt, uint16(BlockAt), m.Word(0x9000))
	assert.Equal(tt, append([]byte("TUNE    PT3"), 0x20, 0x4E, 0, 1, 0), m.Bytes(BlockAt, 16), "the block")
	assert.Equal(tt, uint16(0x9200-2), m.Word(0x9002), "SP: End on the stack")
	assert.Equal(tt, uint16(0x5C3A), m.Word(0x9004))
	assert.NotZero(tt, m.Word(0x9006)&4, "the interrupts on")
	assert.Equal(tt, file[:0x4000], m.RAM[0][:], "the file's first 16K at #C000")
	assert.Equal(tt, byte(1), m.State().IM)
	for _, version := range []byte{0, Version - 1, Version + 1} {
		image := plug(0x1000, 0xC9)
		image[3] = version
		assert.ErrorIs(tt, (&Host{Plugin: image}).Start(), ErrNotPlugin, "version %d", version)
	}
	assert.True(tt, errors.Is((&Host{Plugin: plug(0x4000, 0xC9)}).Start(), ErrNotPlugin), "past SizeMost")
	image := plug(0x1000, 0xC9)
	image[9] = 3
	assert.ErrorIs(tt, (&Host{Plugin: image, Pages: 2}).Start(), ErrNotPlugin, "a page more than there are")
	assert.NoError(tt, (&Host{Plugin: image, Pages: 3}).Start(), "as many pages as there are")
}

// What the contract forbids, told: a write to #5B00-#5CFF, an OUT to #7FFD but ValScreens' values, QC's paging not put
// back after them (FnPage, FnPage7, FnScreenMain, FnScreenSecond) at another call or at the end, QC's memory borrowed
// and not put back at a call or at the end (#7F00 too: ErrNoQc); borrowed and put back, nothing.
func TestHostBroken(tt *testing.T) {
	get := []byte{0x3E, ValVersion, 0xCD, Get & 0xFF, Get >> 8, 0xF5, 0xE1, 0x22, 0x00, 0x90} // Get ValVersion: AF to #9000
	for _, c := range []struct {
		name   string
		code   []byte
		broken string
		noQc   bool
	}{
		{"#5B10", []byte{0xAF, 0x32, 0x10, 0x5B, 0xC9}, "a write to #5B10", false},
		{"key slots freed", []byte{0x3E, 0xFF, 0x32, 0x00, 0x5C, 0x32, 0x04, 0x5C, 0xC9}, "", false},
		{"key slot written", []byte{0xAF, 0x32, 0x00, 0x5C, 0xC9}, "a write to #5C00", false},
		{"at Size", []byte{0xAF, 0x32, 0x00, 0x91, 0xC9}, "a write past plugin Size to #9100", false},
		{"inside Size", []byte{0xE1, 0x31, 0x50, 0x90, 0xE5, 0xAF, 0x32, 0xFF, 0x90, 0xC9}, "", false},
		{"#7FFD", []byte{0x01, 0xFD, 0x7F, 0x3E, 0x18, 0xED, 0x79, 0xC9}, "an OUT to #7FFD (#18)", false},
		{"#7FFD #17 left", []byte{0x01, 0xFD, 0x7F, 0x3E, 0x17, 0xED, 0x79, 0xC9},
			"QC's paging not back (#7FFD written) at the end", false},
		{"#7FFD #1D, FnKey", []byte{0x01, 0xFD, 0x7F, 0x3E, 0x1D, 0xED, 0x79, 0x3E, FnKey, 0xCD, Call & 0xFF, Call >> 8,
			0xC9}, "QC's paging not back (#7FFD written) at #5B84 with A 4", false},
		{"#7FFD #1D, FnPage", []byte{0x01, 0xFD, 0x7F, 0x3E, 0x1D, 0xED, 0x79, 0x2E, 0x00, 0x3E, FnPage, 0xCD, Call & 0xFF,
			Call >> 8, 0xC9}, "", false},
		{"#6000 put back", []byte{0x3A, 0x00, 0x60, 0xF5, 0xAF, 0x32, 0x00, 0x60, 0xF1, 0x32, 0x00, 0x60, 0xC9}, "", false},
		{"#6000 left", []byte{0xAF, 0x32, 0x00, 0x60, 0xC9}, "QC's memory not in place at the end: #6000", false},
		{"#7F00 taken", append([]byte{0xAF, 0x32, 0x00, 0x7F}, append(get, 0x3E, 0xA5, 0x32, 0x00, 0x7F, 0xC9)...),
			"QC's memory not in place at #5B87 with A 0: #7F00", true},
	} {
		h := started(tt, plug(0x1100, c.code...), fileOf(10))
		require.NoError(tt, h.Run(0), c.name)
		if c.broken == "" {
			assert.Empty(tt, h.Broken, c.name)
		} else {
			require.NotEmpty(tt, h.Broken, c.name)
			assert.True(tt, strings.HasPrefix(h.Broken[0], c.broken), "%s: %q", c.name, h.Broken)
		}
		if c.noQc {
			assert.Equal(tt, uint16(ErrNoQc)<<8|1, h.M.Word(0x9000)&0xFF01, c.name)
		}
	}
}

// Frames: a plugin waiting for a key (HALT, FnKey) gets the one the test gives at frame 5 (OnFrame) as its code, NZ;
// Run(n) stops after n frames, the plugin running on; FRAMES counted by the interrupt (the stub's).
func TestHostFrames(tt *testing.T) {
	code := []byte{0xFB, 0x76, // EI: HALT
		0x3E, FnKey, 0xCD, Call & 0xFF, Call >> 8, // FnKey
		0x28, 0xF7, // JR Z,the HALT
		0x32, 0x00, 0x90, 0xC9} // LD (#9000),A: RET
	h := started(tt, plug(0x1100, code...), fileOf(10))
	h.OnFrame = func(h *Host) {
		if h.M.Frame == 5 {
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(3))
	assert.Equal(tt, -1, h.Reason, "running")
	assert.Equal(tt, 3, h.M.Frame)
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonEnd, h.Reason)
	assert.Equal(tt, byte('x'), h.M.Peek(0x9000))
	assert.Equal(tt, 5, h.M.Frame)
	assert.Equal(tt, uint16(5), h.M.Word(0x5C78), "FRAMES")
	assert.Error(tt, started(tt, plug(0x1100, 0xF3, 0x76), nil).Run(0), "HALT with the interrupts off")
}

// The AY (and TurboSound's second), the keyboard and the plugin's pages (FnPage: its own RAM; the file's window
// page 0, FnRead into page 1).
func TestHostMachine(tt *testing.T) {
	code := []byte{0x01, 0xFD, 0xFF, 0x3E, 7, 0xED, 0x79, 0x06, 0xBF, 0x3E, 0x3E, 0xED, 0x79, // R7 #3E
		0x06, 0xFF, 0x3E, 0xFE, 0xED, 0x79, 0x3E, 8, 0xED, 0x79, 0x06, 0xBF, 0x3E, 15, 0xED, 0x79, // the second: R8 15
		0x01, 0xFE, 0xFE, 0xED, 0x78, 0x32, 0x00, 0x90, // IN A,(#FEFE) to #9000
		0x2E, 1, 0x3E, FnPage, 0xCD, Call & 0xFF, Call >> 8, 0x3E, 0x77, 0x32, 0x00, 0xC0, // page 1: #77 at #C000
		0x2E, 0, 0x3E, FnPage, 0xCD, Call & 0xFF, Call >> 8, 0x3A, 0x00, 0xC0, 0x32, 0x01, 0x90, // page 0's byte
		0x21, 0, 0, 0x11, 0, 1, 0x01, 0x10, 0, 0x3E, FnRead, 0xCD, Call & 0xFF, Call >> 8, // FnRead to page 1
		0x3A, 0x00, 0xC0, 0x32, 0x02, 0x90, 0xC9}
	file := fileOf(100)
	h := &Host{Plugin: plug(0x1100, code...), File: file, Name: "T.X", Pages: 3, TurboSound: true}
	require.NoError(tt, h.Start())
	h.M.Hold("x")
	require.NoError(tt, h.Run(0))
	m := h.M
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, byte(0x3E), m.AY[0].Regs[7])
	assert.Equal(tt, []AYWrite{{0, 7, 0x3E}}, m.AY[0].Writes)
	assert.Equal(tt, byte(15), m.AY[1].Regs[8])
	assert.Equal(tt, byte(0xFF&^4), m.Peek(0x9000), "x held: #FEFE's bit 2")
	assert.Equal(tt, file[0], m.Peek(0x9001), "page 0 the file's")
	assert.Equal(tt, file[0], m.Peek(0x9002), "page 1 read into")
	assert.Equal(tt, make([]byte, 156), m.RAM[pagePhysical(1)][100:256], "past the file's end its block's zeros")
}

// ReasonAs (the data in the pages a file of another kind: its extension and length written to the block) runs QC's
// chain for them: the plugins of the extension and of the length as QC ranks them (the length's "5" first: "not mine",
// the window as the detector left it; then XYZ's), the block the file's name with the extension and the length,
// BlockEsx InPages, the pages kept, FnRead ErrEnd (the data are the pages alone). No plugin for the extension: the
// end, Reason ReasonAs; a length past the pages (16K on a 128K, page 0 alone) the contract broken, within them not.
func TestHostAs(tt *testing.T) {
	detector := func(n int) []byte {
		return plug(0x1100, 0x21, 0x00, 0xC0, 0x36, 0x5A, // LD HL,#C000: LD (HL),#5A
			0xDD, 0x36, 8, 'x', 0xDD, 0x36, 9, 'y', 0xDD, 0x36, 10, 'z', // LD (IX+8),"x"...: the extension
			0xDD, 0x36, 11, byte(n), 0xDD, 0x36, 12, byte(n>>8), 0xDD, 0x36, 13, byte(n>>16), // the length
			0x3E, ReasonAs, 0xC3, Exit&0xFF, Exit>>8)
	}
	taker := plug(0x1100, 0xDD, 0xE5, 0xE1, 0x11, 0x00, 0x90, 0x01, 0x10, 0x00, 0xED, 0xB0, // the block to #9000
		0x3A, 0x00, 0xC0, 0x32, 0x10, 0x90, // the window's first byte to #9010
		0x21, 0, 0, 0x11, 0, 0, 0x01, 0, 1, 0x3E, FnRead, 0xCD, Call&0xFF, Call>>8, // FnRead 256 from block 0
		0xF5, 0xE1, 0x22, 0x12, 0x90, 0xC9) // its AF to #9012
	notMine := plug(0x1100, 0x3E, 0x77, 0x32, 0x00, 0x40, // LD A,#77: LD (#4000),A: its mark on the screen
		0x3E, ReasonNotMine, 0xC3, Exit&0xFF, Exit>>8)
	file := fileOf(20000)
	h := &Host{Plugin: detector(5), File: file, Name: "TUNE.C", Esx: true,
		Files: []any{"SYS/QC/PLUGINS/MENU.INI", []byte("SIZE5:5\r\nXYZ:xyz\r\n"), "SYS/QC/PLUGINS/XYZ", taker, "SYS/QC/PLUGINS/SIZE5", notMine}}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonEnd, h.Reason, "XYZ's end")
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, "XYZ", h.AsExt)
	assert.Equal(tt, 5, h.AsLength)
	assert.Equal(tt, append([]byte("TUNE    XYZ"), 5, 0, 0, InPages, 0), h.M.Bytes(0x9000, 16), "the block")
	assert.Equal(tt, byte(0x5A), h.M.Peek(0x9010), "the window as the detector left it")
	assert.Equal(tt, uint16(ErrEnd)<<8|1, h.M.Word(0x9012)&0xFF01, "FnRead past ReasonAs")
	assert.Equal(tt, file[1:0x4000], h.M.RAM[0][1:0x4000])
	assert.Equal(tt, byte(0x77), h.M.Peek(0x4000), "the length's plugin first")

	h = &Host{Plugin: detector(5), File: file, Name: "TUNE.C", Files: []any{"SYS/QC/PLUGINS/MENU.INI", []byte("SIZE5:5\r\n"), "SYS/QC/PLUGINS/SIZE5", notMine}}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonNotMine, h.Reason, "the length's plugin alone, not its: the end")
	assert.Empty(tt, h.Broken)

	h = &Host{Plugin: detector(5), File: file, Name: "TUNE.C"}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonAs, h.Reason, "no plugin: back to the panels")
	assert.Equal(tt, "XYZ", h.AsExt)

	h = &Host{Plugin: detector(0x4001), File: file, Name: "TUNE.C", Files: []any{"SYS/QC/PLUGINS/MENU.INI", []byte("XYZ:xyz\r\n"), "SYS/QC/PLUGINS/XYZ", taker}}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, []string{"ReasonAs with the length 16385"}, h.Broken)

	h = &Host{Plugin: detector(0x4001), File: file, Name: "TUNE.C", Pages: 2, Files: []any{"SYS/QC/PLUGINS/MENU.INI", []byte("XYZ:xyz\r\n"), "SYS/QC/PLUGINS/XYZ", taker}}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Empty(tt, h.Broken, "16K and a byte in two pages")
	assert.Equal(tt, append([]byte("TUNE    XYZ"), 1, 0x40, 0, InPages, 0), h.M.Bytes(0x9000, 16), "the block")
}

// A file in the plugin's pages (InPages: ReasonAs's data, run on their own): its 16K k in page k, the block's
// BlockEsx InPages, FnRead ErrEnd.
func TestHostInPages(tt *testing.T) {
	reader := plug(0x1100, 0xDD, 0x7E, 14, 0x32, 0x00, 0x90, // LD A,(IX+14): LD (#9000),A
		0x21, 1, 0, 0x11, 0, 0, 0x01, 0, 1, 0x3E, FnRead, 0xCD, Call&0xFF, Call>>8, // FnRead 256 from block 1
		0xF5, 0xE1, 0x22, 0x02, 0x90, 0xC9) // its AF to #9002
	file := fileOf(40000)
	h := &Host{Plugin: reader, File: file, Name: "TUNE.PT3", Pages: 3, InPages: true}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Empty(tt, h.Broken)
	assert.Equal(tt, byte(InPages), h.M.Peek(0x9000))
	assert.Equal(tt, uint16(ErrEnd)<<8|1, h.M.Word(0x9002)&0xFF01, "FnRead")
	for k := range 3 {
		n := min(0x4000, len(file)-k*0x4000)
		assert.Equal(tt, file[k*0x4000:k*0x4000+n], h.M.RAM[pagePhysical(k)][:n], "page %d", k)
	}
	h = &Host{Plugin: reader, File: file, Name: "TUNE.PT3", Pages: 2, InPages: true}
	assert.Error(tt, h.Start(), "past the pages")
}

// A packed file's extension X_Y goes to its packer's key X_ (the link UnHrust:p_), in either case; ReasonAs's extension
// of a TR-DOS type ("m  ") to the type's key (M), its spaces left out.
func TestHostPackedKey(tt *testing.T) {
	end := plug(0x1100, 0xC9)
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("UNHRUST:p_\r\n"), "SYS/QC/PLUGINS/UNHRUST", end}
	assert.Len(tt, pluginsFor("SONG.P_M", 100, files), 1)
	assert.Len(tt, pluginsFor("SONG.p_c", 100, files), 1)
	assert.Empty(tt, pluginsFor("SONG.PTM", 100, files))
	detector := plug(0x1100, 0xDD, 0x36, 8, 'm', 0xDD, 0x36, 9, ' ', 0xDD, 0x36, 10, ' ', // the type m
		0xDD, 0x36, 11, 1, 0xDD, 0x36, 12, 0, 0xDD, 0x36, 13, 0, 0x3E, ReasonAs, 0xC3, Exit&0xFF, Exit>>8)
	h := &Host{Plugin: detector, File: fileOf(300), Name: "SONG.p_m", Files: []any{"SYS/QC/PLUGINS/MENU.INI", []byte("M:m\r\n"), "SYS/QC/PLUGINS/M", end}}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(0))
	assert.Equal(tt, ReasonEnd, h.Reason, "M's end")
	assert.Equal(tt, "M", h.AsExt)
	assert.Empty(tt, h.Broken)
}
