package playpsg

import (
	"bytes"
	"testing"

	"qc/plugins/testkit"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func psgFile(events ...byte) []byte {
	header := [16]byte{'P', 'S', 'G', 0x1A}
	return append(header[:], events...)
}

func start(tt *testing.T, file []byte, inPages bool) *testkit.Host {
	tt.Helper()
	files := []any{"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSG:psg\r\n"), "SYS/QC/PLUGINS/PLAYPSG", testkit.Plugin(tt, "PLAYPSG")}
	if inPages {
		return testkit.StartInPages(tt, testkit.Pentagon512, true, "SONG.PSG", file, files...)
	}
	return testkit.Start(tt, testkit.Spectrum128, true, "SONG.PSG", file, files...)
}

func readCount(h *testkit.Host) int {
	reads := 0
	for _, done := range h.Done {
		if done.Point == testkit.Call && done.A == testkit.FnRead {
			reads++
		}
	}
	return reads
}

func musicWrites(tt *testing.T, h *testkit.Host) []testkit.AYWrite {
	tt.Helper()
	require.Empty(tt, h.Broken)
	require.Empty(tt, h.M.AY[1].Writes)
	writes := h.M.AY[0].Writes
	require.GreaterOrEqual(tt, len(writes), 14+4, "initialization and mute")
	mixer := h.M.AY[0].Regs
	require.Equal(tt, byte(0xFF), mixer[7])
	require.Equal(tt, []byte{0, 0, 0}, mixer[8:11])
	return writes[14 : len(writes)-4]
}

// streamWrites records the writes made by the log events, excluding the player's mute and restore writes.
func streamWrites(tt *testing.T, h *testkit.Host) *[]testkit.AYWrite {
	tt.Helper()
	event := testkit.Sym(tt, "playpsg.sym", "psg.writeEvent")
	done := testkit.Sym(tt, "playpsg.sym", "psg.writeDone")
	var writes []testkit.AYWrite
	var pending bool
	previous := h.M.Trace
	h.M.Trace = func(pc uint16) {
		if previous != nil {
			previous(pc)
		}
		switch pc {
		case event:
			pending = true
		case done:
			if pending {
				all := h.M.AY[0].Writes
				writes = append(writes, all[len(all)-1])
				pending = false
			}
		}
	}
	return &writes
}

func TestPsgCommands(tt *testing.T) {
	file := psgFile(0xFF, 0, 50, 13, 9, 13, 9, 14, 16, 16, 90, 7, 0x3E, 8, 15, 0xFE, 2, 8, 4, 0xFD, 9, 15)
	for _, data := range [][]byte{file, append(bytes.Clone(file[:4]), file[16:]...)} {
		h := start(tt, data, false)
		h.Music = testkit.MusicNoLoop
		require.NoError(tt, h.Run(40))
		assert.Equal(tt, testkit.ReasonNext, h.Reason)
		writes := musicWrites(tt, h)
		require.Len(tt, writes, 6)
		var registers, values []byte
		for _, w := range writes {
			registers = append(registers, w.Reg)
			values = append(values, w.Value)
		}
		assert.Equal(tt, []byte{0, 13, 13, 7, 8, 8}, registers)
		assert.Equal(tt, []byte{50, 9, 9, 0xFE, 15, 4}, values)
		assert.Equal(tt, 8, writes[5].Frame-writes[4].Frame)
		assert.Equal(tt, byte('P'), h.Text[22][0])
	}
}

func TestPsgStartsWithWait(tt *testing.T) {
	file := psgFile(0xFE, 2, 8, 7, 0xFF, 8, 5, 0xFD)
	for _, data := range [][]byte{file, append(bytes.Clone(file[:4]), file[16:]...)} {
		h := start(tt, data, false)
		h.Music = testkit.MusicNoLoop
		require.NoError(tt, h.Run(40))
		require.Equal(tt, testkit.ReasonNext, h.Reason)
		writes := musicWrites(tt, h)
		require.Len(tt, writes, 2)
		assert.Equal(tt, 8, writes[0].Frame-h.M.AY[0].Writes[13].Frame)
		assert.Equal(tt, 1, writes[1].Frame-writes[0].Frame)
	}
}

