// The PNG unpacker (png.asm, inflate.asm) as the viewers have it, on the kit's machine: the files made here, the result
// against Go's own decoder made as small the same way.
package common

import (
	"bytes"
	"fmt"
	"image/color"
	"image/png"
	"math/rand/v2"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/mtrisic/gozilog/z80"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// The code's refusals.
const (
	pngDamaged = iota
	pngUnknown
	pngWideRow
	pngStopped
)

type pngResult struct {
	wide, high int
	pixels     []byte // blue, green, red
	refused    int    // -1: taken
}

// pngPages is where the machine has the plugin's work page 0.
const pngPages = 8

// pngBuild is a viewer: its work pages in the windows #0000 and #4000 (0 none), the unpacker's memory there.
type pngBuild struct {
	name, module string
	windows      [2]string // the pages' names
	low, high    uint16    // what may be written there
}

var pngBuilds = []pngBuild{
	{"VIEWPNA", "pna", [2]string{"PageWork", "PageRing2"}, 0, 0x8000},
	{"VIEWPNS", "pns", [2]string{"", "PageWork"}, 0x4000, 0x8000},
	{"VIEWPNG", "png", [2]string{"PageKeep", ""}, 0, 0x3200},
}

// decodePNG runs the file through the plugin's PngDecode with the plugin's own hooks for the pages, the file and the
// lines replaced; stop ends it at that poll of the keys (0: never).
func decodePNG(tt *testing.T, b pngBuild, file []byte, stop int) pngResult {
	sym := func(name string) uint16 { return testkit.Sym(tt, strings.ToLower(b.name)+".sym", b.module+"."+name) }
	code := testkit.Plugin(tt, b.name)
	m := testkit.NewMachine(32, make([]byte, 0x4000))
	m.NoInterrupts = true
	m.Load(testkit.At, code)
	work, ring := int(sym("PngInPages")), int(sym("PngRing"))
	for i, name := range b.windows {
		if name != "" {
			m.Windows[i] = pngPages + int(sym(name))
		}
	}
	hook := func(name string, f func(s *z80.State)) {
		m.Traps[sym(name)] = func(m *testkit.Machine) {
			s := m.State()
			s.BC, s.DE, s.HL = 0x1234, 0x5678, 0x9ABC
			f(&s)
			m.SetState(s)
			m.Ret()
		}
	}
	m.Traps[sym("PngPage")] = func(m *testkit.Machine) {
		m.Slot = pngPages + int(m.State().AF>>8)
		m.Ret()
	}
	at, loads := 0, 0
	hook("PngLoad", func(s *z80.State) {
		pages := 0
		for pages < work && at < len(file) && (loads > 0 || pages < 1) {
			clear(m.RAM[pngPages+pages][:])
			at += copy(m.RAM[pngPages+pages][:], file[at:])
			pages++
		}
		loads++
		s.AF = uint16(pages) << 8
		if pages == 0 {
			s.AF = 1
		}
	})
	r, lines, polls := pngResult{refused: -1}, 0, 0
	lineAt, wideAt, highAt := sym("PngLineAt"), sym("PngWide"), sym("PngHigh")
	m.Traps[sym("PngLine")] = func(m *testkit.Machine) {
		s := m.State()
		require.Equal(tt, lines, int(s.DE), "the lines in turn")
		lines++
		for x := range 3 * int(m.Word(wideAt)) {
			r.pixels = append(r.pixels, m.Peek(lineAt+uint16(x)))
		}
		s.BC, s.DE, s.HL = 0x1234, 0x5678, 0x9ABC
		m.SetState(s)
		m.Ret()
	}
	hook("PngPoll", func(s *z80.State) {
		polls++
		s.AF = 0
		if polls == stop {
			s.AF = 1
		}
	})
	end := uint16(testkit.At) + uint16(len(code))
	stack := uint16(testkit.At) + sym("Size")
	low := stack - sym("StackRoom")
	linePage := -1
	if lineAt >= 0xC000 {
		linePage = pngPages + int(sym("PageLine"))
	}
	m.OnWrite = func(addr uint16, _ byte) {
		switch {
		case addr >= b.low && addr < b.high && (addr >= 0x4000 || addr < lineAt+3*320):
		case addr >= testkit.At && addr < end, addr >= low && addr < stack:
		case addr >= 0xC000 && (m.Slot == pngPages+ring || m.Slot == pngPages+ring+1 && b.name != "VIEWPNA"):
		case addr >= lineAt && addr < lineAt+3*320 && m.Slot == linePage:
		default:
			tt.Fatalf("a write at %04X, page %d, PC %04X", addr, m.Slot-pngPages, m.PC)
		}
	}
	m.Traps[0] = func(m *testkit.Machine) { m.Stop() }
	s := m.State()
	s.SP, s.PC, s.IFF1, s.IFF2 = stack-2, sym("PngDecode"), false, false
	m.Load(stack-2, []byte{0, 0})
	m.SetState(s)
	require.Equal(tt, testkit.ErrStopped, m.Run(2_000_000_000))
	require.Equal(tt, stack, m.State().SP)
	if s := m.State(); s.AF&1 != 0 {
		r.refused = int(s.AF >> 8)
		return r
	}
	r.wide, r.high = int(m.Word(wideAt)), int(m.Word(highAt))
	require.Equal(tt, r.high, lines)
	return r
}

// smallerPNG is the same by Go: a line from the row at its middle, a pixel the mean of two of the row's.
func smallerPNG(file []byte) (wide, high int, pixels []byte, err error) {
	img, err := png.Decode(bytes.NewReader(file))
	if err != nil {
		return
	}
	w, h := img.Bounds().Dx(), img.Bounds().Dy()
	wide, high = w, h
	switch {
	case w*200 >= h*320 && w > 320:
		wide, high = 320, max(1, h*320/w)
	case w*200 < h*320 && h > 200:
		wide, high = max(1, w*200/h), 200
	}
	stepX, stepY := w<<16/wide, h<<16/high
	pair := (stepX/2 + 0x4000) >> 16
	at := func(x, y int) [3]int {
		c := color.NRGBAModel.Convert(img.At(x, y)).(color.NRGBA)
		v := [3]int{int(c.B), int(c.G), int(c.R)}
		if c.A != 255 {
			for i := range v {
				v[i] = v[i] * (int(c.A) + 1) >> 8
			}
		}
		return v
	}
	for y := range high {
		row := (stepY/2 + y*stepY) >> 16
		for x := range wide {
			left := (stepX/4 + x*stepX) >> 16
			a, b := at(left, row), at(left+pair, row)
			for i := range a {
				pixels = append(pixels, byte((a[i]+b[i])/2))
			}
		}
	}
	return
}

// madePNG is a picture of smooth but random contents; filter 5: each row its own.
func madePNG(wide, high int, bits, kind, filter byte, level, chunk int, opacities bool) []byte {
	r := rand.New(rand.NewPCG(uint64(wide), uint64(high)))
	samples := map[byte]int{0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[kind]
	some := func(n int) []byte {
		b := make([]byte, n)
		for i := range b {
			b[i] = byte(r.IntN(256))
		}
		return b
	}
	p := testkit.PNG{Wide: wide, High: high, Bits: bits, Kind: kind, Level: level, Chunk: chunk}
	p.Filter = func(int) byte {
		if filter < 5 {
			return filter
		}
		return byte(r.IntN(5))
	}
	p.Row = func(int) []byte {
		row := some((wide*samples*int(bits) + 7) / 8)
		if bits < 8 {
			if spare := len(row)*8 - wide*int(bits); spare > 0 {
				row[len(row)-1] &= 0xFF << spare
			}
			return row
		}
		for i := samples; i < len(row); i++ {
			if r.IntN(4) > 0 {
				row[i] = row[i-samples] + byte(r.IntN(5)) - 2
			}
		}
		if kind >= 4 {
			for i := samples - 1; i < len(row); i += samples {
				row[i] = []byte{255, 255, 0, row[i]}[r.IntN(4)]
			}
		}
		return row
	}
	if kind == 3 {
		p.Palette = some(3 << bits)
		if opacities {
			p.Clear = some(1 << bits / 2)
		}
	}
	return testkit.MakePNG(p)
}

// Every kind that is shown, each filter alone and mixed, stored, fixed and own codes, the data in chunks of 7 bytes to
// one whole, the sizes from a point to more than the screen both ways.
func TestPNG(tt *testing.T) {
	kinds := []struct{ bits, kind byte }{{8, 0}, {4, 0}, {2, 0}, {1, 0}, {8, 2}, {8, 3}, {4, 3}, {2, 3}, {1, 3},
		{8, 4}, {8, 6}}
	sizes := [][2]int{{1, 1}, {3, 2}, {17, 5}, {320, 200}, {321, 201}, {255, 300}, {700, 90}, {90, 700}}
	levels := []int{-1, 0, 1, 9, -2}
	chunks := []int{7, 100, 8192, 1 << 20}
	for _, k := range kinds {
		for _, size := range sizes {
			for filter := range byte(6) {
				if filter < 5 && size[0] != 255 {
					continue
				}
				// (the two builds with one page of the ring at a time take turns)
				one := pngBuilds[1+(int(k.kind)+int(k.bits)+size[1]+int(filter))%2]
				tt.Run(fmt.Sprintf("kind %d of %d/%dx%d/%d", k.kind, k.bits, size[0], size[1], filter), func(tt *testing.T) {
					tt.Parallel()
					level, chunk := levels[(size[0]+int(filter))%5], chunks[(size[1]+int(filter))%4]
					file := madePNG(size[0], size[1], k.bits, k.kind, filter, level, chunk, size[0]%2 == 1)
					wide, high, want, err := smallerPNG(file)
					require.NoError(tt, err)
					for _, b := range []pngBuild{pngBuilds[0], one} {
						r := decodePNG(tt, b, file, 0)
						require.Equal(tt, -1, r.refused, b.name)
						require.Equal(tt, [2]int{wide, high}, [2]int{r.wide, r.high}, b.name)
						require.True(tt, bytes.Equal(want, r.pixels), "%s: the pixels", b.name)
					}
				})
			}
		}
	}
}

// What isn't shown and what is damaged is refused; nothing is written past the plugin's memory, and it ends.
func TestPNGRefused(tt *testing.T) {
	good := madePNG(120, 150, 8, 6, 5, -1, 1000, false)
	with := func(at int, v byte) []byte {
		b := bytes.Clone(good)
		b[at] = v
		return b
	}
	for _, c := range []struct {
		name string
		file []byte
		why  int
	}{
		{"not a PNG", with(1, 'Q'), pngUnknown},
		{"16 bits", with(24, 16), pngUnknown},
		{"interlaced", with(28, 1), pngUnknown},
		{"no such kind", with(25, 5), pngUnknown},
		{"wide", madePNG(2000, 3, 8, 6, 0, -1, 1000, false), pngWideRow},
		{"cut", good[:len(good)/2], pngDamaged},
		{"the head alone", good[:40], pngDamaged},
		{"no palette", with(25, 3), pngDamaged},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			for _, b := range pngBuilds {
				require.Equal(tt, c.why, decodePNG(tt, b, c.file, 0).refused, b.name)
			}
		})
	}
	tt.Run("a key", func(tt *testing.T) {
		for _, b := range pngBuilds {
			require.Equal(tt, pngStopped, decodePNG(tt, b, good, 50).refused, b.name)
		}
	})
	seed, times := uint64(6), 60
	if v := os.Getenv("QC_PNG_DAMAGED"); v != "" { // the seed and how many: 7,3000
		_, err := fmt.Sscanf(v, "%d,%d", &seed, &times)
		require.NoError(tt, err)
	}
	r := rand.New(rand.NewPCG(5, seed))
	kinds := [][2]byte{{8, 6}, {8, 2}, {8, 3}, {4, 3}, {1, 0}, {8, 4}}
	for i := range times {
		file := bytes.Clone(good)
		if times > 60 {
			k := kinds[r.IntN(len(kinds))]
			file = madePNG(1+r.IntN(400), 1+r.IntN(260), k[0], k[1], 5, []int{-1, 0, 1, 9, -2}[r.IntN(5)], 50+r.IntN(9000), true)
			if len(file) < 200 {
				continue
			}
		}
		for range 1 + r.IntN(3) {
			file[100+r.IntN(len(file)-100)] ^= 1 << r.IntN(8)
		}
		tt.Run(fmt.Sprint("bits turned ", i), func(tt *testing.T) {
			tt.Parallel()
			decodePNG(tt, pngBuilds[i%3], file, 0)
		})
	}
}

