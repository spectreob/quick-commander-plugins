// The PlayGS plugin in QC: MOD and WAV on a General Sound (the kit's testkit.GS, its firmware's commands).
package playgs

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"strings"
	"testing"

	"qc/plugins/testkit"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// mod is a 4-channel module made here of n bytes (1084 at least): its name, 31 samples' headers (the first's length
// the rest), one position, the mark at 1080, a pattern and the sample's bytes (any: the card's player alone reads
// them).
func mod(name, mark string, n int) []byte {
	b := make([]byte, n)
	copy(b, name)
	words := (n - 1084 - 1024) / 2
	b[20+22], b[20+23], b[20+25] = byte(words>>8), byte(words), 64
	b[950] = 1
	copy(b[1080:], mark)
	for i := 1084; i < n; i++ {
		b[i] = byte(i*7 + i>>8)
	}
	return b
}

// plugin is PlayGS and its rule.
func plugin(tt *testing.T) []any {
	return []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYGS:mod,wav\r\n"), "SYS/QC/PLUGINS/PLAYGS", testkit.Plugin(tt, "PLAYGS")}
}

// run runs the plugin on file (SONG.MOD; a RIFF's: SONG.WAV) on machine c with the card gs (nil: none), key given
// once the music plays (0: none), at most frames frames.
func run(tt *testing.T, c testkit.Clone, gs *testkit.GS, file []byte, key byte, frames int) *testkit.Host {
	tt.Helper()
	name := "SONG.MOD"
	if bytes.HasPrefix(file, []byte("RIFF")) {
		name = "SONG.WAV"
	}
	h := testkit.Start(tt, c, false, name, file, plugin(tt)...)
	h.M.GS = gs
	pressed := false
	h.OnFrame = func(h *testkit.Host) {
		if key != 0 && !pressed && gs != nil && gs.Playing {
			h.Key(key)
			pressed = true
		}
	}
	require.NoError(tt, h.Run(frames))
	return h
}

// A module goes to the card whole (the window, then FnRead's 16K: a file of 16K and of 48K their reads' end at
// ErrEnd) and plays (#23, #20, #F3, #30, #D1, #D2, #31); line 22 its format and name, line 23 the card; x stops it (#32)
// and goes back to QC. On a Spectrum 128 and a Pentagon 512. (#F3 first: no module, no sample left of an earlier.)
func TestKitGs(tt *testing.T) {
	for _, c := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
		for _, n := range []int{2000, 16384, 40000, 49152} {
			file := mod("Made by the tests", "M.K.", n)
			gs := testkit.NewGS()
			var line22, line23 string
			h := testkit.Start(tt, c, false, "SONG.MOD", file, plugin(tt)...)
			h.M.GS = gs
			h.OnFrame = func(h *testkit.Host) {
				if gs.Playing && line22 == "" {
					line22, line23 = strings.TrimRight(h.Screen()[22], " "), h.Screen()[23]
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(500), "%s %d", c.Name, n)
			assert.Equal(tt, testkit.ReasonEnd, h.Reason, "%s %d", c.Name, n)
			assert.True(tt, bytes.Equal(file, gs.Module), "%s %d: the module the file (%d bytes sent)", c.Name, n,
				len(gs.Module))
			assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32}, gs.Commands, "%s %d", c.Name, n)
			assert.False(tt, gs.Playing, "%s %d: stopped", c.Name, n)
			assert.Equal(tt, "MOD   : Made by the tests", line22, "%s %d", c.Name, n)
			assert.Regexp(tt, `^General Sound +$`, line23, "%s %d", c.Name, n)
			assert.Empty(tt, h.Broken, "%s %d", c.Name, n)
		}
	}
}

// The marks of 4 channels the card's player takes (M.K., M!K!, FLT4, 4CHN) play; others (8 channels, a 15 samples'
// module), a file too short for a mark and no card are QC's (plugin.ReasonNotMine; the card not asked); with no name,
// the file's.
func TestKitGsMine(tt *testing.T) {
	for _, mark := range []string{"M.K.", "M!K!", "FLT4", "4CHN"} {
		gs := testkit.NewGS()
		h := run(tt, testkit.Spectrum128, gs, mod("", mark, 3000), 'x', 500)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, mark)
		assert.True(tt, gs.Loaded, mark)
		assert.Equal(tt, "MOD   : SONG.MOD", h.Screen()[22][:16], mark)
	}
	for _, c := range []struct {
		name string
		file []byte
		gs   *testkit.GS
	}{
		{"2CHN", mod("x", "2CHN", 3000), testkit.NewGS()},
		{"6CHN", mod("x", "6CHN", 3000), testkit.NewGS()},
		{"8CHN", mod("x", "8CHN", 3000), testkit.NewGS()},
		{"15 samples", mod("x", "\x00\x00\x00\x00", 3000), testkit.NewGS()},
		{"short", mod("x", "M.K.", 1084)[:1083], testkit.NewGS()},
		{"no card", mod("x", "M.K.", 3000), nil},
	} {
		h := run(tt, testkit.Spectrum128, c.gs, c.file, 0, 500)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.name)
		assert.Empty(tt, h.Broken, c.name)
		if c.gs != nil {
			assert.Empty(tt, c.gs.Commands, c.name)
		}
	}
}

// No card: its ports read #FF, a Spectrum 128's floating bus (the screen's bytes while it is drawn, #FF in the
// border) or any bytes at all (a bus with nothing behind it); a card whose pages (#23) or memory (#20) no GS gives.
// QC's file (plugin.ReasonNotMine); with no card not a byte written to #BB or #B3 (a DivMMC decoding its ports in part
// may take them for its own): its state's command bit must stay 0 a whole frame first, as QC finds the mouse.
func TestKitGsNoCard(tt *testing.T) {
	floating := func(h *testkit.Host) func(port uint16) byte {
		return func(port uint16) byte {
			f := h.M.Ticks % 70908
			if f < 14361 || f >= 14361+192*228 || (f-14361)%228 >= 128 {
				return 0xFF
			}
			line, col := int((f-14361)/228), int((f-14361)%228/4)
			if (f-14361)%8 < 4 {
				return h.M.Peek(uint16(0x4000 | (line&0xC0)<<5 | (line&7)<<8 | (line&0x38)<<2 | col))
			}
			return h.M.Peek(uint16(0x5800 + line/8*32 + col))
		}
	}
	random := func(h *testkit.Host) func(port uint16) byte {
		x := uint32(1)
		return func(port uint16) byte {
			x = x*1103515245 + 12345
			return byte(x >> 16)
		}
	}
	for _, c := range []struct {
		name string
		bus  func(h *testkit.Host) func(port uint16) byte
	}{{"#FF", nil}, {"floating", floating}, {"random", random}} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("x", "M.K.", 20000), plugin(tt)...)
		if c.bus != nil {
			in := c.bus(h)
			h.M.In = func(port uint16) byte {
				if p := port & 0xFF; p == 0xBB || p == 0xB3 {
					return in(port)
				}
				return 0xFF
			}
		}
		out := h.M.OnOut
		var written []uint16
		h.M.OnOut = func(port uint16, v byte) {
			if p := port & 0xFF; p == 0xBB || p == 0xB3 {
				written = append(written, port)
			}
			out(port, v)
		}
		require.NoError(tt, h.Run(500))
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.name)
		assert.Empty(tt, written, "%s: GS's ports written", c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
	for _, c := range []struct {
		name         string
		pages        byte
		total        int
		wantCommands []byte
	}{{"no pages", 0, 112 * 1024, []byte{0x23}}, {"200 pages", 200, 112 * 1024, []byte{0x23}},
		{"memory over its pages", 3, 256 * 1024, []byte{0x23, 0x20}}} {
		gs := testkit.NewGS()
		gs.Pages, gs.Total = c.pages, c.total
		h := run(tt, testkit.Spectrum128, gs, mod("x", "M.K.", 3000), 0, 500)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.name)
		assert.Equal(tt, c.wantCommands, gs.Commands, c.name)
	}
}

