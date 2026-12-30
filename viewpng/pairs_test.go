// The table of ViewPNG's colour pairs: made here, compared with pairs.asm. PAIRS=1 writes it.
package viewpng

import (
	"fmt"
	"math"
	"os"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

const (
	blue, green, red = 1, 4, 2 // a colour's bits
	noise            = 0.02    // what the pattern of two far colours costs
)

// pairFor gives the attribute for the light v (blue, green, red, 0..1): the ink and the paper of one brightness, the
// paper with the ink's channels and some more, whose mixture is the nearest; of equal ones the first.
func pairFor(v [3]float64) (best int) {
	channels := [3]struct{ bit, weight int }{{blue, 1}, {green, 3}, {red, 2}}
	least := math.MaxFloat64
	for bright, level := range []float64{192.0 / 255, 1} {
		for ink := range 8 {
			for paper := ink; paper < 8; paper++ {
				if ink&^paper != 0 {
					continue
				}
				var a, b [3]float64
				num, den := 0.0, 0.0
				for i, c := range channels {
					if ink&c.bit != 0 {
						a[i] = level
					}
					if paper&c.bit != 0 {
						b[i] = level
					}
					num += float64(c.weight) * (v[i] - a[i]) * (b[i] - a[i])
					den += float64(c.weight) * (b[i] - a[i]) * (b[i] - a[i])
				}
				part := 0.0
				if den > 0 {
					part = max(0, min(1, num/den))
				}
				far := noise * den * part * (1 - part)
				for i, c := range channels {
					d := v[i] - a[i] - part*(b[i]-a[i])
					far += float64(c.weight) * d * d
				}
				if far < least-1e-9 {
					least, best = far, bright<<6|paper<<3|ink
				}
			}
		}
	}
	return
}

func TestPairs(tt *testing.T) {
	var want strings.Builder
	for at := range 512 {
		v := [3]float64{float64(at&7) / 7, float64(at>>3&7) / 7, float64(at>>6) / 7}
		if at%16 == 0 {
			want.WriteString("        db ")
		} else {
			want.WriteString(",")
		}
		fmt.Fprint(&want, pairFor(v))
		if at%16 == 15 {
			want.WriteString("\n")
		}
	}
	text := "; SPDX-License-Identifier: MIT (see LICENSE)\n;\n; Made by pairs_test.go.\n" + want.String()
	if os.Getenv("PAIRS") != "" {
		require.NoError(tt, os.WriteFile("pairs.asm", []byte(text), 0o644))
	}
	have, err := os.ReadFile("pairs.asm")
	require.NoError(tt, err)
	require.Equal(tt, text, string(have))
}
