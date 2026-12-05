package testkit

import (
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/mtrisic/gozilog/z80"
)

// The contract's numbers (plugin.asm, version 0).
const (
	Version  = 0
	At       = 0x8000 // the plugin's image and memory
	SizeMost = 0x3F00
	Entry    = At + 7
	End      = 0x5B80 // QC's five fixed points
	Exit     = 0x5B81
	Call     = 0x5B84
	Get      = 0x5B87
	Put      = 0x5B8A

	FnPage         = 0
	FnPage7        = 1
	FnScreenMain   = 2
	FnScreenSecond = 3
	FnKey          = 4
	FnPrint        = 5
	FnRead         = 20

	ValVersion  = 0
	ValError    = 1
	ValPages    = 2
	ValControls = 10
	ValMachine  = 11
	ValLongName = 20
	ValMusic    = 30

	ErrUnknown   = 1
	ErrParameter = 2
	ErrNoQc      = 3
	ErrRead      = 20
	ErrEnd       = 21

	ReasonEnd      = 0
	ReasonNotMine  = 1
	ReasonNext     = 2
	ReasonPrevious = 3
	ReasonError    = 4
	ReasonText     = 5
	ReasonAs       = 6

	MusicFast   = 0x02
	MusicOrder  = 0x30
	MusicNoLoop = 0x40

	KeyEdit  = 7 // FnKey's Break
	KeyMouse = 0x80
)

// The host's places of QC's: the file's block (QC's own memory, as QC's viewer.File), QC's fast functions' mark
// (FastAt: a plugin borrowing #7F00 takes QC's memory, ErrNoQc), the memory QC keeps.
const (
	BlockAt   = 0x5BA0
	InPages   = 2 // BlockEsx's: the file the plugin's pages (ReasonAs's data)
	markAt    = 0x7F00
	mark      = 0xA5
	qcFrom    = 0x5D00
	qcTo      = 0x8000
	spoilt    = 0x5A5A // the registers a function spoils: their value after it
	errorMost = 50     // ValError's text's characters at most
)

// Host runs a plugin as QC 4.10 runs it by the contract (plugin.asm, version 0; QC's src/plugins, its behaviour
// checked against QC itself by QC's own tests), on the tests' Machine, with no QC: the plugin at #8000, the file's
// first 16K in its page 0 at #C000, its block at IX, SP its memory's end with End on it, IM 1, the interrupts on,
// IY #5C3A; QC's fixed points trapped: the functions (their results, errors and the registers they spoil as QC's),
// the values (Get, Put), the end and its reason. FnPrint's text is kept by line and column (Text, Screen) and drawn
// on the main screen in a font of the host's (not QC's: its shapes the host's alone). What the contract forbids is
// told (Broken): a write to #5B00-#5CFF (but the block's extension and length, ReasonAs's), an OUT to #7FFD, QC's
// memory (#5D00-#7FFF) not as it was at a call to QC or at the end. ReasonAs runs QC's chain for the data (as).
type Host struct {
	M          *Machine
	Plugin     []byte // the plugin's file
	File       []byte // the file it is given
	Name       string // the file's 8.3 name, "NAME.EXT" (the block's: the name and the extension padded with spaces)
	LongName   string // ValLongName's (none: "")
	Pages      int    // ValPages (0: 1)
	Music      byte   // ValMusic's (Music*)
	Controls   byte   // ValControls'
	Esx        bool   // the block's BlockEsx
	InPages    bool   // the file laid in the plugin's pages (its 16K k in page k; BlockEsx InPages, FnRead ErrEnd)
	Window     byte   // the block's BlockWindow
	ROM        []byte // the 48 BASIC's ROM (nil: the Machine's stub)
	TurboSound bool
	ReadFails  int           // FnRead's ErrRead from its call ReadFails (1..) on (1: an image's or a tape's file); 0 none
	OnFrame    func(h *Host) // each frame's interrupt (h.M.Frame its number)
	Files      []any         // the plugins' files (path, body: Start's) for ReasonAs's chain (none: no plugin)

	Text      [24][51]byte // FnPrint's characters, a line's 51 columns (x/5)
	Reason    int          // the plugin's end: its reason (Reason*); -1 not ended
	ErrorText string       // ReasonError's text (ValError's); none: ""
	Broken    []string     // the contract broken: what and where
	Done      []Done       // the functions and values asked for, in order
	AsExt     string       // ReasonAs's last: the data's extension (none: ""; its spaces left out) and length
	AsLength  int

	reads   int // FnRead's calls so far
	keys    []byte
	errorAt uint16
	size    int
	qc      []byte
	target  int
	window  []byte   // the window the running plugin was given (ReasonNotMine's check)
	chain   [][]byte // ReasonAs's chain: the plugins left to try for the data (ReasonNotMine)
}

