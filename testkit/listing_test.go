package testkit

import (
	"bytes"
	"encoding/binary"
	"testing"

	"github.com/stretchr/testify/require"
)

func listingBasicLine(number uint16, body []byte) []byte {
	line := binary.BigEndian.AppendUint16(nil, number)
	line = binary.LittleEndian.AppendUint16(line, uint16(len(body)+1))
	line = append(line, body...)
	return append(line, 13)
}

func runListing(tt *testing.T, name, plugin string, data []byte, paged bool, clone Clone) *Host {
	tt.Helper()
	ext := name[bytes.LastIndexByte([]byte(name), '.')+1:]
	files := []any{"SYS/QC/PLUGINS/" + plugin, Plugin(tt, plugin), "SYS/QC/PLUGINS/MENU.INI", []byte(plugin + ":" + ext + "\r\n")}
	var h *Host
	if paged {
		h = StartInPages(tt, clone, false, name, data, files...)
	} else {
		h = Start(tt, clone, false, name, data, files...)
	}
	if len(data) <= 0x4000 || paged {
		h.ReadFails = 1 // the bytes in the original window and in pages are used as supplied
	}
	require.NoError(tt, h.Run(1500))
	require.Empty(tt, h.Broken)
	if h.Reason < 0 {
		tt.Fatalf("did not return, PC #%04X", h.M.State().PC)
	}
	return h
}

// TestBasicListing: ViewBAS's listing in ACEdit's colour codes, each in place of a space (the viewer shows it as one):
// the line's number yellow (6), a keyword that a space follows white (7), the rest the text's colour (8), a REM's
// text green (4).
func TestBasicListing(tt *testing.T) {
	data := listingBasicLine(10, []byte{0xf5, '1', 0x0e, 0, 0, 1, 0, 0})
	data = append(data, listingBasicLine(20, []byte{0xa4, '"', 'c', '"', ':', 0xa3})...)
	data = append(data, listingBasicLine(30, []byte{0xf5, '"', 0x10, 2, 0x16, 8, 2, 0xa3, 0xa4, '"'})...)
	data = append(data, listingBasicLine(40, []byte{0xea, 0x0e, 0xff})...)
	data = append(data, listingBasicLine(50, []byte{0xf1, 'n', '=', '9', 0x0e, 0, 0, 7, 0, 0})...)
	data = append(data, listingBasicLine(60, []byte{0xea, ' ', ':', 0xf7, '"', 't', '"'})...)
	data = append(data, 0x80) // the end of the variables
	h := runListing(tt, "PROBE.B", "VIEWBAS", data, false, Spectrum128)
	require.Equal(tt, ReasonAs, h.Reason)
	require.Equal(tt, "TXT", h.AsExt)
	require.Equal(tt, "\x06  10\x08\x07PRINT\x081\r"+
		"\x06  20\x08\x07PLAY\x08\"c\":\x07SPECTRUM\x08\r"+
		"\x06  30\x08\x07PRINT\x08\"{#10,#02}{#16,#08,#02}{#A3}{#A4}\"\r"+
		"\x06  40\x08\x07REM\x04{#0E,#FF}\r"+
		"\x06  50\x08\x07LET\x08n=9{#0007}\r"+
		"\x06  60\x08\x07REM\x04 :\x07RUN\x08\"t\"\r", string(h.Paged(h.AsLength)))
}

func TestZasmListingAcrossBanks(tt *testing.T) {
	line := []byte{'L', 6, 0x84, 5, 0x20, 3, 0x7e, ',', 3, 0x77, 13}
	data := bytes.Repeat(line, 1900)
	want := bytes.Repeat([]byte("L    LD A,B\r"), 1900)
	for _, paged := range []bool{false, true} {
		h := runListing(tt, "PROBE.ASM", "VIEWZX", data, paged, Pentagon512)
		require.Equal(tt, ReasonAs, h.Reason)
		require.Equal(tt, want, h.Paged(h.AsLength), "input in pages: %t", paged)
	}
	h := runListing(tt, "PROBE.ASM", "VIEWZX", data, false, Spectrum128)
	require.Equal(tt, ReasonAs, h.Reason)
	require.True(tt, bytes.HasSuffix(h.Paged(h.AsLength), []byte("\rToo long.\r")))
}

func TestXasListing(tt *testing.T) {
	data := bytes.Repeat([]byte{' '}, 36)
	copy(data, "Example")
	data[30], data[33], data[35] = 0xc0, 0, 1
	data = append(data, 'L', 0xac, 0xdf, ',', 0xd8, 13, 0xca, '"', 0xa0, '"', ';', 0xad, 13, 0)
	h := runListing(tt, "PROBE.XAS", "VIEWXAS", data, false, Spectrum128)
	require.Equal(tt, ReasonAs, h.Reason)
	require.Equal(tt, ";XAS name: Example"+string(bytes.Repeat([]byte{' '}, 22))+"\r\rL\tLD\tA,B\r\tDEFM\t\"\xa0\";\xad\r", string(h.Paged(h.AsLength)))
}

func TestWrongListingFormats(tt *testing.T) {
	data := []byte("plain ASCII source with an extension\r\n")
	for _, c := range []struct{ file, plugin string }{{"FILE.B", "VIEWBAS"}, {"FILE.ASM", "VIEWZX"}, {"FILE.XAS", "VIEWXAS"}} {
		h := runListing(tt, c.file, c.plugin, data, false, Spectrum128)
		require.Equal(tt, ReasonNotMine, h.Reason)
		require.Equal(tt, data, h.Paged(len(data)))
	}
}
