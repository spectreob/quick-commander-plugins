package testkit

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
)

// Golden checks the frames a music plugin played (MusicPlayed's) against the file path, the test package's
// testdata/<name>.txt: a line for each frame whose registers differ from the frame before's or that wrote R13 ("k:" and
// R0-R13 in hex, "R13" when written), the AY's registers as they went. With $PLUGINS_GOLDEN=write it writes the
// file anew instead (after a change of the plugin's sound meant): the plugin's own modules then checked with no
// reference player at hand.
func Golden(tt *testing.T, path string, frames []Frame) {
	tt.Helper()
	text := goldenText(frames)
	if os.Getenv("PLUGINS_GOLDEN") == "write" {
		require.NoError(tt, os.MkdirAll(filepath.Dir(path), 0o755))
		require.NoError(tt, os.WriteFile(path, []byte(text), 0o644))
		return
	}
	want, err := os.ReadFile(path)
	require.NoError(tt, err, "PLUGINS_GOLDEN=write just test writes it")
	if string(want) == text {
		return
	}
	wants, gots := strings.SplitAfter(string(want), "\n"), strings.SplitAfter(text, "\n")
	for i := range max(len(wants), len(gots)) {
		w, g := "(none)\n", "(none)\n"
		if i < len(wants) {
			w = wants[i]
		}
		if i < len(gots) {
			g = gots[i]
		}
		if w != g {
			tt.Fatalf("%s: the line %d\nwant %sgot  %s(PLUGINS_GOLDEN=write just test after a change meant)", path,
				i+1, w, g)
		}
	}
}

// goldenText is Golden's text of the frames.
func goldenText(frames []Frame) string {
	var b strings.Builder
	for k, f := range frames {
		if k > 0 && f.Regs == frames[k-1].Regs && !f.Shape {
			continue
		}
		fmt.Fprintf(&b, "%d:", k)
		for _, r := range f.Regs {
			fmt.Fprintf(&b, " %02X", r)
		}
		if f.Shape {
			b.WriteString(" R13")
		}
		b.WriteByte('\n')
	}
	return b.String()
}

// GoldenFile checks the bytes a test made (a module made by its format) against the file path, the test package's
// testdata/<name>.<its extension>; with $PLUGINS_GOLDEN=write it writes the file anew instead. The file is the
// module the golden frames were played from: others' players can be checked against it (QC's tests do).
func GoldenFile(tt *testing.T, path string, data []byte) {
	tt.Helper()
	if os.Getenv("PLUGINS_GOLDEN") == "write" {
		require.NoError(tt, os.MkdirAll(filepath.Dir(path), 0o755))
		require.NoError(tt, os.WriteFile(path, data, 0o644))
		return
	}
	want, err := os.ReadFile(path)
	require.NoError(tt, err, "PLUGINS_GOLDEN=write just test writes it")
	require.True(tt, string(want) == string(data), "%s: the module made differs from the file "+
		"(PLUGINS_GOLDEN=write just test after a change meant)", path)
}
