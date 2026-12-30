// The menu Menu on the plugins' kit's host (testkit), the list of rules laid as QC lays it.
package menu

import (
	"fmt"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

const (
	keyPageUp   = 4 // Caps Shift+3
	keyPageDown = 5 // Caps Shift+4
	keyLeft     = 8 // Caps Shift+5
	keyRight    = 9 // Caps Shift+8
	keyDown     = 10
	keyUp       = 11
	keyEnter    = 13

	matchEnter   = 1
	matchKey     = 2
	matchNoInput = 4

	text, name, keyed, blue = 0x47, 0x07, 0x45, 0x48 // the colours: the columns', the cursor's bits
	shown                   = 21
)

// rule is a rule of the INI files that matches: its keys' codes, its text, its plugin's name, how it matches.
type rule struct {
	keys, text, name string
	match            byte
}

// list is what QC lays at #C000: refused, a folder's place, then the rules, ListEnd.
func list(refused byte, rules ...rule) []byte {
	b := []byte{refused, 0}
	for _, r := range rules {
		b = append(b, r.keys...)
		if r.text != "" {
			b = append(b, 1)
			b = append(b, r.text...)
		}
		b = append(b, 0)
		b = append(b, fmt.Sprintf("%-8s", r.name)...)
		b = append(b, r.match)
	}
	return append(b, 0xFF)
}

// open starts the menu with the list on the file FILE.TXT.
func open(tt *testing.T, h *testkit.Host, b []byte) *testkit.Host {
	tt.Helper()
	h.Plugin, h.File = testkit.Plugin(tt, "MENU"), b
	if h.Name == "" {
		h.Name = "FILE.TXT"
	}
	require.NoError(tt, h.Start())
	require.NoError(tt, h.Run(50))
	return h
}

func press(tt *testing.T, h *testkit.Host, keys ...byte) {
	tt.Helper()
	for _, k := range keys {
		h.Key(k)
		if h.Reason < 0 {
			require.NoError(tt, h.Run(20))
		}
	}
}

// rows are the list's lines as shown: the text, the name, the key, by "|"; an empty line "".
func rows(h *testkit.Host) []string {
	var out []string
	for y := 2; y < 23; y++ {
		row := field(h, y, 4, 34) + "|" + field(h, y, 180, 8) + "|" + field(h, y, 233, 4)
		if row == "||" {
			row = ""
		}
		out = append(out, row)
	}
	for len(out) > 0 && out[len(out)-1] == "" {
		out = out[:len(out)-1]
	}
	return out
}

// field is the text of n characters printed at x on line y, those since cleared left out.
func field(h *testkit.Host, y, x, n int) string {
	text := h.Text[y][x/5:][:n]
	var b []byte
	for i, c := range text {
		if lit(h, y, x+i*5) {
			b = append(b, c)
		} else {
			b = append(b, ' ')
		}
	}
	return strings.TrimSpace(string(b))
}

// lit tells if a pixel is set in the 5 columns from x on line y.
func lit(h *testkit.Host, y, x int) bool {
	for r := range 8 {
		base := uint16(0x4000 | (y&0x18)<<8 | r<<8 | (y&7)<<5)
		for i := x; i < x+5; i++ {
			if h.M.Peek(base+uint16(i/8))>>(7-i%8)&1 != 0 {
				return true
			}
		}
	}
	return false
}

func attribute(line, cell int) uint16 { return uint16(0x5800 + line*32 + cell) }

// cursorLine is the screen line on blue paper, the whole of it; -1: none.
func cursorLine(tt *testing.T, h *testkit.Host) int {
	tt.Helper()
	at := -1
	for y := 1; y < 23; y++ {
		if h.M.Peek(attribute(y, 0))&0x38 == 0 {
			continue
		}
		require.Equal(tt, -1, at, "two cursors")
		at = y
		for x := range 32 {
			want := byte(text)
			if x >= 28 {
				want = keyed
			}
			require.Equal(tt, want|blue, h.M.Peek(attribute(y, x)), "line %d, cell %d", y, x)
		}
	}
	return at
}

// ran is the plugin the menu left for: its name, its key, 1 with no file, its row.
type ran struct {
	name        string
	key, noFile byte
	row         byte
}

func left(tt *testing.T, h *testkit.Host) ran {
	tt.Helper()
	require.Equal(tt, testkit.ReasonRun, h.Reason)
	require.Empty(tt, h.Broken)
	b := h.M.Bytes(testkit.BlockAt, 11)
	return ran{strings.TrimRight(string(b[:8]), " "), b[8], b[9], b[10]}
}

func kit() []rule {
	return []rule{
		{"u", "Quick Reader", "QReader", matchKey},
		{"u", "Game", "Snake", matchNoInput},
		{"vVh", "Quick Viewer", "QView", matchEnter | matchKey},
		{"u", "Music", "FindTune", matchKey},
		{"P", "Packer", "Pack", matchKey},
		{"J", "Disk runner", "RunDisk", matchKey},
		{"/v", "Sprites", "ViewSPR", matchKey},
		{"e", "Editor", "Ted", matchKey},
	}
}

// Enter's plugin on top, the runner, the viewers and the editor, the other keys, no key; past an empty line the ones
// that need no file. The title the file's name, no words but the rows'.
func TestMenuRows(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0, kit()...))
	assert.Equal(tt, []string{"Quick Viewer|QView|V", "Disk runner|RunDisk|SS+R", "Sprites|ViewSPR|SS+V", "Editor|Ted|E",
		"Packer|Pack|CS+P", "Quick Reader|QReader|", "Music|FindTune|", "", "Game|Snake|"}, rows(h))
	assert.Equal(tt, "FILE.TXT", strings.TrimSpace(h.Screen()[0]))
	for _, y := range []int{1, 22, 23} {
		assert.Empty(tt, strings.TrimSpace(h.Screen()[y]), "line %d", y)
	}
	assert.Equal(tt, 2, cursorLine(tt, h))
	assert.Equal(tt, []byte{text, text, name, name, keyed, keyed}, []byte{
		h.M.Peek(attribute(3, 0)), h.M.Peek(attribute(3, 21)),
		h.M.Peek(attribute(3, 22)), h.M.Peek(attribute(3, 27)), h.M.Peek(attribute(3, 28)), h.M.Peek(attribute(3, 31))})
	assert.Equal(tt, []byte{0x05, 0x05, 0x05, 0x05}, []byte{h.M.Peek(attribute(0, 0)), h.M.Peek(attribute(0, 30)),
		h.M.Peek(attribute(23, 0)), h.M.Peek(attribute(23, 30))}, "the bands, no arrows")
	assert.Empty(tt, h.Broken)
}

