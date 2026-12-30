// SPDX-License-Identifier: MIT (see LICENSE)

package main

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/require"
)

// TestKept checks the kit's plugins that lie built beside their sources: they are built from the present sources, and
// SDCC of the same version makes the same bytes.
func TestKept(t *testing.T) {
	t.Chdir("../../..")
	folders, err := sources(".sums")
	require.NoError(t, err)
	require.Contains(t, folders, "snake", "the kit's game in C")
	require.NotContains(t, folders, "hello", "hello is an example, not the kit's")
	for _, folder := range folders {
		t.Run(filepath.Base(folder), func(t *testing.T) {
			message, err := stale(folder)
			require.NoError(t, err)
			require.Empty(t, message)
			t.Run("bytes", func(t *testing.T) {
				kit, err := openKit()
				if err != nil {
					t.Skip("no SDCC, so the plugin isn't built again to compare the bytes")
				}
				version, err := kit.version()
				require.NoError(t, err)
				by, _, err := keptBy(folder)
				require.NoError(t, err)
				if version != by {
					t.Skipf("%s is built with SDCC %s, this one is %s: the bytes may differ", folder, by, version)
				}
				out := t.TempDir()
				require.NoError(t, run(out, []string{folder}))
				for _, file := range builtFiles(folder) {
					want, err := os.ReadFile(file)
					require.NoError(t, err)
					got, err := os.ReadFile(filepath.Join(out, filepath.Base(file)))
					require.NoError(t, err)
					require.Equal(t, want, got, "%s: just build-c-kit", file)
				}
			})
		})
	}
}

// TestStale: each source and the built plugin itself count, a checkout's CRLF doesn't.
func TestStale(t *testing.T) {
	t.Chdir(t.TempDir())
	write := func(file, text string) {
		t.Helper()
		require.NoError(t, os.MkdirAll(filepath.Dir(file), 0o755))
		require.NoError(t, os.WriteFile(file, []byte(text), 0o644))
	}
	files := []string{"mine/MINE", "mine/mine.sym", "mine/mine.c", "mine/part.h", "common/c/plugin.h", "common/c/start.s",
		"common/c/lib/key.s", "common/c/lib/plugin.inc"}
	for _, file := range files {
		write(file, file+"\n")
	}
	sums, err := sumsOf("mine")
	require.NoError(t, err)
	require.Len(t, sums, len(files))
	text := "SDCC 4.6.0\n"
	for _, line := range sums {
		text += line + "\n"
	}
	write("mine/mine.sums", text)
	message, err := stale("mine")
	require.NoError(t, err)
	require.Empty(t, message)
	for _, file := range files {
		write(file, "changed\n")
		message, err := stale("mine")
		require.NoError(t, err)
		require.Contains(t, message, "changed: "+file+". ")
		write(file, file+"\n")
	}
	write("common/c/plugin.h", "common/c/plugin.h\r\n")
	write("mine/more.c", "")
	version, changed, err := keptBy("mine")
	require.NoError(t, err)
	require.Equal(t, "4.6.0", version)
	require.Equal(t, []string{"mine/more.c"}, changed)
	require.NoError(t, os.Remove("mine/more.c"))
	require.NoError(t, os.Remove("common/c/lib/key.s"))
	_, changed, err = keptBy("mine")
	require.NoError(t, err)
	require.Equal(t, []string{"common/c/lib/key.s"}, changed)
	require.NoError(t, check())
	require.NoError(t, os.Remove("mine/MINE"))
	require.ErrorContains(t, check(), "mine/MINE")
}
