package testkit

// The probe: a plugin made here that asks QC for each function and value of the contract in turn (Probe's steps),
// storing AF, BC, DE and HL from each call at ProbeAt (eight bytes per step) before returning.
// ProbeStep.Same compares the results allowed by the interface.

// ProbeAt is where the probe keeps its steps' results; ProbeName and ProbeText its buffers (ValLongName's, ValError's
// text and FnPrint's).
const (
	ProbeAt   = 0x9000
	ProbeName = 0x9400
	ProbeText = 0x9500
	probeSize = 0x1800
)

// What a step's results the contract tells (the rest is what QC spoils, or QC's own values).
const (
	OutA  = 1 << iota // A (an error's code always)
	OutZ              // F's Z (FnKey's)
	OutBC             // BC
	OutDE             // DE
	OutHL             // HL
)

// ProbeStep is a step: the point (Call, Get, Put; 0: no call, HL the word at Peek), A, the registers given, the
// results the contract tells (Out*; CF always, A with it), the word to peek after it (Peek: 0 none; HL's place then).
type ProbeStep struct {
	Name       string
	Point      uint16
	A          byte
	BC, DE, HL uint16
	Out        int
	Peek       uint16
}

// ProbeResult is a step's results: AF, BC, DE, HL as QC gave them.
type ProbeResult struct{ AF, BC, DE, HL uint16 }

// Same tells the results a and b the same where the step's contract tells them (CF; A with an error or OutA).
func (p ProbeStep) Same(a, b ProbeResult) bool {
	cf := a.AF&1 == 1
	if a.AF&1 != b.AF&1 {
		return false
	}
	if (cf || p.Out&OutA != 0) && a.AF>>8 != b.AF>>8 {
		return false
	}
	if cf {
		return true
	}
	return (p.Out&OutZ == 0 || a.AF&0x40 == b.AF&0x40) && (p.Out&OutBC == 0 || a.BC == b.BC) &&
		(p.Out&OutDE == 0 || a.DE == b.DE) && (p.Out&OutHL == 0 || a.HL == b.HL)
}

