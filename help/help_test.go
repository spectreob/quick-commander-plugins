// The help Help on the plugins' kit's host (testkit): the page of QC's panel first, the cursor over the items and what
// each does under them, Space the next pages, the items QC can't do now grey, another key the end.
package help

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

const (
	keyLeft  = 8
	keyRight = 9
	keyDown  = 10
	keyUp    = 11
	keyEnd   = 0xC8 // Symbol shift+E
)

const findDescription = "Type the start of a name. In an unsorted folder, press Enter to search. Elsewhere, " +
	"typing selects a match and CS+F finds the next."

// help starts the help with the panels' record (mode, medium, the abilities), a PC keyboard or not, and gives it the
// keys a few frames apart.
func help(tt *testing.T, mode, medium, can byte, pc bool, keys ...byte) *testkit.Host {
	tt.Helper()
	return helpOn(tt, mode, medium, can, pc, false, keys...)
}

func helpOn(tt *testing.T, mode, medium, can byte, pc, singleScreen bool, keys ...byte) *testkit.Host {
	tt.Helper()
	panels := make([]byte, testkit.PanelsSize)
	panels[testkit.PanelsMode], panels[testkit.PanelsMedium], panels[testkit.PanelsCan] = mode, medium, can
	h := &testkit.Host{Plugin: testkit.Plugin(tt, "HELP"), File: make([]byte, 16), Name: "FILE.TXT", Panels: panels,
		SingleScreen: singleScreen}
	if pc {
		h.Controls = testkit.ControlPcKeyboard
	}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(50))
	for _, k := range keys {
		h.Key(k)
		if h.Reason < 0 {
			require.NoError(tt, h.Run(20))
		}
	}
	return h
}

// Navigation, page changes and dismissal click once per input when the host enables key clicks.
func TestHelpKeyClick(tt *testing.T) {
	for _, enabled := range []bool{false, true} {
		name, controls := "disabled", byte(0)
		if enabled {
			name, controls = "enabled", testkit.ControlClick
		}
		tt.Run(name, func(tt *testing.T) {
			h := &testkit.Host{Plugin: testkit.Plugin(tt, "HELP"), Controls: controls}
			require.NoError(tt, h.Start())
			var wave []byte
			out := h.M.OnOut
			h.M.OnOut = func(port uint16, value byte) {
				if byte(port) == 0xFE {
					wave = append(wave, value)
				}
				out(port, value)
			}
			require.NoError(tt, h.Run(50))
			require.Empty(tt, wave, "idle")
			for _, key := range []byte{keyUp, keyDown, ' ', 'x'} {
				h.Key(key)
				require.NoError(tt, h.Run(20))
				if enabled {
					assert.Equal(tt, []byte{8, 24, 8, 24, 8, 24, 8, 24, 8}, wave, "key %#x", key)
				} else {
					assert.Empty(tt, wave, "key %#x", key)
				}
				wave = nil
			}
			assert.Equal(tt, testkit.ReasonEnd, h.Reason)
		})
	}
}

// The page of QC's mode and panel first: a drive's in the file menu, the main menu, a folder's (the SD card's), the
// tape's; its title on line 0, the first item's description under the items; the help the whole screen: line 22
// Space's hint (none grey), line 23 the band.
func TestHelpFirstPage(tt *testing.T) {
	for _, c := range []struct {
		mode, medium byte
		title, first string
	}{
		{testkit.PanelModeFiles, testkit.PanelDrive, "Help: file menu", "C, Y     Copy"},
		{testkit.PanelModeBoot, testkit.PanelDrive, "Help: main menu", "N        Disk name"},
		{testkit.PanelModeFiles, testkit.PanelFolder, "Help: SD card", "Enter, 0 Open, run"},
		{testkit.PanelModeFiles, testkit.PanelImage, "Help: SD card", "Enter, 0 Open, run"},
		{testkit.PanelModeFiles, testkit.PanelTape, "Help: tape", "Enter    Run, view"},
		{testkit.PanelModeBoot, testkit.PanelTape, "Help: tape", "Enter, 0 Run"},
	} {
		h := help(tt, c.mode, c.medium, 0xFF, false)
		s := h.Screen()
		assert.Equal(tt, c.title, strings.TrimSpace(s[0]), "%q", s)
		assert.True(tt, strings.HasPrefix(s[1][1:], c.first), "the first item: %q", s[1])
		assert.Equal(tt, "Space: next page", strings.TrimSpace(s[22]), "none grey: line 22 Space's hint alone")
		assert.Empty(tt, strings.TrimSpace(s[23]), "line 23: the band")
		assert.Equal(tt, []byte{0x05, 0x05}, []byte{h.M.Peek(0x5800 + 23*32), h.M.Peek(0x5800 + 23*32 + 31)},
			"line 23: the band's colour")
		assert.Equal(tt, -1, h.Reason, "still on")
		assert.Empty(tt, h.Broken)
	}
}

