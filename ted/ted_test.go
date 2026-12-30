// The text editor Ted on the plugins' kit's host (testkit): the text shown, moved through and edited, saved through
// QC's writer as a new file, the end asked for.
package ted

import (
	"bytes"
	"fmt"
	"slices"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// Key codes as FnKey gives them (the ROM's).
const (
	keyCapsLock = 6
	keyEdit     = 7
	keyLeft     = 8
	keyRight    = 9
	keyDown     = 10
	keyUp       = 11
	keyDelete   = 12
	keyEnter    = 13
	keyExtend   = 14
	keyGraph    = 15
)

// edited starts the editor on the file (TEXT.TXT, the link TXT) on the machine c, gives it the keys (a string's
// characters each a key, a byte a key) a frame apart and runs it till they are taken and the screen is drawn.
func edited(tt *testing.T, c testkit.Clone, file []byte, keys ...any) *testkit.Host {
	tt.Helper()
	h := testkit.Start(tt, c, false, "TEXT.TXT", file, "SYS/QC/PLUGINS/MENU.INI", []byte("TED:txt\r\n"), "SYS/QC/PLUGINS/TED", testkit.Plugin(tt, "TED"))
	require.NoError(tt, h.Run(5))
	press(tt, h, keys...)
	return h
}

// withPanels is edited on "hello" with no keys, in a panel of the kind medium that can do can.
func withPanels(tt *testing.T, c testkit.Clone, medium, can byte) *testkit.Host {
	tt.Helper()
	h := testkit.Start(tt, c, false, "TEXT.TXT", []byte("hello\r"), "SYS/QC/PLUGINS/MENU.INI", []byte("TED:txt\r\n"), "SYS/QC/PLUGINS/TED", testkit.Plugin(tt, "TED"))
	h.Panels = make([]byte, testkit.PanelsSize)
	h.Panels[testkit.PanelsMedium], h.Panels[testkit.PanelsCan] = medium, can
	require.NoError(tt, h.Run(5))
	return h
}

// press gives the keys one a frame and runs on till the editor has drawn after the last (or has ended).
func press(tt *testing.T, h *testkit.Host, keys ...any) {
	tt.Helper()
	run := func(n int) {
		if h.Reason < 0 {
			require.NoError(tt, h.Run(n))
		}
	}
	for _, k := range keys {
		switch k := k.(type) {
		case string:
			for _, c := range []byte(k) {
				h.Key(c)
				run(2)
			}
		case int:
			h.Key(byte(k))
			run(2)
		}
	}
	run(40)
}

// text is the editor's text: the window's bytes up to its end.
func text(tt *testing.T, h *testkit.Host) []byte {
	tt.Helper()
	at := testkit.Sym(tt, "ted.sym", "ed.textEnd")
	end := int(h.M.Peek(at)) | int(h.M.Peek(at+1))<<8
	return bytes.Clone(h.Page(0)[:end-0xC000])
}

// row is line n of the screen as FnPrint left it, its spaces at the end cut.
func row(h *testkit.Host, n int) string { return strings.TrimRight(string(h.Text[n][:]), " ") }

func TestKitEdDescribed(tt *testing.T) {
	rules := string(testkit.Plugin(tt, "MENU.INI"))
	require.Contains(tt, rules, "Ted|E*;Minimal text editor, files to 16K\r\n")
}

// A new text (E on a folder: a nameless file of no bytes in the pages): an empty text, line 22 "New file"; Graph
// asks the name in an empty field and makes the file the answer names.
func TestKitEdNewText(tt *testing.T) {
	h := &testkit.Host{Plugin: testkit.Plugin(tt, "TED"), File: []byte{}, Pages: testkit.Pentagon512.Pages,
		ROM: testkit.ROM(), InPages: true, Frame: testkit.Pentagon512.Frame}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(5))
	press(tt, h)
	assert.True(tt, strings.HasPrefix(row(h, 22), "New file "), "%q", row(h, 22))
	assert.Empty(tt, text(tt, h))
	press(tt, h, "hi", keyGraph)
	assert.Equal(tt, "Save file: _       \xF3", row(h, 23), "an empty field")
	press(tt, h, "NOTE", keyGraph, "TXT", keyEnter)
	require.True(tt, h.Published, "the file made: %q", row(h, 23))
	assert.Equal(tt, "\x05NOTE    TXT", string(h.Created[:12]), "the answer's name")
	assert.Equal(tt, "hi", string(h.Written))
	assert.Equal(tt, "Saved.", row(h, 23))
	press(tt, h, "!", keyGraph)
	assert.Equal(tt, "hi!", string(h.Written), "the named file again, no question")
	assert.True(tt, strings.HasPrefix(row(h, 22), "NOTE.TXT "), row(h, 22))
}

// A text shown a line a row from the top (CR, LF and CR LF line ends all), line 22 the name and the cursor's place,
// line 23 the keys; a key typed at the cursor (the first line's start), its row drawn again.
func TestKitEd(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("one\rtwo\nthree\r\nfour"), "X")
	assert.Equal(tt, "Xone", row(h, 0))
	assert.Equal(tt, "two", row(h, 1))
	assert.Equal(tt, "three", row(h, 2))
	assert.Equal(tt, "four", row(h, 3))
	assert.Equal(tt, "", row(h, 4))
	assert.True(tt, strings.HasPrefix(row(h, 22), "TEXT.TXT"), row(h, 22))
	assert.Contains(tt, row(h, 22), "L    1 C    2 *")
	assert.True(tt, strings.HasPrefix(row(h, 23), "Ext S  Save  Ext F  Find  Ext H  Help  Edit  Exit"), row(h, 23))
	assert.Equal(tt, "Xone\rtwo\nthree\r\nfour", string(text(tt, h)))
	assert.Equal(tt, -1, h.Reason, "editing")
	assert.Empty(tt, h.Broken)
}

