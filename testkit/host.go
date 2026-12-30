package testkit

import (
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/mtrisic/gozilog/z80"
)

// The contract's numbers (plugin.asm, version 2).
const (
	Version      = 2
	HeaderLength = 12     // "QCP", the version, the flags, the size, the masks, the pages, two reserved bytes
	At           = 0x8000 // the plugin's image and memory
	SizeMost     = 0x3F00
	Entry        = At + HeaderLength // the plugin's code, right past its header
	End          = 0x5B80            // QC's five fixed points
	Exit         = 0x5B81
	Call         = 0x5B84
	Get          = 0x5B87
	Put          = 0x5B8A
	PageIn       = 0x5BBE
	BankIn       = 0x5BCF
	PageNow      = 0x5BFE

	FnPage         = 0
	FnPage7        = 1
	FnScreenMain   = 2
	FnScreenSecond = 3
	FnKey          = 4
	FnPrint        = 5
	FnMouse        = 6
	FnTrdosOut     = 11
	FnRead         = 20
	FnCreate       = 21
	FnWrite        = 22
	FnClose        = 23
	FnCloseRead    = 24
	FnReadRam      = 25
	FnInput        = 26
	FnLoadAsset    = 27
	FnSettings     = 28
	FnFindLink     = 29
	FnSector       = 30
	FnFile         = 31
	FnPrompt       = 33
	CreateHere     = 1
	CreateReplace  = 2
	CreateSized    = 4

	ValVersion = 0
	ValError   = 1
	ValPages   = 2

	// ValPanels' record: QC's mode (PanelMode*), the active panel's medium (Panel*) and letter, its cursor's file, its
	// files and the marked ones (words), the other panel's medium and letter.
	PanelsMode          = 0
	PanelsMedium        = 1
	PanelsLetter        = 2
	PanelsCursor        = 3
	PanelsFiles         = 5
	PanelsMarked        = 7
	PanelsOtherMedium   = 9
	PanelsOtherLetter   = 10
	PanelsCan           = 11
	PanelsSize          = 12
	PanelModeFiles      = 0
	PanelModeDrives     = 1 // the list of drives is in the active panel
	PanelModeCommand    = 2 // run by a command (.qp from BASIC): no panels
	PanelDrive          = 0
	PanelFolder         = 1
	PanelImage          = 2
	PanelTape           = 3
	PanelCanMount       = 1 << 0
	PanelCanTape        = 1 << 1
	PanelCanRun         = 1 << 2
	PanelCanCard        = 1 << 3
	PanelCanTapePanel   = 1 << 4
	PanelCanWrite       = 1 << 5
	PanelOtherCanWrite  = 1 << 6
	PanelSinglePlace    = 1 << 7
	ControlClick        = 4
	ControlPcKeyboard   = 8
	ValControls         = 10
	ValMachine          = 11
	ValTurbo            = 12
	ValCaps             = 13 // ValMachineCaps
	MachineDirectPaging = 8  // ValMachineCaps: PageIn, BankIn, a fast FnPage
	MachineSecondScreen = 32 // ValMachineCaps: the second screen and the spare bank
	ValScreens          = 9
	ValGate             = 16
	ValLongName         = 20
	ValEntry            = 21
	ValFolder           = 24
	ValPanels           = 23
	ValMusic            = 30
	ValView             = 31
	ValLook             = 32
	ValLaunchKey        = 33
	ValPointer          = 34
	ValFileStart        = 36
	ValTag              = 41

	ErrUnknown    = 1
	ErrParameter  = 2
	ErrNoQc       = 3
	ErrNoDevice   = 11
	ErrNoMemory   = 10
	ErrRead       = 20
	ErrEnd        = 21
	ErrFull       = 22
	ErrCancelled  = 23
	ErrWrite      = 24
	ErrExists     = 25
	ErrNotAllowed = 26
	ErrNotFound   = 28

	WriteExtend = 2 // FnWrite's modes, E: 0 appends, 1 rewrites a sector
	WriteOffset = 3

	ReasonEnd      = 0
	ReasonNotMine  = 1
	ReasonNext     = 2
	ReasonPrevious = 3
	ReasonError    = 4
	ReasonText     = 5
	ReasonAs       = 6
	ReasonKey      = 7
	ReasonNotText  = 11
	ReasonRun      = 14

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
	page7     = 0xFF   // PageNow after FnPage7
	spoilt    = 0x5A5A // the registers a function spoils: their value after it
	errorMost = 50     // ValError's text's characters at most
	// ValScreens' #7FFD values (the 48 BASIC's ROM): page 7 at #C000 and the main screen, page 5 and the second
	screensMain   = 0x17
	screensSecond = 0x1D
)