// A key goes to the first rule that has it, as in the panel; the rule past it shows its next key.
func TestMenuKeyTaken(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0, rule{"v", "", "First", matchKey}, rule{"vV", "", "Second", matchKey},
		rule{"V", "", "Third", matchKey}))
	assert.Equal(tt, []string{"|First|V", "|Second|CS+V", "|Third|"}, rows(h))
	press(tt, h, 'V')
	assert.Equal(tt, ran{"Second", 'V', 0, 2}, left(tt, h))
}

// A key QC keeps for its own command is no rule's: the row shows its next key or none and the key does nothing here. It
// depends on the panel: a drive leaves Caps Shift+A..D, E, N and T to plugins, a folder Caps Shift+R.
func TestMenuKeyOfQC(tt *testing.T) {
	rules := []rule{{"c", "", "Copier", matchKey}, {"dz", "", "Second", matchKey}, {"A", "", "Mounter", matchKey},
		{"R", "", "Renamer", matchKey}, {"\xC3", "", "Symbol", matchKey}, {"O", "", "Free", matchKey}}
	for _, c := range []struct {
		place         byte // ListLong
		mounter, mask string
	}{{0xFF, "CS+A", ""}, {0, "", "CS+R"}, {1, "", ""}, {3, "", ""}} {
		b := list(0, rules...)
		b[1] = c.place
		h := open(tt, &testkit.Host{}, b)
		assert.ElementsMatch(tt, []string{"|Copier|", "|Second|Z", "|Mounter|" + c.mounter, "|Renamer|" + c.mask,
			"|Symbol|", "|Free|CS+O"}, rows(h), "place %d", c.place)
		press(tt, h, 'c')
		assert.Less(tt, h.Reason, 0, "C runs nothing")
		press(tt, h, 'z')
		assert.Equal(tt, ran{"Second", 'z', 0, 1}, left(tt, h))
	}
}