// An argument can be the first byte of a new window, including past 64K. An EOF without a marker is normal.
func TestPsgWindows(tt *testing.T) {
	file := psgFile(0xFF)
	for _, offset := range []int{0x3FFF, 0x7FFF, 0xBFFF, 0xFFFF} {
		for len(file) < offset {
			file = append(file, 16, 0) // ignored I/O event
		}
		file = append(file, 0, byte(offset>>14))
	}
	for _, data := range [][]byte{file, file[:0xC000]} {
		inPages := len(data) < 0x10000
		h := start(tt, data, inPages)
		writes := streamWrites(tt, h)
		h.Music = testkit.MusicNoLoop
		require.NoError(tt, h.Run(300))
		musicWrites(tt, h)
		n := len(data) / 0x4000
		if inPages { // the stream ends on a command at #BFFF
			assert.Equal(tt, testkit.ReasonError, h.Reason)
			assert.Equal(tt, "Incomplete PSG event", h.ErrorText)
			n--
		} else {
			assert.Equal(tt, testkit.ReasonNext, h.Reason)
		}
		require.Len(tt, *writes, n)
		for index, w := range *writes {
			assert.Equal(tt, byte(0), w.Reg)
			assert.Equal(tt, byte(index), w.Value)
		}
		if inPages {
			assert.Zero(tt, readCount(h))
		} else {
			assert.Equal(tt, 4, readCount(h))
		}
	}
}

func TestPsgReadMutes(tt *testing.T) {
	file := psgFile(0xFF, 2, 30, 7, 0x3D, 9, 15, 13, 9)
	for len(file) < 0x3FFF {
		file = append(file, 16, 0)
	}
	file = append(file, 2, 0x34, 0xFE, 255)
	h := start(tt, file, false)
	h.Music = 0x10 // ACB
	var afterRead int
	h.M.Trace = func(pc uint16) {
		if pc == testkit.Call && byte(h.M.State().AF>>8) == testkit.FnRead {
			assert.Equal(tt, []byte{0xFF, 0, 0, 0}, h.M.AY[0].Regs[7:11])
			afterRead = len(h.M.AY[0].Writes)
		}
	}
	require.NoError(tt, h.Run(100))
	require.Positive(tt, afterRead)
	assert.Equal(tt, []byte{0xFB, 0, 0, 15}, h.M.AY[0].Regs[7:11])
	assert.Equal(tt, byte(0x34), h.M.AY[0].Regs[4], "the next event uses the restored channel order")
	for _, w := range h.M.AY[0].Writes[afterRead:] {
		assert.NotEqual(tt, byte(13), w.Reg, "restore doesn't restart the envelope")
	}
	require.Empty(tt, h.Broken)
}

