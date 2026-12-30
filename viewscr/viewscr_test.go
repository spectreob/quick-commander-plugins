package viewscr

import (
	"bytes"
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestKitTimexHiRes(tt *testing.T) {
	body := make([]byte, 12289)
	body[0], body[6144], body[12288] = 0x63, 0x89, 0x3e
	h := testkit.Start(tt, testkit.Spectrum128, false, "TIMEX.SCR", body,
		"SYS/QC/PLUGINS/MENU.INI", []byte("VIEWSCR:12289\r\n"), "SYS/QC/PLUGINS/VIEWSCR", testkit.Plugin(tt, "VIEWSCR"))
	h.Key('x')
	require.NoError(tt, h.Run(100))
	require.Empty(tt, h.Broken)
	require.Equal(tt, testkit.ReasonEnd, h.Reason)
	require.Equal(tt, byte(0xdb), h.M.Peek(0x4000))
	require.Equal(tt, byte(0x47), h.M.Peek(0x5800))
}

func TestKitRcsScreen(tt *testing.T) {
	const pixels, size = 6144, 6912
	screen := make([]byte, size)
	for i := range screen {
		screen[i] = byte(i*13 + i/67)
	}
	rcs := make([]byte, 0, size)
	for third := 0; third < 3; third++ {
		for column := 0; column < 32; column++ {
			for row := 0; row < 8; row++ {
				for line := 0; line < 8; line++ {
					rcs = append(rcs, screen[third*2048+line*256+row*32+column])
				}
			}
		}
	}
	rcs = append(rcs, screen[pixels:]...)
	for _, tc := range []struct {
		name       string
		body, want []byte
	}{
		{"PIC.rCs", rcs, screen},
		{"PIC.R", rcs, screen},
		{"PIX.RCS", rcs[:pixels], append(bytes.Clone(screen[:pixels]), bytes.Repeat([]byte{7}, size-pixels)...)},
		{"PIC.SCR", screen, screen},
		{"ULA.RCS", append(bytes.Clone(screen), make([]byte, 64)...), screen},
	} {
		tt.Run(tc.name, func(tt *testing.T) {
			plugin := testkit.Plugin(tt, "VIEWSCR")
			h := &testkit.Host{Plugin: plugin, Name: tc.name, File: tc.body, ROM: testkit.ROM()}
			require.NoError(tt, h.Start())
			start := testkit.Sym(tt, "viewscr.sym", "scr.Start")
			last := testkit.Sym(tt, "viewscr.sym", "scr.waitKey")
			var entered uint64
			shown := false
			h.M.Trace = func(pc uint16) {
				if pc == start {
					entered = h.M.Ticks
				}
				if pc == last && !shown {
					shown = true
					tt.Logf("draw to first key wait: %d T-states", h.M.Ticks-entered)
				}
			}
			h.Key('x')
			require.NoError(tt, h.Run(100))
			require.Empty(tt, h.Broken)
			require.Equal(tt, testkit.ReasonEnd, h.Reason)
			require.True(tt, shown)
			require.True(tt, bytes.Equal(tc.want, h.M.Bytes(0x4000, size)), "screen bytes differ")
		})
	}
}