// A card whose data bit is set from the start and #B3's read keeps it till a command (Unreal Speccy's BASS) plays:
// the quiet frame looks at the command bit only.
func TestKitGsHeld(tt *testing.T) {
	gs := testkit.NewGS()
	gs.Held = true
	h := run(tt, testkit.Spectrum128, gs, mod("x", "M.K.", 3000), 'x', 500)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32}, gs.Commands)
	assert.Empty(tt, h.Broken)
}

// A module over the card's memory (#20) is refused, its text on line 23; nothing loaded.
func TestKitGsBig(tt *testing.T) {
	gs := testkit.NewGS()
	gs.Total = 70000
	h := run(tt, testkit.Spectrum128, gs, mod("Big", "M.K.", 70001), 0, 500)
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Equal(tt, "Too big for GS's memory", h.ErrorText)
	assert.Equal(tt, []byte{0x23, 0x20}, gs.Commands)
	gs = testkit.NewGS()
	gs.Total = 70000
	h = run(tt, testkit.Spectrum128, gs, mod("Big", "M.K.", 70000), 'x', 500)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "as big as the memory")
	assert.True(tt, gs.Loaded)
}

// A NeoGS with its SD card on (the tag NSD): the card is turned off (#F3) and the module plays at once. Then QC looks
// for the drivers again; with no installer kept it is to be started again. The next file of a chain goes first, an error
// is told before the drivers' search. A module on that card is not played, and the board gets nothing.
func TestKitGsCardOn(tt *testing.T) {
	const rescan, external = 1, 3 // TagRescan, TagPanelExternal
	const rescanReason, replace = 13, 0x80
	started := []byte{0xF3, 0x23, 0x23, 0x20}
	song, big := mod("Card", "M.K.", 3000), mod("Big", "M.K.", 120_000)
	for _, c := range []struct {
		name         string
		state, panel byte
		file         []byte
		key          byte
		reason       int
		prompt, text string
	}{
		{"played", rescan, 1, song, 'x', rescanReason | replace, "", ""},
		{"played, an older host", rescan, 0, song, 'x', rescanReason, "", ""},
		{"the next file", rescan, 1, song, 13, testkit.ReasonNext, "", ""},
		{"too big", rescan, 1, big, 0, rescanReason | replace, "Too big for GS's memory", ""},
		{"no installer kept", 0, 1, song, 'x', testkit.ReasonError, "", "Restart QC to see the change."},
		{"no installer kept, too big", 0, 1, big, 0, testkit.ReasonError, "", "Too big for GS's memory"},
		{"on the card", rescan, external, song, 0, testkit.ReasonError, "", "Copy it from NS1 first."},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			gs := testkit.NewGS()
			h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", c.file, plugin(tt)...)
			h.M.GS, h.Tag, h.TagState, h.TagPanel = gs, "NSD", c.state, c.panel
			pressed := false
			h.OnFrame = func(h *testkit.Host) {
				if gs.Playing && !pressed {
					h.Key(c.key)
					pressed = true
				}
			}
			require.NoError(tt, h.Run(2000))
			assert.Equal(tt, c.reason, h.Reason)
			assert.Empty(tt, h.Broken)
			if c.prompt != "" {
				assert.Equal(tt, c.prompt, strings.TrimRight(h.Screen()[23], " "))
			}
			if c.text != "" {
				assert.Equal(tt, c.text, h.ErrorText)
			}
			if c.panel == external {
				assert.Empty(tt, gs.Commands)
				return
			}
			require.GreaterOrEqual(tt, len(gs.Commands), len(started))
			assert.Equal(tt, started, gs.Commands[:len(started)])
			assert.Equal(tt, c.key != 0, gs.Loaded)
			assert.False(tt, gs.Playing)
		})
	}
}

// A module on a hard disk in the external slot can play while the NeoGS SD adapter is active.
func TestB8PlayGSFixedStorage(tt *testing.T) {
	const rescan, storage, fixed, external = 1, 2, 4, 3
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", mod("Disk", "M.K.", 3000), plugin(tt)...)
	h.M.GS, h.Tag, h.TagState, h.TagPanel = gs, "NSD", rescan|storage|fixed, external
	h.OnFrame = func(h *testkit.Host) {
		if gs.Playing {
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	require.Contains(tt, gs.Commands, byte(0x31), h.ErrorText)
}

// The board stays silent after #F3 (a card its firmware does not start with): told within two seconds.
func TestKitGsCardOnSilent(tt *testing.T) {
	h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", mod("Card", "M.K.", 3000), plugin(tt)...)
	h.Tag, h.TagState, h.TagPanel = "NSD", 1, 1
	require.NoError(tt, h.Run(100))
	assert.Equal(tt, "General Sound doesn't answer", strings.TrimRight(h.Screen()[23], " "))
	assert.Equal(tt, 13|0x80, h.Reason)
}

// p (or the mouse's right button) the pause (#32, line 23 "Pause"), again on (#33); Enter or 0 the next file
// (plugin.ReasonNext, the music stopped).
func TestKitGsKeys(tt *testing.T) {
	for _, pause := range []byte{'p', testkit.KeyMouse | 1} {
		gs := testkit.NewGS()
		h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", mod("Keys", "M.K.", 3000), plugin(tt)...)
		h.M.GS = gs
		step := 0
		var paused string
		h.OnFrame = func(h *testkit.Host) {
			if !gs.Playing && step == 0 {
				return
			}
			step++
			switch step {
			case 1:
				h.Key(pause)
			case 3:
				paused = h.Screen()[23]
				assert.False(tt, gs.Playing, "the pause")
				h.Key(pause)
			case 5:
				assert.True(tt, gs.Playing, "on again")
				h.Key(13)
			}
		}
		require.NoError(tt, h.Run(500))
		assert.Equal(tt, testkit.ReasonNext, h.Reason)
		assert.Contains(tt, paused, "Pause")
		assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32, 0x33, 0x32}, gs.Commands)
	}
	gs := testkit.NewGS()
	h := run(tt, testkit.Spectrum128, gs, mod("Keys", "M.K.", 3000), '0', 500)
	assert.Equal(tt, testkit.ReasonNext, h.Reason, "0")
	assert.False(tt, gs.Playing)
}

