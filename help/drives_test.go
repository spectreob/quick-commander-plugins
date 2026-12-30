package help

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestHelpOpenDriveClick(t *testing.T) {
	h := help(t, testkit.PanelModeDrives, testkit.PanelDrive, 0xFF, false, keyDown)
	clear(h.Text[:])
	h.Key(keyDown)
	require.NoError(t, h.Run(20))
	description := strings.Join(fields(h.Screen()[7:22]), " ")
	require.Equal(t, "Click to select, again to open. Enter opens. Right opens any row.", description)
}
