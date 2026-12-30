// SPDX-License-Identifier: MIT (see LICENSE)

package main

import (
	"bytes"
	"crypto/sha256"
	"fmt"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strings"
)

// A plugin of the kit written in C lies built beside its source, so the kit is made without SDCC: NAME, name.sym and
// name.sums, whose first line is SDCC's version and the others the sums of the built files and of all the sources they
// are made from. A folder with name.sums is the kit's.

// keep builds the folders' plugins and puts them beside their sources. Without folders it takes the kit's.
func keep(folders []string) error {
	kit, err := openKit()
	if err != nil {
		return err
	}
	version, err := kit.version()
	if err != nil {
		return err
	}
	if len(folders) == 0 {
		if folders, err = sources(".sums"); err != nil {
			return err
		}
	}
	out, err := os.MkdirTemp("", "plugin-c")
	if err != nil {
		return err
	}
	defer os.RemoveAll(out)
	if err := run(out, folders); err != nil {
		return err
	}
	for _, folder := range folders {
		for _, file := range builtFiles(folder) {
			body, err := os.ReadFile(filepath.Join(out, path.Base(file)))
			if err != nil {
				return err
			}
			if err := os.WriteFile(file, body, 0o644); err != nil {
				return err
			}
		}
		sums, err := sumsOf(folder)
		if err != nil {
			return err
		}
		text := "SDCC " + version + "\n" + strings.Join(sums, "\n") + "\n"
		if err := os.WriteFile(sumsFile(folder), []byte(text), 0o644); err != nil {
			return err
		}
	}
	return nil
}

// builtFiles are the plugin and its symbols beside the folder's source.
func builtFiles(folder string) []string {
	name := strings.ToLower(path.Base(filepath.ToSlash(folder)))
	return []string{path.Join(folder, strings.ToUpper(name)), path.Join(folder, name+".sym")}
}

func sumsFile(folder string) string {
	return strings.TrimSuffix(builtFiles(folder)[1], ".sym") + ".sums"
}

// sumsOf returns the lines "sum  file" of the folder's built plugin and its sources, the files from plugins/.
func sumsOf(folder string) ([]string, error) {
	built := builtFiles(folder)
	files := slices.Clone(built)
	for _, pattern := range []string{path.Join(folder, "*.[ch]"), "common/c/plugin.h", "common/c/start.s",
		"common/c/lib/*.s", "common/c/lib/*.inc"} {
		found, err := filepath.Glob(pattern)
		if err != nil {
			return nil, err
		}
		files = append(files, found...)
	}
	var lines []string
	for _, file := range files {
		body, err := os.ReadFile(file)
		if err != nil {
			return nil, err
		}
		if file != built[0] { // the texts have the same sum with a checkout's CRLF
			body = bytes.ReplaceAll(body, []byte("\r\n"), []byte("\n"))
		}
		lines = append(lines, fmt.Sprintf("%x  %s", sha256.Sum256(body), filepath.ToSlash(file)))
	}
	return lines, nil
}

// keptBy reads the folder's sums: SDCC's version, and the files changed, added or removed since the plugin was built.
func keptBy(folder string) (version string, changed []string, err error) {
	text, err := os.ReadFile(sumsFile(folder))
	if err != nil {
		return "", nil, err
	}
	lines := strings.Split(strings.TrimSpace(strings.ReplaceAll(string(text), "\r\n", "\n")), "\n")
	version, ok := strings.CutPrefix(lines[0], "SDCC ")
	if !ok {
		return "", nil, fmt.Errorf("%s: no SDCC's version", sumsFile(folder))
	}
	now, err := sumsOf(folder)
	if err != nil {
		return "", nil, err
	}
	for _, pair := range [][2][]string{{now, lines[1:]}, {lines[1:], now}} {
		for _, line := range pair[0] {
			_, file, _ := strings.Cut(line, "  ")
			if !slices.Contains(pair[1], line) && !slices.Contains(changed, file) {
				changed = append(changed, file)
			}
		}
	}
	return version, changed, nil
}

// stale tells that the folder's built plugin isn't its sources', "" if it is.
func stale(folder string) (string, error) {
	_, changed, err := keptBy(folder)
	if err != nil || len(changed) == 0 {
		return "", err
	}
	return fmt.Sprintf("%s isn't built from its present sources, changed: %s. Build it again with SDCC: just build-c-kit",
		builtFiles(folder)[0], strings.Join(changed, ", ")), nil
}

// check prints which of the kit's built plugins aren't their sources'. It needs no SDCC.
func check() error {
	folders, err := sources(".sums")
	if err != nil {
		return err
	}
	for _, folder := range folders {
		message, err := stale(folder)
		if err != nil {
			return err
		}
		if message != "" {
			fmt.Fprintln(os.Stderr, "WARNING:", message)
		}
	}
	return nil
}