// Done is a function or a value the plugin asked QC for: the point (Call, Get, Put), A, its error (0: none).
type Done struct {
	Point uint16
	A     byte
	Err   byte
}

// ErrNotPlugin is Start's for a file that isn't a plugin QC 4.10 runs.
var ErrNotPlugin = errors.New("not a plugin of version 0")

// Paged is the first n bytes of the plugin's pages as a file laid in them (ReasonAs's data): its 16K k page k's.
func (h *Host) Paged(n int) []byte {
	b := make([]byte, 0, n)
	for k := 0; len(b) < n; k++ {
		b = append(b, h.M.RAM[pagePhysical(k)][:min(0x4000, n-len(b))]...)
	}
	return b
}

// pagePhysical is the plugin's page L's RAM page: 0 the file's window, then the pages past 2, 5 and 7.
func pagePhysical(l int) int {
	if l == 0 {
		return 0
	}
	free := []int{1, 3, 4, 6}
	if l <= len(free) {
		return free[l-1]
	}
	return 8 + l - len(free) - 1
}

// Start loads the plugin and the file and sets the machine at the plugin's entry. An error: not a plugin (its header
// not "QCP", its version not Version, its size past SizeMost or under its image).
func (h *Host) Start() error {
	p := h.Plugin
	if len(p) < 7 || string(p[:3]) != "QCP" || p[3] != Version {
		return ErrNotPlugin
	}
	h.size = int(p[5]) | int(p[6])<<8
	if h.size > SizeMost || h.size < len(p) {
		return fmt.Errorf("%w: its size %d", ErrNotPlugin, h.size)
	}
	if h.Pages == 0 {
		h.Pages = 1
	}
	h.Reason = -1
	m := NewMachine(pagePhysical(h.Pages-1)+1, h.ROM)
	h.M = m
	m.TurboSound = h.TurboSound
	for a := qcFrom; a < qcTo; a++ { // QC's memory: bytes a plugin can't take for zeros
		m.Poke(uint16(a), byte(a*7+a>>8))
	}
	m.Poke(markAt, mark)
	m.Poke(0x5C09, 35) // REPDEL, REPPER as the ROM's start sets them
	m.Poke(0x5C0A, 5)
	h.qc = m.Bytes(qcFrom, qcTo-qcFrom)
	h.window = h.File[:min(len(h.File), 0x4000)]
	copy(m.RAM[0][:], h.window)
	esx := byte(0)
	if h.Esx {
		esx = 1
	}
	if h.InPages {
		if len(h.File) > h.Pages*0x4000 || len(h.File) > 0xFFFF {
			return fmt.Errorf("a file of %d bytes in %d pages", len(h.File), h.Pages)
		}
		for k := 1; k*0x4000 < len(h.File); k++ {
			copy(m.RAM[pagePhysical(k)][:], h.File[k*0x4000:])
		}
		esx = InPages
	}
	_, ext, _ := strings.Cut(h.Name, ".")
	h.block(ext, len(h.File), esx)
	for _, a := range []uint16{End, Exit, Call, Get, Put} {
		m.Poke(a, 0xC9)
	}
	m.Traps[End] = func(m *Machine) { h.end(ReasonEnd) }
	m.Traps[Exit] = func(m *Machine) { h.end(m.State().AF >> 8) }
	m.Traps[Call] = func(m *Machine) { h.qcCall(Call, h.call) }
	m.Traps[Get] = func(m *Machine) { h.qcCall(Get, h.get) }
	m.Traps[Put] = func(m *Machine) { h.qcCall(Put, h.put) }
	m.OnWrite = func(addr uint16, v byte) {
		asBlock := addr >= BlockAt+8 && addr < BlockAt+14 // the block's extension and length: ReasonAs's
		if addr >= 0x5B00 && addr < 0x5D00 && m.PC >= 0x4000 && !asBlock {
			h.broken("a write to #%04X at #%04X", addr, m.PC)
		}
		if int(addr) >= At+h.size && addr < At+SizeMost {
			h.broken("a write past plugin Size to #%04X at #%04X", addr, m.PC)
		}
	}
	m.OnOut = func(port uint16, v byte) {
		if port&0x8002 == 0 {
			h.broken("an OUT to #7FFD (#%02X) at #%04X", v, m.PC)
		}
	}
	m.OnFrame = func(m *Machine) {
		if h.OnFrame != nil {
			h.OnFrame(h)
		}
		if h.target != 0 && m.Frame >= h.target {
			m.Stop()
		}
	}
	h.enter()
	return nil
}

