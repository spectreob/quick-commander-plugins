// SPDX-License-Identifier: MIT (see LICENSE)

// Build makes plugins written in C with SDCC: for each folder given it compiles the folder's .c files, links them with
// common/c/start.s and common/c/lib, checks the result against the plugin interface and writes the plugin, its symbols
// and its map. Without folders it takes every folder of plugins/ with its <folder>.c.
//
// Usage, in the plugins folder:
//
//	go run ./common/c/build [-o out/c] [hello...]
//	go run ./common/c/build -keep [snake...]
//	go run ./common/c/build -check
//
// With -keep it puts the plugin beside its source, where the kit's build takes it without SDCC. Without folders it
// builds again the ones that lie there. With -check it warns of those whose sources have changed since.
//
// SDCC names the compiler if it isn't in PATH.
package main

import (
	"bytes"
	"errors"
	"flag"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
)

const install = `SDCC isn't found: the plugins in C need it, the others don't.
  macOS          brew install sdcc
  Debian, Ubuntu sudo apt install sdcc
  Windows        the installer from https://sdcc.sourceforge.net
Or set SDCC to its sdcc program.`

func main() {
	out := flag.String("o", "out/c", "the folder for the plugins")
	kept := flag.Bool("keep", false, "put the plugins beside their sources, for the kit")
	checked := flag.Bool("check", false, "warn of the plugins beside their sources that are older than them")
	flag.Parse()
	var err error
	switch {
	case *checked:
		err = check()
	case *kept:
		err = keep(flag.Args())
	default:
		err = run(*out, flag.Args())
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func run(out string, folders []string) error {
	kit, err := openKit()
	if err != nil {
		return err
	}
	if len(folders) == 0 {
		if folders, err = sources(".c"); err != nil {
			return err
		}
	}
	if err := os.MkdirAll(out, 0o755); err != nil {
		return err
	}
	work, err := os.MkdirTemp("", "plugin-c")
	if err != nil {
		return err
	}
	defer os.RemoveAll(work)
	if err := kit.library(work); err != nil {
		return err
	}
	for _, folder := range folders {
		if err := kit.plugin(folder, out, filepath.Join(work, filepath.Base(folder))); err != nil {
			return fmt.Errorf("%s: %w", folder, err)
		}
	}
	return nil
}

// sources returns the folders of plugins/ with their <folder><extension>.
func sources(extension string) ([]string, error) {
	found, err := filepath.Glob("*/*" + extension)
	if err != nil {
		return nil, err
	}
	var folders []string
	for _, file := range found {
		folder := filepath.Dir(file)
		if filepath.Base(file) == folder+extension {
			folders = append(folders, folder)
		}
	}
	return folders, nil
}

// kit is the compiler and the C kit's compiled part.
type kit struct {
	bin     string   // the folder of SDCC's programs
	sources []string // the folders with the sources of SDCC's library
	start   string   // start.rel
	lib     string   // the kit's library
}

func openKit() (*kit, error) {
	name := os.Getenv("SDCC")
	if name == "" {
		name = "sdcc"
	}
	path, err := exec.LookPath(name)
	if err != nil {
		return nil, errors.New(install)
	}
	k := &kit{bin: filepath.Dir(path)}
	dirs, err := command(path, "-mz80", "--print-search-dirs")
	if err != nil {
		return nil, err
	}
	for _, line := range strings.Split(dirs, "\n") {
		if dir, ok := strings.CutSuffix(filepath.ToSlash(strings.TrimSpace(line)), "/lib/z80"); ok {
			k.sources = append(k.sources, dir+"/lib/src")
		}
	}
	return k, nil
}

var versionText = regexp.MustCompile(`\b(\d+\.\d+\.\d+) #`)

// version is SDCC's, as 4.6.0.
func (k *kit) version() (string, error) {
	text, err := command(k.tool("sdcc"), "--version")
	if err != nil {
		return "", err
	}
	m := versionText.FindStringSubmatch(text)
	if m == nil {
		return "", fmt.Errorf("SDCC's version isn't known: %s", text)
	}
	return m[1], nil
}

// tool is one of SDCC's programs, from the same folder as sdcc itself.
func (k *kit) tool(name string) string { return filepath.Join(k.bin, name) }

// compile makes the object of a C source. IX is the frame pointer, IY stays the ROM's.
func (k *kit) compile(source, object string, options ...string) error {
	args := append([]string{"-mz80", "--std-sdcc11", "--reserve-regs-iy", "-Icommon/c", "-c", source, "-o", object}, options...)
	text, err := command(k.tool("sdcc"), args...)
	fmt.Fprint(os.Stderr, text)
	return err
}

// library assembles start.s and lib/*.s into work.
func (k *kit) library(work string) error {
	files, err := filepath.Glob("common/c/lib/*.s")
	if err != nil {
		return err
	}
	k.start = filepath.Join(work, "start.rel")
	k.lib = filepath.Join(work, "plugin.lib")
	archive := []string{"-rc", k.lib}
	for _, file := range append(files, "common/c/start.s") {
		object := filepath.Join(work, strings.TrimSuffix(filepath.Base(file), ".s")+".rel")
		if text, err := command(k.tool("sdasz80"), "-Icommon/c/lib", "-o", object, file); err != nil {
			return fmt.Errorf("%s%w", text, err)
		}
		if object != k.start {
			archive = append(archive, object)
		}
	}
	text, err := command(k.tool("sdar"), archive...)
	if err != nil {
		return fmt.Errorf("%s%w", text, err)
	}
	return nil
}

// plugin builds the folder's plugin: NAME, name.sym and name.map in out.
func (k *kit) plugin(folder, out, work string) error {
	name := strings.ToLower(filepath.Base(folder))
	if len(name) > 8 {
		return errors.New("a plugin's name has 8 characters at most")
	}
	if err := os.MkdirAll(work, 0o755); err != nil {
		return err
	}
	files, err := filepath.Glob(filepath.Join(folder, "*.c"))
	if err != nil {
		return err
	}
	var objects []string
	for _, source := range files {
		object := filepath.Join(work, strings.TrimSuffix(filepath.Base(source), ".c")+".rel")
		// The register allocator's bigger limit makes smaller and faster code, a plugin compiles in seconds.
		if err := k.compile(source, object, "--opt-code-speed", "--max-allocs-per-node", "20000"); err != nil {
			return err
		}
		if err := checkIY(object); err != nil {
			return fmt.Errorf("%s: %w", source, err)
		}
		objects = append(objects, object)
	}
	base := filepath.Join(work, "plugin")
	objects, err = k.link(base, work, objects)
	if err != nil {
		return err
	}
	hex, err := os.ReadFile(base + ".ihx")
	if err != nil {
		return err
	}
	image, err := readHex(hex)
	if err != nil {
		return err
	}
	size, err := checkImage(image)
	if err != nil {
		return err
	}
	symbols, err := os.ReadFile(base + ".noi")
	if err != nil {
		return err
	}
	for file, body := range map[string][]byte{
		strings.ToUpper(name): image,
		name + ".sym":         symbolFile(name, symbols),
	} {
		if err := os.WriteFile(filepath.Join(out, file), body, 0o644); err != nil {
			return err
		}
	}
	text, err := os.ReadFile(base + ".map")
	if err != nil {
		return err
	}
	if err := os.WriteFile(filepath.Join(out, name+".map"), text, 0o644); err != nil {
		return err
	}
	fmt.Printf("%-8s %5d bytes, %5d of %d in memory\n", strings.ToUpper(name), len(image), size, sizeMost)
	return nil
}

// link links the objects. The parts of SDCC's library that use IY are compiled again from its sources without it.
func (k *kit) link(base, work string, objects []string) ([]string, error) {
	for {
		args := append([]string{"-mz80", "--no-std-crt0", "--code-loc", "0x800C", "--data-loc", "0", "-o", base + ".ihx",
			k.start}, objects...)
		text, err := command(k.tool("sdcc"), append(args, k.lib)...)
		if err != nil || strings.Contains(text, "?ASlink-Warning-Undefined") {
			if err == nil {
				err = errors.New("not linked")
			}
			return nil, fmt.Errorf("%s%w", text, err)
		}
		table, err := os.ReadFile(base + ".map")
		if err != nil {
			return nil, err
		}
		again := false
		for _, module := range libraryModules(table) {
			uses, err := k.usesIY(module)
			if err != nil {
				return nil, err
			}
			if !uses {
				continue
			}
			object := filepath.Join(work, module.name+".rel")
			if slices.Contains(objects, object) {
				return nil, fmt.Errorf("SDCC's %s uses IY, the ROM's interrupt needs it", module.name)
			}
			source := k.source(module.name)
			if source == "" {
				return nil, fmt.Errorf("SDCC's %s uses IY, the ROM's interrupt needs it, and its C source isn't found",
					module.name)
			}
			if err := k.compile(source, object, "--opt-code-size"); err != nil {
				return nil, err
			}
			if err := checkIY(object); err != nil {
				return nil, fmt.Errorf("%s: %w", source, err)
			}
			objects, again = append(objects, object), true
		}
		if !again {
			return objects, nil
		}
	}
}

// source is the C source of a module of SDCC's library, "" if there is none.
func (k *kit) source(module string) string {
	for _, dir := range k.sources {
		file := filepath.Join(dir, module+".c")
		if _, err := os.Stat(file); err == nil {
			return file
		}
	}
	return ""
}

// module is a part of SDCC's library in the linked plugin.
type module struct{ lib, name string }

// The linker's map names a module as "path/z80.lib [ name.rel ]", a long path on a line of its own.
var moduleLine = regexp.MustCompile(`(?m)^(\S.*z80\.lib)\s+\[ (\S+)\.rel \]`)

// libraryModules reads the modules taken from SDCC's library in the linker's map.
func libraryModules(table []byte) []module {
	var modules []module
	for _, m := range moduleLine.FindAllSubmatch(table, -1) {
		modules = append(modules, module{string(m[1]), string(m[2])})
	}
	return modules
}

// usesIY tells if the module's object has the IY prefix among its bytes. A constant may look like it: the module is
// then compiled again for nothing.
func (k *kit) usesIY(m module) (bool, error) {
	object, err := command(k.tool("sdar"), "p", m.lib, m.name+".rel")
	if err != nil {
		return false, err
	}
	for _, line := range strings.Split(object, "\n") {
		if fields := strings.Fields(line); len(fields) > 5 && fields[0] == "T" && slices.Contains(fields[5:], "FD") {
			return true, nil
		}
	}
	return false, nil
}

var iyUse = regexp.MustCompile(`(?i)^\s*[a-z]+\s[^;]*\biy[hl]?\b`)

// checkIY looks for IY in the assembler text SDCC left beside the object: only a plugin's own __asm can have it.
func checkIY(object string) error {
	text, err := os.ReadFile(strings.TrimSuffix(object, ".rel") + ".asm")
	if err != nil {
		return err
	}
	for _, line := range strings.Split(string(text), "\n") {
		if iyUse.MatchString(line) {
			return fmt.Errorf("IY is the ROM's interrupt's: %s", strings.Join(strings.Fields(line), " "))
		}
	}
	return nil
}

// symbolFile turns the linker's symbols (DEF _name 0x800C) into sjasmplus's form with the plugin's name as the
// module, as testkit reads them.
func symbolFile(name string, noi []byte) []byte {
	var lines []string
	for _, line := range strings.Split(string(noi), "\n") {
		fields := strings.Fields(line)
		if len(fields) != 3 || fields[0] != "DEF" || !strings.HasPrefix(fields[1], "_") {
			continue
		}
		var value uint32
		if _, err := fmt.Sscanf(fields[2], "0x%x", &value); err != nil {
			continue
		}
		lines = append(lines, fmt.Sprintf("%s.%s: EQU 0x%08X\n", name, fields[1][1:], value))
	}
	slices.Sort(lines)
	return []byte(strings.Join(lines, ""))
}

func command(name string, args ...string) (string, error) {
	var text bytes.Buffer
	c := exec.Command(name, args...)
	c.Stdout, c.Stderr = &text, &text
	err := c.Run()
	if errors.Is(err, fs.ErrNotExist) {
		return "", fmt.Errorf("%s isn't beside sdcc", filepath.Base(name))
	}
	return text.String(), err
}
