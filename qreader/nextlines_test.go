package qreader

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// The next lines tell a line's kind: a heading's underline, a table's delimiter row, a style's end. The window can end
// before them or in them: the line is told the same, by End as by Page Downs.
func TestReaderNextLinesPastWindow(tt *testing.T) {
	const line = "A line of the text before it.\n\n"
	filler := strings.Repeat(line, 16290/len(line))
	for _, block := range []string{
		"Before a list\n- its item, with more\n\nThe end.\n",
		"Before a rule\n--- not a rule\n\nThe end.\n",
		"Heading\n=======\n\nThe end.\n",
		"| a | b |\n|---|---|\n| 1 | 2 |\n\nThe end.\n",
		"A **bold text over\ntwo lines** end.\n\nThe end.\n",
	} {
		tt.Run(block[:strings.IndexByte(block, '\n')], func(tt *testing.T) {
			tt.Parallel()
			// The same text with the window's end far from the block.
			ref := viewed(tt, spectrum, "R.MD", []byte("i\n\n"+strings.Repeat(line, 30)+block))
			took(tt, ref, keyEnd)
			items := int(word(tt, ref, "itemCount")) + (len(filler)/len(line)-30)*2
			for at := strings.IndexByte(block, '\n'); at < strings.Index(block, "\n\n"); at++ {
				text := []byte(strings.Repeat("i", 16384-at-len(filler)-2) + "\n\n" + filler + block)
				check := func(h *testkit.Host, way string) {
					require.Empty(tt, rowsDiffer(pixels(ref), pixels(h)), "%s, the window's end after %q", way, block[:at])
					require.EqualValues(tt, items, word(tt, h, "itemCount"), "%s, the window's end after %q", way, block[:at])
				}
				h := viewed(tt, spectrum, "R.MD", text)
				took(tt, h, keyEnd)
				check(h, "End")
			}
		})
	}
}
