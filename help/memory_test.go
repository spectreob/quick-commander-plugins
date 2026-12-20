package help

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestHelpNoMemoryKey(tt *testing.T) {
	h := help(tt, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false)
	for i, title := range []string{"Help: file menu", "Help: main menu"} {
		if i != 0 {
			h.Key(' ')
			require.NoError(tt, h.Run(20))
		}
		screen := h.Screen()
		require.Equal(tt, title, strings.TrimSpace(screen[0]))
		tt.Run(title, func(tt *testing.T) {
			for _, row := range screen[1:22] {
				require.NotContains(tt, strings.Join(strings.Fields(row), " "), "W Memory")
			}
		})
	}
}
