// Coverage prints how much of the plugins' code their tests run, as go test -cover and go tool cover -func do for Go:
// the share of each folder's instructions, or of each procedure of a folder, that the tests ran.
//
// Usage, in the plugins' folder (just coverage):
//
//	go run ./testkit/coverage OUT COUNTS [TESTOUT]
//	go run ./testkit/coverage -lines FOLDER OUT COUNTS
//
// OUT is the build's folder with each plugin's SLD (<folder>.sld: sjasmplus --sld --fullpath=rel run in the plugins'
// folder): each folder with its main file (<folder>/<folder>.asm) and its SLD a plugin. COUNTS is the folder where
// the tests wrote what they ran ($PLUGINS_COVER: a file per test package, testkit/cover.go); TESTOUT is what go test
// printed. Coverage prints TESTOUT with each folder's coverage after its package's line, by all the tests and by the
// folder's own; the folders with no tests of their own (common/), the total, then each plugin's instructions (its
// own and the ones it includes):
//
//	ok  	qc/plugins/playfls	0.08s	coverage: 97.1% of instructions (own tests: 97.1%)
//	?   	qc/plugins/common	[no test files]	coverage: 88.0% of instructions
//	total			coverage: 90.2% of instructions (5123 of 5679)
//	plugin fls			coverage: 93.4% of instructions (1102 of 1180)
//	plugin snake			coverage: not counted, it is written in C
//
// A file several plugins include counts once, its line run in any of them. With -lines (playfls, or qc/plugins/playfls), the
// coverage of each procedure of the folder, and after a procedure run in part, its lines not run:
//
//	playfls/player.asm:52:  fls.Init  88.9% (16 of 18)
//	    playfls/player.asm:61   jr c,stored
//
// A procedure starts at a label that doesn't follow an instruction or another label (after a comment, an empty line
// or a directive; the indented comments inside code don't count) and goes on up to the next one: a label right after
// an instruction is a jump inside a procedure.
package main

import (
	"bufio"
	"errors"
	"flag"
	"fmt"
	"io"
	"math"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"
)

// status is go test's line about a package: "ok  \tqc/plugins/playfls\t0.51s", "FAIL\tqc/plugins/playstc\t1.20s".
var status = regexp.MustCompile(`^(ok  |FAIL)\t(\S+)`)

func main() { os.Exit(run(os.Args[1:], os.Stdout, os.Stderr)) }

// run is coverage with the arguments args (without the program's name): its exit code, 0 if all is well, 1 on an
// error, 2 on wrong usage (as the flag package's own exits: 0 for -h).
func run(args []string, stdout, stderr io.Writer) int {
	flags := flag.NewFlagSet("coverage", flag.ContinueOnError)
	flags.SetOutput(stderr)
	lines := flags.String("lines", "", "print the procedures of this folder and their lines not run")
	flags.Usage = func() {
		fmt.Fprintln(stderr, "usage: coverage OUT COUNTS [TESTOUT]\n       coverage -lines FOLDER OUT COUNTS")
		flags.PrintDefaults()
	}
	if err := flags.Parse(args); err == flag.ErrHelp {
		return 0
	} else if err != nil {
		return 2
	}
	if *lines == "" && flags.NArg() != 2 && flags.NArg() != 3 || *lines != "" && flags.NArg() != 2 {
		flags.Usage()
		return 2
	}
	c, err := load(flags.Arg(0), flags.Arg(1))
	if err == nil {
		if *lines != "" {
			err = c.procedures(stdout, *lines)
		} else {
			err = c.packages(stdout, flags.Arg(2))
		}
	}
	if err != nil {
		fmt.Fprintln(stderr, "coverage:", err)
		return 1
	}
	return 0
}

type coverage struct {
	module  string                    // the import path of the plugins' folder: qc/plugins
	ins     []instruction             // the plugins' instructions, each once
	pkgs    map[string][]int          // the instructions of each folder (indices in ins), by import path
	plugins map[string]map[uint16]int // each plugin's instruction at an address
	units   []unit                    // each plugin's instructions
	inC     []string                  // the kit's plugins in C, which have no SLD
	labels  []label                   // the labels of all the plugins
	all     []bool                    // the instructions run by all the tests
	own     map[string][]bool         // by the test package
}

// instruction is an instruction of the source: its file (from the plugins' folder) and line.
type instruction struct {
	file string
	line int
}

// label is a label of an address in the source: its file, line and full name (fls.Init).
type label struct {
	file string
	line int
	name string
}

// unit is a plugin with its instructions.
type unit struct {
	name string // "plugin fls"
	ins  []int
}

