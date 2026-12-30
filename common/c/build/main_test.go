// SPDX-License-Identifier: MIT (see LICENSE)

package main

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestReadHex(t *testing.T) {
	image, err := readHex([]byte(":0380000051435099\n:02800500123431\n:00000001FF\n"))
	require.NoError(t, err)
	require.Equal(t, []byte{'Q', 'C', 'P', 0, 0, 0x12, 0x34}, image)
	_, err = readHex([]byte(":0100000001FE\n"))
	require.ErrorContains(t, err, "#0000")
	_, err = readHex([]byte(":0280050012\n"))
	require.ErrorContains(t, err, "wrong HEX")
}

func TestCheckImage(t *testing.T) {
	image := []byte{'Q', 'C', 'P', 2, 0, 0, 1, 0, 0, 0, 0, 0, 0xC9}
	size, err := checkImage(image)
	require.NoError(t, err)
	require.Equal(t, 0x100, size)
	image[6] = 0x3F
	image[5] = 1
	_, err = checkImage(image)
	require.ErrorContains(t, err, "at most")
	image[5], image[6] = 100, 0
	_, err = checkImage(image)
	require.ErrorContains(t, err, "wrong Size")
	_, err = checkImage(make([]byte, 20))
	require.ErrorContains(t, err, "pluginHeader")
}

func TestLibraryModules(t *testing.T) {
	table := "Libraries Linked                          [ object file ]\n\n" +
		"/tmp/plugin.lib                           [ key.rel ]\n" +
		"/usr/share/sdcc/lib/z80/z80.lib\n                                          [ _divulong.rel ]\n" +
		"lib/z80.lib                               [ mul.rel ]\n"
	require.Equal(t, []module{{"/usr/share/sdcc/lib/z80/z80.lib", "_divulong"}, {"lib/z80.lib", "mul"}},
		libraryModules([]byte(table)))
}

// inC skips the test without SDCC and builds the plugin's folder.
func inC(t *testing.T, folder string) (out string, err error) {
	t.Helper()
	t.Chdir("../../..")
	if _, err := openKit(); err != nil {
		t.Skip("no SDCC, so nothing in C is built here")
	}
	out = t.TempDir()
	return out, run(out, []string{folder})
}

// TestLibrary runs testdata/library: the start clears and fills the variables, SDCC's library works without IY and
// each call gives QC its registers and returns the result and the error.
func TestLibrary(t *testing.T) {
	out, err := inC(t, "common/c/build/testdata/library")
	require.NoError(t, err)
	plugin, err := os.ReadFile(filepath.Join(out, "LIBRARY"))
	require.NoError(t, err)
	require.Equal(t, []byte{'Q', 'C', 'P', 2, 2 | 0x10 | 0x20}, plugin[:5])
	require.Equal(t, []byte{32, 1}, plugin[7:9])

	t.Setenv("PLUGINS_OUT", out)
	at := func(name string) uint16 { return testkit.Sym(t, "library.sym", "library."+name) }
	file := make([]byte, 1000)
	for i := range file {
		file[i] = byte(i * 7)
	}
	h := &testkit.Host{Plugin: plugin, File: file, Name: "TEST.BIN", Pages: 4, Settings: map[string][]byte{},
		Files: []any{"SYS/QC/PLUGINS/TESTC.FNT", []byte("a font")}}
	require.NoError(t, h.Start())
	for a := testkit.At + len(plugin); a < testkit.At+int(at("memoryEnd")-testkit.At); a++ {
		h.M.Poke(uint16(a), 0xEE) // QC loads the file alone, the memory past it isn't clear
	}
	halfway := h.M.OnWrite
	h.M.OnWrite = func(addr uint16, v byte) {
		halfway(addr, v)
		require.EqualValues(t, 0x5C3A, h.M.State().IY, "IY is the ROM's")
	}
	require.NoError(t, h.Run(0))
	require.Equal(t, testkit.ReasonNext, h.Reason)
	require.Empty(t, h.Broken)

	word := func(name string) uint16 { return h.M.Word(at(name)) }
	require.EqualValues(t, 0x1234, word("preset"))
	require.Zero(t, h.M.Peek(at("dirty")))
	require.Equal(t, "aabcdegh\x00", string(h.M.Bytes(at("moved"), 9)))
	require.Equal(t, "12345678\x00", string(h.M.Bytes(at("copied"), 9)))
	require.EqualValues(t, (0x10000*5+123456)/1000, word("quotient"))
	require.Negative(t, int16(word("order")))
	require.Equal(t, []byte{0, testkit.ErrUnknown, 0, 0, testkit.ErrParameter, 0, 0, 0, testkit.ErrEnd,
		testkit.ErrParameter, 0, testkit.ErrNoDevice, testkit.ErrParameter, testkit.ErrEnd}, h.M.Bytes(at("errors"), 14),
		"the settings' sizes of 257 and 258 aren't 1 and 2")
	require.EqualValues(t, 4, word("pages"))
	require.EqualValues(t, 0x5555, word("unknown"), "an error leaves the result alone")
	require.True(t, h.Turbo)
	require.Equal(t, "a font", string(h.Page(1)[:6]))
	require.EqualValues(t, 6, word("assetLength"))
	require.EqualValues(t, 300, word("readLength"))
	block := (at("block") + 255) &^ 255
	require.Equal(t, file[256:556], h.M.Bytes(block, 300))
	require.Equal(t, map[string][]byte{"TESTC   ": {1, 2}}, h.Settings)
	require.Equal(t, []byte{1, 2}, h.M.Bytes(at("loaded"), 2))
	require.Equal(t, []byte{7, 7, 7}, h.M.Bytes(at("other"), 3))
}

// TestInsertWithIY: a plugin's own assembler that takes IY isn't built, the message shows the line.
func TestInsertWithIY(t *testing.T) {
	out, err := inC(t, "common/c/build/testdata/iy")
	require.ErrorContains(t, err, "IY is the ROM's interrupt's: ld iy, #0")
	require.NoFileExists(t, filepath.Join(out, "IY"))
}

// TestNoCompiler: without SDCC the message says how to install it.
func TestNoCompiler(t *testing.T) {
	t.Setenv("SDCC", filepath.Join(t.TempDir(), "sdcc"))
	err := run(t.TempDir(), nil)
	require.EqualError(t, err, install)
}
