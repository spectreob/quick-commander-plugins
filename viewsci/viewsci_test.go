package viewsci

import (
	"bytes"
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestKitSpecSCII(tt *testing.T) {
	program := []byte{16, 2, 17, 1, 19, 1, 0x81, 13, 22, 23, 31, 'A'}
	h := testkit.Start(tt, testkit.Spectrum128, false, "PICTURE.SPE", program,
		"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWSCI:spe\r\n"), "SYS/QC/PLUGINS/VIEWSCI", testkit.Plugin(tt, "VIEWSCI"))
	font := []byte{0x18, 0x24, 0x42, 0x7e, 0x42, 0x42, 0, 0}
	copy(h.M.ROM[0x3d00+('A'-32)*8:], font)
	h.ReadFails = 1
	require.NoError(tt, h.Run(500))
	require.Empty(tt, h.Broken)
	require.Equal(tt, testkit.ReasonAs, h.Reason)
	require.Equal(tt, "SCR", h.AsExt)
	require.Equal(tt, 6912, h.AsLength)
	result := h.Paged(h.AsLength)
	for y, want := range []byte{15, 15, 15, 15, 0, 0, 0, 0} {
		require.Equal(tt, want, result[testkit.PixelAt(y, 0)])
	}
	require.Equal(tt, byte(0x4a), result[6144])
	require.Equal(tt, byte(7), result[6145])
	for y := range 8 {
		require.Equal(tt, font[y], result[testkit.PixelAt(184+y, 31)])
	}
	require.Equal(tt, byte(0x4a), result[len(result)-1])
}

func TestKitSpecSCIITruncated(tt *testing.T) {
	program := []byte{'x', 22, 23}
	h := testkit.Start(tt, testkit.Spectrum128, false, "BROKEN.SCI", program,
		"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWSCI:sci\r\n"), "SYS/QC/PLUGINS/VIEWSCI", testkit.Plugin(tt, "VIEWSCI"))
	require.NoError(tt, h.Run(500))
	require.Equal(tt, testkit.ReasonNotMine, h.Reason)
	require.True(tt, bytes.Equal(program, h.Paged(len(program))))
}

func TestKitSpecSCIIWindow(tt *testing.T) {
	for _, size := range []int{0x4000, 0x4001} {
		h := testkit.Start(tt, testkit.Spectrum128, false, "PICTURE.SPE", bytes.Repeat([]byte{'A'}, size),
			"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWSCI:spe\r\n"), "SYS/QC/PLUGINS/VIEWSCI", testkit.Plugin(tt, "VIEWSCI"))
		require.NoError(tt, h.Run(500))
		if size == 0x4000 {
			require.Equal(tt, testkit.ReasonAs, h.Reason)
			require.Equal(tt, "SCR", h.AsExt)
			require.Equal(tt, 6912, h.AsLength)
		} else {
			require.Equal(tt, testkit.ReasonNotMine, h.Reason)
		}
	}
}