// block puts the file's block at BlockAt: the file's name, the extension ext, the length n, BlockEsx esx.
func (h *Host) block(ext string, n int, esx byte) {
	name, _, _ := strings.Cut(h.Name, ".")
	block := []byte(fmt.Sprintf("%-8.8s%-3.3s", name, ext))
	n = min(n, 0xFFFFFF)
	block = append(block, byte(n), byte(n>>8), byte(n>>16), esx, h.Window)
	h.M.Load(BlockAt, block)
}

// enter loads the plugin (Plugin, its size read by Start or chained) at At and sets the machine at its entry: SP its
// memory's end with End on it, IX the block, IY #5C3A, IM 1, the interrupts on.
func (h *Host) enter() {
	m := h.M
	m.Load(At, h.Plugin)
	m.cover = coverOf(m, h.Plugin)
	sp := uint16(At + h.size)
	m.Poke(sp-2, End&0xFF)
	m.Poke(sp-1, End>>8)
	m.SetState(z80.State{SP: sp - 2, PC: Entry, IX: BlockAt, IY: 0x5C3A, IM: 1, IFF1: true, IFF2: true})
}

// Run runs the plugin till it ends (Reason) or frames more frames have come (0: till it ends, 100 000 frames at most);
// an error: the machine's (a HALT with the interrupts off, no end within the frames).
func (h *Host) Run(frames int) error {
	if h.Reason >= 0 {
		return fmt.Errorf("the plugin has ended (reason %d)", h.Reason)
	}
	h.target = 0
	limit := uint64(100000 * FrameTicks)
	if frames > 0 {
		h.target = h.M.Frame + frames
		limit = uint64(frames+1) * FrameTicks
	}
	err := h.M.Run(limit)
	if errors.Is(err, ErrStopped) {
		return nil
	}
	return err
}

// Key gives FnKey a key (its code: a character, KeyEdit, KeyMouse plus the buttons), once.
func (h *Host) Key(code byte) { h.keys = append(h.keys, code) }

// Screen is FnPrint's text: a line a string of 51 characters (none: spaces).
func (h *Host) Screen() []string {
	lines := make([]string, 24)
	for i, l := range h.Text {
		b := make([]byte, len(l))
		for j, c := range l {
			if c == 0 {
				c = ' '
			}
			b[j] = c
		}
		lines[i] = string(b)
	}
	return lines
}

func (h *Host) broken(format string, a ...any) {
	if len(h.Broken) < 100 {
		h.Broken = append(h.Broken, fmt.Sprintf(format, a...))
	}
}

// qcInPlace tells QC's memory as it was (the plugin's calls and end: all borrowed put back); the differences told.
// Out: false if the fast functions' mark is gone (QC's ErrNoQc).
func (h *Host) qcInPlace(at string) bool {
	now := h.M.Bytes(qcFrom, qcTo-qcFrom)
	for i := range now {
		if now[i] != h.qc[i] {
			h.broken("QC's memory not in place at %s: #%04X", at, qcFrom+i)
			break
		}
	}
	return h.M.Peek(markAt) == mark
}

// end is End's and Exit's: the reason, ReasonError's text, QC's memory checked (ReasonNotMine: the window too, as
// the plugin was given it, for QC's next plugin), the run stopped; ReasonAs and ReasonNotMine in ReasonAs's chain run
// the chain's next plugin (as).
func (h *Host) end(reason uint16) {
	h.qcInPlace("the end")
	h.Reason = int(reason)
	if h.Reason == ReasonNotMine {
		for i, b := range h.window {
			if h.M.RAM[0][i] != b {
				h.broken("ReasonNotMine with the window changed: #%04X", 0xC000+i)
				break
			}
		}
	}
	if h.Reason == ReasonAs || h.Reason == ReasonNotMine && h.AsExt != "" {
		if h.as() {
			return
		}
	}
	if h.Reason == ReasonError && h.errorAt != 0 {
		var b []byte
		for a := h.errorAt; len(b) < errorMost; a++ {
			c := h.M.Peek(a)
			if c == 0 {
				break
			}
			b = append(b, c&0x7F)
			if c&0x80 != 0 {
				break
			}
		}
		h.ErrorText = string(b)
	}
	h.M.Stop()
}

