// Text detection and rejection on the plugin host.
package qview

import (
	"bytes"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// told runs QView on the file name (DOC.TXT: its link TXT; CODE.C: C; README.MD, MAIN.CC: links of the test's) and
// gives its reason, the contract kept.
func told(tt *testing.T, name string, file []byte) int {
	tt.Helper()
	h := testkit.Start(tt, testkit.Spectrum128, false, name, file, "SYS/QC/PLUGINS/MENU.INI", []byte("QVIEW:txt\r\nQVIEW:c\r\nQVIEW:md\r\nQVIEW:cc\r\nQVIEW:cfg\r\n"), "SYS/QC/PLUGINS/QVIEW", testkit.Plugin(tt, "QVIEW"))
	h.Key(7)
	require.NoError(tt, h.Run(200))
	require.Empty(tt, h.Broken)
	return h.Reason
}

// line is n bytes of one line of ASCII text, no line end.
func line(n int) []byte {
	return []byte(strings.Repeat("A paragraph a line, too long a line for QC's own check. ", n/56+1)[:n])
}

// utf8Text is n bytes of UTF-8 text, a paragraph a line (no line end): "П" (a two-byte sequence) seqs times, then
// letters a, a space past every 7 characters.
func utf8Text(n, seqs int) []byte {
	var d []byte
	for k := 0; len(d) < n; k++ {
		if seqs > 0 {
			d = append(d, "П"...)
			seqs--
		} else {
			d = append(d, 'a')
		}
		if k%7 == 6 {
			d = append(d, ' ')
		}
	}
	return d[:n]
}

// at is d with b put at i.
func at(d []byte, i int, b ...byte) []byte {
	d = bytes.Clone(d)
	copy(d[i:], b)
	return d
}

// codes is d with n control codes b, one every 16 bytes from its 1000th (past utf8Text's sequences).
func codes(d []byte, n int, b byte) []byte {
	d = bytes.Clone(d)
	for i := range n {
		d[1000+i*16+1] = b
	}
	return d
}

// A file of another extension than C (a link brought it: TXT, MD) is a text by it, whatever its bytes; a code file
// (.C, a TR-DOS type C's) only in UTF-8 of 16 sequences at least, each byte from #80 in a right one (one cut by the
// 4K's end let), control codes (0, 11..31 but 13) no more than (n-1)/64 of its first 4K (TAB and ACEdit's colours 1..9
// none); one shorter than 4K without its trailing 0s and #1As, 16 bytes at least. A text: ReasonText; else
// ReasonNotMine.
func TestKitTxt(tt *testing.T) {
	big := append(utf8Text(4096, 16), bytes.Repeat([]byte{0, 0xFF}, 31000)...)
	for _, c := range []struct {
		what string
		name string
		file []byte
		text bool
	}{
		{"a .TXT of one line", "DOC.TXT", line(5000), true},
		{"a .txt, a TR-DOS type t's", "DOC.txt", line(5000), true},
		{"a .TXT of zeros", "DOC.TXT", make([]byte, 512), true},
		{"a .TXT of 15 bytes", "DOC.TXT", line(15), true},
		{"a .MD (its link)", "README.MD", codes(line(5000), 200, 0x1F), true},
		{"a .CC (its link)", "MAIN.CC", line(100), true},
		{"a short .CFG", "SETUP.CFG", []byte("volume=1\r\n"), true},
		{"a .cfg of one line", "SETUP.cfg", line(5000), true},
		{"a .CFG with CP866", "SETUP.CFG", []byte{'k', '=', 0x8F, 0xE0, 0xA8, 0xAC, 0xA5, 0xE0}, true},
		{"a .CFG with UTF-8", "SETUP.CFG", []byte("title=Текст"), true},
		{"a .CFG of zeros", "SETUP.CFG", make([]byte, 512), false},
		{"a .CFG with an embedded zero", "SETUP.CFG", at(line(512), 256, 0), false},
		{"a .CFG with binary controls", "SETUP.CFG", []byte{0x18, 0xFE, 0x1F}, false},
		{"code, 63 control codes in 4K", "CODE.C", codes(utf8Text(5000, 40), 63, 0x1F), true},
		{"code, 64 control codes in 4K", "CODE.C", codes(utf8Text(5000, 40), 64, 0x1F), false},
		{"code, zeros", "CODE.C", codes(utf8Text(5000, 40), 64, 0), false},
		{"code, colours and TABs", "CODE.C", codes(utf8Text(5000, 40), 200, 9), true},
		{"code, LF and CR", "CODE.C", codes(codes(utf8Text(5000, 40), 200, 10), 100, 13), true},
		{"code of 40 bytes, 16 sequences", "CODE.C", utf8Text(40, 16), true},
		{"code of 15 bytes", "CODE.C", utf8Text(15, 15), false},
		{"code, a sector's zeros past it", "CODE.C", append(utf8Text(1000, 100), make([]byte, 24)...), true},
		{"code, #1As past it", "CODE.C", append(utf8Text(1000, 100), bytes.Repeat([]byte{0x1A}, 24)...), true},
		{"code of 15 bytes and zeros", "CODE.C", append(utf8Text(15, 15), make([]byte, 100)...), false},
		{"code of zeros", "CODE.C", make([]byte, 512), false},
		{"code, UTF-8, a paragraph a line", "CODE.C", utf8Text(53237, 16), true},
		{"code, UTF-8, 15 sequences", "CODE.C", utf8Text(5000, 15), false},
		{"code, ASCII of one line", "CODE.C", line(5000), false},
		{"code, UTF-8 of 1000 bytes", "CODE.C", utf8Text(1000, 100), true},
		{"code, a byte starting none", "CODE.C", at(utf8Text(5000, 40), 2000, 0x80), false},
		{"code, #C1 (an overlong)", "CODE.C", at(utf8Text(5000, 40), 2000, 0xC1, 0x81), false},
		{"code, #F5", "CODE.C", at(utf8Text(5000, 40), 2000, 0xF5, 0x80, 0x80, 0x80), false},
		{"code, a sequence cut short", "CODE.C", at(utf8Text(5000, 40), 2000, 0xD0, 'a'), false},
		{"code, a sequence cut by the 4K's end", "CODE.C", at(utf8Text(5000, 16), 4095, 0xD0, 'a'), true},
		{"code, 3 and 4 bytes' sequences", "CODE.C", at(utf8Text(5000, 16), 3000, []byte("—😀")...), true},
		{"code, 64K and more, its 4K UTF-8", "CODE.C", big, true},
		{"code, control codes", "CODE.C", codes(utf8Text(5000, 40), 64, 0x1F), false},
	} {
		want := testkit.ReasonNotMine
		if c.text {
			want = testkit.ReasonEnd
		}
		assert.Equal(tt, want, told(tt, c.name, c.file), c.what)
	}
}

func TestKitTextViewerMenuDescriptions(tt *testing.T) {
	rules := string(testkit.Plugin(tt, "MENU.INI"))
	for _, row := range []string{
		"QView|V*,^V*,H*;Quick Viewer: text and hex dump",
		"QViewATM#VATM|V*,^V*,H*;Quick Viewer 80x25",
		"QViewTS#VTS|V*,^V*,H*;Quick Viewer 80x25",
		"QViewGMX#VGMX|V*,^V*,H*;Quick Viewer 80x25",
	} {
		require.Contains(tt, rules, row+"\r\n")
	}
}