// A plugin named by two rules has one row: the first one's text, the first key found, Enter from either.
func TestMenuNameOnce(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0, rule{"u", "Reader", "QReader", matchKey}, rule{"e", "Editor", "Ted", matchKey},
		rule{"v", "Another", "QREADER", matchEnter | matchKey}, rule{"u", "App", "Both", matchNoInput},
		rule{"Z", "File", "Both", matchKey}))
	assert.Equal(tt, []string{"Reader|QReader|V", "Editor|Ted|E", "App|Both|CS+Z"}, rows(h))
	press(tt, h, keyEnter)
	assert.Equal(tt, ran{"QReader", 0, 0, 1}, left(tt, h), "Enter's rule: Enter's launch")
}

// Every row's own key runs it from any place, told that key. Enter and 0 run the cursor's row. The keys of QC's
// commands, u and h do nothing.
func TestMenuRuns(tt *testing.T) {
	for _, c := range []struct {
		keys []byte
		want ran
	}{
		{[]byte{keyEnter}, ran{"QView", 0, 0, 1}}, {[]byte{'0'}, ran{"QView", 0, 0, 1}},
		{[]byte{'v'}, ran{"QView", 'v', 0, 1}}, {[]byte{'<'}, ran{"RunDisk", 'J', 0, 2}},
		{[]byte{'/'}, ran{"ViewSPR", '/', 0, 3}}, {[]byte{'e'}, ran{"Ted", 'e', 0, 4}},
		{[]byte{'P'}, ran{"Pack", 'P', 0, 5}}, {[]byte{keyDown, keyEnter}, ran{"RunDisk", 'J', 0, 2}},
		{[]byte{keyRight, keyUp, keyEnter}, ran{"FindTune", 'u', 0, 7}},
		{[]byte{keyRight, '0'}, ran{"Snake", 'u', 1, 8}},
	} {
		h := open(tt, &testkit.Host{}, list(0, kit()...))
		press(tt, h, c.keys...)
		assert.Equal(tt, c.want, left(tt, h), "%q", c.keys)
	}
	h := open(tt, &testkit.Host{}, list(0, kit()...))
	press(tt, h, 'c', 'm', 'd', 'r', 'u', 'h', 'J', ' ', 'V', 1, 0xC7)
	assert.Equal(tt, -1, h.Reason)
	assert.Equal(tt, 2, cursorLine(tt, h))
	press(tt, h, testkit.KeyEdit)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)
	assert.Empty(tt, h.Broken)
}

// An application (U with no files on its line) stands below with the key it has, once, and takes the file if that key
// does. Where no rule takes a file it is told that there is none.
func TestMenuApplication(tt *testing.T) {
	both := rule{"Ou", "Converter", "ConvDisk", matchKey | matchNoInput}
	game := rule{"u", "Game", "Snake", matchNoInput}
	viewer := rule{"v", "Viewer", "QView", matchKey}
	h := open(tt, &testkit.Host{}, list(0, both, game, viewer))
	assert.Equal(tt, []string{"Viewer|QView|V", "", "Converter|ConvDisk|CS+O", "Game|Snake|"}, rows(h))
	assert.Equal(tt, 2, cursorLine(tt, h))
	press(tt, h, 'O')
	assert.Equal(tt, ran{"ConvDisk", 'O', 0, 2}, left(tt, h))

	h = open(tt, &testkit.Host{}, list(0, both, game, viewer))
	press(tt, h, keyDown, 13)
	assert.Equal(tt, ran{"ConvDisk", 'O', 0, 2}, left(tt, h))

	h = open(tt, &testkit.Host{}, list(0, rule{"Ou", "Converter", "ConvDisk", matchNoInput}, game))
	assert.Equal(tt, []string{"Converter|ConvDisk|CS+O", "Game|Snake|"}, rows(h))
	press(tt, h, 'O')
	assert.Equal(tt, ran{"ConvDisk", 'O', 1, 1}, left(tt, h))

	// Enter's second rule is a file's too.
	h = open(tt, &testkit.Host{}, list(0, rule{"", "", "ViewSCR", matchEnter}, rule{"", "", "FindType", matchEnter}, both))
	assert.Equal(tt, []string{"|ViewSCR|", "|FindType|", "", "Converter|ConvDisk|CS+O"}, rows(h))

	// Another rule of the same plugin takes the file: one row, a file's.
	h = open(tt, &testkit.Host{}, list(0, both, rule{"", "", "CONVDISK", matchEnter}))
	assert.Equal(tt, []string{"Converter|ConvDisk|CS+O"}, rows(h))
	press(tt, h, 13)
	assert.Equal(tt, ran{"ConvDisk", 0, 0, 1}, left(tt, h))
}