// load reads the plugins' SLDs in out and the tests' counts in counts.
func load(out, counts string) (*coverage, error) {
	gomod, err := os.ReadFile("go.mod")
	if err != nil {
		return nil, err
	}
	module := regexp.MustCompile(`(?m)^module\s+(\S+)`).FindSubmatch(gomod)
	if module == nil {
		return nil, fmt.Errorf("no module in go.mod")
	}
	c := &coverage{module: string(module[1]), pkgs: map[string][]int{}, plugins: map[string]map[uint16]int{},
		own: map[string][]bool{}}
	folders, err := os.ReadDir(".")
	if err != nil {
		return nil, err
	}
	type key struct {
		file      string
		line, nth int
	}
	ids := map[key]int{}
	for _, f := range folders {
		name := f.Name()
		if !f.IsDir() {
			continue
		}
		if _, err := os.Stat(filepath.Join(name, name+".asm")); err != nil {
			if _, err := os.Stat(filepath.Join(name, name+".sums")); err == nil {
				c.inC = append(c.inC, name)
			}
			continue
		}
		ins, labels, err := readSLD(filepath.Join(out, name+".sld"))
		if errors.Is(err, os.ErrNotExist) {
			continue
		} else if err != nil {
			return nil, err
		}
		c.labels = append(c.labels, labels...)
		at := map[uint16]int{}
		u := unit{name: "plugin " + name}
		nth := map[key]int{}
		for _, in := range ins {
			if _, seen := at[in.addr]; seen { // the same instruction again
				continue
			}
			line := key{in.file, in.line, 0}
			k := key{in.file, in.line, nth[line]}
			nth[line]++
			i, ok := ids[k]
			if !ok {
				i = len(c.ins)
				ids[k] = i
				c.ins = append(c.ins, instruction{in.file, in.line})
				pkg := c.pkgOf(in.file)
				c.pkgs[pkg] = append(c.pkgs[pkg], i)
			}
			at[in.addr] = i
			u.ins = append(u.ins, i)
		}
		c.plugins[name] = at
		c.units = append(c.units, u)
	}
	if len(c.plugins) == 0 {
		return nil, fmt.Errorf("no plugin's SLD in %s (just build)", out)
	}

	files, err := filepath.Glob(filepath.Join(counts, "*.cov"))
	if err != nil {
		return nil, err
	}
	c.all = make([]bool, len(c.ins))
	for _, file := range files {
		pkg, plugins, err := readCounts(file)
		if err != nil {
			return nil, err
		}
		if c.own[pkg] == nil {
			c.own[pkg] = make([]bool, len(c.ins))
		}
		for name, addrs := range plugins {
			for _, addr := range addrs {
				if i, ok := c.plugins[name][addr]; ok {
					c.own[pkg][i], c.all[i] = true, true
				}
			}
		}
	}
	return c, nil
}

// placed is an instruction of a SLD: its file, line and address.
type placed struct {
	file string
	line int
	addr uint16
}

// readSLD reads a SLD file: its "T" lines ("file|line|file|line|page|address|T|"), one per instruction (none for DB,
// DW, DS...), and its "F" lines ("...|address|F|name"), one per label of an address.
func readSLD(path string) ([]placed, []label, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, nil, err
	}
	defer f.Close()
	var ins []placed
	var labels []label
	sc := bufio.NewScanner(f)
	for n := 1; sc.Scan(); n++ {
		fields := strings.Split(sc.Text(), "|")
		if len(fields) < 8 || fields[6] != "T" && fields[6] != "F" {
			continue
		}
		line, err1 := strconv.Atoi(strings.SplitN(fields[1], ":", 2)[0]) // "line" or "line:column..."
		addr, err2 := strconv.ParseUint(fields[5], 10, 16)
		if err1 != nil || err2 != nil {
			return nil, nil, fmt.Errorf("%s:%d: not a trace or label line: %s", path, n, sc.Text())
		}
		if fields[6] == "T" {
			ins = append(ins, placed{fields[0], line, uint16(addr)})
		} else {
			labels = append(labels, label{fields[0], line, fields[7]})
		}
	}
	return ins, labels, sc.Err()
}