// as is ReasonAs's (QC's chain for the data in the window as a file of another kind): at ReasonAs the data's
// extension and length read back from the block (the plugin's to write: 3 characters at BlockExtension,
// 1..Pages*16384 and 65535 at most at BlockLength; else the contract broken, the run's end) and their plugins ranked as QC ranks a file's (pluginsFor: by
// the extension, its spaces left out, the length's key the new length); then, and at the chain's ReasonNotMine, the
// next of them run (enter) on the pages as the detector left them, its block the file's name, the extension, the
// length, BlockEsx InPages (the data are the pages alone: FnRead past ReasonAs ErrEnd). Out: false, none left (the end:
// Reason ReasonAs if none took the extension, else the last one's).
func (h *Host) as() bool {
	m := h.M
	if h.Reason == ReasonAs {
		b := m.Bytes(BlockAt, 16)
		n := int(b[11]) | int(b[12])<<8 | int(b[13])<<16
		if n == 0 || n > h.Pages*0x4000 || n > 0xFFFF {
			h.broken("ReasonAs with the length %d", n)
			return false
		}
		// a TR-DOS type's: the type, then spaces ("m  ")
		h.AsExt, h.AsLength = strings.ToUpper(strings.TrimRight(string(b[8:11]), " ")), n
		h.chain = pluginsFor(h.Name[:strings.IndexByte(h.Name+".", '.')]+"."+h.AsExt, n, h.Files)
		h.window = slices.Clone(m.RAM[0][:])
		h.block(h.AsExt, n, InPages)
	}
	if len(h.chain) == 0 {
		return false
	}
	h.Plugin, h.chain = h.chain[0], h.chain[1:]
	h.size = int(h.Plugin[5]) | int(h.Plugin[6])<<8
	h.Reason = -1
	m.Slot = 0
	h.enter()
	return true
}

// qcCall is a fixed point's way into QC: its mark checked (else ErrNoQc), the function or value done (f: its
// error, 0 none, the registers it gives set), the shadow registers clobbered as the contract allows,
// CF and A as QC's, and the way back (RET).
func (h *Host) qcCall(point uint16, f func(s *z80.State) byte) {
	m := h.M
	s := m.State()
	a := byte(s.AF >> 8)
	var e byte
	if !h.qcInPlace(fmt.Sprintf("#%04X with A %d", point, a)) {
		e = ErrNoQc
	} else {
		// Match callWay's dispatch. Put and Get 0..ValPages are fast even for unsupported values.
		switch {
		case point == Call && a == FnPrint:
			s.BC2, s.DE2 = spoilt, spoilt
		case point == Call && a > FnPrint, point == Get && a > ValPages && a != ValMusic:
			s.AF2, s.BC2, s.DE2, s.HL2 = spoilt, spoilt, spoilt, spoilt
		}
		e = f(&s)
	}
	f8 := byte(s.AF) &^ 0x01
	if e != 0 {
		s.AF = uint16(e)<<8 | uint16(f8|0x01)
	} else {
		s.AF = s.AF&0xFF00 | uint16(f8)
	}
	m.SetState(s)
	m.Ret()
	h.Done = append(h.Done, Done{point, a, e})
}

// setA sets A, and F's Z by it (FnKey's), CF 0.
func setA(s *z80.State, a byte) {
	f := byte(0)
	if a == 0 {
		f = 0x40
	}
	s.AF = uint16(a)<<8 | uint16(f)
}

// spoil is a function's work on A, F and the registers it spoils (QC's: A and the flags but CF always; slow: BC, DE,
// HL too, IM 1).
func spoil(s *z80.State, slow bool) {
	s.AF = spoilt
	if slow {
		s.BC, s.DE, s.HL, s.IM = spoilt, spoilt, spoilt, 1
	}
}

// call is Call's: function A.
func (h *Host) call(s *z80.State) byte {
	m := h.M
	fn := byte(s.AF >> 8)
	switch fn {
	case FnPage:
		if int(byte(s.HL)) >= h.Pages {
			return ErrParameter
		}
		m.Slot = pagePhysical(int(byte(s.HL)))
		spoil(s, false)
	case FnPage7:
		m.Slot = 7
		spoil(s, false)
	case FnScreenMain, FnScreenSecond:
		m.SecondScreen = fn == FnScreenSecond
		spoil(s, false)
	case FnKey:
		s.BC, s.DE, s.HL = spoilt, spoilt, spoilt
		if len(h.keys) == 0 {
			setA(s, 0)
			break
		}
		setA(s, h.keys[0])
		h.keys = h.keys[1:]
	case FnPrint:
		h.print(s.HL, byte(s.BC>>8), byte(s.DE>>8), byte(s.DE))
		spoil(s, false)
		s.HL += s.BC >> 8
		s.BC = spoilt
	case FnRead:
		return h.read(s)
	default:
		return ErrUnknown
	}
	return 0
}