// The players' keys the plugin has no use for (f, l, c, 5, 8, Space, Caps Shift's 5 and 8) leave the music playing,
// in a load too; b plays it from the beginning, the pause over (a module #32, #31; a sound #3A, #40, #39); a capital
// letter (Caps Shift) as its small one.
func TestKitGsSharedKeys(tt *testing.T) {
	others := []byte{'f', 'l', 'c', '5', '8', ' ', 8, 9}
	for _, c := range []struct {
		name string
		file []byte
		want []byte
	}{
		{"MOD", mod("Keys", "M.K.", 3000), []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32, 0x32, 0x31, 0x32, 0x31,
			0x32}},
		{"WAV", wav(11025, 1, 8, noise(3000), 0), []byte{0x23, 0x20, 0xF3, 0x38, 0xD1, 0xD2, 0x40, 0x39, 0x3A, 0x3A,
			0x40, 0x39, 0x3A, 0x40, 0x39, 0x3A}},
	} {
		gs := testkit.NewGS()
		name := "SONG.MOD"
		if c.name == "WAV" {
			name = "SONG.WAV"
		}
		h := testkit.Start(tt, testkit.Spectrum128, false, name, c.file, plugin(tt)...)
		h.M.GS = gs
		step := 0
		var paused, again string
		h.OnFrame = func(h *testkit.Host) {
			if !gs.Playing && step == 0 {
				return
			}
			step++
			switch {
			case step <= len(others):
				assert.True(tt, gs.Playing, "%s: %q", c.name, others[step-1])
				h.Key(others[step-1])
			case step == 10:
				assert.True(tt, gs.Playing, "%s: %q", c.name, others[len(others)-1])
				h.Key('P')
			case step == 12:
				paused = h.Screen()[23]
				h.Key('B')
			case step == 14:
				again = h.Screen()[23]
				assert.True(tt, gs.Playing, "%s: B", c.name)
				h.Key('b')
			case step == 16:
				assert.True(tt, gs.Playing, "%s: b", c.name)
				h.Key('X')
			}
		}
		require.NoError(tt, h.Run(500), c.name)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		assert.Contains(tt, paused, "Pause", c.name)
		assert.NotContains(tt, again, "Pause", "%s: b the pause over", c.name)
		assert.Equal(tt, c.want, gs.Commands, c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
	file := mod("Long", "M.K.", 100000)
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
	h.M.GS = gs
	h.OnFrame = func(h *testkit.Host) {
		switch {
		case h.M.Frame == 3:
			h.Key('f')
		case h.M.Frame == 4:
			h.Key('p')
		case h.M.Frame == 5:
			h.Key('B')
		case gs.Playing:
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(2000))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "the load")
	assert.True(tt, bytes.Equal(file, gs.Module), "the load: the module whole (%d bytes sent)", len(gs.Module))
	assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32}, gs.Commands, "the load")
}

// A card slow to take its commands (their bit seen a few reads of the state) plays the same.
func TestKitGsLag(tt *testing.T) {
	file := mod("Slow", "M.K.", 20000)
	gs := testkit.NewGS()
	gs.Lag = 5
	h := run(tt, testkit.Spectrum128, gs, file, 'x', 500)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.True(tt, bytes.Equal(file, gs.Module))
}

// The medium failing past the window: QC's text (ValError none), the card out of its loading (#F3).
func TestKitGsReadFails(tt *testing.T) {
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Fails", "M.K.", 40000), plugin(tt)...)
	h.M.GS = gs
	h.ReadFails = 1
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Empty(tt, h.ErrorText)
	assert.Equal(tt, byte(0xF3), gs.Commands[len(gs.Commands)-1])
	assert.False(tt, gs.Loaded)
}

// wav is a WAV file of a PCM sound: rate, channels, bits, the data's bytes; extra chunks before fmt (an odd one
// padded); size the data chunk's size (0: its bytes').
func wav(rate, channels, bits int, data []byte, size int, extra ...[]byte) []byte {
	b := []byte("RIFF\x00\x00\x00\x00WAVE")
	for _, e := range extra {
		b = append(b, "LIST"...)
		b = binary.LittleEndian.AppendUint32(b, uint32(len(e)))
		b = append(b, e...)
		if len(e)%2 == 1 {
			b = append(b, 0)
		}
	}
	block := channels * bits / 8
	b = append(b, "fmt "...)
	b = binary.LittleEndian.AppendUint32(b, 16)
	b = binary.LittleEndian.AppendUint16(b, 1)
	b = binary.LittleEndian.AppendUint16(b, uint16(channels))
	b = binary.LittleEndian.AppendUint32(b, uint32(rate))
	b = binary.LittleEndian.AppendUint32(b, uint32(rate*block))
	b = binary.LittleEndian.AppendUint16(b, uint16(block))
	b = binary.LittleEndian.AppendUint16(b, uint16(bits))
	b = append(b, "data"...)
	if size == 0 {
		size = len(data)
	}
	b = binary.LittleEndian.AppendUint32(b, uint32(size))
	b = append(b, data...)
	binary.LittleEndian.PutUint32(b[4:], uint32(len(b)-8))
	return b
}

// noise is n bytes of a sound.
func noise(n int) []byte {
	b := make([]byte, n)
	for i := range b {
		b[i] = byte(i*13 + i>>7)
	}
	return b
}

// sample is what the card gets of a sound's data: its channels' high bytes (16 bits: their sign flipped), their mean
// (rounded down), every step-th frame.
func sample(data []byte, channels, bits, step int) []byte {
	var s []byte
	block := channels * bits / 8
	for i := bits/8 - 1; i < len(data); i += block * step {
		sum := 0
		for c := 0; c < channels; c++ {
			v := data[i+c*bits/8]
			if bits == 16 {
				v ^= 0x80
			}
			sum += int(v)
		}
		s = append(s, byte(sum/channels))
	}
	return s
}

// rightOnly is a stereo sound of n bytes, its left channel silent, its right a noise.
func rightOnly(bits, n int) []byte {
	b := noise(n)
	for i := 0; i < n; i += 2 * bits / 8 {
		b[i] = 0x80
		if bits == 16 {
			b[i], b[i+1] = 0, 0
		}
	}
	return b
}

// A WAV goes to the card as a sample (#F3, #38, #D1, its bytes, #D2), its note by the rate (#40: 60 is 16 574 Hz, a
// semitone a step) and plays (#39); x stops it (#3A). 8 and 16 bits, mono and stereo (the channels' mean: a right
// channel alone heard; 16 bits with the data at 2 mod 4, a frame across each 16K's end), past the window (FnRead), a
// chunk of an odd length before fmt; its data chunk longer than the file: the file's. On a Spectrum 128 and a Pentagon 512.
func TestKitGsWave(tt *testing.T) {
	for _, c := range []struct {
		name                 string
		rate, channels, bits int
		data                 []byte
		size, total, step    int
		note                 byte
		extra                [][]byte
	}{
		{"8 bits mono 11025", 11025, 1, 8, noise(3000), 0, 0, 1, 53, nil},
		{"8 bits mono 22050", 22050, 1, 8, noise(3000), 0, 0, 1, 65, [][]byte{[]byte("odd")}},
		{"16 bits stereo 44100", 44100, 2, 16, noise(120000), 0, 0, 1, 77, nil},
		{"16 bits mono 8000", 8000, 1, 16, noise(40000), 0, 0, 1, 47, nil},
		{"8 bits stereo 15625", 15625, 2, 8, noise(50000), 0, 0, 1, 59, nil},
		{"8 bits stereo, the right alone", 22050, 2, 8, rightOnly(8, 40000), 0, 0, 1, 65, nil},
		{"16 bits stereo, the right alone", 22050, 2, 16, rightOnly(16, 80000), 0, 0, 1, 65, nil},
		{"16 bits stereo, frames across the windows", 44100, 2, 16, noise(120000), 0, 0, 1, 77, [][]byte{[]byte("ab")}},
		{"cut", 11025, 1, 8, noise(30000), 50000, 0, 1, 53, nil},
		{"low", 300, 1, 8, noise(100), 0, 0, 1, 0, nil},
		{"high", 65000, 1, 8, noise(100), 0, 0, 1, 84, nil},
	} {
		for _, m := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
			gs := testkit.NewGS()
			if c.total != 0 {
				gs.Total = c.total
			}
			var line22 string
			h := testkit.Start(tt, m, false, "SONG.WAV", wav(c.rate, c.channels, c.bits, c.data, c.size, c.extra...),
				plugin(tt)...)
			h.M.GS = gs
			h.OnFrame = func(h *testkit.Host) {
				if gs.Playing && line22 == "" {
					line22 = strings.TrimRight(h.Screen()[22], " ")
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(3000), "%s %s", c.name, m.Name)
			assert.Equal(tt, testkit.ReasonEnd, h.Reason, "%s %s", c.name, m.Name)
			assert.True(tt, gs.Sample, "%s %s", c.name, m.Name)
			want := sample(c.data, c.channels, c.bits, c.step)
			assert.True(tt, bytes.Equal(want, gs.Module), "%s %s: the sample (%d bytes, %d sent)", c.name, m.Name,
				len(want), len(gs.Module))
			assert.Equal(tt, c.note, gs.Note, "%s %s: the note", c.name, m.Name)
			assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x38, 0xD1, 0xD2, 0x40, 0x39, 0x3A}, gs.Commands, "%s %s",
				c.name, m.Name)
			assert.False(tt, gs.Playing, "%s %s: stopped", c.name, m.Name)
			assert.Equal(tt, "WAV   : SONG.WAV", line22, "%s %s", c.name, m.Name)
			assert.Empty(tt, h.Broken, "%s %s", c.name, m.Name)
		}
	}
}

