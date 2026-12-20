// SCA playback on the plugins' kit's host.
package playsca

import (
	"bytes"
	"encoding/binary"
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

const screenSize = 6912

func animation(kind byte, offset int, delays []byte) ([]byte, [][]byte) {
	pattern := []byte{0xAA, 0x55, 0x11, 0x22, 0x44, 0x88, 0xDD, 0x77}
	data := make([]byte, offset)
	copy(data, "SCA\x01")
	binary.LittleEndian.PutUint16(data[4:], 256)
	binary.LittleEndian.PutUint16(data[6:], 192)
	data[8] = 5
	binary.LittleEndian.PutUint16(data[9:], uint16(len(delays)))
	data[11] = kind
	binary.LittleEndian.PutUint16(data[12:], uint16(offset))
	data = append(data, delays...)
	if kind == 1 {
		data = append(data, pattern...)
	}
	var screens [][]byte
	for f := range delays {
		screen := make([]byte, screenSize)
		for i := range screen {
			screen[i] = byte(i + i/256 + 17*f)
		}
		if kind == 0 {
			data = append(data, screen...)
		} else {
			for i := range 6144 {
				screen[i] = pattern[i/256%8]
			}
			data = append(data, screen[6144:]...)
		}
		screens = append(screens, screen)
	}
	return data, screens
}

func watch(tt *testing.T, h *testkit.Host, screens [][]byte, delays []byte, count int, key byte) {
	tt.Helper()
	shown := testkit.Sym(tt, "playsca.sym", "sca.frameShown")
	var seen int
	var last int
	var border byte
	h.M.OnOut = func(port uint16, value byte) {
		if byte(port) == 0xFE {
			border = value & 7
		}
	}
	h.M.Trace = func(pc uint16) {
		if pc != shown {
			return
		}
		i := seen % len(screens)
		bank := 5
		if h.M.SecondScreen {
			bank = 7
		}
		require.Equal(tt, seen%2 == 0, h.M.SecondScreen, "frame %d's bank", seen)
		require.True(tt, bytes.Equal(screens[i], h.M.RAM[bank][:screenSize]), "frame %d's screen", seen)
		require.Equal(tt, h.File[8]&7, border)
		if seen > 0 {
			prev := (i + len(screens) - 1) % len(screens)
			require.GreaterOrEqual(tt, h.M.Frame-last, max(1, int(delays[prev])), "frame %d's delay", seen-1)
		}
		last = h.M.Frame
		seen++
		if seen == count {
			h.Key(key)
		}
	}
	require.NoError(tt, h.Run(0))
	require.Equal(tt, count, seen)
	require.False(tt, h.M.SecondScreen)
	require.Empty(tt, h.Broken)
}

func TestKitSca(tt *testing.T) {
	plugin := testkit.Plugin(tt, "PLAYSCA")
	delays := []byte{4, 2, 0, 3, 5, 1, 2, 4, 1, 2, 3}
	for _, c := range []struct {
		name   string
		kind   byte
		offset int
		paged  bool
		key    byte
		reason int
	}{
		{"SCR through FnRead past 64K", 0, 0x3FF9, false, 'x', testkit.ReasonEnd},
		{"attributes across a window", 1, 0x3FF9, false, testkit.Enter, testkit.ReasonNext},
		{"SCR already in pages", 0, 14, true, '0', testkit.ReasonNext},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			frameDelays := delays
			if c.paged {
				frameDelays = delays[:5]
			}
			file, screens := animation(c.kind, c.offset, frameDelays)
			fixtures := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", plugin}
			var h *testkit.Host
			if c.paged {
				h = testkit.StartInPages(tt, testkit.Pentagon512, false, "PIC.SCA", file, fixtures...)
			} else {
				h = testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", file, fixtures...)
			}
			watch(tt, h, screens, frameDelays, len(screens)+2, c.key)
			require.Equal(tt, c.reason, h.Reason)
			read := false
			for _, call := range h.Done {
				read = read || call.Point == testkit.Call && call.A == testkit.FnRead
			}
			require.Equal(tt, !c.paged, read)
		})
	}
}

