// Package testkit provides the Spectrum model, plugin interface host, and helpers for loading
// plugins, checking AY registers by frame and comparing the output with reference fixtures.
package testkit

import (
	"bufio"
	"bytes"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/mtrisic/gozilog/z80"
	"github.com/stretchr/testify/require"
)

// Enter is the Enter key's code; KeyX the key that ends a music plugin (any but its own).
const (
	Enter = 0x0D
	keyX  = 'x'
)

// Folder returns a path relative to the plugins source folder.
func Folder(path ...string) string {
	root, _, err := testModule()
	if err != nil {
		panic(err)
	}
	if _, err := os.Stat(filepath.Join(root, "plugin.asm")); os.IsNotExist(err) {
		// The same host can be called by tests in the enclosing module.
		root = filepath.Join(root, "plugins")
	}
	return filepath.Join(append([]string{root}, path...)...)
}

// buildDir is where the plugins as built are taken from, their files and their symbols both: $PLUGINS_OUT (a build's
// folder: the plugins in it or in its PLUGINS/, the symbols beside), else the plugins' folder's out/ (just build's).
func buildDir() string {
	if d := os.Getenv("PLUGINS_OUT"); d != "" {
		return d
	}
	return Folder("out")
}

// outDirs are buildDir's PLUGINS/ and itself.
func outDirs() []string {
	d := buildDir()
	return []string{filepath.Join(d, "PLUGINS"), d}
}

// built is the file name of the plugins' build (buildDir's); none: the test fails.
func built(tt *testing.T, name string) []byte {
	tt.Helper()
	for _, d := range outDirs() {
		if b, err := os.ReadFile(filepath.Join(d, name)); err == nil {
			return b
		}
	}
	tt.Fatalf("no %s built in %s (just build; $PLUGINS_OUT)", name, buildDir())
	return nil
}

// Plugin is the plugin of the kit named name as built (its file: "PLAYFLS", "VIEWGIGA").
func Plugin(tt *testing.T, name string) []byte {
	tt.Helper()
	return built(tt, name)
}

// InC builds the folder's plugin in C with SDCC and returns it. Till the test's end Plugin and Sym take that build.
// Without SDCC the test is skipped.
func InC(tt *testing.T, folder string) []byte {
	tt.Helper()
	sdcc := os.Getenv("SDCC")
	if sdcc == "" {
		sdcc = "sdcc"
	}
	if _, err := exec.LookPath(sdcc); err != nil {
		tt.Skipf("no SDCC, so %s isn't built here", folder)
	}
	out := tt.TempDir()
	build := exec.Command("go", "run", "./common/c/build", "-o", out, folder)
	build.Dir = Folder()
	text, err := build.CombinedOutput()
	require.NoError(tt, err, "%s", text)
	tt.Setenv("PLUGINS_OUT", out)
	return Plugin(tt, strings.ToUpper(folder))
}

// Sym is the label's value in a plugin's symbols (file: "playfls.sym", the label "fls.playFrame").
func Sym(tt *testing.T, file, label string) uint16 {
	tt.Helper()
	sc := bufio.NewScanner(bytes.NewReader(built(tt, file)))
	for sc.Scan() {
		name, value, ok := strings.Cut(sc.Text(), ": EQU ")
		if ok && name == label {
			v, err := strconv.ParseUint(strings.TrimPrefix(strings.TrimSpace(value), "0x"), 16, 32)
			require.NoError(tt, err, label)
			return uint16(v)
		}
	}
	tt.Fatalf("no %s in %s", label, file)
	return 0
}

// ROM is the 48 BASIC's ROM, the file $PLUGINS_ROM names (16K); nil: none (the Machine's stub then).
func ROM() []byte {
	b, err := os.ReadFile(os.Getenv("PLUGINS_ROM"))
	if err != nil || len(b) != 0x4000 {
		return nil
	}
	return b
}

// Clone is a machine as the host gives it to a plugin: its pages (ValPages, as QC gives them there) and its frame's
// T-states.
type Clone struct {
	Name  string
	Pages int
	Frame uint64
}

// Test machines and their plugin page counts. The 128K model supplies only the file window.
var (
	Spectrum128 = Clone{"Spectrum 128", 1, Spectrum128Ticks}
	Pentagon512 = Clone{"Pentagon 512", 22, FrameTicks}
)

// Long is a file of the tests' with its long name (ValLongName's): its 8.3 path and long name, in place of a path.
type Long struct{ Path, Name string }