func TestPsgRejectionAndExit(tt *testing.T) {
	badRate := psgFile(0xFF)
	badRate[4], badRate[5] = 10, 60
	for _, file := range [][]byte{{'P'}, []byte("PSG"), []byte("PSG\x1A"), []byte("PSG\x1A\x00"), psgFile()} {
		h := start(tt, file, false)
		require.NoError(tt, h.Run(10))
		assert.Equal(tt, testkit.ReasonError, h.Reason)
		assert.Equal(tt, "Incomplete file.", h.ErrorText)
		assert.Empty(tt, h.M.AY[0].Writes)
		assert.Empty(tt, h.Broken)
	}
	for _, file := range [][]byte{psgFile(0), badRate, []byte("JUNK FILE")} {
		h := start(tt, file, false)
		require.NoError(tt, h.Run(10))
		assert.Equal(tt, testkit.ReasonNotMine, h.Reason)
		assert.Empty(tt, h.M.AY[0].Writes)
		assert.Empty(tt, h.Broken)
	}
	for key, reason := range map[byte]int{testkit.KeyEdit: testkit.ReasonEnd, 13: testkit.ReasonNext, '0': testkit.ReasonNext} {
		h := start(tt, psgFile(0xFF, 7, 0x3E, 8, 15, 0xFE, 255), false)
		h.OnFrame = func(h *testkit.Host) {
			if h.M.Frame == 4 {
				h.Key(key)
			}
		}
		require.NoError(tt, h.Run(10))
		assert.Equal(tt, reason, h.Reason)
		writes := musicWrites(tt, h)
		want := 2
		if reason == testkit.ReasonNext {
			want += 4 // the shared view mutes on both the exit key and the next-file path
		}
		assert.Len(tt, writes, want)
	}
	file := append(psgFile(0xFF), bytes.Repeat([]byte{16, 0}, 0x2000)...)
	h := start(tt, file, false)
	h.ReadFails = 1
	require.NoError(tt, h.Run(300))
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Empty(tt, h.ErrorText, "QC supplies the medium error")
	assert.Len(tt, musicWrites(tt, h), 4, "mute before an unsuccessful read")
}

func TestPsgPause(tt *testing.T) {
	for _, key := range []byte{'p', testkit.KeyMouse | 1} {
		h := start(tt, psgFile(0xFF, 0, 60, 7, 0x3E, 8, 15, 13, 9, 0xFE, 255), false)
		require.NoError(tt, h.Run(5))
		require.Equal(tt, byte(15), h.M.AY[0].Regs[8])
		h.Key(key)
		require.NoError(tt, h.Run(5))
		require.Equal(tt, byte(0), h.M.AY[0].Regs[8])
		before := len(h.M.AY[0].Writes)
		require.NoError(tt, h.Run(5))
		require.Len(tt, h.M.AY[0].Writes, before, "paused")
		h.Key(key)
		require.NoError(tt, h.Run(5))
		require.Equal(tt, byte(15), h.M.AY[0].Regs[8], "sustained note restored")
		for _, w := range h.M.AY[0].Writes[before:] {
			assert.NotEqual(tt, byte(13), w.Reg, "resume doesn't restart the envelope")
		}
		h.Key(testkit.KeyEdit)
		require.NoError(tt, h.Run(5))
		require.Equal(tt, testkit.ReasonEnd, h.Reason)
		require.Equal(tt, byte(0), h.M.AY[0].Regs[8])
		require.Empty(tt, h.Broken)
	}
}

func TestPsgChannels(tt *testing.T) {
	h := start(tt, psgFile(0xFF, 7, 0x36, 8, 1, 9, 3, 10, 7, 0xFE, 5,
		7, 0x2D, 9, 8, 10, 12, 0xFE, 7, 8, 6, 0xFE, 255), false)
	require.NoError(tt, h.Run(4))
	assert.Equal(tt, []byte{0xF6, 1, 3, 7}, h.M.AY[0].Regs[7:11])
	h.Key('c')
	require.NoError(tt, h.Run(5))
	assert.Equal(tt, byte(0x10), h.Music&testkit.MusicOrder)
	assert.Equal(tt, []byte{0xF6, 1, 7, 3}, h.M.AY[0].Regs[7:11], "ACB on sustained registers")
	require.NoError(tt, h.Run(16))
	assert.Equal(tt, []byte{0xDB, 1, 12, 8}, h.M.AY[0].Regs[7:11], "new writes also mapped in ACB")
	h.Key('c')
	require.NoError(tt, h.Run(5))
	assert.Equal(tt, byte(0x20), h.Music&testkit.MusicOrder)
	assert.Equal(tt, []byte{0xF6, 8, 1, 12}, h.M.AY[0].Regs[7:11], "BAC")
	require.NoError(tt, h.Run(28))
	assert.Equal(tt, []byte{0xF6, 8, 6, 12}, h.M.AY[0].Regs[7:11], "new writes also mapped in BAC")
	h.Key('c')
	require.NoError(tt, h.Run(5))
	assert.Zero(tt, h.Music&testkit.MusicOrder)
	assert.Equal(tt, []byte{0xED, 6, 8, 12}, h.M.AY[0].Regs[7:11], "ABC")
	require.Empty(tt, h.Broken)
}