// A message replaces the highlighted shortcut bar with its ordinary colour.
func TestKitEdMessageColour(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("hello"))
	const bar = 0x5800 + 23*32
	shortcutColours := bytes.Clone(h.M.Bytes(bar, 32))
	require.Contains(tt, shortcutColours, byte(0x68), "shortcut highlights")
	press(tt, h, keyExtend)
	require.Equal(tt, "Ext: S save,D line,F find,G go,C code,R cyr,H help", row(h, 23))
	require.Equal(tt, bytes.Repeat([]byte{0x30}, 32), h.M.Bytes(bar, 32))
	press(tt, h, "z")
	require.Equal(tt, shortcutColours, h.M.Bytes(bar, 32), "highlights restored")
}

// Ext's menu takes its letter as the keyboard gives it: Ext held on past the ROM's repeat (Ext again), Symbol Shift
// still down (S its NOT token, H its ^), Caps Shift (a capital). It waits till all the keys are let go first.
func TestKitEdExtendShifts(tt *testing.T) {
	cases := []struct {
		name  string
		held  []string // the keys down as the letter comes
		codes []int    // FnKey's codes from Ext on
		help  bool
	}{
		{"Ext repeated", []string{"s"}, []int{keyExtend, keyExtend, 's'}, false},
		{"symbol shift S", []string{"symbol", "s"}, []int{keyExtend, 0xC3}, false},
		{"symbol shift H", []string{"symbol", "h"}, []int{keyExtend, '^'}, true},
		{"caps shift H", []string{"caps", "h"}, []int{keyExtend, 'H'}, true},
	}
	for _, c := range cases {
		tt.Run(c.name, func(tt *testing.T) {
			h := edited(tt, testkit.Pentagon512, []byte("hello"))
			h.M.Hold("caps", "symbol")
			for _, k := range c.codes[:len(c.codes)-1] {
				h.Key(byte(k))
				require.NoError(tt, h.Run(2))
			}
			require.NoError(tt, h.Run(40))
			require.Equal(tt, "Ext: S save,D line,F find,G go,C code,R cyr,H help", row(h, 23), "Ext held: the menu waits")
			h.M.Release()
			require.NoError(tt, h.Run(2))
			h.M.Hold(c.held...)
			h.Key(byte(c.codes[len(c.codes)-1]))
			require.NoError(tt, h.Run(2))
			h.M.Release()
			require.NoError(tt, h.Run(40))
			if c.help {
				assert.Equal(tt, "Editor help", row(h, 0))
			} else {
				assert.Contains(tt, row(h, 23), "Save file: ")
			}
		})
	}
}

// Ext with Caps Shift stuck down (as an emulator may leave it): the menu takes a letter all the same, Caps Shift+H the
// help, and any key closes the help (as QC's), Caps Shift+X too, nothing typed. Ext again leaves the menu.
func TestKitEdExtendStuck(tt *testing.T) {
	h := edited(tt, testkit.Pentagon512, []byte("hello"))
	step := func(code byte, held ...string) {
		h.M.Release()
		h.M.Hold(held...)
		h.Key(code)
		require.NoError(tt, h.Run(2))
		h.M.Release()
		h.M.Hold("caps")
		require.NoError(tt, h.Run(40))
	}
	step(keyExtend, "caps", "symbol")
	require.True(tt, strings.HasPrefix(row(h, 23), "Ext"), row(h, 23))
	step('H', "caps", "h")
	require.Equal(tt, "Editor help", row(h, 0), "Caps Shift held: H")
	step('X', "caps", "x")
	assert.Equal(tt, "hello", row(h, 0), "any key closes the help")
	assert.Equal(tt, "hello", string(text(tt, h)))

	h = edited(tt, testkit.Pentagon512, []byte("hello"))
	keys := row(h, 23)
	for range 2 {
		h.M.Hold("caps", "symbol")
		h.Key(keyExtend)
		require.NoError(tt, h.Run(2))
		h.M.Release()
		require.NoError(tt, h.Run(5))
	}
	require.NoError(tt, h.Run(40))
	assert.Equal(tt, keys, row(h, 23), "Ext again: the menu left")
	press(tt, h, "s")
	assert.Equal(tt, "shello", string(text(tt, h)))
	assert.Empty(tt, h.Prompts)
	assert.Empty(tt, h.Broken)
}

// The arrows: right across a line end (CR LF as one) to the next line's start, left back over it; down and up at the
// column of the last move sideways or edit (as nano), a shorter line's end.
func TestKitEdMoves(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("ab\r\ncd"), keyRight, keyRight, keyRight, "X")
	assert.Equal(tt, "ab\r\nXcd", string(text(tt, h)), "right past the line end")
	press(tt, h, keyLeft, keyLeft, "Y")
	assert.Equal(tt, "abY\r\nXcd", string(text(tt, h)), "left back over it")

	h = edited(tt, testkit.Spectrum128, []byte("abcdef\r\nxy\r\nklmnop"), keyRight, keyRight, keyRight, keyRight,
		keyDown, "1")
	assert.Equal(tt, "xy1", row(h, 1), "down at column 4: the shorter line's end")
	press(tt, h, keyDown, "2")
	assert.Equal(tt, "klm2nop", row(h, 2), "the column of the last edit (3)")
	press(tt, h, keyUp, keyUp, "3")
	assert.Equal(tt, "abcd3ef", row(h, 0), "up twice: the shorter line's end, then column 4")
	assert.Contains(tt, row(h, 22), "L    1 C    6")
	assert.Empty(tt, h.Broken)
}