// Frame is the AY's 14 registers as a frame of a music player left them, the writes since the frame before, whether
// R13 (the envelope's shape) was one of them, and the channels (bits 0-2) whose tone was retriggered in it: both its
// registers written 0, then R13, then the tone not 0 (as Fast Tracker's #EF #FE: the envelope starts again while the
// tone is 0).
type Frame struct {
	Regs      [14]byte
	Writes    int
	Shape     bool
	Retrigger byte
}

// frameLog makes a Frame of the AY's writes as they come: the registers, the frame's record, a channel's
// retrigger's steps (bits 0-1 its registers written 0, bit 2 R13 after both; then the tone's zeroes, in either
// order, change nothing).
type frameLog struct {
	regs  [14]byte
	cur   Frame
	steps [3]byte
}

// write takes a write to the AY (a register past R13 none).
func (l *frameLog) write(w AYWrite) {
	if w.Reg >= 14 {
		return
	}
	l.regs[w.Reg] = w.Value
	l.cur.Writes++
	switch ch := w.Reg / 2; {
	case w.Reg == 13:
		l.cur.Shape = true
		for k, s := range l.steps {
			if s == 3 {
				l.steps[k] = 7
			}
		}
	case w.Reg < 6 && l.steps[ch] == 7: // the tone again: its first register not 0 ends it
		if w.Value != 0 {
			l.cur.Retrigger |= 1 << ch
			l.steps[ch] = 0
		}
	case w.Reg < 6 && w.Value == 0:
		l.steps[ch] = l.steps[ch]&3 | 1<<(w.Reg&1)
	case w.Reg < 6:
		l.steps[ch] = 0
	}
}

// frame is the frame so far, the next one's record started.
func (l *frameLog) frame() Frame {
	f := l.cur
	f.Regs = l.regs
	l.cur, l.steps = Frame{}, [3]byte{}
	return f
}

// SilenceFrames is the music view's song end (../common/analyzer.asm): that many frames in a row with every volume 0
// after a sound.
const SilenceFrames = 250

// SilenceEnd is how many of frames (frame 0 Init's) a music plugin plays as they come: up to the SilenceFrames-th
// quiet frame after a sound, whose writes the view's start again (Init) or end follow (in the frame's record), all if
// none.
func SilenceEnd(frames []Frame) int {
	heard, quiet := false, 0
	for k := 1; k < len(frames); k++ {
		if r := frames[k].Regs; (r[8]|r[9]|r[10])&0x1F != 0 {
			heard, quiet = true, 0
		} else if heard {
			if quiet++; quiet == SilenceFrames {
				return k
			}
		}
	}
	return len(frames)
}

// Heard is the AY's registers as heard: a silent channel's (its volume 0, no envelope) mixer bits left out.
func Heard(regs [14]byte) [14]byte {
	for ch := range 3 {
		if regs[8+ch]&0x1F == 0 {
			regs[7] &^= 9 << ch
		}
	}
	return regs
}

// pluginFor is the plugin QC takes first for the file name of length bytes of the files given (pluginsFor's first);
// nil: none.
func pluginFor(name string, length int, files []any) []byte {
	if p := pluginsFor(name, length, files); len(p) > 0 {
		return p[0]
	}
	return nil
}

// pluginsFor reads the format keys in the host's USER.INI and MENU.INI fixtures, in order.
func pluginsFor(name string, length int, files []any) [][]byte {
	const dir = "SYS/QC/PLUGINS/"
	plugins := map[string][]byte{}
	for i := 0; i+1 < len(files); i += 2 {
		if path, ok := files[i].(string); ok {
			if base, found := strings.CutPrefix(strings.ToUpper(path), dir); found {
				plugins[base] = files[i+1].([]byte)
			}
		}
	}
	_, ext, _ := strings.Cut(strings.ToUpper(name), ".")
	if len(ext) == 3 && ext[1] == '_' {
		ext = ext[:2]
	}
	var chain [][]byte
	for _, list := range []string{"USER.INI", "MENU.INI"} {
		for _, line := range strings.Split(string(plugins[list]), "\n") {
			line, _, _ = strings.Cut(line, ";")
			line, _, _ = strings.Cut(line, "|")
			target, keys, ok := strings.Cut(line, ":")
			if !ok {
				continue
			}
			p := plugins[strings.ToUpper(strings.TrimSpace(target))]
			if len(p) <= 4 || !bytes.HasPrefix(p, []byte("QCP")) || p[3] != Version || p[4]&1 != 0 {
				continue
			}
			for _, key := range strings.Split(keys, ",") {
				key = strings.ToUpper(strings.TrimSpace(key))
				size, err := strconv.ParseUint(key, 10, 24)
				if err == nil && int(size) == length || err != nil && strings.TrimPrefix(key, ".") == ext {
					chain = append(chain, p)
					break
				}
			}
		}
	}
	return chain
}

