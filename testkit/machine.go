package testkit

import (
	"errors"
	"fmt"
	"math/bits"

	"github.com/mtrisic/gozilog/z80"
)

// Machine is the plugins' tests' Spectrum, made for them alone (no package of QC's: the plugins' kit tests itself):
// 128K's memory, the 48 BASIC's ROM at #0000 (or a stub), RAM page 5 at #4000, 2 at #8000 and Slot's
// at #C000 (the host pages it: plugins don't write #7FFD), the main screen page 5's, the second page 7's; a frame
// every 71 680 T-states (a Pentagon's), its interrupt 32 of them long; one AY or two (TurboSound: #FE, #FF to the
// register port choose them), the keyboard's half-rows and a Kempston mouse. Traps run Go at an address before its
// instruction (the host's QC functions).
type Machine struct {
	ROM          [0x4000]byte
	RAM          [][0x4000]byte // RAM's pages: 8, more for a plugin's pages past 128K
	Slot         int            // the page at #C000
	Windows      [2]int         // RAM's pages at #0000 and #4000 by a pager with windows, 0: the ROM and page 5
	SecondScreen bool           // page 7's screen shown (FnScreenSecond)
	TurboSound   bool
	NoInterrupts bool  // no frames\' interrupts (a routine run alone, as asmtest\'s machine with no video)
	AY           [2]AY // the AYs: the first, with TurboSound the second
	chip         int
	Keys         [8]byte // the keyboard's half-rows (#FEFE, #FDFE ... #7FFE): a held key's bit 0
	RowAlone     bool    // a read of several half-rows at once answers no key: a PC keyboard's controller (the Profi's)
	Mouse        *Mouse  // a Kempston mouse (nil: none, its ports #FF)
	GS           *GS     // a General Sound (nil: none, its ports #FF)
	FrameLength  uint64  // a frame's T-states (NewMachine: FrameTicks)
	Ticks        uint64  // T-states run
	Frame        int     // the frames' interrupts so far
	Traps        map[uint16]func(m *Machine)
	Trace        func(pc uint16)               // each instruction's address, before it runs
	OnWrite      func(addr uint16, v byte)     // a write to RAM (PC the instruction's: m.PC)
	Mem          func(addr uint16, write bool) // each memory access of the CPU (its instructions\' bytes too)
	In           func(port uint16) byte        // a port\'s read in place of the machine\'s (a test\'s own AY)
	OnOut        func(port uint16, v byte)     // an OUT
	OnFrame      func(m *Machine)              // a frame's interrupt raised (Frame its number)
	PC           uint16                        // the instruction running (OnWrite's, a trap's)
	cover        func(pc uint16)               // the coverage\'s count (coverOf)
	cpu          *z80.CPU
	frameNext    uint64
	intEnd       uint64
	stop         bool
}

// Mouse is a Kempston mouse's state: its ports #FBDF X, #FFDF Y, #FADF the buttons (bit 0 the right one, 1 the left,
// 2 the third: 0 pressed at the port), with the wheel counter in bits 4–7.
type Mouse struct{ X, Y, Buttons, Wheel byte }

// AY is an AY's state: its registers as written (R13 its 4 bits, as the AY keeps them), the one chosen, the writes in
// order.
type AY struct {
	Reg    byte
	Regs   [16]byte
	Writes []AYWrite
}

// AYWrite is a write to an AY's register in a frame.
type AYWrite struct {
	Frame      int
	Reg, Value byte
}

// FrameTicks is a Pentagon's frame's T-states (71 680), Spectrum128Ticks a Spectrum 128's (70 908); IntTicks an
// interrupt's length.
const (
	FrameTicks       = 71680
	Spectrum128Ticks = 70908
	IntTicks         = 32
)

// ErrStopped is Run's end by Stop.
var ErrStopped = errors.New("stopped")