// Enter splits the line with the file's line end (its first one's: CR LF here, CR in a file of none); Delete takes
// the character before the cursor, a line end as one, joining the lines.
func TestKitEdLines(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("ab\r\ncd"), keyRight, keyEnter, "Z")
	assert.Equal(tt, "a\r\nZb\r\ncd", string(text(tt, h)))
	assert.Equal(tt, []string{"a", "Zb", "cd"}, []string{row(h, 0), row(h, 1), row(h, 2)})
	press(tt, h, keyLeft, keyDelete)
	assert.Equal(tt, "aZb\r\ncd", string(text(tt, h)), "the CR LF taken as one")
	assert.Equal(tt, []string{"aZb", "cd", ""}, []string{row(h, 0), row(h, 1), row(h, 2)})
	h = edited(tt, testkit.Spectrum128, []byte("ab"), keyRight, keyEnter)
	assert.Equal(tt, "a\rb", string(text(tt, h)), "no line end in the file: CR")
	assert.Empty(tt, h.Broken)
}

// Delete at the start of the screen's top line, the text scrolled: the line joined to the one above, which is the top
// one then, the rows and the line's number right. A deleted character that leaves a CR and an LF of two line ends side
// by side in the top row does not stop the next key.
func TestKitEdDeleteTopRow(tt *testing.T) {
	for _, end := range []string{"\r", "\n", "\r\n"} {
		tt.Run(fmt.Sprintf("%q", end), func(tt *testing.T) {
			var file strings.Builder
			for i := range 60 {
				fmt.Fprintf(&file, "line %d%s", i, end)
			}
			keys := []any{0xC8} // the text's end: the empty last line on the bottom row
			for range 21 {
				keys = append(keys, keyUp)
			}
			h := edited(tt, testkit.Pentagon512, []byte(file.String()), keys...)
			require.Equal(tt, "line 39", row(h, 0))
			require.Contains(tt, row(h, 22), "L   40 C    1")
			press(tt, h, keyDelete)
			assert.Equal(tt, strings.Replace(file.String(), "line 38"+end, "line 38", 1), string(text(tt, h)))
			assert.Contains(tt, row(h, 22), "L   39 C    8 *")
			assert.Equal(tt, []string{"line 38line 39", "line 40", "line 59", ""}, []string{row(h, 0), row(h, 1), row(h, 20), row(h, 21)})
			press(tt, h, keyUp)
			assert.Contains(tt, row(h, 22), "L   38 C    8 *", "the keys go on")
			assert.Empty(tt, h.Broken)
		})
	}
	tt.Run("a CR and an LF met", func(tt *testing.T) {
		file := strings.Repeat("x\r", 30) + "A\n" + strings.Repeat("y\r", 30)
		h := edited(tt, testkit.Pentagon512, []byte(file), 0xC8)
		for range 31 {
			press(tt, h, keyUp)
		}
		require.Equal(tt, "A", row(h, 0))
		press(tt, h, keyRight, keyDelete, keyUp, "z")
		assert.Equal(tt, strings.Replace(file, "x\rA\n", "zx\r\n", 1), string(text(tt, h)), "the keys go on")
		assert.Empty(tt, h.Broken)
	})
}

// A line past the screen's 51 columns: the cursor going past the right edge moves the rows sideways (it at column 38
// then: 13 columns on), back past the left edge moves them back (it at column 12 then, or the line's start).
func TestKitEdShift(tt *testing.T) {
	line := []byte(strings.Repeat("0123456789", 7)) // 70 characters
	keys := []any{}
	for range 55 {
		keys = append(keys, keyRight)
	}
	h := edited(tt, testkit.Spectrum128, append(line, "\rnext"...), keys...)
	assert.Equal(tt, string(line[13:64]), row(h, 0), "shifted at column 51 by 13: column 51 at 38")
	assert.Contains(tt, row(h, 22), "C   56")
	assert.Equal(tt, "", row(h, 1), "the next line shorter than the shift")
	for range 50 {
		keys = append(keys[:0], keyLeft)
		press(tt, h, keys...)
	}
	assert.Equal(tt, string(line[:51]), row(h, 0), "back: no shift")
	assert.Empty(tt, h.Broken)
}

