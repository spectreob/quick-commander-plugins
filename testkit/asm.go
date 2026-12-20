package testkit

import (
	"os"
	"strings"
	"testing"
)

// T is a test that runs a plugin's routines alone on the tests' Machine (its player's Init and Play, its analyzer):
// the plugins as built (File, SymIn), the files of the repository (Read), a machine with them laid (Machine).
type T struct{ *testing.T }

// New is the test tt as a T (the coverage's counts written at its end: coverWrite).
func New(tt *testing.T) *T {
	coverAtEnd(tt)
	return &T{tt}
}

// SymIn is the label's value in a plugin's symbols (file: "playpt3.sym").
func (t *T) SymIn(file, label string) uint16 {
	t.Helper()
	return Sym(t.T, file, label)
}

// File is a plugin as built: "PLUGINS/PLAYPT3" (its file's name past PLUGINS/).
func (t *T) File(name string) []byte {
	t.Helper()
	return Plugin(t.T, strings.TrimPrefix(name, "PLUGINS/"))
}

// Read is a file's bytes (none: the test skipped: a file of QC's repository the plugins' kit alone hasn't).
func (t *T) Read(path string) []byte {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Skipf("no %s: %v", path, err)
	}
	return b
}

// Block is bytes to lay at an address.
type Block struct {
	Addr uint16
	Data []byte
}

// Machine is the tests' 128K (no ROM: zeros), page 0 at #C000, no interrupts (asmtest's machine's way), the blocks
// laid.
func (t *T) Machine(blocks ...Block) *Machine {
	m := NewMachine(8, make([]byte, 0x4000))
	m.NoInterrupts = true
	for _, b := range blocks {
		m.Load(b.Addr, b.Data)
		if b.Addr == At && m.cover == nil {
			m.cover = coverOf(m, b.Data)
		}
	}
	return m
}

// DefaultSP is Call's stack (asmtest's: QC's memory, below its stack).
const DefaultSP = 0x5FE0

// Call runs the routine at pc with SP DefaultSP till it returns (CallAt).
func (m *Machine) Call(pc uint16) error { return m.CallAt(pc, DefaultSP) }

// Regs are the register pairs.
type Regs struct{ AF, BC, DE, HL, IX, IY, SP uint16 }

// Regs is the CPU's register pairs now.
func (m *Machine) Regs() Regs {
	s := m.cpu.State()
	return Regs{s.AF, s.BC, s.DE, s.HL, s.IX, s.IY, s.SP}
}

// F is the flags now.
func (m *Machine) F() byte { return byte(m.cpu.State().AF) }

// PixelLine is the main screen's pixel line y's first byte.
func PixelLine(y int) uint16 { return uint16(0x4000 | (y&0xC0)<<5 | (y&7)<<8 | (y&0x38)<<2) }