// Host runs a plugin on the test Machine using the interface in plugin.asm. The plugin is at #8000, the file's
// first 16K in its page 0 at #C000, its block at IX, SP its memory's end with End on it, IM 1, the interrupts on,
// IY #5C3A; QC's fixed points trapped: the functions (their results, errors and the registers they spoil as QC's),
// the values (Get, Put), the end and its reason. FnPrint's text is kept by line and column (Text, Screen) and drawn
// on the main screen in a font of the host's (not QC's: its shapes the host's alone). What the contract forbids is
// told (Broken): a write to #5B00-#5CFF (but the block's name to its length, ReasonAs's and ReasonRun's, and #FF
// freeing the ROM's key slot at #5C00 or #5C04), an OUT to #7FFD but
// ValScreens' values (they page and show at once) or with QC's paging not put back by FnPage, FnPage7, FnScreenMain or
// FnScreenSecond before another call or the end, QC's memory (#5D00-#7FFF) not as it was at a call to QC or at the
// end. ReasonAs runs QC's chain for the data (as).
type Host struct {
	M          *Machine
	Plugin     []byte // the plugin's file
	File       []byte // the file it is given
	Before     []byte // the window's bytes before the file came: past a short file's end they stay (QC loads it alone)
	Name       string // the file's 8.3 name, "NAME.EXT" (the block's: the name and the extension padded with spaces)
	LongName   string // ValLongName's (none: "")
	Folder     string // ValFolder's, "/" first and last (none, a drive's file: "")
	Pages      int    // ValPages (0: 1)
	Frame      uint64 // the machine's frame's T-states (0: FrameTicks, a Pentagon's)
	Music      byte   // ValMusic's (Music*)
	Controls   byte   // ValControls' (Control*: ControlPcKeyboard 8, a PC keyboard read)
	Panels     []byte // ValPanels' record (PanelsSize bytes: the mode, the active panel's medium and letter, ...)
	Machine    byte   // ValMachine's machine number
	Clock      byte   // ValMachine's clock interface
	Caps       byte   // ValMachineCaps' (added: MachineDirectPaging but NoDirectPaging, MachineSecondScreen but SingleScreen)
	Entry      uint16 // ValEntry's (read once)
	View       byte   // ValView's text viewing modes
	Look       uint16 // ValLook's body and info attributes
	Pointer    uint16 // ValPointer: panel coordinates at entry, Y in the high byte
	LaunchKey  byte   // ValLaunchKey: zero for Enter
	NextKey    byte   // key requested for ReasonKey
	Esx        bool   // the block's BlockEsx
	InPages    bool   // the file laid in the plugin's pages (its 16K k in page k; BlockEsx InPages, FnRead ErrEnd)
	ROM        []byte // the 48 BASIC's ROM (nil: the Machine's stub)
	TurboSound bool
	Host48     bool          // QHOST48's functions, one file window and no extra screen
	Tag        string        // the installed driver's tag, as in the INI rules
	TagState   byte          // ValTag's TagRescan, TagStorage and TagFixedStorage bits
	TagPanel   byte          // ValTag's C, the active panel's storage; 0: a host that leaves C as it was
	FileStart  uint16        // ValFileStart (0 uses #8000 outside a disk file)
	ReadFails  int           // FnRead's ErrRead from its call ReadFails (1..) on (1: an image's or a tape's file); 0 none
	OnFrame    func(h *Host) // each frame's interrupt (h.M.Frame its number)
	Files      []any         // the plugins' files (path, body: Start's) for ReasonAs's chain (none: no plugin)

	SingleScreen bool // paging the spare bank and selecting a second screen are unavailable
	// NoDirectPaging: a host that pages through QC alone (a 48K's): ValMachineCaps without MachineDirectPaging
	NoDirectPaging bool
	// Settings holds FnSettings' records by their names, 8 characters. nil: a host without FnSettings.
	Settings map[string][]byte
	// Volumes holds the FAT files in the active, other and Gotek volumes. Paths are absolute and uppercase.
	// A nil map means no FAT on that volume. DriveImages holds the active and other TR-DOS drive images.
	Volumes          [3]map[string][]byte
	DriveImages      [2][]byte
	ExtendedServices bool // the fourth overlay bank for FnFindLink and FnSector

	// FnInput supplies the prefilled field unless an answer or an error was queued. An answer is typed over the
	// field from its start, as in QC: the field's text past it kept.
	InputErr   byte
	Answers    []string
	Prompts    []string
	CreateErr  byte // FnCreate's error. ErrExists is cleared by CreateReplace.
	Created    []byte
	CreateSize uint16
	Written    []byte
	Published  bool

	Text      [24][51]byte // FnPrint's characters, a line's 51 columns (x/5)
	Reason    int          // the plugin's end: its reason (Reason*); -1 not ended
	Left      bool         // QC left (the plugin's test sets it): OUTs to #7FFD page, no QC's checks, no call to QC
	Turbo     bool         // Put ValTurbo's last: HL 1 on, 0 off
	ErrorText string       // ReasonError's text (ValError's); none: ""
	Broken    []string     // the contract broken: what and where
	Done      []Done       // the functions and values asked for, in order
	AsExt     string       // ReasonAs's last: the data's extension (none: ""; its spaces left out) and length
	AsLength  int

	reads     int // FnRead's calls so far
	keys      []byte
	errorAt   uint16
	size      int
	qc        []byte
	target    int
	window    []byte // the window the running plugin was given (ReasonNotMine's check)
	raw       bool   // the plugin wrote ValScreens' values to #7FFD: QC's paging (rawSlot, rawSecond) not back yet
	rawSlot   int
	rawSecond bool
	bank      bool     // BankIn's page is in: the next call of QC that pages puts paged back
	paged     int      // the page at #C000 by the last FnPage, FnPage7 or PageIn
	chain     [][]byte // ReasonAs's chain: the plugins left to try for the data (ReasonNotMine)
	handles   [2]openFile
	folders   [3]string
	draft     int
	extended  bool
}