// get is Get's: value A to HL (ValLongName and ValControls QC's slow ones).
func (h *Host) get(s *z80.State) byte {
	switch byte(s.AF >> 8) {
	case ValVersion:
		s.HL = Version
	case ValMusic:
		s.HL = uint16(h.Music & (MusicFast | MusicOrder | MusicNoLoop))
	case ValPages:
		s.HL = uint16(h.Pages)
	case ValLongName:
		at := s.HL
		spoil(s, true)
		if at < At || int(at)+256 > At+h.size {
			return ErrParameter
		}
		name := h.LongName
		if len(name) > 255 {
			name = name[:255]
		}
		h.M.Load(at, append([]byte(name), 0))
		s.HL = uint16(len(name))
		return 0
	case ValControls:
		spoil(s, true)
		s.HL = uint16(h.Controls)
		return 0
	default:
		return ErrUnknown
	}
	spoil(s, false)
	return 0
}

// put is Put's: value A from HL (ValError's address, ValMusic's settings; the others ErrUnknown).
func (h *Host) put(s *z80.State) byte {
	switch byte(s.AF >> 8) {
	case ValError:
		h.errorAt = s.HL
	case ValMusic:
		h.Music = byte(s.HL) & (MusicFast | MusicOrder | MusicNoLoop)
	default:
		return ErrUnknown
	}
	spoil(s, false)
	return 0
}

// read is FnRead's (slow): BC bytes from block HL into consecutive pages from D, or into the plugin's own memory.
// The last block is padded at EOF. BC returns the byte count and HL the next block.
func (h *Host) read(s *z80.State) byte {
	n, block, target := int(s.BC), int(s.HL), int(s.DE>>8)
	own := target >= At/256
	at := target * 256
	if n == 0 {
		return ErrParameter
	}
	if own {
		if at+(n+255)/256*256 > At+h.size {
			return ErrParameter
		}
	} else if target+(n-1)/0x4000 >= h.Pages {
		return ErrParameter
	}
	start := block * 256
	if start >= len(h.File) || h.AsExt != "" || h.InPages { // past ReasonAs the data are the pages alone
		return ErrEnd
	}
	if h.reads++; h.ReadFails > 0 && h.reads >= h.ReadFails {
		spoil(s, true)
		return ErrRead
	}
	n = min(n, len(h.File)-start)
	count := (n + 255) / 256
	blocks := make([]byte, count*256)
	copy(blocks, h.File[start:])
	if own {
		h.M.Load(uint16(at), blocks)
	} else {
		for i := 0; i < len(blocks); i += 0x4000 {
			p := pagePhysical(target + i/0x4000)
			copy(h.M.RAM[p][:], blocks[i:])
			h.M.Slot = p
		}
	}
	spoil(s, true)
	s.BC = uint16(n)
	s.HL = uint16(block + count)
	return 0
}

// print is FnPrint's: n characters from at to line y, x pixels, kept as text (column x/5) and drawn on the main
// screen 5 dots wide, 8 lines, in the host's font (glyph).
func (h *Host) print(at uint16, n, y, x byte) {
	m := h.M
	for i := range uint16(n) {
		c := m.Peek(at + i)
		col := int(x)/5 + int(i)
		if int(y) < 24 && col < 51 {
			h.Text[y][col] = c
		}
		px := int(x) + int(i)*5
		if int(y) >= 24 || px > 251 {
			continue
		}
		for r := range 8 {
			line := int(y)*8 + r
			addr := 0x4000 | (line&0xC0)<<5 | (line&7)<<8 | (line&0x38)<<2 | px>>3
			shift := 11 - px&7 // the glyph's 5 dots in a word's bits 15..11 moved to the pixel
			word := uint16(m.Peek(uint16(addr)))<<8 | uint16(m.Peek(uint16(addr+1)))
			word = word&^(0x1F<<shift) | uint16(glyph(c, r))<<shift
			m.RAM[5][addr&0x3FFF] = byte(word >> 8)
			if px&7 > 3 && addr&31 != 31 {
				m.RAM[5][(addr+1)&0x3FFF] = byte(word)
			}
		}
	}
}

// glyph is the host's font: character c's line r, 5 dots (bits 4..0); its top and bottom lines empty, a space's all.
func glyph(c byte, r int) byte {
	if c == ' ' || r == 0 || r == 7 {
		return 0
	}
	return byte(int(c)*7+r*13) & 0x1F
}
