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

// The page of QC's panel first: a drive's, a folder's (the SD card's), the tape's; its title on line 0, the first
// item's description under the items; the help the whole screen: line 22 Space's hint (none grey), line 23 the band.
func TestHelpFirstPage(tt *testing.T) {
	for _, c := range []struct {
		medium       byte
		title, first string
	}{
		{testkit.PanelDrive, "Help: drive", "C, Y     Copy"},
		{testkit.PanelFolder, "Help: folders", "Enter, 0 Open, run"},
		{testkit.PanelImage, "Help: folders", "Enter, 0 Open, run"},
		{testkit.PanelTape, "Help: tape", "Enter    Run"},
	} {
		h := help(tt, testkit.PanelModeFiles, c.medium, 0xFF, false)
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

// The list of drives has its own page first whatever medium its panel shows.
func TestHelpDrivesFirst(tt *testing.T) {
	for _, medium := range []byte{testkit.PanelDrive, testkit.PanelFolder, testkit.PanelImage, testkit.PanelTape} {
		h := help(tt, testkit.PanelModeDrives, medium, 0xFF, false)
		assert.Equal(tt, "Help: drives", strings.TrimSpace(h.Screen()[0]), "medium %d", medium)
	}
}

// The cursor: down, right to the other column, End, up; the item's cells blue, what it does under the band, its words
// wrapped within 48 characters.
func TestHelpCursor(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false, keyDown)
	s := h.Screen()
	rows := 14 // the drive's 28 items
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
	assert.Equal(tt, byte(0x4E), h.M.Peek(0x5800+14*32+16), "End selects the last item")
	clear(h.Text[:])
	h.Key(keyUp)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, findDescription, strings.Join(fields(h.Screen()[1+rows+1:22]), " "), "Find is the one before it")
	for range 2 {
		h.Key(keyUp)
		require.NoError(tt, h.Run(20))
	}
	// The plugin clears unused rows in video memory without calling FnPrint.
	clear(h.Text[:])
	h.Key(keyUp)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, "The plugins that open the file and those that need no file (on a folder these alone). "+
		"Enter or a plugin's key starts it; left and right: the first and the last one.",
		strings.Join(fields(h.Screen()[1+rows+1:22]), " "), "U: plugin menu")
}

// Space: the next pages in turn, the PC keys' with a PC keyboard alone, then the first again.
func TestHelpPages(tt *testing.T) {
	titles := func(pc bool) []string {
		h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, pc)
		var got []string
		for range 6 {
			screen := h.Screen()
			title := strings.TrimSpace(screen[0])
			got = append(got, title)
			if title == "Help: drives" {
				page := strings.Join(screen[1:], "\n")
				for _, item := range []string{"One row", "First, last", "Open drive", "Back to files", "Switch panel", "Exit to TR-DOS"} {
					assert.Contains(tt, page, item)
				}
			}
			h.Key(' ')
			require.NoError(tt, h.Run(20))
		}
		return got
	}
	assert.Equal(tt, []string{"Help: drive", "Help: folders", "Help: tape", "Help: drives", "Help: drive", "Help: folders"},
		titles(false))
	assert.Equal(tt, []string{"Help: drive", "Help: folders", "Help: tape", "Help: drives", "Help: PC keys", "Help: drive"},
		titles(true))
}