// Graph saves the open file in the active panel. Line 23 confirms it and the star goes away.
// On a Spectrum 128 (one
// working page) no saving: line 23 tells why. The question cancelled (ErrCancelled): not saved, the star kept.
func TestKitEdSave(tt *testing.T) {
	h := edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyGraph)
	require.True(tt, h.Published, "the file made")
	assert.Equal(tt, byte(testkit.CreateHere|testkit.CreateReplace|testkit.CreateSized), h.Created[0])
	assert.Equal(tt, "TEXT    TXT\x00\x80", string(h.Created[1:]))
	assert.EqualValues(tt, len(h.Written), h.CreateSize)
	assert.Empty(tt, h.Prompts)
	assert.Equal(tt, "Ahello\r", string(h.Written))
	assert.Equal(tt, "Saved.", row(h, 23))
	assert.NotContains(tt, row(h, 22), "*")
	assert.Equal(tt, "Ahello", row(h, 0), "the text drawn again")
	press(tt, h, "B")
	assert.True(tt, strings.HasPrefix(row(h, 23), "Ext S  Save  Ext F  Find  Ext H  Help  Edit  Exit"), "keys restored")

	h = edited(tt, testkit.Spectrum128, []byte("hello\r"), "A", keyGraph)
	assert.True(tt, h.Published, "one work page is enough")
	assert.Equal(tt, "Ahello\r", string(h.Written))
	assert.Equal(tt, "Saved.", row(h, 23))

	h = edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyExtend, "s", keyEdit)
	assert.False(tt, h.Published)
	assert.Equal(tt, "Not saved.", row(h, 23))
	assert.Contains(tt, row(h, 22), "*")
	assert.Empty(tt, h.Broken)
}

// A place that takes no writing: "Not saved: read only." On 48K (one page, no direct paging) the panel without
// PanelCanWrite (a drive's under esxDOS), not "too little memory". On 128K FnCreate's ErrNotAllowed (Graph) and the
// panel without it for Save as (placeGet, past the name), not "the disk failed".
func TestKitEdSaveReadOnly(tt *testing.T) {
	tt.Run("48K, PanelCanWrite cleared", func(tt *testing.T) {
		h := withPanels(tt, testkit.Spectrum128, 0, testkit.PanelSinglePlace|testkit.PanelCanRun)
		h.NoDirectPaging = true
		press(tt, h, "A", keyGraph)
		assert.Nil(tt, h.Created)
		assert.Equal(tt, "Not saved: read only.", row(h, 23))
		assert.Contains(tt, row(h, 22), "*", "the edit is still unsaved")
		assert.Empty(tt, h.Broken)
	})
	tt.Run("128K, ErrNotAllowed", func(tt *testing.T) {
		h := edited(tt, testkit.Pentagon512, []byte("hello\r"), "A")
		h.CreateErr = testkit.ErrNotAllowed
		press(tt, h, keyGraph)
		assert.False(tt, h.Published)
		assert.Equal(tt, "Not saved: read only.", row(h, 23))
		assert.Contains(tt, row(h, 22), "*", "the edit is still unsaved")

		h = withPanels(tt, testkit.Pentagon512, 0, testkit.PanelCanRun)
		press(tt, h, "A", keyExtend, "s", keyEnter)
		assert.Nil(tt, h.Created)
		assert.Equal(tt, "Not saved: read only.", row(h, 23))
		assert.Empty(tt, h.Broken)
	})
}

func TestKitEdDiskFull(tt *testing.T) {
	h := edited(tt, testkit.Pentagon512, []byte("hello\r"), "A")
	h.CreateErr = testkit.ErrFull
	press(tt, h, keyGraph)
	assert.Equal(tt, "Not saved: disk full.", row(h, 23))
	assert.Equal(tt, "Ahello\r", string(text(tt, h)), "the edit is still in memory")
	assert.Contains(tt, row(h, 22), "*", "the edit is still unsaved")
	assert.Nil(tt, h.Created)
	assert.False(tt, h.Published)
	assert.Equal(tt, -1, h.Reason, "still editing")
}

// Edit goes back to QC (ReasonEnd); a changed text asked first: n leaves it unsaved, y saves it then leaves, another
// key goes on editing. Caps Lock (the editor's own) types the letters as capitals.
func TestKitEdLeave(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("hello\r"), keyEdit)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "unchanged: back at once")

	h = edited(tt, testkit.Spectrum128, []byte("hello\r"), "A", keyEdit)
	assert.Equal(tt, "Save the changes? Y/N", row(h, 23))
	press(tt, h, " ")
	assert.Equal(tt, -1, h.Reason, "another key: editing on")
	assert.True(tt, strings.HasPrefix(row(h, 23), "Ext S  Save  Ext F  Find  Ext H  Help  Edit  Exit"))
	press(tt, h, keyEdit, "n")
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "n: back unsaved")
	assert.Nil(tt, h.Created)

	h = edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyEdit, "y")
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "y: saved, back")
	assert.True(tt, h.Published)
	assert.Empty(tt, h.Prompts)
	assert.Equal(tt, "Ahello\r", string(h.Written))

	h = edited(tt, testkit.Spectrum128, []byte("x"), keyCapsLock, "ab1", keyCapsLock, "c")
	assert.Equal(tt, "AB1cx", string(text(tt, h)), "Caps Lock's capitals, letters alone")
	press(tt, h, keyCapsLock)
	assert.Contains(tt, row(h, 22), "CAPS")
	press(tt, h, keyEdit, "n")
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken, "QC's system variables not written")
}

// A file of 16384 bytes and more is not edited: its error.
func TestKitEdTooLong(tt *testing.T) {
	h := testkit.Start(tt, testkit.Spectrum128, false, "TEXT.TXT", make([]byte, 0x4000), "SYS/QC/PLUGINS/MENU.INI", []byte("TED:txt\r\n"), "SYS/QC/PLUGINS/TED",
		testkit.Plugin(tt, "TED"))
	require.NoError(tt, h.Run(5))
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Equal(tt, "Too long to edit: 16383 bytes at most", h.ErrorText)
}

