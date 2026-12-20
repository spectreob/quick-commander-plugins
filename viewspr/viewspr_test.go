package viewspr

import (
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestSpriteRows(tt *testing.T) {
	// 33000 on: the file past the window's 16K (none padded with zeros: a short file alone, up to #E000, ~4 frames)
	for _, n := range []int{100, 5887, 5888, 10000, 30000, 33000, 41000, 50000, 60000, 70000} {
		data := make([]byte, n)
		for i := range data {
			data[i] = byte(i + i/256)
		}
		h := testkit.Start(tt, testkit.Spectrum128, false, "PICTURE.C", data,
			"SYS/QC/PLUGINS/MENU.INI", []byte("PICTURE:picture\r\nPICTURE:c\r\n"), "SYS/QC/PLUGINS/PICTURE", testkit.Plugin(tt, "VIEWSPR"))
		h.OnFrame = func(h *testkit.Host) {
			if h.M.Frame == 6 {
				require.Equal(tt, data[:32], h.M.RAM[5][:32], "%d bytes", n)
				h.Key(0xc8)
			}
			if h.M.Frame == 8 {
				last := max(0, min(n, 0xFFFF)-32*184) // a file past 64K seen as its first 65535 bytes
				require.Equal(tt, data[last:last+32], h.M.RAM[5][:32], "%d bytes", n)
				h.Key('0')
			}
		}
		require.NoError(tt, h.Run(16))
		require.Equal(tt, testkit.ReasonNext, h.Reason)
		require.Empty(tt, h.Broken, "%d bytes", n)
	}
}
