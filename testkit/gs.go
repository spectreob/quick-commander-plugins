package testkit

// GS is a General Sound at its commands' level, as its firmware (1.04/1.05, gs-firmware's COM_H.a80, LOAD_L.a80)
// answers them: the ports #BB (a command; the state: bit 7 data, bit 0 command, the others not defined: 1 here) and
// #B3 (data each way: a byte written sets the data bit, the card's read clears it; the card's answer sets it, the
// Spectrum's read clears it). A command runs once Lag reads of the state have seen its bit; the commands a music
// plugin gives: #20, #21 the memory (3 bytes, each as the last is read), #23 its pages, #30 a module loaded (the bytes
// written till #D2; #D1 taken, ignored), #31 played, #32 stopped, #33 on again; #38 a sample loaded (its number the
// samples' since the restart), #40 its note, #39 played, #3A its channels stopped; #F3 the warm restart (no module,
// no sample; in a load too, LOAD_L's LOADCM: COMF3). #60..#64 report the MOD's order, row and channel state.
// A module loaded, the card readies it (PLAYMD) Prepare T-states: no command taken meanwhile.
type GS struct {
	Prepare  uint64 // T-states past a module's #D2 with no command taken
	Pages    byte   // #23's
	Total    int    // #20's: the memory for modules
	Lag      int    // the state's reads before a command runs
	Module   []byte // the module or the sample loaded last (#30 or #38 ... #D2)
	Sample   bool   // it is a sample (#38)
	Note     byte   // the sample's (#40; 60 as loaded)
	Loaded   bool
	Playing  bool // #31 or #39 and not #32 or #3A since
	Commands []byte
	Hold     map[byte]uint64 // T-states a command holds the command bit before it runs (PI-MUSICA's #30, #D2)
	Held     bool            // the data bit set from the start, kept by #B3's read till a command (Unreal Speccy's BASS)
	samples  byte
	data     bool // the data bit
	command  bool // the command bit
	pending  byte
	wait     int
	in, out  byte
	queue    []byte // the answer's bytes past out
	packet   bool   // HSEND blocks command processing until the MOD packet has been read
	last     int    // the queue of a packet with no byte read
	since    uint64 // the ticks of the last command's write, by the state's read before it
	Stalled  uint64 // T-states from the packets' commands to their first bytes' reads: the card mixes nothing then
	loading  bool
	handle   byte
	busy     uint64 // no command taken till then (T-states)
	ticks    uint64 // the machine's, the state's last read

	Position       byte   // the MOD's order, #60
	PositionDelay  uint64 // T-states from accepting #60 to its reply
	SilentPosition bool   // accept #60 without a reply
	PositionsRead  int    // #60 replies read from the data port
	positionAt     uint64
	positionReady  bool

	Row             byte         // #61 and the low six bits of #62
	Notes, Volumes  [4]byte      // #63 and #64, including the firmware's repeat bits
	TelemetryLength map[byte]int // a reply shortened to this length, 0 for no reply
}

// NewGS is a 128K card (3 pages, 112K for modules), with commands processed at once.
func NewGS() *GS { return &GS{Pages: 3, Total: 112 * 1024} }

// Read and Write are the status, command and data ports.
func (g *GS) Read(port byte, ticks uint64) byte {
	switch port {
	case 0xBB:
		return g.state(ticks)
	case 0xB3:
		if g.packet && len(g.queue) == g.last {
			g.Stalled += ticks - g.since
		}
		return g.readData()
	default:
		return 0xFF
	}
}

func (g *GS) Write(port, value byte) {
	switch port {
	case 0xBB:
		g.writeCommand(value)
	case 0xB3:
		g.writeData(value)
	}
}

func (g *GS) state(ticks uint64) byte {
	g.ticks = ticks
	if g.command && !g.packet && ticks >= g.busy {
		if g.wait > 0 {
			g.wait--
		} else {
			g.run()
		}
	}
	if g.positionAt != 0 && ticks >= g.positionAt {
		g.answerPosition()
	}
	v := byte(0x7E)
	if g.data || g.Held {
		v |= 0x80
	}
	if g.command {
		v |= 1
	}
	return v
}