func TestKitScaPause(tt *testing.T) {
	file, screens := animation(1, 14, []byte{5, 6})
	h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", testkit.Plugin(tt, "PLAYSCA"))
	shown := testkit.Sym(tt, "playsca.sym", "sca.frameShown")
	intoPause := testkit.Sym(tt, "playsca.sym", "sca.pauseFrame")
	var frames, paused int
	h.M.Trace = func(pc uint16) {
		switch pc {
		case shown:
			frames++
			if frames == 1 {
				h.Key('p')
			} else {
				h.Key('x')
			}
		case intoPause:
			paused++
			require.Equal(tt, 1, frames, "no new frame while paused")
			require.True(tt, h.M.SecondScreen)
			require.True(tt, bytes.Equal(screens[0], h.M.RAM[7][:screenSize]))
			if paused == 250 {
				h.Key(testkit.KeyMouse | 1)
			}
		}
	}
	require.NoError(tt, h.Run(0))
	require.Equal(tt, 2, frames)
	require.Equal(tt, 250, paused)
	require.Equal(tt, testkit.ReasonEnd, h.Reason)
	require.Empty(tt, h.Broken)
}

// shown is the index of the frame on the screen shown, -1 none.
func shown(h *testkit.Host, screens [][]byte) int {
	bank := 5
	if h.M.SecondScreen {
		bank = 7
	}
	for i, screen := range screens {
		if bytes.Equal(screen, h.M.RAM[bank][:screenSize]) {
			return i
		}
	}
	return -1
}

// The players' keys: f fast (each delay a third, rounded up), l the looping (off: the next file past the last frame's
// delay), b from the first frame (in the pause too: the pause over), f and l put to QC (ValMusic); c, 5, 8, Space and
// Caps Shift's 5 and 8 nothing; a capital letter (Caps Shift) as its small one.
func TestKitScaKeys(tt *testing.T) {
	plugin := testkit.Plugin(tt, "PLAYSCA")
	delays := []byte{9, 12, 9, 15, 9}
	file, screens := animation(0, 14, delays)
	// play runs the plugin, at(frame shown, its index, the frames since the last one) at each frame shown.
	play := func(music byte, at func(h *testkit.Host, n, index, held int)) *testkit.Host {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", plugin)
		h.Music = music
		frameShown := testkit.Sym(tt, "playsca.sym", "sca.frameShown")
		n, last := 0, 0
		h.M.Trace = func(pc uint16) {
			if pc == frameShown {
				at(h, n, shown(h, screens), h.M.Frame-last)
				n++
				last = h.M.Frame
			}
		}
		require.NoError(tt, h.Run(3000))
		require.False(tt, h.M.SecondScreen)
		require.Empty(tt, h.Broken)
		return h
	}
	tt.Run("fast", func(tt *testing.T) {
		h := play(0, func(h *testkit.Host, n, index, held int) {
			prev := delays[(index+len(delays)-1)%len(delays)]
			switch {
			case n == 1:
				h.Key('F')
			case n >= 3 && n < 8:
				third := (int(prev) + 2) / 3
				assert.GreaterOrEqual(tt, held, third, "frame %d: a third of %d", n, prev)
				assert.Less(tt, held, third+3, "frame %d: a third of %d", n, prev)
			case n == 8:
				h.Key('f')
			case n >= 10 && n < 13:
				assert.GreaterOrEqual(tt, held, int(prev), "frame %d: %d again", n, prev)
			case n == 13:
				h.Key('x')
			}
		})
		assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		assert.Zero(tt, h.Music&testkit.MusicFast, "QC's setting put back")
	})
	tt.Run("fast from QC", func(tt *testing.T) {
		h := play(testkit.MusicFast, func(h *testkit.Host, n, index, held int) {
			if n == 2 {
				prev := delays[(index+len(delays)-1)%len(delays)]
				assert.Less(tt, held, int(prev), "QC's fast")
				h.Key('x')
			}
		})
		assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	})
	tt.Run("looping off", func(tt *testing.T) {
		var frames, end int
		h := play(0, func(h *testkit.Host, n, index, held int) {
			if n == 0 {
				h.Key('L')
			}
			assert.Equal(tt, n, index, "the frames in turn")
			frames++
			end = h.M.Frame
		})
		assert.Equal(tt, testkit.ReasonNext, h.Reason)
		assert.Equal(tt, len(delays), frames, "the frames once")
		assert.GreaterOrEqual(tt, h.M.Frame-end, int(delays[len(delays)-1]), "the last frame its delay")
		assert.NotZero(tt, h.Music&testkit.MusicNoLoop, "QC's setting put")
		h = play(testkit.MusicNoLoop, func(h *testkit.Host, n, index, held int) {
			if n == 0 {
				h.Key('l')
			}
			if n == 2*len(delays) {
				h.Key('x')
			}
		})
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, "QC's looping off, l: on")
	})
	tt.Run("from the beginning", func(tt *testing.T) {
		var after []int
		h := play(0, func(h *testkit.Host, n, index, held int) {
			switch n {
			case 2:
				h.Key('b')
			case 5:
				h.Key('p')
				h.Key('B')
			case 9:
				h.Key('x')
			}
			if n == 3 || n == 6 {
				after = append(after, index)
			}
		})
		assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		assert.Equal(tt, []int{0, 0}, after, "b, then p and B: the first frame")
	})
	tt.Run("no use", func(tt *testing.T) {
		keys := []byte{'c', '5', '8', ' ', 8, 9}
		var frames int
		h := play(0, func(h *testkit.Host, n, index, held int) {
			frames++
			switch {
			case n < len(keys):
				h.Key(keys[n])
			case n == len(keys):
				h.Key('P')
				for _, k := range keys {
					h.Key(k)
				}
				h.Key('x')
			}
		})
		assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		assert.Equal(tt, len(keys)+1, frames, "played on, then the pause from P on")
	})
}