func TestKitEdReplace(tt *testing.T) {
	h := edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyExtend, "s")
	h.CreateErr = testkit.ErrExists
	assert.Equal(tt, "Save file: _EXT    \xF3TXT", row(h, 23), "the file's name offered")
	press(tt, h, "OTHER", keyEnter)
	assert.Contains(tt, []string{"Replace? _", "Replace? N"}, row(h, 23))
	press(tt, h, "y", keyEnter)
	require.True(tt, h.Published)
	assert.Empty(tt, h.Prompts, "QC asks nothing")
	assert.Equal(tt, byte(testkit.CreateHere|testkit.CreateReplace), h.Created[0])
	assert.Equal(tt, "Ahello\r", string(h.Written))
}

func TestKitEdSameFatName(tt *testing.T) {
	h := withPanels(tt, testkit.Pentagon512, 1, testkit.PanelCanWrite) // PanelFolder
	h.CreateErr = testkit.ErrExists
	press(tt, h, "A", keyExtend, "s", "text", keyGraph, "txt", keyEnter)
	require.True(tt, h.Published)
	assert.Equal(tt, byte(testkit.CreateHere|testkit.CreateReplace|testkit.CreateSized), h.Created[0])
	assert.Equal(tt, "TEXT    TXT\x00\x80", string(h.Created[1:]))
	assert.EqualValues(tt, len(h.Written), h.CreateSize)
}

// A folder's writer refuses (ErrParameter) the file's own save where its name in the panel is only the short one of a
// long one: "read only", as a place that takes no writing; a name asked for that it can't take: "Not saved.".
// Neither is the disk's failure, and the text stays unsaved.
func TestKitEdRefusedName(tt *testing.T) {
	for _, c := range []struct {
		name string
		keys []any
		told string
	}{
		{"its own save", []any{"A", keyGraph}, "Not saved: read only."},
		{"a name asked for", []any{"A", keyExtend, "s", "OTHER", keyEnter}, "Not saved."},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := withPanels(tt, testkit.Pentagon512, 1, testkit.PanelCanWrite) // PanelFolder
			h.CreateErr = testkit.ErrParameter
			press(tt, h, c.keys...)
			assert.False(tt, h.Published)
			assert.Equal(tt, c.told, row(h, 23))
			assert.Contains(tt, row(h, 22), "*", "the edit is still unsaved")
			assert.Empty(tt, h.Broken)
		})
	}
}

// A new file of a folder gets a name of FAT's: its letters capitals, a space and the signs FAT doesn't take "_".
func TestKitEdNewFatName(tt *testing.T) {
	h := withPanels(tt, testkit.Pentagon512, 1, testkit.PanelCanWrite) // PanelFolder
	press(tt, h, "A", keyExtend, "s", "my note", keyGraph, "doc", keyEnter)
	require.True(tt, h.Published, row(h, 23))
	assert.Equal(tt, "MY_NOTE DOC", string(h.Created[1:12]))
}

// Past a save under another name the editor edits that file: line 22 names it, Graph and an exit's Y write it with no
// question and Save as offers it. A refused one keeps the file edited till then. A drive's file keeps its extension's
// last two characters as its start address, #8000 with none.
func TestKitEdSaveAs(tt *testing.T) {
	own := byte(testkit.CreateHere | testkit.CreateReplace | testkit.CreateSized)
	h := edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyExtend, "s", "OTHER", keyGraph, "DOC", keyEnter)
	require.True(tt, h.Published)
	assert.Equal(tt, "\x05OTHER   DOCOC", string(h.Created))
	assert.True(tt, strings.HasPrefix(row(h, 22), "OTHER.DOC "), row(h, 22))
	assert.NotContains(tt, row(h, 22), "*")
	press(tt, h, "B", keyGraph)
	assert.Equal(tt, string(own)+"OTHER   DOCOC", string(h.Created), "Graph writes the new file")
	assert.Equal(tt, "ABhello\r", string(h.Written))
	press(tt, h, keyExtend, "s")
	assert.Equal(tt, "Save file: _THER   \xF3DOC", row(h, 23), "its name offered")

	h.CreateErr = testkit.ErrFull
	press(tt, h, "THIRD", keyEnter)
	assert.Equal(tt, "Not saved: disk full.", row(h, 23))
	assert.True(tt, strings.HasPrefix(row(h, 22), "OTHER.DOC "), row(h, 22))
	h.CreateErr = testkit.ErrExists
	press(tt, h, keyExtend, "s", "THIRD", keyEnter, "n", keyEnter)
	assert.Equal(tt, "Not saved.", row(h, 23))
	assert.True(tt, strings.HasPrefix(row(h, 22), "OTHER.DOC "), row(h, 22))
	press(tt, h, keyExtend, "s", "FOURTH", keyGraph, "C  ", keyEnter, "y", keyEnter)
	assert.Equal(tt, "\x03FOURTH  C  \x00\x80", string(h.Created), "a taken name replaced")
	assert.True(tt, strings.HasPrefix(row(h, 22), "FOURTH.C "), row(h, 22))
	h.CreateErr = 0
	press(tt, h, "C", keyEdit, "y")
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Equal(tt, string(own)+"FOURTH  C  \x00\x80", string(h.Created), "the exit's Y writes it")
	assert.Equal(tt, "ABChello\r", string(h.Written))
	assert.Empty(tt, h.Broken)

	h = edited(tt, testkit.Pentagon512, []byte("hello\r"), "A", keyExtend, "s", "OTHER", keyEnter, keyEdit)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason, "saved: no question at the exit")
}

