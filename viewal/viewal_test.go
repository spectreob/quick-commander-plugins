package viewal

import (
	"bytes"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func source(lines ...[]byte) []byte {
	data := make([]byte, 64)
	data[8], data[0x28] = 'H', 0x80
	for _, line := range lines {
		data = append(data, byte(len(line)+1))
		data = append(data, line...)
	}
	return append(data, 0)
}

func start(tt *testing.T, data []byte) *testkit.Host {
	return testkit.Start(tt, testkit.Pentagon512, false, "SOURCE.H", data,
		"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWAL:h\r\n"), "SYS/QC/PLUGINS/VIEWAL", testkit.Plugin(tt, "VIEWAL"))
}

func TestAlasmColourAndPages(tt *testing.T) {
	lines := make([][]byte, 1900)
	for i := range lines {
		lines[i] = []byte{';', 'n', 'o', 't', 'e', ' ', byte('A' + i%26)}
	}
	data := source(lines...)
	prefix := []byte{';', 'n', 'o', 't', 'e', ' ', 'A', 4, 13}
	for _, pages := range []int{1, 3} {
		h := start(tt, data)
		h.Pages = pages
		h.ReadFails = 1
		require.NoError(tt, h.Run(100))
		require.Empty(tt, h.Broken)
		require.Equal(tt, testkit.ReasonAs, h.Reason)
		require.Equal(tt, "TXT", h.AsExt)
		text := h.Paged(h.AsLength)
		if pages == 1 {
			require.Positive(tt, h.AsLength)
			require.Less(tt, h.AsLength, 0x4000)
			note := []byte("\rToo long.\r")
			require.True(tt, bytes.HasSuffix(text, note))
			text = text[:len(text)-len(note)]
		} else {
			require.Equal(tt, 1900*len(prefix), h.AsLength)
		}
		require.True(tt, bytes.HasPrefix(text, prefix))
		for i := range len(text) / len(prefix) {
			require.Equal(tt, byte('A'+i%26), text[i*len(prefix)+6])
		}
	}
}

func TestAlasmRejectsMalformed(tt *testing.T) {
	data := source([]byte("; first"))
	data[64] = 255
	h := start(tt, data)
	require.NoError(tt, h.Run(10))
	require.Equal(tt, testkit.ReasonNotMine, h.Reason)
	require.Empty(tt, h.Broken)
}

func TestAlasmSourceAtPrefixBoundary(tt *testing.T) {
	for _, length := range []int{0x2fff, 0x3000, 0x3001, 0x4000} {
		remaining := length - 65
		var lines [][]byte
		for remaining != 0 {
			line := min(remaining, 250)
			lines = append(lines, bytes.Repeat([]byte{';'}, line-1))
			remaining -= line
		}
		for _, pages := range []int{1, 3} {
			h := start(tt, source(lines...))
			h.Pages = pages
			h.ReadFails = 1
			require.NoError(tt, h.Run(100), "input length %d, pages %d", length, pages)
			require.Equal(tt, testkit.ReasonAs, h.Reason, "input length %d, pages %d", length, pages)
			if length == 0x4000 && pages == 1 {
				require.True(tt, bytes.HasSuffix(h.Paged(h.AsLength), []byte("\rToo long.\r")))
				continue
			}
			require.Equal(tt, length-65+len(lines), h.AsLength, "input length %d, pages %d", length, pages)
		}
	}
}

func TestAlasmLargeReadFailureLeavesInput(tt *testing.T) {
	lines := make([][]byte, 80)
	for i := range lines {
		lines[i] = bytes.Repeat([]byte{';'}, 249)
	}
	data := source(lines...)
	h := start(tt, data)
	h.ReadFails = 1
	require.NoError(tt, h.Run(100))
	require.Equal(tt, testkit.ReasonNotMine, h.Reason)
	require.Empty(tt, h.Broken)
	require.Equal(tt, data[:0x4000], h.Paged(0x4000))
}
