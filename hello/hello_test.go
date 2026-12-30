// SPDX-License-Identifier: MIT (see LICENSE)

package hello

import (
	"bytes"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// TestHello runs the example in assembler and in C: both show the file's name on the same screen and leave on a key
// with the same reason.
func TestHello(t *testing.T) {
	screen := run(t, testkit.Plugin(t, "HELLO"))
	t.Run("C", func(t *testing.T) {
		require.Equal(t, screen, run(t, testkit.InC(t, "hello")))
	})
}

// run returns the plugin's screen, the pixels and the colours.
func run(t *testing.T, plugin []byte) []byte {
	t.Helper()
	h := &testkit.Host{Plugin: plugin, File: []byte("text"), Name: "README.TXT"}
	require.NoError(t, h.Start())
	for x := range uint16(32) {
		h.M.Poke(testkit.PixelLine(187)+x, 0xFE) // QC's keys line under the text
		h.M.Poke(0x5AE0+x, 0x28)
	}
	require.NoError(t, h.Run(5))
	require.Equal(t, "File: README   TXT", strings.TrimSpace(h.Screen()[23]))
	require.Equal(t, bytes.Repeat([]byte{0x47}, 32), h.M.Bytes(0x5AE0, 32))
	require.Negative(t, h.Reason, "it waits for a key")
	screen := h.M.Bytes(0x4000, 6912)
	h.Key(' ')
	require.NoError(t, h.Run(5))
	require.Equal(t, testkit.ReasonEnd, h.Reason)
	require.Empty(t, h.Broken)
	return screen
}