// Unsupported WAVs fall through to QC. Samples that exceed the card's memory after conversion to 8-bit mono
// are rejected before transfer.
func TestKitGsWaveNot(tt *testing.T) {
	bad := func(at int, v byte) []byte {
		b := wav(11025, 1, 8, noise(100), 0)
		b[at] = v
		return b
	}
	dataFirst := append([]byte("RIFF\x00\x00\x00\x00WAVEdata\x04\x00\x00\x00abcd"), wav(11025, 1, 8, noise(100), 0)[12:]...)
	for _, c := range []struct {
		name string
		file []byte
	}{
		{"not PCM", bad(20, 3)},
		{"24 bits", bad(34, 24)},
		{"3 channels", bad(22, 3)},
		{"no channels", bad(22, 0)},
		{"rate past 65535", bad(26, 1)},
		{"rate 0", wav(0, 1, 8, noise(100), 0)},
		{"data first", dataFirst},
		{"no data in the window", wav(11025, 1, 8, noise(100), 0, make([]byte, 0x4000))},
		{"no data", wav(11025, 1, 8, nil, 0)},
		{"not WAVE", bad(8, 'X')},
	} {
		gs := testkit.NewGS()
		h := run(tt, testkit.Spectrum128, gs, c.file, 0, 500)
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason, c.name)
		assert.Empty(tt, gs.Commands, c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
	for _, c := range []struct {
		name                 string
		channels, bits, size int
	}{
		{"8 bits mono", 1, 8, 112*1024 + 1},
		{"16 bits stereo", 2, 16, 4 * (112*1024 + 1)},
	} {
		gs := testkit.NewGS()
		h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.WAV", wav(44100, c.channels, c.bits, noise(c.size), 0),
			plugin(tt)...)
		h.M.GS = gs
		require.NoError(tt, h.Run(100), c.name)
		assert.Equal(tt, testkit.ReasonError, h.Reason, c.name)
		assert.Equal(tt, "Too big for GS's memory", h.ErrorText, c.name)
		assert.Equal(tt, []byte{0x23, 0x20}, gs.Commands, c.name)
		assert.Less(tt, h.M.Frame, 5, "%s: at once", c.name)
	}
	gs := testkit.NewGS()
	h := run(tt, testkit.Spectrum128, gs, wav(44100, 2, 16, noise(4*112*1024), 0), 'x', 3000)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "as big as the memory")
	assert.Len(tt, gs.Module, 112*1024)
}

// A WAV's pause: p stops it (#3A), again plays it from its start (#39).
func TestKitGsWavePause(tt *testing.T) {
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.WAV", wav(11025, 1, 8, noise(3000), 0), plugin(tt)...)
	h.M.GS = gs
	step := 0
	h.OnFrame = func(h *testkit.Host) {
		if !gs.Playing && step == 0 {
			return
		}
		step++
		switch step {
		case 1:
			h.Key('p')
		case 3:
			assert.False(tt, gs.Playing, "the pause")
			h.Key('p')
		case 5:
			assert.True(tt, gs.Playing, "again")
			h.Key(13)
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonNext, h.Reason)
	assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x38, 0xD1, 0xD2, 0x40, 0x39, 0x3A, 0x39, 0x3A}, gs.Commands)
}

// Peaks from the converted stereo frames, including a partial tenth and a file window crossing; at the time mark's end
// (shown a frame) the sound again from its start (the looping on: #3A, #39), the mark at its start again.
func TestKitGsWaveView(tt *testing.T) {
	const samplesPerTenth = 1657 // note 60
	levels := []byte{4, 9, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12}
	samples := (len(levels)-1)*samplesPerTenth + 20
	data := make([]byte, samples*4)
	for i, level := range levels {
		at := (min((i+1)*samplesPerTenth, samples)-1)*4 + 1
		data[at], data[at+2] = 255-level*8, 255-level*8
	}
	data[samplesPerTenth*4-3], data[samplesPerTenth*4-1] = 64, 0 // 32 after mixing
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.WAV", wav(16574, 2, 16, data, 0, []byte("ab")),
		plugin(tt)...)
	h.M.GS = gs
	mark := testkit.Sym(tt, "playgs.sym", "gs.waveMark")
	savedPosition := []byte{1, 2, 3, 4, 5, 6}
	h.M.Load(positionLine, savedPosition)
	h.M.Poke(0x579A, 0xE7)
	var started, ended int
	var paused byte
	var played bool
	h.OnFrame = func(h *testkit.Host) {
		plays := bytes.Count(gs.Commands, []byte{0x39})
		if plays == 0 {
			return
		}
		if plays == 1 {
			if started == 0 {
				started = h.M.Frame
				assert.Equal(tt, byte(1), h.M.Peek(mark))
			}
			switch h.M.Frame - started {
			case 7:
				assert.Equal(tt, uint16(0x0F), analyzerBand(h, 22))
				assert.Zero(tt, analyzerBand(h, 21))
			case 12:
				assert.Equal(tt, uint16(0x1FF), analyzerBand(h, 22))
				assert.Equal(tt, uint16(0x0F), analyzerBand(h, 21))
				paused = h.M.Peek(mark)
				h.Key('p')
			case 18:
				assert.False(tt, gs.Playing)
				assert.Equal(tt, paused, h.M.Peek(mark))
				assert.Equal(tt, uint16(0x1FF), analyzerBand(h, 22))
				h.Key('p')
			}
			return
		}
		if !played {
			played = true
			started = h.M.Frame
			assert.Equal(tt, byte(1), h.M.Peek(mark))
			assert.Zero(tt, analyzerBand(h, 22))
		}
		if ended == 0 && h.M.Peek(mark) == 41 {
			ended = h.M.Frame
			assert.InDelta(tt, 66, ended-started, 1, "the partial tenth counts towards the end")
			for i, level := range levels {
				assert.Equal(tt, uint16(1<<level)-1, analyzerBand(h, 23-len(levels)+i), "tenth %d", i)
			}
		}
		if ended != 0 && h.M.Frame == ended {
			assert.Equal(tt, 2, plays, "the mark at the end a frame")
		}
		if ended != 0 && h.M.Frame == ended+1 {
			assert.Equal(tt, 3, plays, "then again from the start")
		}
		if ended != 0 && h.M.Frame == ended+6 {
			assert.Equal(tt, 3, plays)
			assert.True(tt, gs.Playing)
			assert.Less(tt, h.M.Peek(mark), byte(41), "the mark from the start")
			assert.NotContains(tt, gs.Commands, byte(0x60))
			assert.Equal(tt, -1, h.Reason)
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(1000))
	assert.NotZero(tt, ended)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, savedPosition, h.M.Bytes(positionLine, 6))
	assert.Equal(tt, byte(0xE7), h.M.Peek(0x579A))
}

