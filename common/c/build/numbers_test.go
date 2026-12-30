// SPDX-License-Identifier: MIT (see LICENSE)

package main

import (
	"os"
	"regexp"
	"strconv"
	"strings"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

// The names of plugin.asm a plugin in C has no use for: the memory's layout and the kit's own runners' calls, which
// a later QC may change.
var asmOnly = regexp.MustCompile(`^(At|SizeMost|Signature|\w+At|HeaderLength|Entry|Version|End|Exit|Call|Get|Put|` +
	`PageIn|BankIn|PageNow|FlagPacked|Block\w+|RomRam\w+|RamDisk\w+|Tape\w+|FnReadRam|ReadTapeBank|FnGotekSelect|Gotek\w+|ValGate|ValEntry|ValRomRam|` +
	`ValRamDisk|ValTapeTail|ValMount|Mount\w+|InTape|List\w+|Run\w+|ReasonDiskTooLarge|ReasonRamResize|ReasonImageMounted|ReasonWrite)$`)

// The names plugin.asm has only in its text.
var headerOnly = regexp.MustCompile(`^Key(Edit|Left|Right|Down|Up|Enter)$`)

// TestNumbers compares the numbers of plugin.h and lib/plugin.inc with plugin.asm's, as sjasmplus gives them.
func TestNumbers(t *testing.T) {
	interfaceNumbers := map[string]int64{}
	for _, m := range regexp.MustCompile(`(?m)^plugin\.(\w+): EQU (\w+)$`).
		FindAllStringSubmatch(string(testkit.Plugin(t, "viewscr.sym")), -1) {
		interfaceNumbers[m[1]] = number(t, m[2])
	}
	require.NotEmpty(t, interfaceNumbers)
	for file, line := range map[string]string{
		"../plugin.h":       `(?m)^#define (\w+) +(\w+)`,
		"../lib/plugin.inc": `(?m)^(\w+)\s+= (\w+)$`,
	} {
		text, err := os.ReadFile(file)
		require.NoError(t, err)
		found := map[string]int64{}
		for _, m := range regexp.MustCompile(line).FindAllStringSubmatch(string(text), -1) {
			found[m[1]] = number(t, m[2])
		}
		for name, value := range found {
			if headerOnly.MatchString(name) {
				continue
			}
			want, ok := interfaceNumbers[name]
			require.True(t, ok, "%s: plugin.asm has no %s", file, name)
			require.Equal(t, want, value, "%s: %s", file, name)
		}
		if strings.HasSuffix(file, ".h") {
			for name := range interfaceNumbers {
				if !asmOnly.MatchString(name) {
					require.Contains(t, found, name, "plugin.h needs plugin.asm's new name")
				}
			}
		}
	}
}

// Compare within each selector family. The host gives each family its own dispatch.
func TestUniqueInterfaceNumbers(t *testing.T) {
	asm := testkit.Plugin(t, "viewscr.sym")
	header, err := os.ReadFile("../plugin.h")
	require.NoError(t, err)
	for _, table := range []struct {
		name, pattern string
		data          []byte
	}{
		{"plugin.asm", `(?m)^plugin\.((Val|Reason|Fn)\w+): EQU (\w+)$`, asm},
		{"plugin.h", `(?m)^#define ((Val|Reason|Fn)\w+) +(\w+)`, header},
	} {
		t.Run(table.name, func(t *testing.T) {
			families := map[string]map[int64]string{"Val": {}, "Reason": {}, "Fn": {}}
			for _, m := range regexp.MustCompile(table.pattern).FindAllSubmatch(table.data, -1) {
				name, family := string(m[1]), string(m[2])
				value := number(t, string(m[3]))
				require.NotContains(t, families[family], value, "%s and %s both use %d",
					families[family][value], name, value)
				families[family][value] = name
			}
			for family, values := range families {
				require.NotEmpty(t, values, family)
			}
		})
	}
}

func number(t *testing.T, text string) int64 {
	t.Helper()
	value, err := strconv.ParseInt(text, 0, 32)
	require.NoError(t, err)
	return value
}