// Start is a host running the plugin the files give for the file name (path or Long: its long name too) on the
// machine c, TurboSound if turbo; started. The files are its Files too: ReasonAs's chain.
func Start(tt *testing.T, c Clone, turbo bool, name any, file []byte, files ...any) *Host {
	tt.Helper()
	path, long := "", ""
	switch n := name.(type) {
	case string:
		path = n
	case Long:
		path, long = n.Path, n.Name
	}
	plugin := pluginFor(path, len(file), files)
	require.NotNil(tt, plugin, "no plugin for %s", path)
	coverAtEnd(tt)
	h := &Host{Plugin: plugin, File: file, Name: path, LongName: long, Pages: c.Pages, TurboSound: turbo, ROM: ROM(),
		Files: files, Frame: c.Frame}
	require.NoError(tt, h.Start())
	return h
}

// StartInPages is Start for a file laid in the plugin's pages (ReasonAs's data, BlockEsx InPages: Host's InPages).
func StartInPages(tt *testing.T, c Clone, turbo bool, name string, file []byte, files ...any) *Host {
	tt.Helper()
	plugin := pluginFor(name, len(file), files)
	require.NotNil(tt, plugin, "no plugin for %s", name)
	coverAtEnd(tt)
	h := &Host{Plugin: plugin, File: file, Name: name, Pages: c.Pages, TurboSound: turbo, ROM: ROM(), Files: files,
		InPages: true, Frame: c.Frame}
	require.NoError(tt, h.Start())
	return h
}

// MusicPlayed plays module (the file name: its extension chooses the plugin) with a music plugin of the kit (its
// symbols sym, <plugin>.sym: its view's <plugin>.playFrame; the plugins' files given as path, body) for n frames and
// returns n+1 frames: frame 0 Init's (the view's first playFrame), frame k the quark k's (Frame's Play, the AY written
// in the frame it is computed in); then x, the plugin's end.
func MusicPlayed(tt *testing.T, sym, name string, module []byte, n int, files ...any) []Frame {
	tt.Helper()
	return MusicPlayedOn(tt, Spectrum128, sym, name, module, n, files...)
}

// MusicPlayedOn is MusicPlayed on the machine c.
func MusicPlayedOn(tt *testing.T, c Clone, sym, name string, module []byte, n int, files ...any) []Frame {
	tt.Helper()
	return musicPlayed(tt, c, false, sym, name, module, n, files...)[0]
}

// MusicPlayedTurbo is MusicPlayed with TurboSound (two AYs, #FE and #FF to the register port choose them): the first
// AY's frames and the second's.
func MusicPlayedTurbo(tt *testing.T, sym, name string, module []byte, n int, files ...any) [2][]Frame {
	tt.Helper()
	return musicPlayed(tt, Spectrum128, true, sym, name, module, n, files...)
}

// MusicPlayedTurboOn is MusicPlayedTurbo on the machine c.
func MusicPlayedTurboOn(tt *testing.T, c Clone, sym, name string, module []byte, n int, files ...any) [2][]Frame {
	tt.Helper()
	return musicPlayed(tt, c, true, sym, name, module, n, files...)
}

// MusicPlayedAs is MusicPlayedTurboOn (turbo: TurboSound) for a file a plugin gives on to the music plugin of sym
// (ReasonAs, the extension as: an unpacker's, a detector's), its frames those played past it (an unpacker's code at
// the music plugin's playFrame's place not taken for them). Files InPages: the file laid in the plugin's pages.
func MusicPlayedAs(tt *testing.T, c Clone, turbo bool, sym, as, name string, file []byte, n int,
	files ...any) [2][]Frame {
	tt.Helper()
	return played(tt, c, turbo, false, sym, as, name, file, n, files...)
}

// MusicPlayedInPages is MusicPlayedTurboOn for a file laid in the plugin's pages (ReasonAs's data: Host's InPages).
func MusicPlayedInPages(tt *testing.T, c Clone, turbo bool, sym, name string, module []byte, n int,
	files ...any) [2][]Frame {
	tt.Helper()
	return played(tt, c, turbo, true, sym, "", name, module, n, files...)
}