// A WAV's end with the looping off (QC's l): the sound stopped (#3A) and the next file, at the time mark's end (shown
// a frame), the screen's position line given back. On a Spectrum 128 and a Pentagon 512.
func TestKitGsWaveEndNext(tt *testing.T) {
	for _, m := range []testkit.Clone{testkit.Spectrum128, testkit.Pentagon512} {
		gs := testkit.NewGS()
		h := testkit.Start(tt, m, false, "SONG.WAV", wav(11025, 1, 8, noise(3000), 0), plugin(tt)...)
		h.M.GS = gs
		h.Music = testkit.MusicNoLoop
		mark := testkit.Sym(tt, "playgs.sym", "gs.waveMark")
		savedPosition := []byte{1, 2, 3, 4, 5, 6}
		h.M.Load(positionLine, savedPosition)
		var started, ended int
		h.OnFrame = func(h *testkit.Host) {
			if started == 0 && gs.Playing {
				started = h.M.Frame
			}
			if ended == 0 && h.M.Peek(mark) == 41 {
				ended = h.M.Frame
			}
		}
		require.NoError(tt, h.Run(500), m.Name)
		assert.Equal(tt, testkit.ReasonNext, h.Reason, m.Name)
		assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x38, 0xD1, 0xD2, 0x40, 0x39, 0x3A}, gs.Commands, m.Name)
		assert.False(tt, gs.Playing, m.Name)
		require.NotZero(tt, ended, m.Name)
		// 3000 samples at note 53's 1104.8 a second (11 048 a tenth: rounded): 0.27 s, 14 frames
		assert.InDelta(tt, 14, ended-started, 1, m.Name)
		assert.Equal(tt, savedPosition, h.M.Bytes(positionLine, 6), m.Name)
		assert.Empty(tt, h.Broken, m.Name)
	}
}

func TestKitGsShortenedWave(tt *testing.T) {
	for _, c := range []struct {
		name        string
		channels    int
		bits        int
		sentSamples int
	}{{"mono", 1, 8, 0x4000 - 54}, {"crossing stereo frame", 2, 16, (0x4000 - 54) / 4}} {
		tt.Run(c.name, func(tt *testing.T) {
			gs := testkit.NewGS()
			file := wav(16574, c.channels, c.bits, noise(0x6000), 0, []byte("ab"))
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.WAV", file, plugin(tt)...)
			h.M.GS = gs
			h.File = h.File[:0x4000] // the next read reaches the medium's end
			total := testkit.Sym(tt, "playgs.sym", "gs.total")
			h.OnFrame = func(h *testkit.Host) {
				if gs.Playing {
					size := h.M.Bytes(total, 3)
					assert.Equal(tt, c.sentSamples, int(size[0])|int(size[1])<<8|int(size[2])<<16)
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(500))
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Len(tt, gs.Module, c.sentSamples)
		})
	}
}

func TestKitGsWaveTableFull(tt *testing.T) {
	first := testkit.Sym(tt, "playgs.sym", "gs.WaveLevels")
	limit := testkit.Sym(tt, "playgs.sym", "gs.WaveWindow")
	const samplesPerTenth = 52 // note 0
	for _, extra := range []int{0, 1} {
		tt.Run(fmt.Sprint(extra), func(tt *testing.T) {
			gs := testkit.NewGS()
			gs.Pages, gs.Total = 127, 4*1024*1024 // a NeoGS of 4M: its pages too (the probe's check)
			count := int(limit-first)*2*samplesPerTenth + extra
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.WAV",
				wav(1, 1, 8, bytes.Repeat([]byte{0xFF}, count), 0), plugin(tt)...)
			h.M.GS = gs
			mark := testkit.Sym(tt, "playgs.sym", "gs.waveMark")
			shown := testkit.Sym(tt, "playgs.sym", "gs.analyzerShown")
			h.OnFrame = func(h *testkit.Host) {
				if gs.Playing {
					assert.Equal(tt, byte(1), h.M.Peek(mark))
					assert.Equal(tt, byte(1-extra), h.M.Peek(shown), "only a longer stream drops the tape")
					assert.Equal(tt, byte(0xFF), h.M.Peek(limit-1), "last pair of peaks")
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(2500))
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Len(tt, gs.Module, count)
			assert.Empty(tt, h.Broken)
		})
	}
}

// Check the progress text at the right of line 23. Loading rises from 0% as the card accepts each 16K;
// Preparing appears after the final byte until the firmware finishes. Check modules and mono and stereo WAVs,
// including sample frames that cross windows.
func TestKitGsProgress(tt *testing.T) {
	for _, c := range []struct {
		name          string
		file          []byte
		first, stride int // the first byte sent's place in the file, the step
		sends         int
	}{
		{"MOD", mod("Progress", "M.K.", 100000), 0, 1, 100000},
		{"WAV 8 bits mono", wav(11025, 1, 8, noise(70000), 0), 44, 1, 70000},
		{"WAV 16 bits stereo", wav(44100, 2, 16, noise(120000), 0), 45, 4, 30000},
		{"WAV 16 bits stereo across", wav(44100, 2, 16, noise(120000), 0, []byte("ab")), 55, 4, 30000},
	} {
		want := []string{"Loading  0%"}
		for end := 0x4000; ; end += 0x4000 {
			sent := (end - c.first + c.stride - 1) / c.stride
			if sent >= c.sends {
				break
			}
			if w := fmt.Sprintf("Loading %2d%%", sent*100/c.sends); w != want[len(want)-1] {
				want = append(want, w)
			}
		}
		want = append(want, "Preparing  ", "           ")
		gs := testkit.NewGS()
		gs.Hold = map[byte]uint64{0xD2: 3500000}
		name := "SONG.MOD"
		if c.stride != 1 || c.first != 0 {
			name = "SONG.WAV"
		}
		h := testkit.Start(tt, testkit.Spectrum128, false, name, c.file, plugin(tt)...)
		h.M.GS = gs
		var seen []string
		h.OnFrame = func(h *testkit.Host) {
			if l := h.Screen()[23]; strings.HasPrefix(l, "General Sound") {
				if w := l[40:51]; len(seen) == 0 || w != seen[len(seen)-1] {
					seen = append(seen, w)
				}
			}
			if gs.Playing {
				h.Key('x')
			}
		}
		require.NoError(tt, h.Run(3000), c.name)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		assert.Equal(tt, want, seen, c.name)
		assert.Greater(tt, len(want), 6, "%s: several windows", c.name)
		assert.Empty(tt, h.Broken, c.name)
	}
}

// After PLAYMD, wait by frames for the firmware to prepare the module. Preparation beyond 20 seconds
// reports an error.
func TestKitGsPrepare(tt *testing.T) {
	gs := testkit.NewGS()
	gs.Prepare = 2 * 3500000
	h := run(tt, testkit.Spectrum128, gs, mod("Big", "M.K.", 3000), 'x', 2000)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "2 s")
	assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32}, gs.Commands)
	gs = testkit.NewGS()
	gs.Prepare = 25 * 3500000
	h = run(tt, testkit.Spectrum128, gs, mod("Big", "M.K.", 3000), 0, 2000)
	assert.Equal(tt, testkit.ReasonError, h.Reason, "25 s")
	assert.Equal(tt, "General Sound doesn't answer", h.ErrorText)
}