// The cursor: a line, over the empty one, not past the ends; left and right the first and the last row.
func TestMenuCursor(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0, kit()...))
	for _, c := range []struct {
		key  byte
		line int
	}{
		{keyUp, 2}, {'7', 2}, {keyDown, 3}, {'6', 4}, {'7', 3}, {keyUp, 2},
		{'8', 10}, {keyDown, 10}, {'6', 10}, {keyUp, 8}, {keyDown, 10}, {'5', 2}, {keyRight, 10}, {keyLeft, 2},
		{keyPageDown, 10}, {keyPageUp, 2},
	} {
		press(tt, h, c.key)
		assert.Equal(tt, c.line, cursorLine(tt, h), "%d", c.key)
	}
	assert.Empty(tt, h.Broken)
}

func many(n int) []rule {
	var r []rule
	for i := range n {
		r = append(r, rule{"u", fmt.Sprintf("Text %d", i+1), fmt.Sprintf("P%d", i+1), matchNoInput})
	}
	return r
}

// arrows tells the two arrows shown: their colour and their pixels, the band else.
func arrows(tt *testing.T, h *testkit.Host) (above, below bool) {
	tt.Helper()
	at := func(line int) bool {
		a, b := h.M.Peek(attribute(line, 29)), h.M.Peek(attribute(line, 30))
		require.Equal(tt, a, b)
		assert.Equal(tt, byte(0x05), h.M.Peek(attribute(line, 31)))
		require.Contains(tt, []byte{0x05, 0x46}, a)
		base := uint16(0x4000 | (line&0x18)<<8 | (line&7)<<5)
		lit := 0
		for r := range uint16(8) {
			for _, x := range []uint16{29, 30} {
				for v := h.M.Peek(base + r<<8 + x); v != 0; v &= v - 1 {
					lit++
				}
			}
		}
		assert.Equal(tt, map[bool]int{true: 16, false: 32}[a == 0x46], lit, "line %d", line)
		return a == 0x46
	}
	return at(0), at(23)
}

// A list longer than the screen: 21 rows stand, the next ones scroll a line, Caps Shift+3 and 4 and the arrows a
// screen; an arrow only while there are rows that way.
func TestMenuLong(tt *testing.T) {
	for _, n := range []int{1, 20, 21, 22, 60, 249, 250, 300} {
		tt.Run(fmt.Sprint(n), func(tt *testing.T) {
			count := min(n, 250)
			h := open(tt, &testkit.Host{}, list(0, many(n)...))
			if n > 100 { // each name looked for among the ones before it
				require.NoError(tt, h.Run(200))
			}
			check := func(top, cursor int) {
				tt.Helper()
				got := rows(h)
				require.Len(tt, got, min(count, shown))
				require.Equal(tt, fmt.Sprintf("Text %d|P%d|", top, top), got[0])
				last := top + len(got) - 1
				require.Equal(tt, fmt.Sprintf("Text %d|P%d|", last, last), got[len(got)-1])
				require.Equal(tt, 2+cursor-top, cursorLine(tt, h))
				above, below := arrows(tt, h)
				require.Equal(tt, top > 1, above, "the upper arrow")
				require.Equal(tt, last < count, below, "the lower arrow")
			}
			check(1, 1)
			press(tt, h, keyRight)
			end := max(1, count-shown+1)
			check(end, count)
			press(tt, h, keyDown)
			check(end, count)
			press(tt, h, keyLeft)
			check(1, 1)
			for i := range min(count-1, 22) {
				press(tt, h, keyDown)
				check(max(1, i+2-shown+1), i+2)
			}
			press(tt, h, keyLeft, keyPageDown)
			check(min(end, 1+shown), min(count, 1+shown))
			press(tt, h, keyPageUp)
			check(1, 1)
			for range count/shown + 1 {
				press(tt, h, keyPageDown)
			}
			check(end, count)
			press(tt, h, keyEnter)
			assert.Equal(tt, ran{fmt.Sprintf("P%d", count), 'u', 1, byte(count)}, left(tt, h))
		})
	}
}

