package help

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestHelp48DriveCopy(t *testing.T) {
	h := helpOn(t, testkit.PanelModeFiles, testkit.PanelDrive, 0xFF, false, true)
	require.Contains(t, strings.Join(h.Screen(), "\n"), "C, Y     Copy")
}

func TestHelp48ViewText(t *testing.T) {
	h := helpOn(t, testkit.PanelModeFiles, testkit.PanelFolder, 0xFF, false, true)
	for range 6 {
		h.Key(keyDown)
		require.NoError(t, h.Run(20))
	}
	clear(h.Text[:])
	h.Key(keyDown)
	require.NoError(t, h.Run(20))
	require.Contains(t, strings.Join(fields(h.Screen()[10:22]), " "), "CS+V shows text")
}