// Check for a key after each 16K during transfer and on each frame during preparation. #F3 cancels
// the operation. x returns to QC and Enter advances to the next file.
func TestKitGsLoadStopped(tt *testing.T) {
	for _, c := range []struct {
		key    byte
		reason int
	}{{'x', testkit.ReasonEnd}, {13, testkit.ReasonNext}} {
		gs := testkit.NewGS()
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Long", "M.K.", 100000), plugin(tt)...)
		h.M.GS = gs
		h.OnFrame = func(h *testkit.Host) {
			if h.M.Frame == 3 {
				h.Key(c.key)
			}
		}
		require.NoError(tt, h.Run(500))
		assert.Equal(tt, c.reason, h.Reason, "%c", c.key)
		assert.Equal(tt, byte(0xF3), gs.Commands[len(gs.Commands)-1], "%c", c.key)
		assert.False(tt, gs.Loaded, "%c", c.key)
		assert.Less(tt, len(gs.Module), 40000, "%c: stopped within its 16K", c.key)
	}
	gs := testkit.NewGS()
	gs.Prepare = 25 * 3500000
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Long", "M.K.", 3000), plugin(tt)...)
	h.M.GS = gs
	at := 0
	h.OnFrame = func(h *testkit.Host) {
		if gs.Loaded && at == 0 {
			at = h.M.Frame
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(2000))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "as the card readies it")
	assert.Less(tt, h.M.Frame-at, 50, "at once")
	assert.False(tt, gs.Playing)
}

// A card taken out in a load (its ports #FF; a hung one alike): no wait without an end. No key: "doesn't answer" past
// the frames' wait (20 s); x back to QC at once (the bit's Polls, then a frame's key); Enter the next file, the card's
// #F3 waited for by frames, another key leaving at once.
func TestKitGsDeafLoad(tt *testing.T) {
	for _, c := range []struct {
		name   string
		keys   []byte
		reason int
		within int
	}{{"no key", nil, testkit.ReasonError, 1200}, {"x", []byte{'x'}, testkit.ReasonEnd, 80},
		{"Enter, x", []byte{13, 'x'}, testkit.ReasonNext, 160}} {
		gs := testkit.NewGS()
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Long", "M.K.", 100000), plugin(tt)...)
		h.M.GS = gs
		h.OnFrame = func(h *testkit.Host) {
			switch f := h.M.Frame; {
			case f == 3:
				h.M.GS = nil
			case f >= 5 && (f-5)%100 == 0 && (f-5)/100 < len(c.keys):
				h.Key(c.keys[(f-5)/100])
			}
		}
		require.NoError(tt, h.Run(1500), c.name)
		assert.Equal(tt, c.reason, h.Reason, c.name)
		assert.Less(tt, h.M.Frame, c.within, c.name)
		if c.reason == testkit.ReasonNext {
			assert.GreaterOrEqual(tt, h.M.Frame, 105, "%s: the #F3 waited for till x", c.name)
		}
		if c.reason == testkit.ReasonError {
			assert.Equal(tt, "General Sound doesn't answer", h.ErrorText, c.name)
			assert.Greater(tt, h.M.Frame, 1000, "%s: 20 s waited", c.name)
		}
		assert.Empty(tt, h.Broken, c.name)
	}
}

// A card that stops taking commands as it plays: p (its #32 not taken) changes neither the pause nor line 23, the card
// back, p pauses; x with the stop not taken: "doesn't answer" (#F3 tried), not a quiet end with the music on.
func TestKitGsDeafPlaying(tt *testing.T) {
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Deaf", "M.K.", 3000), plugin(tt)...)
	h.M.GS = gs
	at := 0
	var lost, back string
	h.OnFrame = func(h *testkit.Host) {
		switch {
		case at == 0 && gs.Playing:
			at = h.M.Frame
			h.M.GS = nil
			h.Key('p')
		case at != 0 && h.M.Frame == at+60:
			lost = h.Screen()[23]
			h.M.GS = gs
			h.Key('p')
		case at != 0 && h.M.Frame == at+70:
			back = h.Screen()[23]
			assert.False(tt, gs.Playing, "paused")
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.NotContains(tt, lost, "Pause", "the card out")
	assert.Contains(tt, back, "Pause", "the card back")
	assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32, 0x32}, gs.Commands)

	gs = testkit.NewGS()
	h = testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Deaf", "M.K.", 3000), plugin(tt)...)
	h.M.GS = gs
	h.OnFrame = func(h *testkit.Host) {
		if gs.Playing && h.M.GS != nil {
			h.M.GS = nil
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonError, h.Reason, "x")
	assert.Equal(tt, "General Sound doesn't answer", h.ErrorText, "x")
}

// A card holding the command bit through a long #30 (PI-MUSICA readies the memory) or #D2 (it takes the module): the
// long wait, the file plays.
func TestKitGsHold(tt *testing.T) {
	for _, c := range []byte{0x30, 0xD2} {
		gs := testkit.NewGS()
		gs.Hold = map[byte]uint64{c: 3500000}
		h := run(tt, testkit.Spectrum128, gs, mod("Hold", "M.K.", 3000), 'x', 500)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, "#%02X", c)
		assert.Equal(tt, []byte{0x23, 0x20, 0xF3, 0x30, 0xD1, 0xD2, 0x31, 0x32}, gs.Commands, "#%02X", c)
	}
}

// Enter advances to another file after cancelling the load with #F3. If the card is still preparing
// the first module, wait for #F3 before loading the next one.
func TestKitGsNextAfterStop(tt *testing.T) {
	for _, c := range []struct {
		name    string
		prepare uint64
		size    int
	}{{"in the load", 0, 100000}, {"as the card readies it", 3 * 3500000, 3000}} {
		gs := testkit.NewGS()
		gs.Prepare = c.prepare
		h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("First", "M.K.", c.size), plugin(tt)...)
		h.M.GS = gs
		pressed := false
		h.OnFrame = func(h *testkit.Host) {
			if !pressed && (c.prepare == 0 && h.M.Frame == 3 || c.prepare != 0 && gs.Loaded) {
				h.Key(13)
				pressed = true
			}
		}
		require.NoError(tt, h.Run(1000), c.name)
		assert.Equal(tt, testkit.ReasonNext, h.Reason, c.name)
		gs.Prepare = 0
		next := mod("Next", "M.K.", 2000)
		h = run(tt, testkit.Spectrum128, gs, next, 'x', 500)
		assert.Equal(tt, testkit.ReasonEnd, h.Reason, c.name)
		assert.True(tt, bytes.Equal(next, gs.Module), "%s: the next file loaded", c.name)
	}
}

const positionLine = 0x51BA