// The empty line counts as a line of the list: 20 rows of the file, it and one more fill the screen past its end.
func TestMenuLongGap(tt *testing.T) {
	var rules []rule
	for i := range 20 {
		rules = append(rules, rule{"u", "", fmt.Sprintf("F%d", i+1), matchKey})
	}
	h := open(tt, &testkit.Host{}, list(0, append(rules, many(1)...)...))
	require.Len(tt, rows(h), 20, "the empty line the screen's last")
	_, below := arrows(tt, h)
	assert.True(tt, below)
	press(tt, h, keyRight)
	got := rows(h)
	require.Len(tt, got, shown)
	assert.Equal(tt, []string{"|F2|", "", "Text 1|P1|"}, []string{got[0], got[19], got[20]})
	press(tt, h, keyUp)
	assert.Equal(tt, 20, cursorLine(tt, h), "over the empty line")
}

// A plugin that refused the file: its row under the cursor, told on line 23 till a key, which does its own work too.
func TestMenuRefused(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(3, kit()...))
	assert.Equal(tt, 4, cursorLine(tt, h))
	assert.Equal(tt, "Plugin can't open this file.", strings.TrimSpace(h.Screen()[23]))
	assert.Equal(tt, byte(0x07), h.M.Peek(attribute(23, 0)))
	press(tt, h, keyDown)
	assert.Equal(tt, 5, cursorLine(tt, h))
	assert.Equal(tt, byte(0x05), h.M.Peek(attribute(23, 0)), "the band again")
	assert.Equal(tt, byte(0xFF), h.M.Peek(0x50E0+0x500))
	h = open(tt, &testkit.Host{}, list(8, kit()...))
	assert.Equal(tt, 10, cursorLine(tt, h))
	assert.Equal(tt, "Plugin can't run.", strings.TrimSpace(h.Screen()[23]), "one that needs no file")
	h = open(tt, &testkit.Host{}, list(40, many(60)...))
	assert.Equal(tt, 22, cursorLine(tt, h), "scrolled to it")
	assert.Equal(tt, "Text 40|P40|", rows(h)[20])
	press(tt, h, 'x')
	_, below := arrows(tt, h)
	assert.True(tt, below, "the arrow back with the band")
	h = open(tt, &testkit.Host{}, list(9, kit()...))
	assert.Equal(tt, 2, cursorLine(tt, h), "past the list: none refused")
	assert.Empty(tt, h.Broken)
}

// The mouse: the row under the pointer is the cursor's once the pointer moves to it; a click runs it, the right button
// goes back; an arrow turns a screen; nothing on the empty line and the bands.
func TestMenuMouse(tt *testing.T) {
	const left1, right1 = testkit.KeyMouse + 2, testkit.KeyMouse + 1
	place := func(h *testkit.Host, x, y int) {
		at := testkit.Sym(tt, "menu.sym", "menu.MousePlace")
		for range 3 { // a counter's step past 127 is one back
			h.M.Mouse.X += byte(max(-100, min(100, x-int(h.M.Peek(at)))))
			h.M.Mouse.Y += byte(max(-100, min(100, int(h.M.Peek(at+1))-y)))
			require.NoError(tt, h.Run(5))
		}
		require.Equal(tt, []byte{byte(x), byte(y)}, h.M.Bytes(at, 2))
	}
	start := func(b []byte) *testkit.Host {
		return open(tt, &testkit.Host{Controls: 1, Pointer: 100<<8 | 60}, b)
	}
	h := start(list(0, kit()...))
	assert.Equal(tt, 2, cursorLine(tt, h), "the pointer as it stood: the cursor's own place")
	place(h, 60, 5*8+3)
	assert.Equal(tt, 5, cursorLine(tt, h))
	press(tt, h, keyUp)
	assert.Equal(tt, 4, cursorLine(tt, h), "the pointer still: the keys' place")
	place(h, 80, 9*8)
	assert.Equal(tt, 4, cursorLine(tt, h), "the empty line")
	press(tt, h, left1)
	assert.Equal(tt, -1, h.Reason)
	place(h, 80, 6*8)
	press(tt, h, left1)
	assert.Equal(tt, ran{"Pack", 'P', 0, 5}, left(tt, h))

	h = start(list(0, kit()...))
	press(tt, h, right1)
	assert.Equal(tt, testkit.ReasonEnd, h.Reason)

	h = start(list(0, many(60)...))
	place(h, 240, 23*8+4)
	for _, want := range []int{22, 40, 40} {
		press(tt, h, left1)
		assert.Equal(tt, fmt.Sprintf("Text %d|P%d|", want, want), rows(h)[0])
	}
	place(h, 100, 23*8+4)
	place(h, 240, 2)
	for _, want := range []int{19, 1, 1} {
		press(tt, h, left1)
		assert.Equal(tt, fmt.Sprintf("Text %d|P%d|", want, want), rows(h)[0])
	}
	place(h, 100, 2)
	press(tt, h, left1)
	assert.Equal(tt, -1, h.Reason)
	assert.Empty(tt, h.Broken)
}