func TestPsgFast(tt *testing.T) {
	file := psgFile(bytes.Repeat([]byte{0xFF, 13, 8}, 200)...)
	h := start(tt, file, false)
	shapes := func() int {
		n := 0
		for _, w := range h.M.AY[0].Writes {
			if w.Reg == 13 {
				n++
			}
		}
		return n
	}
	require.NoError(tt, h.Run(5))
	n := shapes()
	require.NoError(tt, h.Run(4))
	assert.Equal(tt, 4, shapes()-n)
	h.Key('f')
	require.NoError(tt, h.Run(4))
	assert.NotZero(tt, h.Music&testkit.MusicFast)
	n = shapes()
	require.NoError(tt, h.Run(4))
	assert.Equal(tt, 12, shapes()-n)
	h.Key('f')
	require.NoError(tt, h.Run(4))
	assert.Zero(tt, h.Music&testkit.MusicFast)
	n = shapes()
	require.NoError(tt, h.Run(4))
	assert.Equal(tt, 4, shapes()-n)
	require.Empty(tt, h.Broken)
}

func TestPsgNoLoopKey(tt *testing.T) {
	h := start(tt, psgFile(0xFF, 8, 3, 0xFE, 8, 0xFD), false)
	require.NoError(tt, h.Run(5))
	h.Key('l')
	require.NoError(tt, h.Run(100))
	assert.Equal(tt, testkit.ReasonNext, h.Reason)
	assert.NotZero(tt, h.Music&testkit.MusicNoLoop)
	assert.Equal(tt, byte(0), h.M.AY[0].Regs[8])
	require.Empty(tt, h.Broken)
}

func TestPsgRewind(tt *testing.T) {
	for _, c := range []struct {
		name, key string
		windows   int
		inPages   bool
	}{
		{"begin in first window", "b", 0, false},
		{"loop in first window", "", 0, false},
		{"begin past 64K", "b", 4, false},
		{"loop past 64K", "", 4, false},
		{"begin in pages", "b", 2, true},
		{"loop in pages", "", 2, true},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			file := psgFile(0xFF, 13, 0x0B)
			for len(file) < c.windows*0x4000 {
				file = append(file, 0xFF, 0, 50, 8, 1, 7, 0x3E)
			}
			file = append(file, 13, 0x0C, 0xFE, 8, 0xFD)
			h := start(tt, file, c.inPages)
			var starts, index int
			var rewound bool
			h.OnFrame = func(h *testkit.Host) {
				writes := h.M.AY[0].Writes
				for _, w := range writes[index:] {
					switch {
					case w.Reg == 13 && w.Value == 0x0B:
						starts++
					case w.Reg == 13 && w.Value == 0x0C && c.key != "" && !rewound:
						h.Key(c.key[0])
						rewound = true
					}
				}
				index = len(writes)
				if starts == 2 {
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(15000))
			require.Equal(tt, testkit.ReasonEnd, h.Reason)
			assert.Equal(tt, 2, starts)
			assert.Equal(tt, c.key != "", rewound)
			assert.Equal(tt, byte(0), h.M.AY[0].Regs[8])
			require.Empty(tt, h.Broken)
			if c.windows == 0 || c.inPages {
				assert.Zero(tt, readCount(h))
			} else {
				assert.Equal(tt, c.windows+1, readCount(h), "all later windows, then the first one again")
			}
		})
	}
}

