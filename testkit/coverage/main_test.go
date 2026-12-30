// Tests for coverage on a plugins' folder of its own: go.mod, the sources, the SLDs, the counts and go test's output,
// all made up.
package main

import (
	"bytes"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// folder writes the files (paths from the plugins' folder; go.mod "module qc/plugins") to a new folder and makes it
// the current one, as coverage runs in the plugins' folder.
func folder(t *testing.T, files map[string]string) {
	t.Helper()
	dir := t.TempDir()
	files["go.mod"] = "module qc/plugins\n\ngo 1.26\n"
	for name, text := range files {
		path := filepath.Join(dir, filepath.FromSlash(name))
		require.NoError(t, os.MkdirAll(filepath.Dir(path), 0o755))
		require.NoError(t, os.WriteFile(path, []byte(text), 0o644))
	}
	t.Chdir(dir)
}

// sld is a SLD file with the lines, "T file line addr" (an instruction) or "F file line addr name" (a label), as
// sjasmplus writes them.
func sld(lines ...string) string {
	out := []string{"|SLD.data.version|1", "one/one.asm|10||0|-1|-1|Z|pages.size:16384,pages.count:8"}
	for _, line := range lines {
		var file, name string
		var n, addr int
		var err error
		switch {
		case strings.HasPrefix(line, "T "):
			_, err = fmt.Sscanf(line, "T %s %d %d", &file, &n, &addr)
			line = fmt.Sprintf("%s|%d||0|5|%d|T|", file, n, addr)
		case strings.HasPrefix(line, "F "):
			_, err = fmt.Sscanf(line, "F %s %d %d %s", &file, &n, &addr, &name)
			line = fmt.Sprintf("%s|%d||0|5|%d|F|%s", file, n, addr, name)
		}
		if err != nil {
			panic(fmt.Sprintf("sld: %q: %v", line, err))
		}
		out = append(out, line)
	}
	return strings.Join(out, "\n") + "\n"
}

// report runs coverage with the arguments and returns its exit code and what it printed.
func report(args ...string) (code int, stdout, stderr string) {
	var out, errs bytes.Buffer
	code = run(args, &out, &errs)
	return code, out.String(), errs.String()
}

// plugins is a plugins' folder: one and two, each with its main file and SLD, both including common/view.asm (at
// their own addresses); common has no main file and no SLD, none a main file and no SLD. The tests of
// qc/plugins/one ran one's code; those of qc/plugins/two two's.
func plugins(t *testing.T) {
	folder(t, map[string]string{
		"one/one.asm":     "",
		"two/two.asm":     "",
		"none/none.asm":   "",
		"common/view.asm": "View\n        nop\n        ret\n",
		"one/player.asm":  "",
		"four/four.sums":  "",
		"out/one.sld": sld(
			"T one/one.asm 5 32775", // #8007
			"T one/one.asm 6 32776",
			"T common/view.asm 2 32800", // #8020
			"T common/view.asm 3 32801",
			"F common/view.asm 1 32800 one.View",
		),
		"out/two.sld": sld(
			"T two/two.asm 5 32775",
			"T common/view.asm 2 33024", // #8100
			"T common/view.asm 3 33025",
			"F common/view.asm 1 33024 two.View",
		),
		"counts/one.cov": "package qc/plugins/one\nplugin one\n8007 1\n8020 1\npiece fetch.bin\n8008 1\n",
		"counts/two.cov": "package qc/plugins/two\noverlay 1\n8007 5\nplugin two\n8007 2\n8101 1\n8020 0\n" +
			"plugin three\n8000 1\n",
		"test.txt": "ok  \tqc/plugins/one\t0.10s\nok  \tqc/plugins/two\t0.20s\n",
	})
}

// The folders are the packages, their instructions from each plugin's SLD in OUT (one for each folder with its main
// file and SLD); an included file's line counts once, run in any plugin that has it (common's line 2 by one, line 3
// by two); the counts are the "plugin" sections alone (an overlay's, a piece's and an unknown plugin's left out, a
// count of 0 none); after the total, each plugin's instructions, the included ones too. Without TESTOUT, the folders
// alone.
func TestPackages(t *testing.T) {
	plugins(t)
	code, out, errs := report("out", "counts", "test.txt")
	require.Equal(t, 0, code, errs)
	assert.Equal(t, "?   \tqc/plugins/common\t[no test files]\tcoverage: 100.0% of instructions\n"+
		"ok  \tqc/plugins/one\t0.10s\tcoverage: 50.0% of instructions (own tests: 50.0%)\n"+
		"ok  \tqc/plugins/two\t0.20s\tcoverage: 100.0% of instructions (own tests: 100.0%)\n"+
		"total\t\t\tcoverage: 80.0% of instructions (4 of 5)\n"+
		"plugin one\t\t\tcoverage: 75.0% of instructions (3 of 4)\n"+
		"plugin two\t\t\tcoverage: 100.0% of instructions (3 of 3)\n"+
		"plugin four\t\t\tcoverage: not counted, it is written in C\n", out)

	code, out, errs = report("out", "counts")
	require.Equal(t, 0, code, errs)
	assert.True(t, strings.HasPrefix(out, "?   \tqc/plugins/common\t[no test files]\tcoverage: 100.0% of instructions\n"+
		"?   \tqc/plugins/one\t[no test files]\tcoverage: 50.0% of instructions\n"), out)
}

// -lines: a folder's procedures (by its name or its import path), its lines not run after a procedure run in part.
func TestProcedures(t *testing.T) {
	plugins(t)
	code, out, errs := report("-lines", "common", "out", "counts")
	require.Equal(t, 0, code, errs)
	assert.Equal(t, "qc/plugins/common\tcoverage: 100.0% of instructions (2 of 2)\n"+
		"common/view.asm:1:  one.View  100.0% (2 of 2)\n", out)

	require.NoError(t, os.WriteFile("one/one.asm", []byte("; one\n\n\nStart\n        nop\n        ret\n"), 0o644))
	require.NoError(t, os.WriteFile("out/one.sld", []byte(sld("T one/one.asm 5 32775", "T one/one.asm 6 32776",
		"F one/one.asm 4 32775 one.Start")), 0o644))
	code, out, errs = report("-lines", "qc/plugins/one", "out", "counts")
	require.Equal(t, 0, code, errs)
	assert.Equal(t, "qc/plugins/one\tcoverage: 50.0% of instructions (1 of 2)\n"+
		"one/one.asm:4:  one.Start  50.0% (1 of 2)\n"+
		"    one/one.asm:6   ret\n", out)
}

// Errors: no SLD in OUT, a folder with no instructions, counts not of the format, wrong usage.
func TestErrors(t *testing.T) {
	plugins(t)
	code, _, errs := report("none", "counts", "test.txt")
	assert.Equal(t, 1, code)
	assert.Contains(t, errs, "no plugin's SLD in none")

	code, _, errs = report("-lines", "none", "out", "counts")
	assert.Equal(t, 1, code)
	assert.Contains(t, errs, "no instructions in the folder none")

	require.NoError(t, os.WriteFile("counts/bad.cov", []byte("package x\nplugin one\nzz\n"), 0o644))
	code, _, errs = report("out", "counts")
	assert.Equal(t, 1, code)
	assert.Contains(t, errs, "bad.cov:3")

	code, _, errs = report("out")
	assert.Equal(t, 2, code)
	assert.Contains(t, errs, "usage: coverage OUT COUNTS [TESTOUT]")
}

// percent: one decimal; of 0, 0.0%.
func TestPercent(t *testing.T) {
	assert.Equal(t, "0.0%", percent(0, 0))
	assert.Equal(t, "33.3%", percent(1, 3))
	assert.Equal(t, "100.0%", percent(5, 5))
}
