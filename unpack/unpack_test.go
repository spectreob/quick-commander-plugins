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
		{"128K", false, "Not packed."},
		{"48K", true, "Not available on 48K."},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			h := &testkit.Host{Plugin: testkit.Plugin(tt, "UNPACK"), File: []byte{0x85}, Name: "FILE.C",
				Pages: 1, NoDirectPaging: c.noDirectPaging}
			require.NoError(tt, h.Start())
			require.NoError(tt, h.Run(10))
			require.Equal(tt, testkit.ReasonError, h.Reason)
			require.Equal(tt, c.text, h.ErrorText)
		})
	}
}
