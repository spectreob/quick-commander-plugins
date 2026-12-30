package qreader

import (
	"bytes"
	"fmt"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestReaderMalformedUTF8KeepsText(tt *testing.T) {
	for _, tc := range []struct {
		name, input, want string
	}{
		{"cyrillic and LF", "First \xd0\nSecond line", "First ?\nSecond line"},
		{"cyrillic and CR", "First \xd1\rSecond line", "First ?\rSecond line"},
		{"two bytes", "First \xc2A follows", "First ?A follows"},
		{"three bytes", "First \xe2\x80A follows", "First ?A follows"},
		{"four bytes", "First \xf0\x9fA follows", "First ?A follows"},
		{"short EOF", "Last \xf0\x9f\x92", "Last ?"},
		{"window seam", strings.Repeat("x", 16382) + "\n\xd0\n# Next", strings.Repeat("x", 16382) + "\n?\n# Next"},
	} {
		tt.Run(tc.name, func(tt *testing.T) {
			h := viewed(tt, spectrum, "TEXT.MD", []byte(tc.input))
			if mem(tt, h, "coding")[0] != 0 {
				took(tt, h, 'c')
			}
			want := viewed(tt, spectrum, "TEXT.MD", []byte(tc.want))
			require.Empty(tt, rowsDiffer(pixels(want), pixels(h)), "opening")
			took(tt, h, keyEnd)
			took(tt, want, keyEnd)
			require.Empty(tt, rowsDiffer(pixels(want), pixels(h)), "ending")
		})
	}
}

// A tab that reaches a full input line still leaves the next line available.
func TestReaderTabAtLineLimit(tt *testing.T) {
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	for _, tc := range []struct {
		name   string
		length int
	}{
		{"fills", 1020},
		{"already full", 1023},
	} {
		tt.Run(tc.name, func(tt *testing.T) {
			prefix := strings.Repeat("x", tc.length)
			h := started(tt, spectrum, "TEXT.TXT", []byte(prefix+"\t\nNext line\n"))
			done := false
			h.M.Trace = func(pc uint16) {
				if pc == wait {
					done = true
					h.M.Stop()
				}
			}
			require.NoError(tt, h.Run(120))
			h.M.Trace = nil
			require.True(tt, done, "the reader finished the line")
			took(tt, h, keyEnd)
			want := viewed(tt, spectrum, "TEXT.TXT", []byte(prefix+"\nNext line\n"))
			took(tt, want, keyEnd)
			require.Empty(tt, rowsDiffer(pixels(want), pixels(h)))
		})
	}
}

// End reads the next 16K window across the 4 MiB boundary.
func TestReaderLargeFileWindow(tt *testing.T) {
	const seam = 0x400000
	text := bytes.Repeat([]byte{' '}, seam+0x4000+11)
	copy(text, strings.Repeat("Start\n", 30))
	for at := 0x3FFF; at < seam-1; at += 0x4000 {
		copy(text[at-2:], "\nx\n")
	}
	copy(text[seam-1:], "Across\n")
	copy(text[len(text)-10:], "\nLast line")
	h := viewed(tt, spectrum, "BIG.TXT", text)
	var blocks []uint16
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	taken := testkit.Sym(tt, "qreader.sym", "rd.keyFind")
	active, done := false, false
	h.M.Trace = func(pc uint16) {
		switch pc {
		case testkit.Call:
			state := h.M.State()
			if byte(state.AF>>8) == testkit.FnRead {
				blocks = append(blocks, state.HL)
			}
		case taken:
			active = true
		case wait:
			if active {
				done = true
				h.M.Stop()
			}
		}
	}
	h.Key(keyEnd)
	require.NoError(tt, h.Run(25000))
	h.M.Trace = nil
	require.GreaterOrEqual(tt, len(blocks), 256)
	for _, block := range blocks {
		require.Zero(tt, block&1, "FnRead begins on a FAT sector")
	}
	require.GreaterOrEqual(tt, blocks[len(blocks)-1], uint16(seam/256), "a window starts beyond 4 MiB")
	require.Empty(tt, h.Broken)
	require.Equal(tt, -1, h.Reason)
	require.True(tt, done, "End finished after %d window reads", len(blocks))
	require.Equal(tt, fmt.Sprintf("BIG.TXT UTF 100%% of %d", len(text)), status(h))
	line := mem(tt, h, "Line")
	require.Equal(tt, "Last line", strings.TrimSpace(string(line[:bytes.IndexByte(line, 0)])))
}

func TestReaderMathSigns(t *testing.T) {
	h := viewed(t, spectrum, "SIGNS.MD", []byte("≥ ≤ ≈\n"))
	want := []byte{0xd9, ' ', 0xda, ' ', 0xdb, 0}
	require.Equal(t, want, mem(t, h, "Line")[:len(want)])
	dos := viewed(t, spectrum, "SIGNS.MD", append(bytes.Clone(want[:len(want)-1]), '\n'))
	require.Equal(t, pixels(dos), pixels(h), "UTF-8 selects the dedicated glyphs")
	for _, fallback := range []string{"? ? ?", "     "} {
		other := viewed(t, spectrum, "SIGNS.MD", []byte(fallback+"\n"))
		require.NotEmpty(t, rowsDiffer(pixels(other), pixels(h)))
	}
	shot(t, h, "math-signs")
}

func TestReaderEarlyEOF(t *testing.T) {
	file := bytes.Repeat([]byte("Text to read in another window.\n"), 1200)
	h := viewed(t, spectrum, "SHORT.TXT", file)
	h.File = h.File[:16*1024]
	h.Key(keyEnd)
	require.NoError(t, h.Run(5000))
	require.Empty(t, h.Broken)
	require.Equal(t, testkit.ReasonError, h.Reason)
	require.Equal(t, "Early EOF.", h.ErrorText)
}
