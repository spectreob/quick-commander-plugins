package testkit

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"testing"
)

// The coverage (just coverage; testkit/coverage reports it): with $PLUGINS_COVER set, the tests' machines count the
// instructions of a plugin of the kit they run (Host's plugin, a T's Machine's block at At), by their addresses, while
// its bytes are in place (the instruction's first byte and the plugin's first 16, its header and its code's start), its
// folder found by the build's file it is (each folder's <folder>.asm: its savebin's name); each test's end
// (coverAtEnd) writes the test package's counts so far to $PLUGINS_COVER/<the package's path in its module, "/" as
// "_">.cov: "package IMPORTPATH", then for each plugin "plugin FOLDER" and its lines "ADDR COUNT" (hex, decimal; QC's
// own tests of the plugins write theirs the same way).

// coverage is the test package's counts by plugin folder.
var coverage struct {
	sync.Mutex
	counts  map[string]*[0x10000]uint64
	folders map[string]string // a plugin's image (its bytes as a string) to its folder
	ended   map[*testing.T]bool
}

// coverOf is the counting of the plugin image (none: $PLUGINS_COVER unset, or no folder of the kit's builds it) for a
// machine's instructions.
func coverOf(m *Machine, image []byte) func(pc uint16) {
	if os.Getenv("PLUGINS_COVER") == "" || len(image) < 16 {
		return nil
	}
	folder := folderOf(image)
	if folder == "" {
		return nil
	}
	coverage.Lock()
	if coverage.counts == nil {
		coverage.counts = map[string]*[0x10000]uint64{}
	}
	c := coverage.counts[folder]
	if c == nil {
		c = &[0x10000]uint64{}
		coverage.counts[folder] = c
	}
	coverage.Unlock()
	return func(pc uint16) {
		i := int(pc) - At
		if i < 0 || i >= len(image) || m.Peek(pc) != image[i] {
			return
		}
		for j := range 16 {
			if m.Peek(At+uint16(j)) != image[j] {
				return
			}
		}
		coverage.Lock()
		c[pc]++
		coverage.Unlock()
	}
}

var savebin = regexp.MustCompile(`(?m)^\s*savebin\s+"([^"]+)"`)

// folderOf is the kit's plugin folder whose build the image is ("": none).
func folderOf(image []byte) string {
	coverage.Lock()
	defer coverage.Unlock()
	if coverage.folders == nil {
		coverage.folders = map[string]string{}
		dirs, _ := os.ReadDir(Folder())
		for _, d := range dirs {
			name := d.Name()
			src, err := os.ReadFile(Folder(name, name+".asm"))
			if err != nil {
				continue
			}
			for _, m := range savebin.FindAllSubmatch(src, -1) {
				for _, out := range outDirs() {
					if b, err := os.ReadFile(filepath.Join(out, string(m[1]))); err == nil {
						coverage.folders[string(b)] = name
						break
					}
				}
			}
		}
	}
	return coverage.folders[string(image)]
}

// coverAtEnd writes the test package's counts at the test's end ($PLUGINS_COVER set; once a test).
func coverAtEnd(tt *testing.T) {
	if os.Getenv("PLUGINS_COVER") == "" {
		return
	}
	coverage.Lock()
	if coverage.ended == nil {
		coverage.ended = map[*testing.T]bool{}
	}
	seen := coverage.ended[tt]
	coverage.ended[tt] = true
	coverage.Unlock()
	if !seen {
		tt.Cleanup(func() {
			if err := coverWrite(); err != nil {
				tt.Errorf("the coverage's counts: %v", err)
			}
		})
	}
}

// coverWrite writes the test package's counts so far ($PLUGINS_COVER unset: nothing).
func coverWrite() error {
	dir := os.Getenv("PLUGINS_COVER")
	if dir == "" {
		return nil
	}
	pkg, file, err := coverPackage()
	if err != nil {
		return err
	}
	coverage.Lock()
	defer coverage.Unlock()
	var b strings.Builder
	fmt.Fprintf(&b, "package %s\n", pkg)
	folders := make([]string, 0, len(coverage.counts))
	for f := range coverage.counts {
		folders = append(folders, f)
	}
	sort.Strings(folders)
	for _, f := range folders {
		fmt.Fprintf(&b, "plugin %s\n", f)
		for addr, n := range coverage.counts[f] {
			if n != 0 {
				fmt.Fprintf(&b, "%04X %d\n", addr, n)
			}
		}
	}
	return os.WriteFile(filepath.Join(dir, file), []byte(b.String()), 0o644)
}

// coverPackage is the test package's import path and its counts' file's name.
func coverPackage() (pkg, file string, err error) {
	root, rel, err := testModule()
	if err != nil {
		return "", "", err
	}
	gomod, err := os.ReadFile(filepath.Join(root, "go.mod"))
	if err != nil {
		return "", "", err
	}
	m := regexp.MustCompile(`(?m)^module\s+(\S+)`).FindSubmatch(gomod)
	if m == nil {
		return "", "", fmt.Errorf("no module in %s/go.mod", root)
	}
	rel = filepath.ToSlash(rel)
	return string(m[1]) + "/" + rel, strings.ReplaceAll(rel, "/", "_") + ".cov", nil
}

// testModule finds the nearest go.mod above the test package's working directory.
func testModule() (root, rel string, err error) {
	wd, err := os.Getwd()
	if err != nil {
		return "", "", err
	}
	for root = wd; ; root = filepath.Dir(root) {
		if _, err := os.Stat(filepath.Join(root, "go.mod")); err == nil {
			rel, err := filepath.Rel(root, wd)
			return root, rel, err
		} else if !os.IsNotExist(err) {
			return "", "", err
		}
		if filepath.Dir(root) == root {
			return "", "", fmt.Errorf("no go.mod above %s", wd)
		}
	}
}