// readCounts reads a file of counts (testkit/cover.go's): the test package's import path and the addresses each
// plugin ran (the sections "plugin FOLDER"; the others, QC's own code's, "overlay N" and "piece FILE", left out).
func readCounts(path string) (pkg string, plugins map[string][]uint16, err error) {
	f, err := os.Open(path)
	if err != nil {
		return "", nil, err
	}
	defer f.Close()
	plugins = map[string][]uint16{}
	sc := bufio.NewScanner(f)
	if !sc.Scan() {
		return "", nil, fmt.Errorf("%s: empty", path)
	}
	if _, err := fmt.Sscanf(sc.Text(), "package %s", &pkg); err != nil {
		return "", nil, fmt.Errorf("%s:1: no package line", path)
	}
	plugin := ""
	for n := 2; sc.Scan(); n++ {
		text := sc.Text()
		if name, ok := strings.CutPrefix(text, "plugin "); ok {
			if name == "" || strings.ContainsAny(name, " \t/") {
				return "", nil, fmt.Errorf("%s:%d: not a plugin's folder: %s", path, n, text)
			}
			plugin = name
			continue
		}
		if strings.HasPrefix(text, "overlay ") || strings.HasPrefix(text, "piece ") {
			plugin = ""
			continue
		}
		var addr uint16
		var count uint64
		if _, err := fmt.Sscanf(text, "%X %d", &addr, &count); err != nil {
			return "", nil, fmt.Errorf("%s:%d: %v", path, n, err)
		}
		if plugin != "" && count != 0 {
			plugins[plugin] = append(plugins[plugin], addr)
		}
	}
	return pkg, plugins, sc.Err()
}

// pkgOf is the import path of a source file's folder.
func (c *coverage) pkgOf(file string) string {
	if dir := path.Dir(file); dir != "." {
		return c.module + "/" + dir
	}
	return c.module
}

// packages prints the go test output testOut ("": none) with the coverage of the folders.
func (c *coverage) packages(w io.Writer, testOut string) error {
	names := make([]string, 0, len(c.pkgs))
	total, run := 0, 0
	for name, ins := range c.pkgs {
		names = append(names, name)
		total += len(ins)
		run += ran(ins, c.all)
	}
	sort.Strings(names)

	var lines []string
	if testOut != "" {
		f, err := os.Open(testOut)
		if err != nil {
			return err
		}
		defer f.Close()
		sc := bufio.NewScanner(f)
		sc.Buffer(nil, math.MaxInt) // lines of any length: testify prints a []byte on one line
		for sc.Scan() {
			lines = append(lines, sc.Text())
		}
		if err := sc.Err(); err != nil {
			return err
		}
	}
	tested := map[string]bool{}
	for _, line := range lines {
		if m := status.FindStringSubmatch(line); m != nil {
			tested[m[2]] = true
		}
	}

	next := 0 // the first of names not yet passed
	untestedUpTo := func(pkg string) {
		for ; next < len(names) && (pkg == "" || names[next] < pkg); next++ {
			if name := names[next]; !tested[name] {
				fmt.Fprintf(w, "?   \t%s\t[no test files]\tcoverage: %s of instructions\n", name,
					percent(ran(c.pkgs[name], c.all), len(c.pkgs[name])))
			}
		}
	}
	for _, line := range lines {
		if strings.Contains(line, "[no test files]") {
			continue
		}
		m := status.FindStringSubmatch(line)
		if m == nil || m[2] != c.module && !strings.HasPrefix(m[2], c.module+"/") {
			fmt.Fprintln(w, line)
			continue
		}
		pkg := m[2]
		untestedUpTo(pkg)
		if ins, ok := c.pkgs[pkg]; ok {
			fmt.Fprintf(w, "%s\tcoverage: %s of instructions (own tests: %s)\n", line,
				percent(ran(ins, c.all), len(ins)), percent(ran(ins, c.own[pkg]), len(ins)))
		} else {
			fmt.Fprintf(w, "%s\tcoverage: [no instructions]\n", line)
		}
	}
	untestedUpTo("")
	fmt.Fprintf(w, "total\t\t\tcoverage: %s of instructions (%d of %d)\n", percent(run, total), run, total)
	for _, u := range c.units {
		n := ran(u.ins, c.all)
		fmt.Fprintf(w, "%s\t\t\tcoverage: %s of instructions (%d of %d)\n", u.name, percent(n, len(u.ins)), n,
			len(u.ins))
	}
	for _, name := range c.inC {
		fmt.Fprintf(w, "plugin %s\t\t\tcoverage: not counted, it is written in C\n", name)
	}
	return nil
}

// procedure is a part of a file: a procedure, or the code before the first one.
type procedure struct {
	name  string
	line  int           // its label's
	lines map[int][]int // its instructions by line
	order []int         // the lines in order
}