func (g *GS) readData() byte {
	v := g.out
	if g.positionReady {
		g.PositionsRead++
		g.positionReady = false
	}
	g.data = false
	if len(g.queue) > 0 { // the firmware's HSEND: the next byte once this one is read
		g.out, g.queue = g.queue[0], g.queue[1:]
		g.data = true
	} else {
		g.packet = false
	}
	return v
}

func (g *GS) writeData(v byte) {
	g.in, g.data = v, true
	if g.loading && !g.command {
		g.Module = append(g.Module, v)
		g.data = false // LOAD's IN A,(DATRG)
	}
}

func (g *GS) writeCommand(v byte) {
	g.Held = false
	g.pending, g.command, g.wait, g.since = v, true, g.Lag, g.ticks
	g.positionAt, g.positionReady = 0, false
	if h := g.Hold[v]; h > 0 && g.ticks+h > g.busy {
		g.busy = g.ticks + h
	}
}

// answer puts the answer's bytes, the first in the data register at once.
func (g *GS) answer(b ...byte) {
	g.out, g.queue, g.data = b[0], b[1:], true
}

func (g *GS) answerPosition() {
	g.answer(g.Position)
	g.positionAt, g.positionReady = 0, true
}

// telemetry answers an optional MOD command, with the packet possibly truncated.
func (g *GS) telemetry(command byte, packet ...byte) {
	if n, ok := g.TelemetryLength[command]; ok && n < len(packet) {
		packet = packet[:max(n, 0)]
	}
	if len(packet) != 0 {
		g.answer(packet...)
		g.packet, g.last = command >= 0x63, len(g.queue)
	}
}

func (g *GS) run() {
	c := g.pending
	g.command, g.busy = false, 0 // (busy over: a later run's machine counts from 0)
	g.Commands = append(g.Commands, c)
	if g.loading && c != 0xF3 {
		if c == 0xD2 {
			g.loading, g.Loaded = false, true
			if !g.Sample {
				g.busy = g.ticks + g.Prepare
			}
		}
		return // (LOAD: #D1 and others taken, ignored; #F3 the restart)
	}
	switch c {
	case 0x20:
		g.answer(byte(g.Total), byte(g.Total>>8), byte(g.Total>>16))
	case 0x21:
		free := g.Total
		if g.Loaded {
			free -= len(g.Module)
		}
		g.answer(byte(free), byte(free>>8), byte(free>>16))
	case 0x23:
		g.answer(g.Pages)
	case 0x30, 0x38: // a module over the last (COM30: INITVAR first), a sample past the others (COM38)
		g.Module, g.Loaded, g.Playing, g.loading, g.Sample = nil, false, false, true, c == 0x38
		g.handle, g.Note = 1, 60
		if g.Sample {
			g.samples++
			g.handle = g.samples
		}
		g.out, g.data = g.handle, false // OUT (OUTRG), then IN A,(DATRG)
	case 0x31, 0x39:
		h := g.in
		g.data = false
		if h == 0 {
			h = g.handle
		}
		if g.Loaded && h == g.handle && g.Sample == (c == 0x39) {
			g.Playing, g.out = true, h
			if c == 0x31 {
				g.answer(h) // the MOD play command leaves its number in the output register
			}
		} else {
			g.out = 0
		}
	case 0x32:
		g.out, g.data = g.handle, false
		if !g.Sample {
			g.Playing = false
		}
	case 0x33:
		g.Playing = g.Loaded && !g.Sample
		g.answer(0)
	case 0x3A:
		g.data = false
		if g.Sample && g.in != 0 {
			g.Playing = false
		}
	case 0x40:
		g.Note, g.data = g.in, false
	case 0x60:
		if !g.SilentPosition {
			if g.PositionDelay == 0 {
				g.answerPosition()
			} else {
				g.positionAt = g.ticks + g.PositionDelay
			}
		}
	case 0x61:
		g.telemetry(c, g.Row)
	case 0x62:
		g.telemetry(c, (g.Position&3)<<6|g.Row&63)
	case 0x63:
		g.telemetry(c, g.Notes[:]...)
	case 0x64:
		g.telemetry(c, g.Volumes[:]...)
	case 0xF3:
		g.Module, g.Loaded, g.Playing, g.data, g.samples, g.loading = nil, false, false, false, 0, false
	}
}