// Ext D takes the cursor's line with its line end (as nano's ^K), the cursor at the start of the line in its place;
// the last line, with no line end, left empty; an empty last line nothing.
func TestKitEdLineDelete(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("one\r\ntwo\r\nthree"), keyDown, keyRight, keyExtend, "d", "X")
	assert.Equal(tt, "one\r\nXthree", string(text(tt, h)), "the line and its CR LF")
	assert.Equal(tt, []string{"one", "Xthree", ""}, []string{row(h, 0), row(h, 1), row(h, 2)})
	h = edited(tt, testkit.Spectrum128, []byte("a\nb"), keyExtend, "d", "Y")
	assert.Equal(tt, "Yb", string(text(tt, h)), "the first line")
	h = edited(tt, testkit.Spectrum128, []byte("ab\ncd"), keyDown, keyRight, keyExtend, "d", "Z")
	assert.Equal(tt, "ab\nZ", string(text(tt, h)), "the last line, no line end: empty")
	h = edited(tt, testkit.Spectrum128, []byte("ab\n"), keyDown, keyExtend, "d")
	assert.Equal(tt, "ab\n", string(text(tt, h)), "an empty last line: nothing")
	assert.NotContains(tt, row(h, 22), "*", "not changed")
	assert.Empty(tt, h.Broken)
}

// numbered is a text of n lines "L1".."Ln", LF ends, none after the last.
func numbered(n int) []byte {
	var b []byte
	for i := 1; i <= n; i++ {
		if i > 1 {
			b = append(b, '\n')
		}
		b = append(b, fmt.Sprintf("L%d", i)...)
	}
	return b
}

// The pages, as the text viewer's (True video and Inv video: Caps Shift+3 and 4): the cursor and the top a screen's
// 22 lines up or down at the column wanted, the top no lower than the last screen's; Home (Symbol Shift+Q) the text's
// start, End (Symbol Shift+E) its end, its line on the bottom row.
func TestKitEdPages(tt *testing.T) {
	const pageUp, pageDown, home, end = 4, 5, 0xC7, 0xC8
	h := edited(tt, testkit.Spectrum128, numbered(60), keyRight, pageDown)
	assert.Equal(tt, "L23", row(h, 0), "a page down")
	assert.Contains(tt, row(h, 22), "L   23 C    2", "at the column wanted")
	press(tt, h, pageDown)
	assert.Equal(tt, "L39", row(h, 0), "the last screen's top")
	assert.Equal(tt, "L60", row(h, 21))
	assert.Contains(tt, row(h, 22), "L   45 C    2")
	press(tt, h, pageDown)
	assert.Contains(tt, row(h, 22), "L   60 C    2", "the last line")
	press(tt, h, pageDown)
	assert.Contains(tt, row(h, 22), "L   60 C    2", "nothing past it")
	press(tt, h, pageUp)
	assert.Equal(tt, "L17", row(h, 0), "a page up")
	assert.Contains(tt, row(h, 22), "L   38 C    2")
	press(tt, h, home)
	assert.Equal(tt, "L1", row(h, 0))
	assert.Contains(tt, row(h, 22), "L    1 C    1", "Home")
	press(tt, h, end)
	assert.Equal(tt, "L39", row(h, 0))
	assert.Equal(tt, "L60", row(h, 21), "End: its line on the bottom row")
	assert.Contains(tt, row(h, 22), "L   60 C    4")
	press(tt, h, "X")
	assert.Equal(tt, "L60X", row(h, 21))
	press(tt, h, pageUp, pageUp, pageUp)
	assert.Equal(tt, "L1", row(h, 0), "up to the start")
	assert.Contains(tt, row(h, 22), "L    1 C    3", "the first line, its end short of the column wanted")
	assert.Empty(tt, h.Broken)
}

// Ext F finds a text (the field "Find: " in the keys' row) from the cursor on, Latin letters in either case, the
// next one on a repeat; "Not found." past the last, the cursor kept. Ext G goes to a line's start: 0 the first, a
// number past the lines the last; its line in the screen's middle if it was off the screen.
func TestKitEdFind(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("alpha\nthe NeEdLe one\nbeta\nneedle two\r\nNEEDLE"))
	find := func(text string) {
		press(tt, h, keyExtend, "f")
		assert.Equal(tt, "Find: _", row(h, 23), "the field emptied")
		assert.NotEmpty(tt, row(h, 0), "the text stays")
		press(tt, h, text, keyEnter)
	}
	find("needle")
	assert.Contains(tt, row(h, 22), "L    2 C    5", "either case")
	find("")
	assert.Contains(tt, row(h, 22), "L    4 C    1", "the field's last text: the next one")
	find("")
	assert.Contains(tt, row(h, 22), "L    5 C    1", "the text's last bytes")
	find("")
	assert.Equal(tt, "Not found.", row(h, 23))
	assert.Contains(tt, row(h, 22), "L    5 C    1", "the cursor kept")
	press(tt, h, keyUp)
	find("ALPHA")
	assert.Equal(tt, "Not found.", row(h, 23), "behind the cursor")
	press(tt, h, keyExtend, "f", "n", keyEdit)
	assert.Contains(tt, row(h, 22), "L    4 C    1", "cancelled: kept")
	assert.True(tt, strings.HasPrefix(row(h, 23), "Ext S"), "the keys back")
	assert.Empty(tt, h.Prompts, "QC asks nothing")
	assert.Empty(tt, h.Broken)

	h = edited(tt, testkit.Spectrum128, numbered(60))
	for _, c := range []struct {
		answer    string
		line, top int
	}{{"40", 40, 29}, {"7", 7, 1}, {"999", 60, 39}, {"0", 1, 1}, {"99999", 60, 39}, {"12345", 60, 39}, {"1", 1, 1}} {
		press(tt, h, keyExtend, "g")
		assert.Equal(tt, "Go to line: _", row(h, 23))
		press(tt, h, c.answer, keyEnter)
		assert.Contains(tt, row(h, 22), fmt.Sprintf("L%5d C    1", c.line), c.answer)
		assert.Equal(tt, fmt.Sprintf("L%d", c.top), row(h, 0), c.answer)
	}
	assert.Empty(tt, h.Broken)
}