// procedures prints the coverage of the procedures of the folder pkg and their lines not run.
func (c *coverage) procedures(w io.Writer, pkg string) error {
	pkg = strings.TrimSuffix(strings.TrimPrefix(pkg, c.module+"/"), "/")
	ids, ok := c.pkgs[c.module+"/"+pkg]
	if !ok {
		return fmt.Errorf("no instructions in the folder %s", pkg)
	}
	run := ran(ids, c.all)
	fmt.Fprintf(w, "%s/%s\tcoverage: %s of instructions (%d of %d)\n", c.module, pkg, percent(run, len(ids)), run,
		len(ids))

	byFile := map[string][]int{}
	for _, i := range ids {
		if file := c.ins[i].file; path.Dir(file) == pkg {
			byFile[file] = append(byFile[file], i)
		}
	}
	files := make([]string, 0, len(byFile))
	for file := range byFile {
		files = append(files, file)
	}
	sort.Strings(files)

	type row struct {
		file   string // from the plugins' folder: playfls/player.asm
		src    []string
		p      *procedure
		where  string // file:line:
		cover  string
		inPart bool // some of its instructions ran, not all
	}
	var rows []row
	for _, file := range files {
		data, err := os.ReadFile(file)
		if err != nil {
			return err
		}
		src := strings.Split(string(data), "\n")
		for _, p := range c.split(file, src, byFile[file]) {
			var ins []int
			for _, line := range p.order {
				ins = append(ins, p.lines[line]...)
			}
			run := ran(ins, c.all)
			rows = append(rows, row{file, src, p, fmt.Sprintf("%s:%d:", file, p.line),
				fmt.Sprintf("%s (%d of %d)", percent(run, len(ins)), run, len(ins)), run != 0 && run != len(ins)})
		}
	}
	whereWidth, nameWidth := 0, 0
	for _, r := range rows {
		whereWidth = max(whereWidth, len(r.where))
		nameWidth = max(nameWidth, len(r.p.name))
	}
	for _, r := range rows {
		fmt.Fprintf(w, "%-*s  %-*s  %s\n", whereWidth, r.where, nameWidth, r.p.name, r.cover)
		if !r.inPart {
			continue
		}
		for _, line := range r.p.order {
			ins := r.p.lines[line]
			n := ran(ins, c.all)
			if n == len(ins) {
				continue
			}
			text := ""
			if line <= len(r.src) {
				text = strings.TrimSpace(strings.TrimSuffix(r.src[line-1], "\r"))
			}
			if n != 0 {
				text += fmt.Sprintf("   (%d of its %d instructions run)", n, len(ins))
			}
			fmt.Fprintf(w, "    %s:%d   %s\n", r.file, line, text)
		}
	}
	return nil
}

// split cuts the instructions of a file (src: its lines) into its procedures.
func (c *coverage) split(file string, src []string, ins []int) []*procedure {
	code := map[int]bool{} // the lines with instructions
	for _, i := range ins {
		code[c.ins[i].line] = true
	}
	var starts []*procedure
	labelled := map[int]bool{} // a line's label once (an included file's again in each plugin that has it)
	for _, l := range c.labels {
		if l.file != file || labelled[l.line] {
			continue
		}
		labelled[l.line] = true
		// the line before the label, past the comments inside code (indented)
		prev := l.line - 1
		for prev >= 1 && prev <= len(src) && strings.HasPrefix(strings.TrimSpace(src[prev-1]), ";") &&
			!strings.HasPrefix(src[prev-1], ";") {
			prev--
		}
		label := prev >= 1 && prev <= len(src) && src[prev-1] != "" && !strings.ContainsAny(src[prev-1][:1], " \t;\r")
		if !code[prev] && !label {
			starts = append(starts, &procedure{name: l.name, line: l.line, lines: map[int][]int{}})
		}
	}
	sort.Slice(starts, func(i, j int) bool { return starts[i].line < starts[j].line })
	head := &procedure{name: "(before the first label)", line: 1, lines: map[int][]int{}}
	sorted := slices.Clone(ins)
	sort.SliceStable(sorted, func(i, j int) bool { return c.ins[sorted[i]].line < c.ins[sorted[j]].line })
	for _, i := range sorted {
		line := c.ins[i].line
		p := head
		for _, s := range starts {
			if s.line > line {
				break
			}
			p = s
		}
		if p.lines[line] == nil {
			p.order = append(p.order, line)
		}
		p.lines[line] = append(p.lines[line], i)
	}
	var out []*procedure
	for _, p := range append([]*procedure{head}, starts...) {
		if len(p.order) != 0 {
			out = append(out, p)
		}
	}
	return out
}

// ran is how many of the instructions ins the tests ran (by run: nil, none).
func ran(ins []int, run []bool) int {
	n := 0
	for _, i := range ins {
		if run != nil && run[i] {
			n++
		}
	}
	return n
}

// percent is n of of as a percentage with one decimal.
func percent(n, of int) string {
	if of == 0 {
		return "0.0%"
	}
	return fmt.Sprintf("%.1f%%", 100*float64(n)/float64(of))
}