// The cursor: down, right to the other column, End, up; the item's cells blue, what it does under the band, its words
// wrapped within 48 characters.
func TestHelpCursor(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false, keyDown)
	s := h.Screen()
	rows := 12 // the file menu's 24 items
	described := strings.Join(fields(s[1+rows+1:22]), " ")
	assert.Equal(tt, "Compact the disk: its files moved over the deleted ones; with marked files, from the first "+
		"marked one on.", described)
	for _, l := range s[1+rows+1 : 22] {
		assert.LessOrEqual(tt, len(strings.TrimRight(l, " ")), 1+48, "%q", l)
	}
	assert.Equal(tt, byte(0x4E), h.M.Peek(0x5800+2*32+1), "the cursor's key's cell: yellow on blue")
	assert.Equal(tt, byte(0x46), h.M.Peek(0x5800+1*32+1), "the item before it back")
	h.Key(keyRight)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, byte(0x4E), h.M.Peek(0x5800+2*32+16), "the right column's line 2")
	h.Key(keyEnd)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, byte(0x4E), h.M.Peek(0x5800+12*32+16), "the last item")
	assert.Equal(tt, findDescription, strings.Join(fields(h.Screen()[1+rows+1:22]), " "), "End selects Find")
	for range 2 {
		h.Key(keyUp)
		require.NoError(tt, h.Run(20))
	}
	// The plugin clears unused rows in video memory without calling FnPrint.
	clear(h.Text[:])
	h.Key(keyUp)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, "Matching plugins by name, with the selected description below. Enter opens the file.",
		strings.Join(fields(h.Screen()[1+rows+1:22]), " "), "U: plugin menu")
}

// Space: the next pages in turn, the PC keys' with a PC keyboard alone, then the first again.
func TestHelpPages(tt *testing.T) {
	titles := func(pc bool) []string {
		h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, pc)
		var got []string
		for range 7 {
			got = append(got, strings.TrimSpace(h.Screen()[0]))
			h.Key(' ')
			require.NoError(tt, h.Run(20))
		}
		return got
	}
	assert.Equal(tt, []string{"Help: file menu", "Help: main menu", "Help: SD card", "Help: tape", "Help: tape",
		"Help: file menu", "Help: main menu"}, titles(false))
	assert.Equal(tt, []string{"Help: file menu", "Help: main menu", "Help: SD card", "Help: tape", "Help: tape",
		"Help: PC keys", "Help: file menu"}, titles(true))
}

func TestHelp48Keys(tt *testing.T) {
	h := helpOn(tt, testkit.PanelModeFiles, testkit.PanelFolder, 0xFF, false, true)
	card := strings.Join(h.Screen(), "\n")
	assert.Contains(tt, card, "View screen")
	assert.NotContains(tt, card, "Find")
	assert.NotContains(tt, card, "Other panel")
	for _, page := range []struct {
		title string
		items []string
	}{
		{"Help: tape", []string{"Delete", "Main menu"}},
		{"Help: tape", []string{"File menu"}},
		{"Help: file menu", []string{"Rename", "Delete", "Mark", "Full catalog", "Find"}},
		{"Help: main menu", []string{"File menu", "Find"}},
		{"Help: SD card", nil},
	} {
		h.Key(' ')
		require.NoError(tt, h.Run(20))
		screen := h.Screen()
		assert.Equal(tt, page.title, strings.TrimSpace(screen[0]))
		for _, item := range page.items {
			assert.Contains(tt, strings.Join(screen[1:], "\n"), item)
		}
	}
}

func TestHelpFolderFind(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelFolder, 0xFF, false)
	require.Contains(tt, strings.Join(h.Screen(), "\n"), "CS+F     Find")
	h.Key(keyRight)
	require.NoError(tt, h.Run(20))
	for range 5 {
		h.Key(keyDown)
		require.NoError(tt, h.Run(20))
	}
	assert.Equal(tt, findDescription, strings.Join(fields(h.Screen()[18:22]), " "))
}

// The items QC can't do now grey: no card found, the SD card's; no tape's panel, the tape's; why on line 22, grey.
func TestHelpGrey(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0, false)
	s := h.Screen()
	for _, c := range []struct {
		item string
		line int
		cell uint16
	}{{"S, SS+S  SD card", 6, 16}, {"T, SS+T  Tape", 8, 16}} {
		assert.Contains(tt, s[c.line], c.item)
		assert.Equal(tt, byte(0x07), h.M.Peek(0x5800+uint16(c.line)*32+c.cell), c.item)
	}
	assert.Equal(tt, byte(0x46), h.M.Peek(0x5800+7*32+16), "Gotek's needs none")
	assert.Equal(tt, " Grey: no esxDOS                 Space: next page  ", s[22],
		"why: no esxDOS, on line 22 under the description; Space's hint at its end")
	assert.Equal(tt, []byte{0x07, 0x07, 0x47, 0x47}, []byte{h.M.Peek(0x5800 + 22*32 + 1), h.M.Peek(0x5800 + 22*32 + 20),
		h.M.Peek(0x5800 + 22*32 + 21), h.M.Peek(0x5800 + 22*32 + 30)}, "the note grey, the hint white")
	h = help(tt, testkit.PanelModeFiles, testkit.PanelFolder, testkit.PanelCanTapePanel|testkit.PanelCanCard, false)
	assert.True(tt, strings.HasPrefix(h.Screen()[22], " Grey: not on ZC "), "esxDOS there: the card's abilities not")
	h = help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false)
	assert.Equal(tt, "Space: next page", strings.TrimSpace(h.Screen()[22]), "none grey: Space's hint alone")
}

// A key not the help's ends it (ReasonEnd); the panels drawn again by QC (FlagCovers).
func TestHelpEnd(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false, 'd')
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken)
}

func fields(lines []string) []string {
	var out []string
	for _, l := range lines {
		if t := strings.TrimSpace(l); t != "" {
			out = append(out, t)
		}
	}
	return out
}