// The title: the long name cut to the plate, a short one with no extension; no name asked for where the list tells the
// file has no long one; with no plugin for a file the menu's own.
func TestMenuTitle(tt *testing.T) {
	long := "A very long name of a file on the card, longer.txt"
	short := list(0, kit()...)
	short[1] = 0xFF
	for _, c := range []struct {
		host testkit.Host
		list []byte
		want string
	}{
		{testkit.Host{LongName: "Long name.txt"}, list(0, kit()...), "Long name.txt"},
		{testkit.Host{LongName: long[:39]}, list(0, kit()...), long[:39]},
		{testkit.Host{LongName: long}, list(0, kit()...), long[:38] + "\xFC"},
		{testkit.Host{LongName: long}, short, "FILE.TXT"},
		{testkit.Host{Name: "GAME"}, short, "GAME"},
		{testkit.Host{Name: "GAME"}, list(0, kit()...), "GAME"},
		{testkit.Host{LongName: ".tapein"}, list(0, kit()...), ".tapein"},
		{testkit.Host{}, list(0, many(3)...), "Menu"},
	} {
		h := open(tt, &c.host, c.list)
		assert.Equal(tt, c.want, strings.TrimSpace(h.Screen()[0]))
		plate := 0
		for x := range 32 {
			if h.M.Peek(attribute(0, x)) == 0x78 {
				plate++
			}
		}
		assert.Equal(tt, (len(c.want)*5+19)/8, plate)
		assert.NotEqual(tt, byte(0x78), h.M.Peek(attribute(0, 29)), "the arrow's place free")
		assert.Empty(tt, h.Broken)
	}
}

// The names of the keys as the INI files' letters.
func TestMenuKeyNames(tt *testing.T) {
	for code, want := range map[byte]string{'a': "A", 'Z': "CS+Z", '5' + 0x80: "", 0xE2: "SS+A", '*': "SS+B", 0xC6: "SS+Y",
		':': "SS+Z", '"': "SS+P", '_': "SS+0", ')': "SS+9", 0x60: "SS+X", '^': "SS+H", 12: "CS+0"} {
		h := open(tt, &testkit.Host{}, list(0, rule{string([]byte{code}), "", "P", matchKey}))
		assert.Equal(tt, []string{"|P|" + want}, rows(h), "%#x", code)
	}
}

func TestMenuTexts(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0, rule{"v", strings.Repeat("0123456789", 4)[:35], "EIGHTCHR", matchKey},
		rule{"e", "a\tb", "X", matchKey}))
	assert.Equal(tt, []string{"0123456789012345678901234567890123|EIGHTCHR|V", "a b|X|E"}, rows(h))
}

func TestMenuEmpty(tt *testing.T) {
	h := open(tt, &testkit.Host{}, list(0))
	assert.Equal(tt, testkit.ReasonError, h.Reason)
	assert.Equal(tt, "No matching plugins.", h.ErrorText)
	assert.Empty(tt, h.Broken)
}

func TestMenuKeyClick(tt *testing.T) {
	for _, controls := range []byte{0, testkit.ControlClick} {
		h := &testkit.Host{Controls: controls}
		waves := 0
		h = open(tt, h, list(0, kit()...))
		out := h.M.OnOut
		h.M.OnOut = func(port uint16, value byte) {
			if byte(port) == 0xFE {
				waves++
			}
			out(port, value)
		}
		press(tt, h, keyDown)
		assert.Equal(tt, controls != 0, waves > 0)
	}
}