// TestKitEdFieldsEmptied: Ext F's and Ext G's fields are emptied before the question: a short text after a long one is
// found, a small line's number after a big one goes there. Enter on Ext F's empty field finds the last text again (after a cancel too), with none it does nothing;
// Enter on Ext G's empty field keeps the cursor.
func TestKitEdFieldsEmptied(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("alpha needle beta\nneedle\nzeta\nneedle"))
	press(tt, h, keyExtend, "f", keyEnter)
	assert.Contains(tt, row(h, 22), "L    1 C    1", "no text yet: nothing")
	assert.NotEqual(tt, "Not found.", row(h, 23))
	for _, c := range []struct {
		answer    string
		line, col int
	}{{"alpha needle", 1, 1}, {"needle", 1, 7}, {"", 2, 1}} {
		press(tt, h, keyExtend, "f", c.answer, keyEnter)
		assert.Contains(tt, row(h, 22), fmt.Sprintf("L%5d C%5d", c.line, c.col), "%q", c.answer)
	}
	press(tt, h, keyExtend, "f", "zeta", keyEdit)
	assert.Contains(tt, row(h, 22), "L    2 C    1", "cancelled: kept")
	press(tt, h, keyExtend, "f", keyEnter)
	assert.Contains(tt, row(h, 22), "L    4 C    1", "the last text kept through the cancel")
	assert.Empty(tt, h.Broken)

	h = edited(tt, testkit.Spectrum128, numbered(60))
	for _, c := range []struct {
		answer string
		line   int
	}{{"100", 60}, {"5", 5}, {"", 5}, {"x", 1}} {
		press(tt, h, keyExtend, "g")
		assert.Equal(tt, "Go to line: _", row(h, 23))
		press(tt, h, c.answer, keyEnter)
		assert.Contains(tt, row(h, 22), fmt.Sprintf("L%5d C    1", c.line), "%q", c.answer)
	}
	assert.Empty(tt, h.Broken)
}

// cp866 is s in cp866 (ASCII, Cyrillic, Ё, ё).
func cp866(s string) string {
	var b []byte
	for _, r := range s {
		switch {
		case r < 0x80:
			b = append(b, byte(r))
		case r >= 'А' && r <= 'п':
			b = append(b, byte(r-'А'+0x80))
		case r >= 'р' && r <= 'я':
			b = append(b, byte(r-'р'+0xE0))
		case r == 'Ё':
			b = append(b, 0xF0)
		case r == 'ё':
			b = append(b, 0xF1)
		default:
			panic(fmt.Sprintf("no cp866 %q", r))
		}
	}
	return string(b)
}

// The coding: a text with no 8-bit byte DOS, one in right UTF-8 UTF (the status line tells). UTF-8 shown in cp866
// (Ё and ё as Е and е on the Spectrum: QC's font lacks them), the cursor, Delete and the column by characters; Ext C
// switches the coding shown, the bytes kept.
func TestKitEdCoding(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte("hello"))
	assert.Contains(tt, row(h, 22), "L    1 C    1        DOS LAT", row(h, 22))

	h = edited(tt, testkit.Spectrum128, []byte("Привет, мир\r\nёлка Ёж"))
	assert.Contains(tt, row(h, 22), " UTF LAT", row(h, 22))
	assert.Equal(tt, cp866("Привет, мир"), row(h, 0))
	assert.Equal(tt, cp866("елка Еж"), row(h, 1))
	press(tt, h, keyRight, keyRight, "X")
	assert.Equal(tt, "ПрXивет, мир\r\nёлка Ёж", string(text(tt, h)))
	assert.Contains(tt, row(h, 22), "L    1 C    4", row(h, 22))
	press(tt, h, keyDelete, keyDelete)
	assert.Equal(tt, "Пивет, мир\r\nёлка Ёж", string(text(tt, h)), "a character's two bytes")
	press(tt, h, keyDown, keyRight, keyRight)
	assert.Contains(tt, row(h, 22), "L    2 C    4", row(h, 22))
	press(tt, h, keyUp, keyLeft)
	assert.Contains(tt, row(h, 22), "L    1 C    3", row(h, 22))
	press(tt, h, keyExtend, "c")
	assert.Contains(tt, row(h, 22), " DOS LAT", row(h, 22))
	assert.Equal(tt, "Пивет, мир\r\nёлка Ёж", string(text(tt, h)), "the bytes kept")
	assert.NotEqual(tt, cp866("Пивет, мир"), row(h, 0))
	press(tt, h, keyExtend, "c")
	assert.Contains(tt, row(h, 22), " UTF LAT", row(h, 22))
	assert.Equal(tt, cp866("Пивет, мир"), row(h, 0))
	assert.Empty(tt, h.Broken)

	many := strings.Repeat("ж", 16) // the coding told by 16 right sequences: a wrong one past them
	h = edited(tt, testkit.Spectrum128, []byte("\uFEFFa→b…c"+many+"\xD0d"))
	assert.Contains(tt, row(h, 22), " UTF LAT", row(h, 22))
	assert.Equal(tt, "?a?b.c"+cp866(many)+"?d", row(h, 0), "a BOM, an arrow cp866 lacks, the ellipsis, a lead byte cut short")
	press(tt, h, keyRight, keyRight, keyRight, keyDelete)
	assert.Equal(tt, "\uFEFFab…c"+many+"\xD0d", string(text(tt, h)), "the arrow's three bytes")
	assert.Empty(tt, h.Broken)

	h = edited(tt, testkit.Spectrum128, []byte("\xB3\xFCa\xF1\x86"))
	assert.Contains(tt, row(h, 22), " DOS LAT", "not UTF-8: %s", row(h, 22))
	assert.Equal(tt, "??a"+cp866("еЖ"), row(h, 0), "pseudographics and QC's own signs are not in its font")
	assert.Empty(tt, h.Broken)
}