// musicPlayed is MusicPlayedOn with TurboSound as turbo: the AYs' frames (one AY: the second's none).
func musicPlayed(tt *testing.T, c Clone, turbo bool, sym, name string, module []byte, n int,
	files ...any) [2][]Frame {
	tt.Helper()
	return played(tt, c, turbo, false, sym, "", name, module, n, files...)
}

// playFrame is a player's playFrame in its symbols (file: "playfls.sym", the label "fls.playFrame": the source's
// module).
func playFrame(tt *testing.T, file string) uint16 {
	tt.Helper()
	sc := bufio.NewScanner(bytes.NewReader(built(tt, file)))
	for sc.Scan() {
		if name, _, ok := strings.Cut(sc.Text(), ": EQU "); ok && strings.HasSuffix(name, ".playFrame") {
			return Sym(tt, file, name)
		}
	}
	tt.Fatalf("no playFrame in %s", file)
	return 0
}

// played is musicPlayed with the file in the plugin's pages (inPages) and the frames past ReasonAs to as (none: all).
func played(tt *testing.T, c Clone, turbo, inPages bool, sym, as, name string, module []byte, n int,
	files ...any) [2][]Frame {
	tt.Helper()
	var h *Host
	if inPages {
		h = StartInPages(tt, c, turbo, name, module, files...)
	} else {
		h = Start(tt, c, turbo, name, module, files...)
	}
	frame := playFrame(tt, sym)
	var (
		frames [2][]Frame
		logs   [2]frameLog
		seen   [2]int
	)
	h.M.Trace = func(pc uint16) {
		if pc != frame || h.AsExt != as {
			return
		}
		for chip := range 2 {
			writes := h.M.AY[chip].Writes
			for ; seen[chip] < len(writes); seen[chip]++ {
				logs[chip].write(writes[seen[chip]])
			}
			if f := logs[chip].frame(); chip == 0 || turbo {
				frames[chip] = append(frames[chip], f)
			}
		}
		if len(frames[0]) == n+1 {
			h.Key(keyX)
		}
	}
	require.NoError(tt, h.Run(n+100), name)
	require.Len(tt, frames[0], n+1, "%s: still playing", name)
	require.NotEqual(tt, -1, h.Reason, "%s: the plugin's end at x", name)
	require.Empty(tt, h.Broken, name)
	return frames
}

// PlayingByte is the music plugin's byte at its label (of sym, <plugin>.sym: "sqt.PositionCount") in its first
// playFrame, as it plays module (the file name: its extension chooses the plugin; the plugins' files as
// MusicPlayed's).
func PlayingByte(tt *testing.T, sym, label, name string, module []byte, files ...any) byte {
	tt.Helper()
	h := Start(tt, Spectrum128, false, name, module, files...)
	frame := playFrame(tt, sym)
	at := Sym(tt, sym, label)
	v, seen := byte(0), false
	h.M.Trace = func(pc uint16) {
		if pc == frame && !seen {
			v, seen = h.M.Peek(at), true
			h.Key(keyX)
		}
	}
	require.NoError(tt, h.Run(200), name)
	require.True(tt, seen, "%s: played", name)
	return v
}

// Compiled runs a compiled module's own player (its code and module at start: init at init, a quark at play) on the
// tests' Machine with the BASIC 48 ROM (ROM: a player reading past its module reads the same; none, the stub's
// zeros) and returns the AY's registers after init (frame 0) and after each of n quarks.
func Compiled(tt *testing.T, compiled []byte, start, init, play uint16, n int) []Frame {
	tt.Helper()
	return CompiledOn(tt, nil, compiled, start, init, play, n)
}

// CompiledOn is Compiled with the machine given to watch first (its Trace, OnWrite set by watch; nil: none).
func CompiledOn(tt *testing.T, watch func(m *Machine), compiled []byte, start, init, play uint16, n int) []Frame {
	tt.Helper()
	return CompiledStack(tt, watch, 0xBFF0, compiled, start, init, play, n)
}