// The files other programs made: PngSuite and the pictures in Go's own tests; QC_PNG_FILES=folder adds a folder's.
func TestPNGOthers(tt *testing.T) {
	var files []string
	root := runtime.GOROOT()
	if root == "" { // built with -trimpath
		out, err := exec.Command("go", "env", "GOROOT").Output()
		require.NoError(tt, err)
		root = strings.TrimSpace(string(out))
	}
	root = filepath.Join(root, "src/image")
	for _, folder := range []string{root + "/png/testdata/pngsuite", root + "/testdata", os.Getenv("QC_PNG_FILES")} {
		if folder != "" {
			found, err := filepath.Glob(folder + "/*.png")
			require.NoError(tt, err)
			files = append(files, found...)
		}
	}
	if len(files) == 0 {
		tt.Skip("no Go sources here")
	}
	shown := new(atomic.Int32)
	for i, name := range files {
		tt.Run(filepath.Base(name), func(tt *testing.T) {
			tt.Parallel()
			file, err := os.ReadFile(name)
			require.NoError(tt, err)
			require.Greater(tt, len(file), 33)
			b := pngBuilds[i%3]
			r := decodePNG(tt, b, file, 0)
			if file[24] > 8 || file[28] != 0 {
				require.Equal(tt, pngUnknown, r.refused, b.name)
				return
			}
			plain := file
			if at := bytes.Index(file, []byte("tRNS")); file[25] == 2 && at > 0 { // one colour of 24 bits is clear: shown as it is
				plain = slices.Concat(file[:at-4], file[at+8+int(file[at-1]):])
			}
			wide, high, want, err := smallerPNG(plain)
			if r.refused == pngWideRow {
				tt.Skip("the row is too wide")
			}
			require.NoError(tt, err)
			require.Equal(tt, -1, r.refused, b.name)
			require.Equal(tt, [2]int{wide, high}, [2]int{r.wide, r.high}, b.name)
			require.True(tt, bytes.Equal(want, r.pixels), "%s: the pixels", b.name)
			shown.Add(1)
		})
	}
	tt.Cleanup(func() { tt.Logf("%d files, %d shown whole", len(files), shown.Load()) })
}
