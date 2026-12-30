// The music view (view.asm, analyzer.asm, output.asm: the music plugins' common part) on the plugins' kit's host
// (testkit), on the PlayPT3 plugin
// playing One Man's PT3 module (../playpt3/testdata): its keys (the pause, fast, the looping, the order of the channels, from the beginning, the next
// file, back to QC), QC's settings put back as they change, the AY's channels in their order, the AY silenced at
// the end.
package common

import (
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// viewer is the PlayPT3 plugin playing a module on the host: the AY's registers as written (regs); each, a trace of the
// plugin's (each instruction's address) beside the view's.
type viewer struct {
	tt     *testing.T
	h      *testkit.Host
	plugin []byte
	regs   [14]byte
	seen   int
	each   func(pc uint16)
}

// newViewer is the host with SONG.PT3 (One Man's), the PlayPT3 plugin and its link PT3.
func newViewer(tt *testing.T) *viewer { return newViewerOn(tt, false) }

// newViewerOn is newViewer, with turbo on TurboSound (two AYs) playing a pair of the module (PTSPlay's tail: both
// modules One Man's).
func newViewerOn(tt *testing.T, turbo bool) *viewer {
	tt.Helper()
	module := testkit.New(tt).Read(testkit.Folder("playpt3", "testdata", "One_Man_-_NONAME_(1999).pt3"))
	if turbo {
		tail := []byte("PT3!..PT3!..02TS")
		tail[4], tail[5] = byte(len(module)), byte(len(module)>>8)
		tail[10], tail[11] = tail[4], tail[5]
		module = slices.Concat(module, module, tail)
	}
	plugin := testkit.Plugin(tt, "PLAYPT3")
	h := testkit.Start(tt, testkit.Spectrum128, turbo, "SONG.PT3", module, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPT3:pt3\r\n"), "SYS/QC/PLUGINS/PLAYPT3", plugin)
	return &viewer{tt: tt, h: h, plugin: plugin}
}

// sym is the address of the plugin's name (playpt3.sym).
func (v *viewer) sym(name string) uint16 { return testkit.Sym(v.tt, "playpt3.sym", "pts."+name) }

// bytes is n bytes of the plugin's file at its name (playpt3.sym).
func (v *viewer) bytes(name string, n int) []byte {
	at := int(v.sym(name)) - 0x8000
	return v.plugin[at : at+n]
}

// key gives FnKey the key (after the frame's quarks).
func (v *viewer) key(k byte) { v.h.Key(k) }

// writes is the AY's writes so far.
func (v *viewer) writes() int { return len(v.h.M.AY[0].Writes) }

// synced takes the AY's writes so far into regs.
func (v *viewer) synced() {
	for writes := v.h.M.AY[0].Writes; v.seen < len(writes); v.seen++ {
		if w := writes[v.seen]; w.Reg < 14 {
			v.regs[w.Reg] = w.Value
		}
	}
}

// play runs the plugin: at each of the view's frames (its HALTs, playing or paused: from 0, Init's; the AY's
// registers as written so far in regs) at(frame, paused) runs; it returns the frames and the plugin's end's reason.
func (v *viewer) play(at func(frame int, paused bool)) (frames int, reason byte) {
	v.tt.Helper()
	play, pause := v.sym("playFrame"), v.sym("pauseFrame")
	v.h.M.Trace = func(pc uint16) {
		if v.each != nil {
			v.each(pc)
		}
		if pc == play || pc == pause {
			v.synced()
			at(frames, pc == pause)
			frames++
		}
	}
	require.NoError(v.tt, v.h.Run(0))
	v.synced()
	require.NotEqual(v.tt, -1, v.h.Reason, "the plugin's end")
	require.Empty(v.tt, v.h.Broken)
	return frames, byte(v.h.Reason)
}

// icon is the 8x8 icon in line 23's cell (fastCell, loopCell).
func (v *viewer) icon(cell string) []byte {
	at := 0x50E0 + v.sym(cell)
	icon := make([]byte, 8)
	for row := range icon {
		icon[row] = v.h.M.Peek(at + uint16(row)*0x100)
	}
	return icon
}

// musicSetting is QC's music settings as the plugin put them (ValMusic): the looping off, the order, the quarks a
// frame (1, 3 fast).
func (v *viewer) musicSetting() (noLoop bool, order byte, quarks byte) {
	quarks = 1
	if v.h.Music&testkit.MusicFast != 0 {
		quarks = 3
	}
	return v.h.Music&testkit.MusicNoLoop != 0, v.h.Music & testkit.MusicOrder, quarks
}

// reference is the AY's registers at the first n frames of the module played on, no key.
func reference(tt *testing.T, n int) [][14]byte {
	v := newViewer(tt)
	var regs [][14]byte
	v.play(func(frame int, _ bool) {
		regs = append(regs, v.regs)
		if frame == n-1 {
			v.key('x')
		}
	})
	require.Len(tt, regs, n)
	return regs
}

// silent tells if the AY is silenced as Mute leaves it: the mixer #FF, the volumes 0.
func silent(regs [14]byte) bool {
	return regs[7] == 0xFF && regs[8] == 0 && regs[9] == 0 && regs[10] == 0
}

// p (or the mouse's right button, a click) pauses: the AY silenced, the pause's icon, no writes till p (a click)
// again, then the music on from where it was; a key ends the view (ReasonEnd), the AY silenced.
func TestViewPause(tt *testing.T) {
	tt.Parallel()
	want := reference(tt, 20)
	for _, right := range []bool{false, true} {
		v := newViewer(tt)
		press := func() {
			if right {
				v.key(testkit.KeyMouse | 1) // the right button's click
			} else {
				v.key('p')
			}
		}
		var paused, writesPaused int
		var icon []byte
		var muted bool
		_, reason := v.play(func(frame int, inPause bool) {
			switch frame {
			case 5:
				press()
			case 7:
				icon, muted = v.icon("fastCell"), silent(v.regs)
				writesPaused = v.writes()
			case 12:
				writesPaused = v.writes() - writesPaused
				press()
			case 20:
				v.key('x')
			}
			if inPause {
				paused++
			}
			if frame >= 14 && frame < 20 {
				assert.Equal(tt, want[frame-7], v.regs, "right %v, frame %d: the music on where it was", right,
					frame)
			}
		})
		assert.Equal(tt, byte(0), reason, "right %v: ReasonEnd", right)
		assert.Equal(tt, 7, paused, "right %v: the paused frames", right)
		assert.Zero(tt, writesPaused, "right %v: no AY writes paused", right)
		assert.True(tt, muted, "right %v: the AY silenced paused", right)
		assert.Equal(tt, v.bytes("iconPause", 8), icon, "right %v: the pause's icon", right)
		assert.True(tt, silent(v.regs), "right %v: the AY silenced at the end", right)
	}
}

// f plays 3 quarks a frame (the fast icon, QC's MusicQuarks 3), f again 1, the music on with no gap (the AY not
// muted); b plays the module from its beginning.
func TestViewFastAndBegin(tt *testing.T) {
	tt.Parallel()
	want := reference(tt, 40)
	v := newViewer(tt)
	var fastIcon, slowIcon []byte
	var fastQuarks, slowQuarks byte
	v.play(func(frame int, _ bool) {
		switch {
		case frame == 3:
			v.key('f')
		case frame == 4, frame == 5, frame == 6: // (frame 4: f's, the AY not muted)
			assert.Equal(tt, want[4+3*(frame-4)], v.regs, "frame %d: 3 quarks a frame", frame)
			if frame == 6 {
				_, _, fastQuarks = v.musicSetting()
				fastIcon = v.icon("fastCell")
				v.key('f')
			}
		case frame == 7, frame == 8:
			assert.Equal(tt, want[13+frame-7], v.regs, "frame %d: a quark a frame again", frame)
			if frame == 8 {
				_, _, slowQuarks = v.musicSetting()
				slowIcon = v.icon("fastCell")
				v.key('b')
			}
		case frame >= 10 && frame < 30: // (R13 as it was: Init doesn't write it)
			assert.Equal(tt, want[frame-9][:13], v.regs[:13], "frame %d: from the beginning", frame)
		case frame == 30:
			v.key('x')
		}
	})
	assert.Equal(tt, byte(3), fastQuarks, "QC's MusicQuarks fast")
	assert.Equal(tt, byte(1), slowQuarks, "QC's MusicQuarks")
	assert.Equal(tt, v.bytes("iconFast", 8), fastIcon)
	assert.Equal(tt, v.bytes("iconNone", 8), slowIcon)
}

// swapped is the AY's registers with the channels the order tells (1 ACB: B and C swapped; 2 BAC: A and B): the
// tones, the volumes, the mixer's tone and noise bits (6 and 7 kept).
func swapped(r [14]byte, order int) [14]byte {
	if order == 0 {
		return r
	}
	a, b := 1, 2 // ACB
	if order == 2 {
		a, b = 0, 1
	}
	r[2*a], r[2*b] = r[2*b], r[2*a]
	r[2*a+1], r[2*b+1] = r[2*b+1], r[2*a+1]
	r[8+a], r[8+b] = r[8+b], r[8+a]
	m := r[7]
	for _, bit := range []int{0, 3} {
		ba, bb := m>>(bit+a)&1, m>>(bit+b)&1
		m = m&^(1<<(bit+a)|1<<(bit+b)) | bb<<(bit+a) | ba<<(bit+b)
	}
	r[7] = m
	return r
}

// heard is the AY's registers as heard: a silent channel's (its volume 0, no envelope) tone left out (the player keeps
// a silent channel's tone register as it was, whichever channel it is now).
func heard(r [14]byte) [14]byte {
	for ch := range 3 {
		if r[8+ch]&0x1F == 0 {
			r[2*ch], r[2*ch+1] = 0, 0
		}
	}
	return r
}

// c turns the order of the channels: ABC, ACB, BAC, ABC again, shown at line 23's right and put to QC's settings
// (TextModes' MusicOrder); the AY's channels swapped so from the next quark (as heard: a silent channel's tone left
// out), the AY not muted (no gap in the sound). The view's end silences the AY in any order (the mixer #FF: its bits 6
// and 7 kept by the swap).
func TestViewChannels(tt *testing.T) {
	tt.Parallel()
	want := reference(tt, 40)
	v := newViewer(tt)
	var orders []byte
	var names []string
	order := 0
	v.play(func(frame int, _ bool) {
		switch {
		case frame >= 4 && frame%8 >= 2 && frame < 36:
			assert.Equal(tt, heard(swapped(want[frame], order%3)), heard(v.regs), "frame %d, order %d", frame, order%3)
		case frame%8 == 1 && frame > 1 && frame < 32: // c's frame: its quark in the order before, the AY not muted
			assert.Equal(tt, heard(swapped(want[frame], (order-1)%3)), heard(v.regs), "frame %d, order %d", frame,
				(order-1)%3)
		}
		switch {
		case frame%8 == 0 && frame > 0 && frame <= 32:
			_, o, _ := v.musicSetting()
			orders = append(orders, o)
			fields := strings.Fields(v.h.Screen()[23])
			names = append(names, fields[len(fields)-1])
			if frame < 32 {
				v.key('c')
				order++
			}
		case frame == 34:
			v.key('x')
		}
	})
	assert.Equal(tt, []byte{0, 0x10, 0x20, 0x00}, orders, "QC's MusicOrder")
	assert.Equal(tt, []string{"ABC", "ACB", "BAC", "ABC"}, names, "line 23's right")
	assert.True(tt, silent(v.regs), "silenced at the end")
	for _, o := range []byte{0x10, 0x20} {
		v := newViewer(tt)
		v.h.Music = v.h.Music&^testkit.MusicOrder | o
		v.play(func(frame int, _ bool) {
			if frame == 10 {
				assert.Equal(tt, heard(swapped(want[10], int(o>>4))), heard(v.regs), "order %d from QC's settings", o>>4)
				v.key('x')
			}
		})
		assert.True(tt, silent(v.regs), "order %d: silenced at the end", o>>4)
	}
}

// l turns the looping off and on: its icon gone and back, QC's setting (Config's ConfigNoLoop) put back, the AY muted
// till the next frame (Mute after the frame's quark), then the music on where it was.
func TestViewLooping(tt *testing.T) {
	tt.Parallel()
	want := reference(tt, 8)
	v := newViewer(tt)
	var icons [][]byte
	var noLoops []bool
	v.play(func(frame int, _ bool) {
		switch {
		case frame == 3 || frame == 5:
			muted := want[frame]
			muted[7], muted[8], muted[9], muted[10] = 0xFF, 0, 0, 0
			assert.Equal(tt, muted, v.regs, "frame %d: muted after l", frame)
		case frame < 7:
			assert.Equal(tt, want[frame], v.regs, "frame %d", frame)
		}
		switch frame {
		case 2, 4, 6:
			icons = append(icons, v.icon("loopCell"))
			noLoop, _, _ := v.musicSetting()
			noLoops = append(noLoops, noLoop)
			if frame < 6 {
				v.key('l')
			} else {
				v.key('x')
			}
		}
	})
	loop, none := v.bytes("iconLoop", 8), v.bytes("iconNone", 8)
	assert.Equal(tt, [][]byte{loop, none, loop}, icons)
	assert.Equal(tt, []bool{false, true, false}, noLoops)
}

// l puts the looping to QC (ValMusic) with the AY muted (QC may write it into the CMOS then, a pause of a few
// frames), one AY and TurboSound's two alike; f and c put theirs with no Mute (no gap in the sound).
func TestViewLoopingMuted(tt *testing.T) {
	tt.Parallel()
	for _, turbo := range []bool{false, true} {
		for _, k := range []byte{'l', 'f', 'c'} {
			v := newViewerOn(tt, turbo)
			mute := v.sym("Mute")
			var muted bool
			var puts []bool          // each Put's: Mute called since the key
			var volumes [][2][3]byte // each Put's: the AYs' volumes (R8..R10)
			var sound bool           // the AYs' volumes not all 0 before the key
			v.each = func(pc uint16) {
				switch pc {
				case mute:
					muted = true
				case testkit.Put:
					puts = append(puts, muted)
					var vol [2][3]byte
					for chip := range vol {
						copy(vol[chip][:], v.h.M.AY[chip].Regs[8:11])
					}
					volumes = append(volumes, vol)
				}
			}
			v.play(func(frame int, _ bool) {
				switch frame {
				case 20: // (the module's sound from frame 17)
					for chip := 0; chip < 1+btoi(turbo); chip++ {
						for _, r := range v.h.M.AY[chip].Regs[8:11] {
							sound = sound || r != 0
						}
					}
					muted = false
					v.key(k)
				case 22:
					v.key('x')
				}
			})
			require.True(tt, sound, "turbo %v, %c: a sound before the key", turbo, k)
			require.Len(tt, puts, 1, "turbo %v, %c: one Put", turbo, k)
			assert.Equal(tt, k == 'l', puts[0], "turbo %v, %c: Mute before the Put", turbo, k)
			if k == 'l' {
				assert.Equal(tt, [2][3]byte{}, volumes[0], "turbo %v: the AYs' volumes at the Put", turbo)
			}
		}
	}
}

// btoi is 1 for true.
func btoi(b bool) int {
	if b {
		return 1
	}
	return 0
}

// Enter and 0 (the Cursor joystick's fire) end the view with the next file (ReasonNext), another key back to the
// panels (ReasonEnd); the AY silenced each way; the same paused (a key there as it plays).
func TestViewEndKeys(tt *testing.T) {
	tt.Parallel()
	for _, c := range []struct {
		key    byte
		reason byte
	}{{13, 2}, {'0', 2}, {'x', 0}, {'X', 0}} {
		for _, pause := range []bool{false, true} {
			v := newViewer(tt)
			paused := false
			_, reason := v.play(func(frame int, inPause bool) {
				paused = paused || inPause
				switch {
				case frame == 3 && pause:
					v.key('p')
				case frame == 5:
					v.key(c.key)
				}
			})
			assert.Equal(tt, c.reason, reason, "key %q, paused %v", c.key, pause)
			assert.Equal(tt, pause, paused, "key %q, paused %v: the pause", c.key, pause)
			assert.True(tt, silent(v.regs), "key %q, paused %v: silenced", c.key, pause)
		}
	}
}

// An earlier QC (no ValMusic: Get's CF) leaves the view its own settings, whatever QC's are (here no looping):
// looping, ABC, not fast.
func TestViewEarlierQc(tt *testing.T) {
	tt.Parallel()
	for _, earlier := range []bool{false, true} {
		v := newViewer(tt)
		v.h.Music |= testkit.MusicNoLoop
		taken := v.sym("View") + 8 // past its call of requireAy and its Get of ValMusic
		v.each = func(pc uint16) {
			if pc == taken && earlier {
				r := v.h.M.State()
				r.AF |= 1 // CF
				v.h.M.SetState(r)
			}
		}
		var icon []byte
		v.play(func(frame int, _ bool) {
			if frame == 2 {
				icon = v.icon("loopCell")
				v.key('x')
			}
		})
		want := v.bytes("iconNone", 8)
		if earlier {
			want = v.bytes("iconLoop", 8)
		}
		assert.Equal(tt, want, icon, "earlier %v: the looping's icon", earlier)
	}
}

// l, f and c in the pause change their modes (QC's settings) and the pause goes on: the AY silent (f and c no AY
// writes, l Mute's again), the pause's icon still there; p then plays on; b in the pause plays from the beginning.
func TestViewPauseModes(tt *testing.T) {
	tt.Parallel()
	for _, k := range []byte{'l', 'f', 'c'} {
		v := newViewer(tt)
		var paused, writes int
		var icon []byte
		before := v.h.Music
		_, reason := v.play(func(frame int, inPause bool) {
			if frame > 5 && frame <= 12 {
				assert.True(tt, silent(v.regs), "%c, frame %d: the AY silent paused", k, frame)
			}
			switch frame {
			case 5:
				v.key('p')
			case 8:
				writes = v.writes()
				v.key(k)
			case 12:
				icon, writes = v.icon("fastCell"), v.writes()-writes
				v.key('p')
			case 20:
				v.key('x')
			}
			if inPause {
				paused++
			}
		})
		assert.Equal(tt, byte(0), reason, "%c: ReasonEnd", k)
		assert.Equal(tt, 7, paused, "%c: the paused frames, the key's too", k)
		if k != 'l' {
			assert.Zero(tt, writes, "%c: no AY writes in the pause", k)
		}
		assert.Equal(tt, v.bytes("iconPause", 8), icon, "%c: the pause's icon", k)
		assert.NotEqual(tt, before, v.h.Music, "%c: the mode changed", k)
	}
	v := newViewer(tt)
	var paused int
	v.play(func(frame int, inPause bool) {
		switch frame {
		case 5:
			v.key('p')
		case 8:
			v.key('b')
		case 15:
			v.key('x')
		}
		if inPause {
			paused++
		}
	})
	assert.Equal(tt, 3, paused, "b: the pause over")
}

// The players' keys the view has no use for (5, 8, Space, Caps Shift's 5 and 8) are no key: the music plays on, no
// gap (the AY's registers as with no key), the pause goes on; a capital letter (Caps Shift) as its small one: F fast.
func TestViewNoUse(tt *testing.T) {
	tt.Parallel()
	want := reference(tt, 12)
	keys := []byte{'5', '8', ' ', 8, 9}
	v := newViewer(tt)
	var paused int
	var quarks byte
	_, reason := v.play(func(frame int, inPause bool) {
		if frame > 2 && frame < 12 {
			assert.Equal(tt, want[frame], v.regs, "frame %d: played on", frame)
		}
		switch {
		case frame >= 2 && frame < 2+len(keys):
			v.key(keys[frame-2])
		case frame == 12:
			v.key('p')
		case frame == 14:
			for _, k := range keys {
				v.key(k)
			}
		case frame == 22:
			v.key('F')
		case frame == 24:
			_, _, quarks = v.musicSetting()
			v.key('x')
		}
		if inPause {
			paused++
		}
	})
	assert.Equal(tt, byte(0), reason, "ReasonEnd")
	assert.Equal(tt, 12, paused, "the pause on from frame 13")
	assert.Equal(tt, byte(3), quarks, "F: fast")
}