func TestKitGsPosition(tt *testing.T) {
	file := mod("Orders", "M.K.", 40000)
	file[950] = 4
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", file, plugin(tt)...)
	h.M.GS = gs
	saved := []byte{1, 2, 3, 4, 5, 6}
	h.M.Load(positionLine, saved)
	at := 0
	var first, last, repeated, paused []byte
	h.OnFrame = func(h *testkit.Host) {
		if at == 0 {
			if !gs.Playing {
				return
			}
			at = h.M.Frame
		}
		switch h.M.Frame - at {
		case 8:
			first = h.M.Bytes(positionLine, 6)
			gs.Position, gs.Row = 3, 63
		case 18:
			last = h.M.Bytes(positionLine, 6)
			gs.Position, gs.Row = 0, 0
		case 29:
			repeated = h.M.Bytes(positionLine, 6)
			h.Key('p')
		case 35:
			paused = h.M.Bytes(positionLine, 6)
			assert.False(tt, gs.Playing)
			h.Key('p')
		case 39:
			assert.True(tt, gs.Playing)
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	require.Len(tt, first, 6)
	require.Len(tt, last, 6)
	assert.Equal(tt, byte(0x3F), first[0], "the stale module number must not become the position")
	assert.Equal(tt, byte(0x2A), last[0], "the mark has passed the beginning")
	assert.Equal(tt, byte(0xBF), last[5], "the last order is at the right edge")
	assert.Equal(tt, first, repeated, "the order wraps")
	assert.Equal(tt, repeated, paused, "the mark stays during the pause")
	assert.Equal(tt, saved, h.M.Bytes(positionLine, 6), "the panel line is restored on exit")
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
}

// A module's end with the looping off: the order the card plays goes back (3, then 0: the card plays it on from its
// start or its loop) and the next file follows, the music stopped (TestKitGsPosition: with the looping it plays on).
func TestKitGsModuleEndNext(tt *testing.T) {
	file := mod("Orders", "M.K.", 40000)
	file[950] = 4
	gs := testkit.NewGS()
	h := testkit.Start(tt, testkit.Pentagon512, false, "SONG.MOD", file, plugin(tt)...)
	h.M.GS = gs
	h.Music = testkit.MusicNoLoop
	at, ended := 0, 0
	h.OnFrame = func(h *testkit.Host) {
		if at == 0 {
			if !gs.Playing {
				return
			}
			at = h.M.Frame
		}
		switch h.M.Frame - at {
		case 8:
			gs.Position = 3
		case 18:
			gs.Position = 0
			ended = h.M.Frame
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonNext, h.Reason)
	assert.False(tt, gs.Playing, "the music stopped")
	assert.Less(tt, h.M.Frame-ended, 30, "the next file soon past the end")
	assert.Empty(tt, h.Broken)
}

func TestKitGsPositionUnavailable(tt *testing.T) {
	for _, late := range []bool{false, true} {
		tt.Run(fmt.Sprintf("late=%v", late), func(tt *testing.T) {
			file := mod("Timeout", "M.K.", 4000)
			gs := testkit.NewGS()
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
			h.M.GS = gs
			saved := []byte{1, 2, 3, 4, 5, 6}
			h.M.Load(positionLine, saved)
			at := 0
			h.OnFrame = func(h *testkit.Host) {
				if at == 0 {
					if !gs.Playing {
						return
					}
					at = h.M.Frame
				}
				switch h.M.Frame - at {
				case 8:
					assert.NotEqual(tt, saved, h.M.Bytes(positionLine, 6), "the first query drew the bar")
					if late {
						gs.PositionDelay = 6 * 70000
					} else {
						gs.SilentPosition = true
					}
				case 25:
					assert.Equal(tt, saved, h.M.Bytes(positionLine, 6), "the timeout hid the bar")
					assert.True(tt, gs.Playing, "the song plays after the timeout")
					if late {
						assert.Equal(tt, 2, gs.PositionsRead, "the late reply was discarded before querying the bars")
					} else {
						assert.Equal(tt, 1, gs.PositionsRead)
					}
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(500))
			assert.Equal(tt, 2, bytes.Count(gs.Commands, []byte{0x60}), "no polling after the timeout")
			if late {
				assert.Equal(tt, 2, gs.PositionsRead, "the late reply was read just once")
			}
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.False(tt, gs.Playing)
		})
	}
}

func TestKitGsPositionKey(tt *testing.T) {
	gs := testkit.NewGS()
	gs.PositionDelay = 8 * 70000
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Position key", "M.K.", 4000), plugin(tt)...)
	h.M.GS = gs
	at := 0
	h.OnFrame = func(h *testkit.Host) {
		if at == 0 {
			if !gs.Playing {
				return
			}
			at = h.M.Frame
		}
		switch h.M.Frame - at {
		case 7:
			assert.Contains(tt, gs.Commands, byte(0x60))
			assert.Zero(tt, gs.PositionsRead)
			h.Key('p')
		case 8:
			assert.False(tt, gs.Playing, "the pause was accepted while the position was pending")
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Zero(tt, gs.PositionsRead)
}

// analyzerBand reads the 16 pixels of a band, from its bottom to the peak above it.
func analyzerBand(h *testkit.Host, band int) uint16 {
	x := 210 + band*2
	mask := byte(0xC0 >> (x & 7))
	var pixels uint16
	for i := range 16 {
		y := 167 - i
		at := 0x4000 | (y&0xC0)<<5 | (y&7)<<8 | (y&0x38)<<2 | x>>3
		if h.M.Peek(uint16(at))&mask != 0 {
			pixels |= 1 << i
		}
	}
	return pixels
}

func TestKitGsNoteBars(tt *testing.T) {
	gs := testkit.NewGS()
	gs.Notes = [4]byte{0x24, 0xA4, 0xC7, 0xFF}
	gs.Volumes = [4]byte{64, 4, 0x94, 64}
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Notes", "M.K.", 4000), plugin(tt)...)
	h.M.GS = gs
	stage, levels := 0, 0 // levels: the frame past the first #64, its bars drawn in the next one
	h.OnFrame = func(h *testkit.Host) {
		if levels == 0 && bytes.Contains(gs.Commands, []byte{0x64}) {
			levels = h.M.Frame
		}
		switch {
		case stage == 0 && levels != 0 && h.M.Frame == levels+1:
			assert.Equal(tt, uint16(0xBFFF), analyzerBand(h, 0), "the loudest channel, peak above height 14")
			assert.Equal(tt, uint16(0x005F), analyzerBand(h, 22), "the highest note and its repeat bit")
			for i := 1; i < 22; i++ {
				assert.Zero(tt, analyzerBand(h, i), "band %d, no note for #7F", i)
			}
			gs.Notes = [4]byte{0x7F, 0x7F, 0x7F, 0x7F}
			stage++
		case stage == 1 && bytes.Count(gs.Commands, []byte{0x64}) >= 5:
			assert.Zero(tt, analyzerBand(h, 0)&1, "the height faded after the note ended")
			assert.NotZero(tt, analyzerBand(h, 0), "the peak lingers")
			stage++
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(500))
	assert.Equal(tt, 2, stage)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
}

func TestKitGsNotePackets(tt *testing.T) {
	for _, c := range []struct {
		name       string
		command    byte
		length     int
		afterStart bool
		hold       uint64
	}{
		{"silent notes", 0x63, 0, false, 0},
		{"short levels", 0x64, 2, false, 0},
		{"levels lost during playback", 0x64, 0, true, 0},
		{"late notes", 0x63, 4, false, 700000},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			file := mod("Packets", "M.K.", 4000)
			file[950] = 4
			gs := testkit.NewGS()
			gs.Notes[0], gs.Volumes[0] = 0x24, 64
			gs.Hold = map[byte]uint64{c.command: c.hold}
			gs.TelemetryLength = make(map[byte]int)
			if !c.afterStart {
				gs.TelemetryLength[c.command] = c.length
			}
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
			h.M.GS = gs
			const pixel = 0x579A
			h.M.Poke(pixel, 0x09)
			start := 0
			h.OnFrame = func(h *testkit.Host) {
				if start == 0 && gs.Playing {
					start = h.M.Frame
				}
				if start == 0 {
					return
				}
				switch h.M.Frame - start {
				case 16:
					if c.afterStart {
						assert.NotEqual(tt, byte(0x09), h.M.Peek(pixel), "bars visible before losing the response")
						gs.TelemetryLength[c.command] = c.length
					} else {
						assert.Equal(tt, byte(0x09), h.M.Peek(pixel), "the panel pixels stayed")
					}
					gs.Position, gs.Row = 3, 63
				case 45:
					assert.Equal(tt, byte(0x09), h.M.Peek(pixel), "bars hidden and the panel pixels restored")
					assert.Equal(tt, byte(0xBF), h.M.Peek(positionLine+5), "position still reaches the end")
					assert.True(tt, gs.Playing)
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(300))
			count := bytes.Count(gs.Commands, []byte{c.command})
			if c.afterStart {
				assert.InDelta(tt, 3, count, 1, "polling the bars stopped after losing the packet")
			} else {
				assert.Equal(tt, 1, count, "no retry of the unsupported command")
			}
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		})
	}
}

// The card mixes nothing from a packet's command until its first byte is read: the plugin takes the reply in the same
// frame. Without the order or the row queries between the packets, the frame that reads one gives no other command.
// With them all, the bars keep their rate. A slow card's replies are taken on the next frame.
func TestKitGsPacketRest(tt *testing.T) {
	slow := map[byte]uint64{0x60: 50000, 0x61: 50000, 0x62: 50000, 0x63: 50000, 0x64: 50000}
	for _, c := range []struct {
		name   string
		orders byte
		card   func(gs *testkit.GS)
		gap    int
	}{
		{"all the queries", 4, func(*testkit.GS) {}, 1},
		{"no order count", 0, func(*testkit.GS) {}, 2},
		{"an unusual order count", 200, func(*testkit.GS) {}, 2},
		{"no order replies", 4, func(gs *testkit.GS) { gs.SilentPosition = true }, 2},
		{"no row replies", 4, func(gs *testkit.GS) { gs.TelemetryLength = map[byte]int{0x61: 0} }, 2},
		{"slow, all the queries", 4, func(gs *testkit.GS) { gs.Hold = slow }, 1},
		{"slow, no order count", 0, func(gs *testkit.GS) { gs.Hold = slow }, 2},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			file := mod("Packets", "M.K.", 4000)
			file[950] = c.orders
			gs := testkit.NewGS()
			c.card(gs)
			checkPacketGaps(tt, file, gs, c.gap)
		})
	}
}

// checkPacketGaps plays file for 60 frames with the bars on: gap frames from each packet's command to the next command,
// the reply taken in the command's frame (but a slow card's), a wait for the interrupt in each frame.
func checkPacketGaps(tt *testing.T, file []byte, gs *testkit.GS, gap int) {
	tt.Helper()
	gs.Notes[0], gs.Volumes[0] = 0x24, 64
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
	h.M.GS = gs
	var gaps []int
	packets, packet := 0, 0 // the packets' commands, the frame of the last one (0 past the next command)
	out := h.M.OnOut
	h.M.OnOut = func(port uint16, v byte) {
		if byte(port) == 0xBB && gs.Playing && v >= 0x60 && v <= 0x64 {
			if packet != 0 {
				gaps = append(gaps, h.M.Frame-packet)
				packet = 0
			}
			if v >= 0x63 {
				packet = h.M.Frame
				packets++
			}
		}
		out(port, v)
	}
	// each frame gets to the wait for the next one: the longest work, in T-states from the interrupt
	frame, worst := testkit.Sym(tt, "playgs.sym", "gs.frame"), uint64(0)
	interrupt := uint64(0)
	waits := 0
	start := 0
	h.M.Trace = func(pc uint16) {
		if start != 0 && pc == frame && gs.Playing {
			worst = max(worst, h.M.Ticks-interrupt)
			waits++
		}
	}
	h.OnFrame = func(h *testkit.Host) {
		interrupt = h.M.Ticks
		if start == 0 && gs.Playing {
			start = h.M.Frame
		}
		if start != 0 && h.M.Frame == start+60 {
			assert.True(tt, gs.Playing)
			assert.InDelta(tt, 60, waits, 1, "a wait each frame")
			assert.NotZero(tt, analyzerBand(h, 0), "the bars")
			h.Key('x')
		}
	}
	require.NoError(tt, h.Run(300))
	require.Greater(tt, len(gaps), 10)
	for _, got := range gaps {
		assert.Equal(tt, gap, got, "frames from a packet's command to the next command")
	}
	if gs.Hold == nil {
		assert.Less(tt, gs.Stalled/uint64(packets), uint64(1000), "T-states the card waits with a packet")
	}
	assert.Less(tt, worst, uint64(testkit.Spectrum128Ticks))
	tt.Logf("the longest frame's work %d T-states, a packet's wait %d", worst, gs.Stalled/uint64(packets))
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken)
}

func TestKitGsPositionBoundary(tt *testing.T) {
	file := mod("Pattern", "M.K.", 4000)
	file[950] = 5
	gs := testkit.NewGS()
	gs.Row = 2
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
	h.M.GS = gs
	step := 0
	var first, second []byte
	h.OnFrame = func(h *testkit.Host) {
		orders := bytes.Count(gs.Commands, []byte{0x60})
		switch {
		case step == 0 && bytes.Count(gs.Commands, []byte{0x61}) == 1:
			first = h.M.Bytes(positionLine, 6)
			gs.Position, gs.Row = 4, 8 // #62 alone cannot distinguish the two orders
			step++
		case step == 1 && orders == 2:
			assert.Equal(tt, first, h.M.Bytes(positionLine, 6), "the following order rejected the stale sample")
			step++
		case step == 2 && orders == 3:
			second = h.M.Bytes(positionLine, 6)
			assert.NotEqual(tt, first, second, "the next sample locates the new pattern")
			gs.Row = 54
			step++
		case step == 3 && orders == 5:
			assert.NotEqual(tt, second, h.M.Bytes(positionLine, 6), "the mark advanced inside the order")
			h.Key('x')
			step++
		}
	}
	require.NoError(tt, h.Run(300))
	assert.Equal(tt, 4, step)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
}

func TestKitGsPositionOrderFallback(tt *testing.T) {
	for _, cmd := range []byte{0x61, 0x62} {
		tt.Run(fmt.Sprintf("#%02X", cmd), func(tt *testing.T) {
			file := mod("Old firmware", "M.K.", 4000)
			file[950] = 4
			gs := testkit.NewGS()
			gs.TelemetryLength = map[byte]int{cmd: 0}
			h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", file, plugin(tt)...)
			h.M.GS = gs
			start := 0
			h.OnFrame = func(h *testkit.Host) {
				if start == 0 && gs.Playing {
					start = h.M.Frame
				}
				if start == 0 {
					return
				}
				switch h.M.Frame - start {
				case 20:
					gs.Position = 3
				case 40:
					assert.Equal(tt, byte(0xBF), h.M.Peek(positionLine+5), "order-only bar reaches the end")
					assert.True(tt, gs.Playing)
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(300))
			assert.Equal(tt, 1, bytes.Count(gs.Commands, []byte{cmd}), "only one query for an unsupported row")
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		})
	}
}

func TestKitGsNotePacketKey(tt *testing.T) {
	gs := testkit.NewGS()
	gs.Lag = 1
	h := testkit.Start(tt, testkit.Spectrum128, false, "SONG.MOD", mod("Waiting", "M.K.", 4000), plugin(tt)...)
	h.M.GS = gs
	step := 0
	h.OnFrame = func(h *testkit.Host) {
		switch {
		case step == 0 && bytes.Contains(gs.Commands, []byte{0x62}):
			assert.NotContains(tt, gs.Commands, byte(0x63))
			h.Key('p')
			step++
		case step == 1:
			assert.False(tt, gs.Playing, "the keyboard has priority over the pending note packet")
			h.Key('x')
			step++
		}
	}
	require.NoError(tt, h.Run(300))
	assert.Equal(tt, 2, step)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
}