// NewMachine starts with at least eight RAM pages, page 0 at #C000, IM 1 and interrupts off.
// A nil ROM uses stubs for the interrupt and bitmap address calculation.
func NewMachine(pages int, rom []byte) *Machine {
	m := &Machine{RAM: make([][0x4000]byte, max(pages, 8)), Traps: map[uint16]func(*Machine){}}
	if rom != nil {
		copy(m.ROM[:], rom)
	} else {
		copy(m.ROM[0x38:], []byte{0xE5, 0x2A, 0x78, 0x5C, 0x23, 0x22, 0x78, 0x5C, 0xE1, 0xFB, 0xC9}) // PUSH HL: FRAMES+1: POP HL: EI: RET
		m.Traps[0x22B0] = func(m *Machine) {
			// PIXEL-ADD after the bounds check: A is the row, C the pixel column.
			s := m.State()
			y, x := s.AF>>8, s.BC&0xFF
			s.HL = PixelLine(int(y)) | x>>3
			s.BC = y<<8 | x
			shift := byte(x & 7)
			flags := byte(0x10) // H from AND 7.
			if shift == 0 {
				flags |= 0x40
			}
			if bits.OnesCount8(shift)%2 == 0 {
				flags |= 4
			}
			s.AF = uint16(shift)<<8 | uint16(flags)
			m.SetState(s)
			m.Ret()
		}
	}
	m.cpu = z80.New(bus{m})
	m.FrameLength = FrameTicks
	m.frameNext = FrameTicks
	return m
}

// page is the memory at addr: its page's bytes (nil: the ROM) and the place in it.
func (m *Machine) page(addr uint16) (*[0x4000]byte, uint16) {
	switch addr >> 14 {
	case 0:
		if n := m.Windows[0]; n != 0 {
			return &m.RAM[n], addr
		}
		return nil, addr
	case 1:
		if n := m.Windows[1]; n != 0 {
			return &m.RAM[n], addr & 0x3FFF
		}
		return &m.RAM[5], addr & 0x3FFF
	case 2:
		return &m.RAM[2], addr & 0x3FFF
	}
	return &m.RAM[m.Slot], addr & 0x3FFF
}

// Peek is the byte at addr as the CPU sees it now.
func (m *Machine) Peek(addr uint16) byte {
	p, a := m.page(addr)
	if p == nil {
		return m.ROM[a]
	}
	return p[a]
}

// Poke writes the byte at addr (the ROM's: nothing).
func (m *Machine) Poke(addr uint16, v byte) {
	if p, a := m.page(addr); p != nil {
		p[a] = v
	}
}

// Bytes is n bytes from addr (a copy).
func (m *Machine) Bytes(addr uint16, n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = m.Peek(addr + uint16(i))
	}
	return b
}

// Load puts data at addr on.
func (m *Machine) Load(addr uint16, data []byte) {
	for i, v := range data {
		m.Poke(addr+uint16(i), v)
	}
}

// Word is the word at addr.
func (m *Machine) Word(addr uint16) uint16 { return uint16(m.Peek(addr)) | uint16(m.Peek(addr+1))<<8 }

// State is the CPU's registers; SetState sets them.
func (m *Machine) State() z80.State { return m.cpu.State() }

func (m *Machine) SetState(s z80.State) { m.cpu.SetState(s) }

// Ret is a RET's way back (a trap's end): PC the word on the stack, SP past it.
func (m *Machine) Ret() {
	s := m.cpu.State()
	s.PC = m.Word(s.SP)
	s.SP += 2
	m.cpu.SetState(s)
}

// Stop ends the Run going on: a trap's (the plugin's end), a Trace's or an OnFrame's, before the next instruction.
func (m *Machine) Stop() { m.stop = true }

// Run runs the CPU from where it is till Stop or an error: a HALT with the interrupts off (a Spectrum would hang), a
// trap that leaves PC where it was, limit T-states past (0: 3 000 frames'). A HALT with the interrupts on waits
// for the frame's interrupt.
func (m *Machine) Run(limit uint64) error {
	if limit == 0 {
		limit = 3000 * FrameTicks
	}
	start := m.Ticks
	m.stop = false
	for {
		m.frames()
		if m.stop {
			return ErrStopped
		}
		s := m.cpu.State()
		pc := s.PC
		m.PC = pc
		if m.cover != nil {
			m.cover(pc)
		}
		if m.Trace != nil {
			m.Trace(pc)
			if m.stop {
				return ErrStopped
			}
		}
		if t := m.Traps[pc]; t != nil {
			t(m)
			if m.stop {
				return ErrStopped
			}
			if m.cpu.State().PC == pc {
				return fmt.Errorf("the trap at #%04X left PC there", pc)
			}
			continue
		}
		if s.Halted {
			if !s.IFF1 {
				return fmt.Errorf("HALT at #%04X with the interrupts off: the machine hangs", pc-1)
			}
			if m.Ticks < m.frameNext && m.Ticks >= m.intEnd {
				m.Ticks = m.frameNext // the wait to the frame's interrupt
				continue
			}
		}
		m.Ticks += uint64(m.cpu.Step())
		if m.Ticks-start > limit {
			return fmt.Errorf("no end after %d T-states, PC = #%04X", m.Ticks-start, m.cpu.State().PC)
		}
	}
}