// A UTF-8 line past the screen's 51 columns moved sideways by characters.
func TestKitEdCodingShift(tt *testing.T) {
	line := strings.Repeat("абвгдежзик", 7) // 70 characters
	keys := []any{}
	for range 55 {
		keys = append(keys, keyRight)
	}
	h := edited(tt, testkit.Spectrum128, []byte(line+"\rnext"), keys...)
	assert.Equal(tt, cp866(string([]rune(line)[13:64])), row(h, 0))
	assert.Contains(tt, row(h, 22), "C   56")
	for range 50 {
		press(tt, h, keyLeft)
	}
	assert.Equal(tt, cp866(string([]rune(line)[:51])), row(h, 0))
	press(tt, h, keyDown, 0xC8)
	assert.Contains(tt, row(h, 22), "L    2 C    5", row(h, 22))
	assert.Empty(tt, h.Broken)
}

// Ext R types Cyrillic, ЙЦУКЕН over the Latin keys (х, ъ also at Symbol Shift+Y, U: AND, OR; ё at £), capitals
// by Caps Shift and Caps Lock; in the file's coding: DOS a byte, UTF-8 two. Ext R again: Latin.
func TestKitEdRussian(tt *testing.T) {
	keys := []any{keyExtend, "r", "Ghbdtn", " ", keyCapsLock, "vbh", keyCapsLock, " ;`", 0xC6, 0xC5, "'", "/", "?", "1",
		keyCapsLock, "`", keyCapsLock}
	h := edited(tt, testkit.Spectrum128, []byte(""), keys...)
	assert.Contains(tt, row(h, 22), " DOS CYR", row(h, 22))
	assert.Equal(tt, cp866("Привет МИР жёхъэ.,1Ё"), string(text(tt, h)))
	press(tt, h, keyExtend, "r", "q")
	assert.Contains(tt, row(h, 22), " DOS LAT", row(h, 22))
	assert.Equal(tt, cp866("Привет МИР жёхъэ.,1Ёq"), string(text(tt, h)))

	h = edited(tt, testkit.Spectrum128, []byte("ё\r"), append(keys, keyDelete, keyLeft, keyDelete)...)
	assert.Contains(tt, row(h, 22), " UTF CYR", row(h, 22))
	assert.Equal(tt, "Привет МИР жёхъэ.1ё\r", string(text(tt, h)), "Delete: Ё, then the comma")
	assert.Equal(tt, cp866("Привет МИР жехъэ.1е"), row(h, 0))
	assert.Empty(tt, h.Broken)
}

// Symbol Shift with Y, U, F, G, S, D and A types the signs drawn on these keys (their tokens AND, OR, TO, THEN, NOT,
// STEP and STOP), Caps Lock or not; in Cyrillic Y and U are х and ъ. Another token and a click type nothing.
func TestKitEdSigns(tt *testing.T) {
	signs := []any{0xC6, 0xC5, 0xCC, 0xCB, 0xC3, 0xCD, 0xE2}
	keys := append(slices.Clone(signs), 0xAC, 0xE3, 0x82, keyCapsLock)
	keys = append(append(keys, signs...), keyCapsLock, keyExtend, "r")
	keys = append(append(keys, signs...), "f")
	for _, file := range []string{"", "ё\r"} {
		h := edited(tt, testkit.Spectrum128, []byte(file), keys...)
		want := `[]{}|\~[]{}|\~хъ{}|\~а` + file
		if file == "" {
			want = cp866(want)
		}
		assert.Equal(tt, want, string(text(tt, h)))
		assert.True(tt, strings.HasPrefix(row(h, 0), `[]{}|\~[]{}|\~`), row(h, 0))
		assert.Empty(tt, h.Broken)
	}
}

// Cyrillic has ";" and ":" at Symbol Shift+4 and 6 ("$", "&": a PC's Russian Shift+4 and 6), Caps Lock or not; Latin
// keeps "$" and "&".
func TestKitEdCyrillicSigns(tt *testing.T) {
	h := edited(tt, testkit.Spectrum128, []byte(""), keyExtend, "r", "$&", keyCapsLock, "$&", keyCapsLock,
		keyExtend, "r", "$&")
	assert.Equal(tt, ";:;:$&", string(text(tt, h)))
	assert.Empty(tt, h.Broken)
}