func TestHelp48Keys(tt *testing.T) {
	h := helpOn(tt, testkit.PanelModeFiles, testkit.PanelFolder, 0xFF, false, true)
	card := strings.Join(h.Screen(), "\n")
	assert.Contains(tt, card, "V        View")
	assert.NotContains(tt, card, "Find")
	assert.NotContains(tt, card, "Other panel")
	for _, page := range []struct {
		title string
		items []string
	}{
		{"Help: tape", []string{"Delete", "Mark", "Exit"}},
		{"Help: drives", []string{"Open drive", "Volume name", "Back to files", "Exit to TR-DOS"}},
		{"Help: drive", []string{"Rename", "Delete", "Mark", "Full catalog", "Find", "Disk name", "Exit"}},
		{"Help: folders", nil},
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

func TestHelp48Target(tt *testing.T) {
	for _, letter := range []byte{0, 'S'} {
		panels := make([]byte, testkit.PanelsSize)
		panels[testkit.PanelsMedium] = testkit.PanelFolder
		panels[testkit.PanelsOtherLetter] = letter
		h := &testkit.Host{Plugin: testkit.Plugin(tt, "HELP"), Panels: panels, SingleScreen: true}
		require.NoError(tt, h.Start())
		require.NoError(tt, h.Run(50))
		screen := strings.Join(h.Screen(), "\n")
		require.Contains(tt, screen, "C, Y     Copy")
		require.Contains(tt, screen, "M        Move")
		if letter == 0 {
			require.Contains(tt, screen, "Grey: no target")
		} else {
			require.NotContains(tt, screen, "Grey: no target")
		}
	}
}

func TestHelpFolderFind(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelFolder, 0xFF, false)
	require.Contains(tt, strings.Join(h.Screen(), "\n"), "CS+F     Find")
	h.Key(keyRight)
	require.NoError(tt, h.Run(20))
	for range 4 {
		h.Key(keyDown)
		require.NoError(tt, h.Run(20))
	}
	// The plugin clears unused rows in video memory without calling FnPrint.
	clear(h.Text[:])
	h.Key(keyDown)
	require.NoError(tt, h.Run(20))
	assert.Equal(tt, findDescription, strings.Join(fields(h.Screen()[18:22]), " "))
}

// Every item's description fits its page: the lines left under the page's rows of items, their words wrapped as the
// plugin wraps them.
func TestHelpDescriptionsFit(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false)
	sym := func(name string) uint16 { return testkit.Sym(tt, "help.sym", "hl."+name) }
	text := func(at uint16) (string, uint16) {
		var b []byte
		for ; h.M.Peek(at) != 0; at++ {
			b = append(b, h.M.Peek(at))
		}
		return string(b), at + 1
	}
	width, pages := int(sym("descChars")), int(sym("pages48")-sym("pages"))
	require.Equal(tt, 10, pages)
	for i := range uint16(pages) {
		page := h.M.Word(sym("pages") + 2*i)
		title := string(h.M.Bytes(page, int(sym("titleLength"))))
		count := int(h.M.Peek(page + sym("titleLength")))
		room := int(sym("bottom")) - (int(sym("top")) + (count+1)/2)
		for item := range uint16(count) {
			entry := h.M.Word(page + sym("titleLength") + 1 + 2*item)
			_, at := text(entry + 1)
			name, at := text(at)
			description, _ := text(at)
			if entry == sym("item_view") {
				assert.Equal(tt, "Enter or V opens RCS. CS+V shows text, SS+V sprites. "+
					"In QReader, Tab selects a link. Enter and 0 follow it or open the next file. Click follows a link.",
					description)
			}
			lines := 0
			for rest := description; rest != ""; lines++ {
				n := min(width, len(rest))
				if n < len(rest) && rest[n] != ' ' {
					n = strings.LastIndexByte(rest[:n], ' ')
				}
				require.Positive(tt, n, description)
				rest = strings.TrimPrefix(rest[n:], " ")
			}
			assert.LessOrEqual(tt, lines, room, "%s, %s: %s", title, name, description)
		}
	}
}

// The items QC can't do now grey: no card found, the SD card's; no tape's panel, the tape's; why on line 22, grey.
func TestHelpGrey(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0, false)
	s := h.Screen()
	for _, c := range []struct {
		item string
		line int
		cell uint16
	}{{"S, SS+S  Card, disk", 4, 16}, {"T, SS+T  Tape", 6, 16}} {
		assert.Contains(tt, s[c.line], c.item)
		assert.Equal(tt, byte(0x07), h.M.Peek(0x5800+uint16(c.line)*32+c.cell), c.item)
	}
	assert.Equal(tt, byte(0x46), h.M.Peek(0x5800+5*32+16), "Gotek's needs none")
	assert.Equal(tt, " Grey: no esxDOS                 Space: next page  ", s[22],
		"why: no esxDOS, on line 22 under the description; Space's hint at its end")
	assert.Equal(tt, []byte{0x07, 0x07, 0x47, 0x47}, []byte{h.M.Peek(0x5800 + 22*32 + 1), h.M.Peek(0x5800 + 22*32 + 20),
		h.M.Peek(0x5800 + 22*32 + 21), h.M.Peek(0x5800 + 22*32 + 30)}, "the note grey, the hint white")
	h = help(tt, testkit.PanelModeFiles, testkit.PanelFolder, testkit.PanelCanTapePanel|testkit.PanelCanCard, false)
	assert.True(tt, strings.HasPrefix(h.Screen()[22], " Grey: not on ZC "), "esxDOS there: the card's abilities not")
	h = help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false)
	assert.Equal(tt, "Space: next page", strings.TrimSpace(h.Screen()[22]), "none grey: Space's hint alone")
}

// ProfROM (its BASIC 48's LD-BYTES asks its service) mounts tapes and images with no esxDOS: T is there, in a folder
// that mounts a tape the images' keys too, nothing grey.
func TestHelpProfROM(tt *testing.T) {
	for _, c := range []struct {
		name        string
		medium, can byte
	}{
		{"drive", testkit.PanelDrive, testkit.PanelCanCard},
		{"folder", testkit.PanelFolder, testkit.PanelCanCard | testkit.PanelCanTape},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			panels := make([]byte, testkit.PanelsSize)
			panels[testkit.PanelsMedium], panels[testkit.PanelsCan] = c.medium, c.can
			h := &testkit.Host{Plugin: testkit.Plugin(tt, "HELP"), File: make([]byte, 16), Name: "FILE.TXT", Panels: panels}
			require.NoError(tt, h.Start())
			copy(h.M.ROM[0x567:], []byte{0xCF, 0x94})
			require.NoError(tt, h.Run(50))
			assert.Equal(tt, "Space: next page", strings.TrimSpace(h.Screen()[22]), "none grey")
		})
	}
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