func TestKitScaErrors(tt *testing.T) {
	plugin := testkit.Plugin(tt, "PLAYSCA")
	file, _ := animation(0, 14, []byte{1, 2, 3})
	for _, c := range []struct {
		name   string
		edit   func([]byte) []byte
		reason int
		text   string
	}{
		{"short signature", func(f []byte) []byte { return f[:2] }, testkit.ReasonNotMine, ""},
		{"foreign", func(f []byte) []byte { f[0] = 'Z'; return f }, testkit.ReasonNotMine, ""},
		{"short header", func(f []byte) []byte { return f[:13] }, testkit.ReasonError, "Incomplete or invalid SCA file."},
		{"unknown version", func(f []byte) []byte { f[3] = 2; return f }, testkit.ReasonError, "Unsupported SCA format."},
		{"unknown type", func(f []byte) []byte { f[11] = 2; return f }, testkit.ReasonError, "Unsupported SCA format."},
		{"zero frames", func(f []byte) []byte { f[9] = 0; return f }, testkit.ReasonError, "Incomplete or invalid SCA file."},
		{"payload in header", func(f []byte) []byte { f[12] = 13; return f }, testkit.ReasonError, "Incomplete or invalid SCA file."},
		{"truncated frame", func(f []byte) []byte { return f[:len(f)-1] }, testkit.ReasonError, "Incomplete or invalid SCA file."},
		{"frame count overflow", func(f []byte) []byte {
			binary.LittleEndian.PutUint16(f[9:], 0xFFFF)
			return f
		}, testkit.ReasonError, "Incomplete or invalid SCA file."},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", c.edit(bytes.Clone(file)), "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", plugin)
			require.NoError(tt, h.Run(12))
			require.Equal(tt, c.reason, h.Reason)
			require.Equal(tt, c.text, h.ErrorText)
			require.Empty(tt, h.Broken)
		})
	}
	tt.Run("read error", func(tt *testing.T) {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", plugin)
		h.ReadFails = 1
		require.NoError(tt, h.Run(30))
		require.Equal(tt, testkit.ReasonError, h.Reason)
		require.False(tt, h.M.SecondScreen)
		require.Empty(tt, h.Broken)
	})
}

// The real corpus is optional. The kit tests above run without the workspace's sample collection.
func TestKitScaCorpus(tt *testing.T) {
	dir := os.Getenv("PLUGINS_SCA")
	if dir == "" {
		tt.Skip("set PLUGINS_SCA to the directory of ZX-Art SCA samples")
	}
	files, err := filepath.Glob(filepath.Join(dir, "*.sca"))
	require.NoError(tt, err)
	require.NotEmpty(tt, files)
	plugin := testkit.Plugin(tt, "PLAYSCA")
	for _, path := range files {
		tt.Run(filepath.Base(path), func(tt *testing.T) {
			file, err := os.ReadFile(path)
			require.NoError(tt, err)
			require.GreaterOrEqual(tt, len(file), 14)
			require.Zero(tt, file[11], "the corpus files contain SCR frames")
			count := int(binary.LittleEndian.Uint16(file[9:]))
			offset := int(binary.LittleEndian.Uint16(file[12:]))
			require.Positive(tt, count)
			require.GreaterOrEqual(tt, len(file), offset+count*(screenSize+1))
			delays := file[offset : offset+count]
			var screens [][]byte
			for screen := range count {
				at := offset + count + screen*screenSize
				screens = append(screens, file[at:at+screenSize])
			}
			h := testkit.Start(tt, testkit.Spectrum128, false, "PIC.SCA", file, "SYS/QC/PLUGINS/MENU.INI", []byte("PLAYSCA:sca\r\n"), "SYS/QC/PLUGINS/PLAYSCA", plugin)
			watch(tt, h, screens, delays, count+1, 'x')
			require.Equal(tt, testkit.ReasonEnd, h.Reason)
		})
	}
}