// frames raises the frames' interrupts the time has come to (OnFrame each) and drops each past its length.
func (m *Machine) frames() {
	for m.Ticks >= m.frameNext {
		m.Frame++
		m.intEnd = m.frameNext + IntTicks
		m.frameNext += m.FrameLength
		if m.OnFrame != nil {
			m.OnFrame(m)
		}
	}
	m.cpu.SetINT(m.Ticks < m.intEnd && !m.NoInterrupts)
}

// keyRows is the keyboard's keys by half-row (#FEFE on) and bit: caps and symbol the shifts.
var keyRows = [8][5]string{
	{"caps", "z", "x", "c", "v"}, {"a", "s", "d", "f", "g"}, {"q", "w", "e", "r", "t"}, {"1", "2", "3", "4", "5"},
	{"0", "9", "8", "7", "6"}, {"p", "o", "i", "u", "y"}, {"enter", "l", "k", "j", "h"},
	{"space", "symbol", "m", "n", "b"},
}

// Hold holds the keys named (keyRows' names, letters in lower case), Release lets all go.
func (m *Machine) Hold(keys ...string) {
	for _, k := range keys {
		found := false
		for row, names := range keyRows {
			for bit, name := range names {
				if name == k {
					m.Keys[row] |= 1 << bit
					found = true
				}
			}
		}
		if !found {
			panic("testkit: no key " + k)
		}
	}
}

func (m *Machine) Release() { m.Keys = [8]byte{} }

type bus struct{ m *Machine }

func (b bus) MemRead(addr uint16) byte {
	if b.m.Mem != nil {
		b.m.Mem(addr, false)
	}
	return b.m.Peek(addr)
}

func (b bus) MemWrite(addr uint16, v byte) {
	if b.m.Mem != nil {
		b.m.Mem(addr, true)
	}
	if addr < 0x4000 && b.m.Windows[0] == 0 {
		return
	}
	if b.m.OnWrite != nil {
		b.m.OnWrite(addr, v)
	}
	b.m.Poke(addr, v)
}

func (b bus) IORead(port uint16) byte {
	m := b.m
	if m.In != nil {
		return m.In(port)
	}
	switch {
	case m.GS != nil && (byte(port) == 0xBB || byte(port) == 0xB3):
		return m.GS.Read(byte(port), m.Ticks)
	case port&1 == 0: // the keyboard: the half-rows chosen by the port's high byte's 0 bits
		if m.RowAlone && bits.OnesCount8(byte(port>>8)) != 7 {
			return 0xFF
		}
		v := byte(0x1F)
		for row := range 8 {
			if port&(0x100<<row) == 0 {
				v &^= m.Keys[row]
			}
		}
		return v | 0xE0
	case port&0xC002 == 0xC000: // the AY's register
		return m.AY[m.chip].Regs[m.AY[m.chip].Reg&15]
	case m.Mouse != nil && port == 0xFADF:
		return ^m.Mouse.Buttons&7 | 8 | m.Mouse.Wheel<<4
	case m.Mouse != nil && port == 0xFBDF:
		return m.Mouse.X
	case m.Mouse != nil && port == 0xFFDF:
		return m.Mouse.Y
	}
	return 0xFF
}

func (b bus) IOWrite(port uint16, v byte) {
	m := b.m
	if m.GS != nil {
		m.GS.Write(byte(port), v)
	}
	switch port & 0xC002 {
	case 0xC000:
		if m.TurboSound && v >= 0xFE {
			m.chip = int(0xFF - v)
			break
		}
		m.AY[m.chip].Reg = v
	case 0x8000:
		ay := &m.AY[m.chip]
		if ay.Reg&15 == 13 {
			v &= 0x0F // the envelope's shape: the AY keeps 4 bits
		}
		ay.Regs[ay.Reg&15] = v
		ay.Writes = append(ay.Writes, AYWrite{m.Frame, ay.Reg, v})
	}
	if m.OnOut != nil {
		m.OnOut(port, v)
	}
}
