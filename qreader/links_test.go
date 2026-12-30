package qreader

import (
	"bytes"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestReaderLinkFocus(t *testing.T) {
	large := spectrum
	large.Pages = 7
	h := viewed(t, large, "LINKS.MD", []byte("[First](first.md) [Second](second.md)"))
	original := pixels(h)
	took(t, h, 14)
	first := pixels(h)
	require.False(t, bytes.Equal(original, first), "first link highlight")
	took(t, h, 14)
	second := pixels(h)
	require.False(t, bytes.Equal(original, second), "second link highlight")
	require.False(t, bytes.Equal(first, second), "focus advances")
	took(t, h, 14)
	require.True(t, bytes.Equal(first, pixels(h)), "focus wraps")
}

// The selected link is black on white: its cells hold more ink than paper, the text beside it is as it was.
func TestReaderLinkInverted(t *testing.T) {
	large := spectrum
	large.Pages = 7
	h := viewed(t, large, "LINKS.MD", []byte("Before [the link](first.md) after"))
	original := pixels(h)
	took(t, h, 14)
	selected := pixels(h)
	at := func(b []byte, x, y int) int { return int(b[y*32+x/8]>>(7-x%8)) & 1 }
	left, right, top, bottom := 256, -1, 184, -1
	for y := range 184 {
		for x := range 256 {
			if at(original, x, y) != at(selected, x, y) {
				left, right, top, bottom = min(left, x), max(right, x), min(top, y), max(bottom, y)
			}
		}
	}
	require.Greater(t, right-left, 20, "the link's width")
	require.Less(t, right-left, 60, "the link alone")
	require.Greater(t, bottom-top, 7, "the line's height")
	ink := 0
	for y := top; y <= bottom; y++ {
		for x := left; x <= right; x++ {
			ink += at(selected, x, y)
		}
	}
	require.Greater(t, 3*ink, 2*(right-left+1)*(bottom-top+1), "white under black letters")
}

func TestReaderLink128(t *testing.T) {
	for _, tc := range []struct {
		name, doc string
		notice    bool
	}{
		{"local", "[Open](target.md)", true},
		{"remote", "[Open](https://host.test/target.md)", false},
		{"plain", "This line has no links.", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h := started(t, spectrum, "LINKS.MD", []byte(tc.doc))
			h.M.Mouse = &testkit.Mouse{Y: 0xff}
			h.Pointer = 0x0404
			waited(t, h)
			took(t, h, 14)
			if tc.notice {
				require.Contains(t, status(h), "Needs 256K and QC.OVR.")
			} else {
				require.NotContains(t, status(h), "Not available")
			}
			if tc.notice {
				h = started(t, spectrum, "LINKS.MD", []byte(tc.doc))
				h.M.Mouse = &testkit.Mouse{Y: 0xff}
				h.Pointer = 0x0404
				waited(t, h)
				h.M.Mouse.Buttons = 2
				h.Key(testkit.KeyMouse | 2)
				require.NoError(t, h.Run(12))
				require.Contains(t, status(h), "Needs 256K and QC.OVR.")
			}
		})
	}
}

func TestReaderLinkAfterPage(t *testing.T) {
	large := spectrum
	large.Pages = 7
	body := "[First](first.md)\n\n" + strings.Repeat("Short item.  \n", 28) +
		"\n[Later](later.md)\n\n" + strings.Repeat("Short item.  \n", 40)
	h := viewed(t, large, "LINKS.MD", []byte(body))
	took(t, h, 14)
	took(t, h, keyPageDown)
	plain := viewed(t, large, "LINKS.MD", []byte(body))
	took(t, plain, keyPageDown)
	require.True(t, bytes.Equal(pixels(plain), pixels(h)), "leaving the page clears its highlight")
	item, skip := screenPosition(t, h)
	took(t, h, 14)
	require.False(t, bytes.Equal(pixels(plain), pixels(h)), "the new page has its own link")
	nextItem, nextSkip := screenPosition(t, h)
	require.Equal(t, [2]int{item, skip}, [2]int{nextItem, nextSkip})
}

func TestReaderLink128Windows(t *testing.T) {
	h := viewed(t, spectrum, "LINKS.HTM", []byte("<a href=\"\xF0.htm\">Open</a>"))
	require.Contains(t, status(h), " WIN ")
	took(t, h, 14)
	require.Contains(t, status(h), "Needs 256K and QC.OVR.")
}

func TestReaderLinkAssetVersion(t *testing.T) {
	links := int(sym(t, "rd.FontHeadingsEnd")) - 0xc000
	trailerSize := int(sym(t, "LinkPayloadSize"))
	for _, tc := range []struct {
		name   string
		offset int
		pages  int
	}{
		{"link page", links + 1, 7},
		{"128K scanner", links + trailerSize + 1, 3},
	} {
		t.Run(tc.name, func(t *testing.T) {
			font := bytes.Clone(testkit.Plugin(t, "QREAD256.FNT"))
			font[tc.offset] ^= 1
			clone := spectrum
			clone.Pages = tc.pages
			h := testkit.Start(t, clone, false, "LINKS.MD", []byte("[Open](other.md)"),
				"SYS/QC/PLUGINS/MENU.INI", []byte("QREADER:md\r\n"),
				"SYS/QC/PLUGINS/QREADER", testkit.Plugin(t, "QREADER"),
				"SYS/QC/PLUGINS/QREAD256.FNT", font)
			require.NoError(t, h.Run(500))
			require.Empty(t, h.Broken)
			require.Equal(t, testkit.ReasonError, h.Reason)
			require.Equal(t, "Can't load QREAD256.FNT", h.ErrorText)
		})
	}
}
