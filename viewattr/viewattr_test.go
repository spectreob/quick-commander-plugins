// The attribute screen viewer (53C, the link ATR) on the plugins' kit's host (testkit).
package viewattr

import (
	"math/rand/v2"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// A 768-byte file of attributes shown over a checkerboard (#55 on even lines, #AA on odd ones); Space back to QC,
// Enter the next file; with a PC keyboard's controller too (the Profi's: a read of several half-rows at once answers
// no key, RowAlone; slideshow.RawKey reads them one at a time).
func TestKitAtr(tt *testing.T) {
	r := rand.New(rand.NewPCG(3, 4))
	file := make([]byte, 768)
	for i := range file {
		file[i] = byte(r.Uint32())
	}
	for _, c := range []struct {
		name, key string
		reason    int
		rowAlone  bool
	}{
		{"PIC.53C", "space", testkit.ReasonEnd, false}, {"PIC.ATR", "enter", testkit.ReasonNext, false},
		{"PIC.53C", "space", testkit.ReasonEnd, true},
	} {
		h := testkit.Start(tt, testkit.Spectrum128, false, c.name, file, "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWATTR:53c\r\nVIEWATTR:atr\r\n"), "SYS/QC/PLUGINS/VIEWATTR", testkit.Plugin(tt, "VIEWATTR"))
		h.M.RowAlone = c.rowAlone
		wait := testkit.Sym(tt, "viewattr.sym", "atr.waitFrame")
		frames := 0
		var screen []byte
		h.M.Trace = func(pc uint16) {
			if pc == wait {
				frames++
				switch frames {
				case 3:
					screen = h.M.Bytes(0x4000, 6912)
				case 4:
					h.M.Hold(c.key)
				}
			}
		}
		require.NoError(tt, h.Run(400), c.name)
		assert.Equal(tt, c.reason, h.Reason, c.name)
		require.NotNil(tt, screen, c.name)
		for i := range 6144 {
			want := byte(0x55)
			if i>>8&1 != 0 {
				want = 0xAA
			}
			if screen[i] != want {
				tt.Fatalf("%s: the pixels' #%04X: #%02X, want #%02X", c.name, 0x4000+i, screen[i], want)
			}
		}
		assert.Equal(tt, file, screen[6144:], c.name+": the attributes")
		assert.Empty(tt, h.Broken, c.name)
	}
}

// A file of another length sent here by its extension is QC's (ReasonNotMine).
func TestKitAtrNotMine(tt *testing.T) {
	for _, n := range []int{767, 769, 6912} {
		testkit.Declined(tt, "PIC.53C", make([]byte, n), "SYS/QC/PLUGINS/MENU.INI", []byte("VIEWATTR:53c\r\n"), "SYS/QC/PLUGINS/VIEWATTR", testkit.Plugin(tt, "VIEWATTR"))
	}
}