// Done is a function or a value the plugin asked QC for: the point (Call, Get, Put), A, its error (0: none).
type Done struct {
	Point uint16
	A     byte
	Err   byte
}

// ErrNotPlugin is Start's for a file that isn't a plugin QC runs.
var ErrNotPlugin = errors.New("not a plugin of this version")

// Paged is the first n bytes of the plugin's pages as a file laid in them (ReasonAs's data): its 16K k page k's.
func (h *Host) Paged(n int) []byte {
	b := make([]byte, 0, n)
	for k := 0; len(b) < n; k++ {
		b = append(b, h.M.RAM[pagePhysical(k)][:min(0x4000, n-len(b))]...)
	}
	return b
}

// Page is the plugin's page l's 16K (FnPage's l).
func (h *Host) Page(l int) []byte { return h.M.RAM[pagePhysical(l)][:] }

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
// not "QCP", its version not Version, its size past SizeMost or under its image, more pages needed than Pages).
func (h *Host) Start() error {
	p := h.Plugin
	if len(p) <= HeaderLength || string(p[:3]) != "QCP" || p[3] != Version {
		return ErrNotPlugin
	}
	h.size = int(p[5]) | int(p[6])<<8
	if h.size > SizeMost || h.size < len(p) {
		return fmt.Errorf("%w: its size %d", ErrNotPlugin, h.size)
	}
	if h.Pages == 0 {
		h.Pages = 1
	}
	if h.Host48 {
		h.Pages, h.SingleScreen, h.NoDirectPaging = 1, true, true
		devices := byte(2)
		if h.Controls&1 != 0 {
			devices |= 1
		}
		if p[4]&0xc0 != 0 || p[7] != 0 || p[8]&^devices != 0 {
			return ErrNotPlugin
		}
	}
	if int(p[9]) > h.Pages {
		return fmt.Errorf("%w: it needs %d pages of %d", ErrNotPlugin, p[9], h.Pages)
	}
	h.Reason = -1
	h.folders = [3]string{"/", "/", "/"}
	if h.Folder != "" {
		h.folders[0] = strings.ToUpper(h.Folder)
	}
	m := NewMachine(pagePhysical(h.Pages-1)+1, h.ROM)
	h.M = m
	if h.Frame != 0 {
		m.FrameLength = h.Frame
	}
	if h.Controls&1 != 0 {
		m.Mouse = &Mouse{Y: 0xff}
	}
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
	if len(h.Before) > len(h.window) {
		copy(m.RAM[0][len(h.window):], h.Before[len(h.window):min(len(h.Before), 0x4000)])
	}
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
	for _, a := range []uint16{End, Exit, Call, Get, Put, PageIn, BankIn} {
		m.Poke(a, 0xC9)
	}
	m.Traps[End] = func(m *Machine) { h.end(ReasonEnd) }
	m.Traps[Exit] = func(m *Machine) { h.end(m.State().AF >> 8) }
	m.Traps[Call] = func(m *Machine) { h.qcCall(Call, h.call) }
	m.Traps[Get] = func(m *Machine) { h.qcCall(Get, h.get) }
	m.Traps[Put] = func(m *Machine) { h.qcCall(Put, h.put) }
	m.Traps[PageIn] = func(m *Machine) { h.pagingCall(PageIn) }
	m.Traps[BankIn] = func(m *Machine) { h.pagingCall(BankIn) }
	m.OnWrite = func(addr uint16, v byte) {
		if h.Left {
			return
		}
		asBlock := addr >= BlockAt && addr < BlockAt+14             // the block's name to its length: ReasonAs's, ReasonRun's
		keyFreed := (addr == 0x5C00 || addr == 0x5C04) && v == 0xFF // a ROM's key slot (KSTATE) freed, as QC does
		if addr >= 0x5B00 && addr < 0x5D00 && m.PC >= 0x4000 && !asBlock && !keyFreed {
			h.broken("a write to #%04X at #%04X", addr, m.PC)
		}
		if int(addr) >= At+h.size && addr < At+SizeMost {
			h.broken("a write past plugin Size to #%04X at #%04X", addr, m.PC)
		}
	}
	m.OnOut = func(port uint16, v byte) {
		if port&0x8002 != 0 {
			return
		}
		if h.Left { // a Pentagon 512's paging: bits 6 and 7 the page's bits 3 and 4 (pageValue)
			if p := int(v&7 | v>>3&0x18); p < len(m.RAM) {
				m.Slot = p
			}
			m.SecondScreen = v&8 != 0
			return
		}
		if v != screensMain && v != screensSecond || h.Machine >= 2 && h.Machine <= 5 {
			h.broken("an OUT to #7FFD (#%02X) at #%04X", v, m.PC)
			return
		}
		if !h.raw {
			h.raw, h.rawSlot, h.rawSecond = true, m.Slot, m.SecondScreen
		}
		m.Slot, m.SecondScreen = int(v&7), v&8 != 0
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
	block = append(block, byte(n), byte(n>>8), byte(n>>16), esx, 0)
	h.M.Load(BlockAt, block)
}

// enter loads the plugin (Plugin, its size read by Start or chained) at At and sets the machine at its entry: SP its
// memory's end with End on it, IX the block, IY #5C3A, IM 1, the interrupts on.
func (h *Host) enter() {
	m := h.M
	h.pageIn(0)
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
	if h.raw {
		h.broken("QC's paging not back (#7FFD written) at the end")
		h.raw = false
	}
	h.Reason = int(reason)
	clear(h.handles[:])
	if !h.Published {
		h.Created, h.Written = nil, nil
	}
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
	if h.Left {
		h.broken("QC called after the plugin left it at #%04X with A %d", point, a)
		m.Stop()
		return
	}
	if h.raw {
		if point != Call || a > FnScreenSecond {
			h.broken("QC's paging not back (#7FFD written) at #%04X with A %d", point, a)
		}
		h.raw = false
		m.Slot, m.SecondScreen = h.rawSlot, h.rawSecond
	}
	var e byte
	if !h.qcInPlace(fmt.Sprintf("#%04X with A %d", point, a)) {
		e = ErrNoQc
	} else {
		// Match the full host's fast and swapping paths.
		slow := !h.Host48 && (point == Call && a > FnMouse && a != FnTrdosOut ||
			point == Get && !fastValue(a) || point == Put && a != ValError && a != ValMusic && a != ValView)
		if h.bank && (slow || point == Call && a == FnPrint) {
			m.Slot, h.bank = h.paged, false
		}
		switch {
		case point == Call && a == FnPrint && s.BC>>8 != 0 && s.DE>>8 < 24:
			s.BC2, s.DE2 = spoilt, spoilt
		case slow:
			s.AF2, s.BC2, s.DE2, s.HL2 = spoilt, spoilt, spoilt, spoilt
		}
		e = f(&s)
		if slow {
			s.IM, s.IFF1, s.IFF2 = 1, true, true
			s.DE = spoilt
		}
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

// pageIn has the plugin's page l at #C000, page7 for FnPage7's.
func (h *Host) pageIn(l byte) {
	h.paged, h.bank = 7, false
	if l != page7 {
		h.paged = pagePhysical(int(l))
	}
	h.M.Slot = h.paged
	h.M.RAM[5][PageNow&0x3FFF] = l
}

// pagingCall is PageIn or BankIn, QC's page switch called with no swap.
func (h *Host) pagingCall(point uint16) {
	m := h.M
	s := m.State()
	a := byte(s.AF >> 8)
	switch {
	case h.Host48 || h.SingleScreen:
		h.broken("#%04X with no direct paging", point)
	case point == PageIn && int(a) >= h.Pages && a != page7, point == BankIn && a > 7:
		h.broken("#%04X with page %d", point, a)
	case point == PageIn:
		h.pageIn(a)
	default:
		m.Slot, h.bank, s.DE = int(a), true, spoilt
	}
	s.AF, s.BC, s.HL = spoilt, spoilt, spoilt
	m.SetState(s)
	m.Ret()
}

func fastValue(value byte) bool {
	switch value {
	case ValVersion, ValError, ValPages, ValScreens, ValControls, ValMachine, ValCaps,
		ValEntry, ValMusic, ValView, ValLook, ValLaunchKey, ValPointer:
		return true
	default:
		return false
	}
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
	case FnMouse:
		if m.Mouse == nil {
			return ErrNoDevice
		}
		s.HL = uint16(^m.Mouse.Y)<<8 | uint16(m.Mouse.X)
		s.BC = spoilt
		return 0
	case FnPage:
		if int(byte(s.HL)) >= h.Pages {
			return ErrParameter
		}
		h.pageIn(byte(s.HL))
		spoil(s, false)
	case FnPage7:
		if h.SingleScreen {
			return ErrNoDevice
		}
		h.pageIn(page7)
		spoil(s, false)
	case FnScreenMain, FnScreenSecond:
		if h.SingleScreen && fn == FnScreenSecond {
			return ErrNoDevice
		}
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
		n, y := byte(s.BC>>8), byte(s.DE>>8)
		if n == 0 {
			return 0
		}
		if y >= 24 {
			return ErrParameter
		}
		h.print(s.HL, n, y, byte(s.DE))
		spoil(s, false)
		s.HL += s.BC >> 8
		s.BC = spoilt
	case FnRead:
		return h.read(s)
	case FnCloseRead:
		spoil(s, !h.Host48)
		return 0
	case FnReadRam:
		if h.Host48 {
			return ErrParameter
		}
		return ErrNoDevice
	case FnTrdosOut:
		return ErrNoDevice
	case FnInput:
		at, width, prompt := s.HL, int(s.BC>>8), int(s.BC&255)
		skip := byte(s.DE)
		if width == 0 || prompt+width > 50 || skip != 255 && int(skip)+1 >= width ||
			h.Host48 && skip == 0 || !h.pluginRange(at, prompt+width, true) {
			return ErrParameter
		}
		h.Prompts = append(h.Prompts, string(h.M.Bytes(at, prompt)))
		if h.InputErr == 0 && len(h.Answers) != 0 {
			h.M.Load(at+uint16(prompt), []byte(h.Answers[0][:min(len(h.Answers[0]), width)]))
			h.Answers = h.Answers[1:]
		}
		spoil(s, true)
		return h.InputErr
	case FnCreate, FnWrite, FnClose:
		return h.write(s, fn)
	case FnLoadAsset:
		if h.Host48 {
			return ErrUnknown
		}
		return h.loadAsset(s)
	case FnSettings:
		if h.Host48 {
			return ErrUnknown
		}
		if h.Settings == nil {
			return ErrNotAllowed
		}
		return h.settings(s)
	case FnFindLink:
		return h.findLink(s)
	case FnSector:
		return h.sector(s)
	case FnFile:
		return h.fileIO(s)
	case FnPrompt:
		return h.prompt(s)
	default:
		return ErrUnknown
	}
	return 0
}

func (h *Host) pluginRange(at uint16, n int, firstChunk bool) bool {
	end := At + h.size
	if firstChunk && !h.Host48 {
		end = min(end, 0xA300)
	}
	return at >= At && int(at)+n <= end
}

// pageValue is the plugin's page l's #7FFD value (a Pentagon 512's: bits 6 and 7 the page's 3 and 4).
func pageValue(l int) byte {
	p := pagePhysical(l)
	return byte(p&7 | p&0x18<<3)
}

// gate is ValGate's record for this host's pages (pagePhysical: past the first five, the banks from 8 on, a
// Pentagon 512's): K, i0, kind 0 (#7FFD alone), number 0, the gate's code; with none past 128K kind #FF, the gate
// to the standard page 1.
func (h *Host) gate() []byte {
	rec := make([]byte, 16)
	value := byte(0x11)
	rec[2] = 0xFF
	if first := 5; h.Pages > first {
		rec[0], rec[1], rec[2] = byte(h.Pages-first), byte(first), 0
		value = pageValue(first) | 0x10
	}
	copy(rec[4:], []byte{0x01, 0xFD, 0x7F, 0x26, value, 0xED, 0x61})
	return rec
}

// get is Get's: value A to HL (ValLongName, ValFolder and ValControls QC's slow ones).
func (h *Host) get(s *z80.State) byte {
	value := byte(s.AF >> 8)
	switch value {
	case ValVersion:
		s.HL = Version
	case ValMusic:
		s.HL = uint16(h.Music & (MusicFast | MusicOrder | MusicNoLoop))
	case ValPages:
		s.HL = uint16(h.Pages)
	case ValLongName, ValFolder:
		at := s.HL
		if h.Host48 {
			if value == ValFolder {
				return ErrUnknown
			}
			if h.LongName == "" {
				s.HL = 0
				return 0
			}
		} else {
			spoil(s, true)
		}
		if at < At || int(at)+256 > At+h.size || value == ValFolder && h.Folder == "" {
			return ErrParameter
		}
		name := h.LongName
		if value == ValFolder {
			name = h.Folder
		}
		if len(name) > 255 {
			name = name[:255]
		}
		h.M.Load(at, append([]byte(name), 0))
		s.HL = uint16(len(name))
		return 0
	case ValPanels:
		at := s.HL
		spoil(s, true)
		record := make([]byte, PanelsSize)
		record[PanelsCan] = PanelCanWrite | PanelOtherCanWrite
		copy(record, h.Panels)
		if !h.pluginRange(at, len(record), true) {
			return ErrParameter
		}
		h.M.Load(at, record)
		s.BC = uint16(len(record))
		return 0
	case ValCaps:
		if h.Host48 {
			s.HL = 0
			break
		}
		s.HL = uint16(h.Caps)
		if !h.NoDirectPaging {
			s.HL |= MachineDirectPaging
		}
		if !h.SingleScreen {
			s.HL |= MachineSecondScreen
		}
	case ValGate:
		if h.Host48 {
			return ErrNoDevice
		}
		at := s.HL
		spoil(s, true)
		if at < At || int(at)+16 > min(At+h.size, 0xA300) {
			return ErrParameter
		}
		h.M.Load(at, h.gate())
		return 0
	case ValEntry:
		s.HL, h.Entry = h.Entry, 0
		if h.Host48 {
			s.HL = 0
		}
		return 0
	case ValPointer:
		if h.M.Mouse == nil {
			return ErrNoDevice
		}
		s.HL = h.Pointer
		return 0
	case ValLaunchKey:
		s.HL = uint16(h.LaunchKey)
		if h.Host48 && s.HL == 13 {
			s.HL = 0
		}
		return 0
	case ValScreens:
		s.HL = screensSecond<<8 | screensMain
		if h.SingleScreen || h.Machine >= 2 && h.Machine <= 5 {
			s.HL = 0
		}
		return 0
	case ValControls, ValMachine, ValLook, ValView:
		switch value {
		case ValControls:
			s.HL = uint16(h.Controls)
		case ValMachine:
			s.HL = uint16(h.Clock)<<8 | uint16(h.Machine)
			if h.Host48 {
				s.HL = 0
			}
		case ValLook:
			s.HL = h.Look
		case ValView:
			s.HL = uint16(h.View & 15)
		}
		return 0
	case ValFileStart:
		s.HL = h.FileStart
		if h.Host48 || s.HL == 0 {
			s.HL = At
		}
		return 0
	case ValTag:
		if h.Host48 {
			return ErrUnknown
		}
		want := string([]byte{byte(s.HL), byte(s.HL >> 8), byte(s.DE)})
		tag := h.Tag
		if len(tag) == 2 {
			tag += " "
		}
		s.HL = uint16(h.TagState&7) << 8
		if h.TagPanel != 0 {
			s.BC = s.BC&0xFF00 | uint16(h.TagPanel)
		}
		if tag == want || tag == "NGS" && want == "GS " {
			s.HL |= 1
		}
		return 0
	default:
		return ErrUnknown
	}
	spoil(s, false)
	return 0
}

// put sets value A from HL, checking the byte-sized key before saving it.
func (h *Host) put(s *z80.State) byte {
	switch byte(s.AF >> 8) {
	case ValError:
		if h.Host48 && s.HL != 0 && !h.pluginRange(s.HL, 1, false) {
			return ErrParameter
		}
		h.errorAt = s.HL
	case ValMusic:
		h.Music = byte(s.HL) & (MusicFast | MusicOrder | MusicNoLoop)
	case ValView:
		h.View = byte(s.HL) & 15
		return 0
	case ValControls:
		if h.Host48 {
			return ErrUnknown
		}
		h.Controls = h.Controls&^ControlClick | byte(s.HL)&ControlClick
		spoil(s, true)
		return 0
	case ValTurbo:
		on := s.HL
		spoil(s, true)
		if on > 2 {
			return ErrParameter
		}
		h.Turbo = !h.Host48 && on == 1
		return 0
	case ValLaunchKey:
		if h.Host48 {
			return ErrUnknown
		}
		key := s.HL
		spoil(s, true)
		if key > 255 {
			return ErrParameter
		}
		h.NextKey = byte(key)
		return 0
	default:
		return ErrUnknown
	}
	spoil(s, false)
	return 0
}

// read is FnRead's (slow): BC bytes from block HL into consecutive pages from D, or into the plugin's own memory.
// The last block is padded at EOF. BC returns the byte count and HL the next block.
func (h *Host) read(s *z80.State) byte {
	requested, block, target := int(s.BC), int(s.HL), int(s.DE>>8)
	own := target >= At/256
	at := uint16(target) << 8
	count := (requested + 255) &^ 255
	if requested == 0 || own && !h.pluginRange(at, count, false) ||
		!own && target+(count-1)/0x4000 >= h.Pages {
		return ErrParameter
	}
	if h.AsExt != "" || h.InPages {
		return ErrEnd
	}
	if h.reads++; h.ReadFails > 0 && h.reads >= h.ReadFails {
		spoil(s, !h.Host48)
		return ErrRead
	}
	start := block * 256
	n := min(requested, max(0, len(h.File)-start))
	if h.Host48 {
		n = min(count, max(0, len(h.File)-start))
	} else {
		count = (n + 255) &^ 255
	}
	if count != 0 {
		blocks := make([]byte, count)
		if start < len(h.File) {
			copy(blocks, h.File[start:])
		}
		if own {
			h.M.Load(at, blocks)
		} else {
			for i := 0; i < len(blocks); i += 0x4000 {
				p := pagePhysical(target + i/0x4000)
				copy(h.M.RAM[p][:], blocks[i:])
				h.M.Slot = p
			}
		}
	}
	if n == 0 {
		return ErrEnd
	}
	spoil(s, !h.Host48)
	s.BC = uint16(n)
	s.HL = uint16(block + (n+255)/256)
	return 0
}

// settings is FnSettings': BC = 0 reads the record, B = 1 saves its C bytes. The 14 bytes at HL lie in the plugin's
// first piece.
func (h *Host) settings(s *z80.State) byte {
	at, save, length := s.HL, s.BC>>8, int(s.BC&255)
	name := string(h.M.Bytes(at, 8))
	spoil(s, true)
	if !h.pluginRange(at, 14, true) || name[0] <= ' ' || strings.IndexFunc(name, func(c rune) bool {
		return c < ' ' || c >= 'a'
	}) >= 0 || save > 1 ||
		save == 0 && length != 0 || save == 1 && (length == 0 || length > 6) {
		return ErrParameter
	}
	if save == 1 {
		h.Settings[name] = h.M.Bytes(at+8, length)
	} else if h.Settings[name] == nil {
		return ErrEnd
	} else {
		h.M.Load(at+8, h.Settings[name])
	}
	s.HL = uint16(len(h.Settings[name]))
	return 0
}

// loadAsset is FnLoadAsset's: the file beside the plugins (Files) named by the 11 bytes at HL into the page D, BC bytes at
// most; the name lies in the plugin's first piece. The page at #C000 stays.
func (h *Host) loadAsset(s *z80.State) byte {
	name := strings.ToUpper(string(h.M.Bytes(s.HL, 11)))
	page, most := int(s.DE>>8), int(s.BC)
	if !h.pluginRange(s.HL, 11, true) || most == 0 || page >= h.Pages || name[0] == ' ' ||
		strings.IndexFunc(name, func(c rune) bool { return c < ' ' || strings.ContainsRune("./:*?\\", c) }) >= 0 {
		return ErrParameter
	}
	spoil(s, true)
	path := "SYS/QC/PLUGINS/" + strings.TrimRight(name[:8], " ")
	if extension := strings.TrimRight(name[8:], " "); extension != "" {
		path += "." + extension
	}
	for i := 0; i+1 < len(h.Files); i += 2 {
		if file, ok := h.Files[i].(string); !ok || strings.ToUpper(strings.TrimPrefix(file, "/")) != path {
			continue
		}
		data := h.Files[i+1].([]byte)
		if len(data) > min(most, 0x4000) {
			return ErrParameter
		}
		copy(h.Page(page), data)
		s.HL, s.BC = uint16(len(data)), uint16(len(data))
		return 0
	}
	return ErrRead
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