// Probe is the probe plugin and its steps for a file of length bytes (FnRead's: its blocks, the last one's bytes).
func Probe(length int) ([]byte, []ProbeStep) {
	keep := OutBC | OutDE | OutHL
	last := uint16((length - 1) / 256)
	steps := []ProbeStep{
		{Name: "ValVersion", Point: Get, A: ValVersion, BC: 0x1111, DE: 0x2222, Out: OutBC | OutDE | OutHL},
		{Name: "ValPages", Point: Get, A: ValPages, Out: OutHL},
		{Name: "ValMusic", Point: Get, A: ValMusic, Out: OutHL},
		{Name: "ValMusic put all", Point: Put, A: ValMusic, BC: 0x1111, DE: 0x2222, HL: 0xFFFF, Out: keep},
		{Name: "ValMusic as kept", Point: Get, A: ValMusic, Out: OutHL},
		{Name: "ValMusic put none", Point: Put, A: ValMusic, HL: 0},
		{Name: "ValMusic none", Point: Get, A: ValMusic, Out: OutHL},
		{Name: "Get 3", Point: Get, A: 3},
		{Name: "Get ValMachine", Point: Get, A: ValMachine, Out: OutHL},
		{Name: "ValScreens", Point: Get, A: ValScreens, Out: OutHL},
		{Name: "ValLook", Point: Get, A: ValLook, Out: OutHL},
		{Name: "ValPointer", Point: Get, A: ValPointer, Out: OutHL},
		{Name: "Put ValPointer", Point: Put, A: ValPointer, HL: 0x4321},
		{Name: "Put ValView", Point: Put, A: ValView, HL: 9},
		{Name: "ValView", Point: Get, A: ValView, Out: OutHL},
		{Name: "Put ValVersion", Point: Put, A: ValVersion, HL: 2},
		{Name: "Put ValPages", Point: Put, A: ValPages, HL: 2},
		{Name: "Put ValLongName", Point: Put, A: ValLongName},
		{Name: "Put ValControls", Point: Put, A: ValControls},
		{Name: "Put ValLaunchKey", Point: Put, A: ValLaunchKey, HL: 'j'},
		{Name: "Put non-byte launch key", Point: Put, A: ValLaunchKey, HL: 256},
		{Name: "ValLaunchKey", Point: Get, A: ValLaunchKey, Out: OutHL},
		{Name: "Put ValError", Point: Put, A: ValError, HL: ProbeText, Out: OutHL},
		{Name: "Get ValError", Point: Get, A: ValError},
		{Name: "FnMouse", Point: Call, A: FnMouse, Out: OutHL},
		{Name: "Call 40", Point: Call, A: 40},
		{Name: "FnPage past the pages", Point: Call, A: FnPage, HL: 1},
		{Name: "FnPage 0", Point: Call, A: FnPage, BC: 0x1111, DE: 0x2222, HL: 0, Out: keep},
		{Name: "FnRead 300", Point: Call, A: FnRead, BC: 300, HL: 0, Out: OutBC | OutHL},
		{Name: "its bytes", Peek: 0xC000 + 298, Out: OutHL},
		{Name: "FnRead past the end", Point: Call, A: FnRead, BC: 1, HL: last + 1},
		{Name: "FnRead 0", Point: Call, A: FnRead, BC: 0},
		{Name: "FnRead past the only page", Point: Call, A: FnRead, BC: 0x4001},
		{Name: "FnRead past the pages", Point: Call, A: FnRead, BC: 1, DE: 0x0100},
		{Name: "FnRead the last block", Point: Call, A: FnRead, BC: 0x4000, HL: last, Out: OutBC | OutHL},
		{Name: "its last bytes", Peek: 0xC000 + uint16((length-1)%256) - 1, Out: OutHL},
		{Name: "FnPage 0 again", Point: Call, A: FnPage, HL: 0},
		{Name: "FnRead into plugin memory", Point: Call, A: FnRead, BC: 16, DE: 0x9600, Out: OutBC | OutHL},
		{Name: "the bytes in plugin memory", Peek: 0x9600 + 16, Out: OutHL},
		{Name: "FnRead beyond plugin size", Point: Call, A: FnRead, BC: 257, DE: 0x9700},
		{Name: "FnRead into the resident", Point: Call, A: FnRead, BC: 1, DE: 0xBF00},
		{Name: "FnRead into plugin memory at EOF", Point: Call, A: FnRead, BC: 1, DE: 0x9500, HL: last + 1},
		{Name: "ValLongName", Point: Get, A: ValLongName, HL: ProbeName, Out: OutHL},
		{Name: "its characters", Peek: ProbeName, Out: OutHL},
		{Name: "its end", Peek: ProbeName + 4, Out: OutHL},
		{Name: "ValFolder", Point: Get, A: ValFolder, HL: ProbeName, Out: OutHL},
		{Name: "the folder", Peek: ProbeName, Out: OutHL},
		{Name: "ValFolder past the memory", Point: Get, A: ValFolder, HL: 0xBF01},
		{Name: "ValControls", Point: Get, A: ValControls},
		{Name: "FnKey none", Point: Call, A: FnKey, Out: OutA | OutZ},
		{Name: "FnPrint", Point: Call, A: FnPrint, BC: 0x0300, DE: 0x1600, HL: ProbeText, Out: OutDE | OutHL},
		{Name: "FnScreenSecond", Point: Call, A: FnScreenSecond, BC: 0x1111, DE: 0x2222, HL: 0x3333, Out: keep},
		{Name: "FnScreenMain", Point: Call, A: FnScreenMain, BC: 0x1111, DE: 0x2222, HL: 0x3333, Out: keep},
		{Name: "FnPage7", Point: Call, A: FnPage7, BC: 0x1111, DE: 0x2222, HL: 0x3333, Out: keep},
		{Name: "FnPage 0 at the end", Point: Call, A: FnPage, HL: 0},
	}
	code := []byte{}
	w := func(op []byte, v uint16) { code = append(code, append(op, byte(v), byte(v>>8))...) }
	for i, s := range steps {
		at := uint16(ProbeAt + 8*i)
		if s.Point == 0 {
			w([]byte{0x2A}, s.Peek) // LD HL,(nn)
			w([]byte{0x22}, at+6)   // LD (nn),HL
			continue
		}
		w([]byte{0x01}, s.BC)          // LD BC,nn
		w([]byte{0x11}, s.DE)          // LD DE,nn
		w([]byte{0x21}, s.HL)          // LD HL,nn
		code = append(code, 0x3E, s.A) // LD A,n
		w([]byte{0xCD}, s.Point)       // CALL point
		code = append(code, 0xF5)      // PUSH AF
		w([]byte{0xED, 0x43}, at+2)    // LD (nn),BC
		w([]byte{0xED, 0x53}, at+4)    // LD (nn),DE
		w([]byte{0x22}, at+6)          // LD (nn),HL
		code = append(code, 0xE1)      // POP HL
		w([]byte{0x22}, at)            // LD (nn),HL
	}
	code = append(code, 0xC9) // RET
	p := append([]byte{'Q', 'C', 'P', Version, 0, probeSize & 0xFF, probeSize >> 8, 0, 0, 0, 0, 0}, code...)
	text := []byte("Probe text.")
	text[len(text)-1] |= 0x80
	p = append(p, make([]byte, ProbeText-At-len(p))...)
	return append(p, text...), steps
}

// ProbeResults reads the steps' results from the probe's memory (peek: n bytes from addr).
func ProbeResults(steps []ProbeStep, peek func(addr uint16, n int) []byte) []ProbeResult {
	r := make([]ProbeResult, len(steps))
	for i := range steps {
		b := peek(uint16(ProbeAt+8*i), 8)
		w := func(j int) uint16 { return uint16(b[j]) | uint16(b[j+1])<<8 }
		r[i] = ProbeResult{w(0), w(2), w(4), w(6)}
	}
	return r
}