func TestPsgPreload(tt *testing.T) {
	const window = 0x4000
	for _, c := range []struct {
		name        string
		pages, size int
		preload, b  bool
	}{
		{"48K then B", 3, 3 * window, true, true},
		{"48K then repeat", 3, 3 * window, true, false},
		{"48K plus one", 3, 3*window + 1, false, false},
		{"64K then B", 4, 4 * window, true, true},
		{"64K then repeat", 4, 4 * window, true, false},
		{"64K plus one", 4, 4*window + 1, false, false},
		{"one page", 1, window + 16, false, true},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			file := psgFile(0xFF, 13, 0x0B, 0xFF)
			end := []byte{13, 0x0C, 0xFE, 1, 0xFD}
			padding := c.size - len(file) - len(end)
			file = append(file, bytes.Repeat([]byte{16, 0}, padding/2)...)
			if padding%2 != 0 {
				file = append(file, 0xFF)
			}
			file = append(file, end...)
			require.Len(tt, file, c.size)
			h := testkit.Start(tt, testkit.Clone{Pages: c.pages}, false, "SONG.PSG", file,
				"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSG:psg\r\n"), "SYS/QC/PLUGINS/PLAYPSG", testkit.Plugin(tt, "PLAYPSG"))
			init := testkit.Sym(tt, "playpsg.sym", "psg.Init")
			firstWindow := testkit.Sym(tt, "playpsg.sym", "psg.firstWindow")
			inits, initialReads, restartReads, rewindReads := 0, -1, -1, -1
			h.M.Trace = func(pc uint16) {
				switch pc {
				case init:
					inits++
					switch inits {
					case 1:
						initialReads = readCount(h)
						if c.preload {
							require.Equal(tt, file, h.Paged(len(file)))
						}
					case 2:
						restartReads = readCount(h)
					}
				case firstWindow:
					if inits == 2 {
						rewindReads = readCount(h)
					}
				}
			}
			var seen, starts, ends int
			h.OnFrame = func(h *testkit.Host) {
				writes := h.M.AY[0].Writes
				for _, w := range writes[seen:] {
					if w.Reg != 13 {
						continue
					}
					switch w.Value {
					case 0x0B:
						starts++
					case 0x0C:
						ends++
						if c.b && ends == 1 {
							h.Key('b')
						}
					}
				}
				seen = len(writes)
				if starts == 2 {
					h.Key('x')
				}
			}
			require.NoError(tt, h.Run(500))
			require.Equal(tt, testkit.ReasonEnd, h.Reason)
			require.Empty(tt, h.Broken)
			require.Equal(tt, 1, ends)
			require.Equal(tt, 2, starts)
			laterWindows := (c.size - 1) / window
			if c.preload {
				assert.Equal(tt, laterWindows, initialReads)
				assert.Equal(tt, initialReads, rewindReads)
				assert.Equal(tt, initialReads, readCount(h), "playback and rewind use pages")
			} else {
				assert.Zero(tt, initialReads)
				assert.Equal(tt, laterWindows, restartReads, "playback reads windows")
				assert.Equal(tt, restartReads+1, rewindReads, "rewind reloads page 0")
			}
		})
	}
}

func TestPsgPreloadError(tt *testing.T) {
	file := append(psgFile(0xFF), make([]byte, 0x4000)...)
	h := testkit.Start(tt, testkit.Clone{Pages: 3}, true, "SONG.PSG", file,
		"SYS/QC/PLUGINS/MENU.INI", []byte("PLAYPSG:psg\r\n"), "SYS/QC/PLUGINS/PLAYPSG", testkit.Plugin(tt, "PLAYPSG"))
	h.ReadFails = 1
	require.NoError(tt, h.Run(10))
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Empty(tt, h.ErrorText, "QC supplies the medium error")
	assert.Empty(tt, h.M.AY[0].Writes)
	assert.Empty(tt, h.M.AY[1].Writes)
	assert.Empty(tt, h.Broken)
}