// CompiledStack is CompiledOn with the stack at sp (a player whose data lies over #BFF0).
func CompiledStack(tt *testing.T, watch func(m *Machine), sp uint16, compiled []byte, start, init, play uint16,
	n int) []Frame {
	tt.Helper()
	m := NewMachine(8, ROM())
	m.Load(start, compiled)
	if watch != nil {
		watch(m)
	}
	var (
		log   frameLog
		seen  int
		frame []Frame
	)
	for k := 0; k <= n; k++ {
		at := init
		if k > 0 {
			at = play
		}
		require.NoError(tt, m.CallAt(at, sp), "quark %d", k)
		for ; seen < len(m.AY[0].Writes); seen++ {
			log.write(m.AY[0].Writes[seen])
		}
		frame = append(frame, log.frame())
	}
	return frame
}

// CallAt runs the routine at pc with SP sp (a return address 0 pushed under it: the routine's RET ends it there),
// IM 1, the interrupts off as a player's quark from a frame's interrupt runs (no interrupt within it). An error: the
// machine's, or no return within 50 frames' time.
func (m *Machine) CallAt(pc, sp uint16) error {
	m.Poke(sp-2, 0)
	m.Poke(sp-1, 0)
	m.SetState(z80.State{SP: sp - 2, PC: pc, IY: 0x5C3A, IM: 1})
	trap := m.Traps[0]
	m.Traps[0] = func(m *Machine) { m.Stop() }
	defer func() { m.Traps[0] = trap }()
	err := m.Run(50 * FrameTicks)
	if err == ErrStopped {
		if sp2 := m.State().SP; sp2 != sp {
			return fmt.Errorf("got to 0 with SP #%04X, not #%04X: not a return", sp2, sp)
		}
		return nil
	}
	return err
}

// Shown runs a music plugin of the kit (sym, <plugin>.sym: its view's playFrame) on the file (name: a path, or Long
// with its long name) and gives the view's lines 22 and 23 at its playFrame k (FnPrint's text), then x: the plugin's
// end (ReasonEnd), the contract kept.
func Shown(tt *testing.T, sym string, name any, file []byte, k int, files ...any) (line22, line23 string) {
	tt.Helper()
	h := Start(tt, Spectrum128, false, name, file, files...)
	frame := playFrame(tt, sym)
	frames := 0
	h.M.Trace = func(pc uint16) {
		if pc == frame {
			if frames++; frames == k {
				line22, line23 = h.Screen()[22], h.Screen()[23]
				h.Key(keyX)
			}
		}
	}
	require.NoError(tt, h.Run(k+100))
	require.Equal(tt, k, frames, "x at playFrame %d", k)
	require.Equal(tt, ReasonEnd, h.Reason)
	require.Empty(tt, h.Broken)
	return line22, line23
}

// Declined checks that the plugin returns ReasonNotMine without writing to the AY or breaking the interface.
func Declined(tt *testing.T, name string, file []byte, files ...any) {
	tt.Helper()
	declined(tt, Start(tt, Spectrum128, false, name, file, files...), name)
}

// TextFallback checks that the plugin asks QC to show the file as text without writing to either AY.
func TextFallback(tt *testing.T, name string, file []byte, files ...any) {
	tt.Helper()
	h := Start(tt, Spectrum128, true, name, file, files...)
	require.NoError(tt, h.Run(10), name)
	require.Equal(tt, ReasonText, h.Reason, name)
	for _, ay := range h.M.AY {
		require.Empty(tt, ay.Writes, "%s: no AY writes", name)
	}
	require.Empty(tt, h.Broken, name)
}

// DeclinedOver is Declined with the window past the file's end as QC leaves it: before's bytes there (what QC's page
// held before; QC loads a file alone), a module cut short over its whole self for one.
func DeclinedOver(tt *testing.T, name string, file, before []byte, files ...any) {
	tt.Helper()
	plugin := pluginFor(name, len(file), files)
	require.NotNil(tt, plugin, "no plugin for %s", name)
	coverAtEnd(tt)
	h := &Host{Plugin: plugin, File: file, Before: before, Name: name, Pages: Spectrum128.Pages, ROM: ROM(),
		Files: files, Frame: Spectrum128.Frame}
	require.NoError(tt, h.Start())
	declined(tt, h, name)
}

// declined runs the host's plugin and tells it left the file to QC at once (Declined's checks).
func declined(tt *testing.T, h *Host, name string) {
	tt.Helper()
	require.NoError(tt, h.Run(10), name)
	require.Equal(tt, ReasonNotMine, h.Reason, name)
	require.Empty(tt, h.M.AY[0].Writes, "%s: no AY", name)
	require.Empty(tt, h.Broken, name)
}
