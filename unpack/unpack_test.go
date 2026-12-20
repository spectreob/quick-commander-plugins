// The unpacker Unpack on the plugins' kit's host (testkit): with one page of memory it refuses at once, its text by
// ValMachineCaps' MachineDirectPaging: a 128K's advice, a 48K's (no direct paging) none.
package unpack

import (
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestUnpackerOnePage(tt *testing.T) {
	for _, c := range []struct {
		name           string
		noDirectPaging bool
		text           string
	}{
		{"128K", false, "Not enough memory: needs 256K or esxDOS."},
		{"48K", true, "Not available on 48K."},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := &testkit.Host{Plugin: testkit.Plugin(tt, "UNPACK"), File: make([]byte, 16), Name: "FILE.C",
				Pages: 1, NoDirectPaging: c.noDirectPaging}
			require.NoError(tt, h.Start())
			require.NoError(tt, h.Run(10))
			require.Equal(tt, testkit.ReasonError, h.Reason)
			require.Equal(tt, c.text, h.ErrorText)
		})
	}
}
