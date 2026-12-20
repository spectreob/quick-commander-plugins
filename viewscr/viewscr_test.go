package viewscr

import (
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
