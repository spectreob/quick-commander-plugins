package help

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestHelpDrivesPageOnH(t *testing.T) {
	h := help(t, testkit.PanelModeDrives, testkit.PanelDrive, 0xFF, false)
	require.Equal(t, "Help: drives", strings.TrimSpace(h.Screen()[0]))
	clear(h.Text[:])
	h.Key(keyEnd)
	require.NoError(t, h.Run(20))
	require.Equal(t, "Open Help for the list of drives.", strings.Join(fields(h.Screen()[7:22]), " "))
}
