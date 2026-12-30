// Web pages in QReader: what each line of a page is told as, the pages longer than Line and than the
// file's window, their navigation.
package qreader

import (
	"bytes"
	"fmt"
	"math/rand"
	"os"
	"sort"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

// toldText is a marked line's characters readable: {N} a style, | a cell's bar, _ a space with no break; UTF-8.
func toldText(line []byte) string {
	const low, high = "АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмноп", "рстуфхцчшщъыьэюяЁё"
	signs := map[byte]string{1: "_", 2: "|", 0xDC: "»", 0xDD: "«", 0xDE: "–", 0xDF: "—", 0xFC: "№"}
	var s strings.Builder
	for _, c := range line {
		switch {
		case signs[c] != "":
			s.WriteString(signs[c])
		case c >= 16 && c < 32:
			fmt.Fprintf(&s, "{%d}", c-16)
		case c < 0x80:
			s.WriteByte(c)
		case c < 0xB0:
			s.WriteRune([]rune(low)[c-0x80])
		case c >= 0xE0 && c < 0xF2:
			s.WriteRune([]rune(high)[c-0xE0])
		default:
			fmt.Fprintf(&s, "<%02X>", c)
		}
	}
	return s.String()
}

// told is what QReader tells of the page's lines, up to the text's end, in their order: a gap "", a text its marked
// characters after its heading's level, its quotes' bars and its item's mark ("+" before one that goes on in the
// paragraph, "\" after one that ends in a break), a code line "`...", a fence "~", a rule "---". Gaps in a row are one.
func told(tt *testing.T, page []byte) []string {
	tt.Helper()
	h := started(tt, spectrum, "PAGE.HTM", page)
	lines := map[int]string{}
	parsed, wait, taken := sym(tt, "rd.rememberParsed"), sym(tt, "rd.waitKey"), sym(tt, "rd.keyFind")
	drawing := true
	h.M.Trace = func(pc uint16) {
		switch {
		case pc == taken:
			drawing = true
		case pc == wait && drawing:
			drawing = false
			h.M.Stop()
		}
		if pc != parsed {
			return
		}
		field := func(label string) int { return int(mem(tt, h, label)[0]) }
		line := mem(tt, h, "Line")
		text := toldText(line[:bytes.IndexByte(line, 0)])
		switch field("lineKind") {
		case 0:
			text = ""
		case 1:
			mark := ""
			switch {
			case field("lineCont") != 0:
				mark = "+"
			case field("lineMark") == 1:
				mark = fmt.Sprintf("%d* ", field("lineIndent")/12)
			case field("lineMark") == 2:
				mark = string(mem(tt, h, "Mark")[:field("markLength")]) + " "
			}
			if field("lineStyle") != 0 {
				text = fmt.Sprintf("{%d}", field("lineStyle")) + text
			}
			text = strings.Repeat("#", field("lineLevel")) + strings.Repeat(">", field("lineQuote")) + mark + text +
				strings.Repeat("\\", field("lineBreak"))
		case 2:
			text = "`" + text
		case 4:
			text = "---"
		case 5:
			text = "~"
		default:
			return // no item
		}
		lines[word(tt, h, "lineOff")|int(mem(tt, h, "lineOff")[2])<<16] = text
	}
	require.NoError(tt, h.Run(5000))
	h.Key(keyEnd)
	require.NoError(tt, h.Run(5000))
	h.M.Trace = nil
	require.False(tt, drawing)
	require.NotZero(tt, mem(tt, h, "screenEnd")[0], "laid out up to the text's end")
	require.Empty(tt, h.Broken)
	var at []int
	for k := range lines {
		at = append(at, k)
	}
	sort.Ints(at)
	var list []string
	for _, k := range at {
		if lines[k] != "" || len(list) != 0 && list[len(list)-1] != "" {
			list = append(list, lines[k])
		}
	}
	for len(list) != 0 && list[len(list)-1] == "" {
		list = list[:len(list)-1]
	}
	return list
}

func TestPageTold(tt *testing.T) {
	for _, c := range []struct {
		name, page string
		want       []string
	}{
		{"hidden parts", "<!DOCTYPE html><html><head><title>Title</title>\n<style>p { x: y }</style>\n" +
			"<script>if (a<p && b>c) w('<p>no</p>');for(i=0;i<p;i++){}</script></head><body>seen</body></html>",
			[]string{"seen"}},
		{"headings", "<h1>One</h1><H2 class=x>Two</H2>\n<h6>Six</h6>text",
			[]string{"#One", "", "##Two", "", "######Six", "", "text"}},
		{"paragraphs", "<p>First   line\n\tgoes on.</p><p>Second<div>Third</div>fourth",
			[]string{"First line", "+goes on.", "", "Second", "Third", "fourth"}},
		{"breaks", "<p>a<br>b<BR/>\nc<br />", []string{"a\\", "+b\\", "+c\\"}},
		{"an empty row", "a<br><br>b", []string{"a\\", "+\\", "+b"}},
		{"styles", "<b>b</b> <strong>s</strong> <i>i</i> <em>e</em> <code>c</code><kbd>k</kbd> <b><i>bi</i></b> n",
			[]string{"{1}b{0} {1}s{0} {2}i{0} {2}e{0} {4}c{0}{4}k{0} {3}bi{1}{0} n"}},
		{"a style across lines", "<p>x <b>bold\nmore</b>\nplain", []string{"x {1}bold", "+{1}more{0}", "+plain"}},
		{"links", "<a href=\"x.htm\" title='a > b'>link</a>, <a\n href=y>two\nlines</a>.",
			[]string{"{8}link{0}, ", "+{8}two", "+{8}lines{0}."}},
		{"lists", "<ul><li>one<li>two<ul><li>in</li></ul></li></ul><ol><li>a</li>\n<li><p>b</p><li>c</ol>",
			[]string{"1* one", "1* two", "2* in", "", "1. a", "", "2. b", "", "3. c"}},
		{"code", "<pre>\nld a,b  <b>x</b>\n\n &lt;i&gt; a< b\n</pre>after",
			[]string{"~", "`ld a,b  x", "`", "` <i> a< b", "~", "after"}},
		{"code ending in its own tag", "<pre><code>just build\n\n</code>\n</pre>after<pre><code>\nx\n</code></pre>",
			[]string{"~", "`just build", "`", "~", "after", "~", "`x", "~"}},
		{"a style alone", "a <b>\n</b> <i> b</i>\n<p><b>\nc", []string{"a ", "+{1}{2}b{0}", "", "{1}c"}},
		{"images", "[<img src=a.png alt=\"A &amp; B\">][<IMG ALT='two words' src=b>][<img src=c>]",
			[]string{"[A & B][two words][]"}},
		{"a table", "<table><tr><th>A</th><th>B</th></tr>\n<tr>\n<td><b>c</b></td>\n<td></td><td><code>d</code>\n</td></table>",
			[]string{"{1}A | B", "---", "{1}c{0} | | {4}d{0} "}},
		{"table inside a list", "<ul><li>before<table><tr><td>A</td><td>B</td></tr></table>after</li></ul>",
			[]string{"1* before", "A | B", "after"}},
		{"a quote and a rule", "<blockquote>q<blockquote>w</blockquote></blockquote><hr>e",
			[]string{">q", "", ">>w", "", "---", "e"}},
		{"entities", "&lt;&gt;&amp;&quot;&nbsp;&laquo;&raquo;&mdash;&copy;&hellip; &#8470;&#x416;&#1078; &lt &foo; AT&T &",
			[]string{"<>&\"_«»—(c)... №Жж < &foo; AT&T &"}},
		{"signs", "« » — – № © → ×", []string{"« » — – № (c) -> x"}},
		{"a comment", "a <!-- <b>x</b> --> b <!-- c\n<p>d</p>\n--> e", []string{"a b ", "+e"}},
		{"a tag across lines", "a<div\nclass=\"x>y\nz\">b</div>c", []string{"a", "b", "c"}},
		{"no tags", "1 < 2, a <3, <>, </>, x<", []string{"1 < 2, a <3, <>, </>, x<"}},
		{"unknown tags", "<x-y>a</x-y> <span style='q'>b</span><o:p>c</o:p>", []string{"a bc"}},
	} {
		tt.Run(c.name, func(tt *testing.T) {
			assert.Equal(tt, c.want, told(tt, []byte(c.page)))
			crlf := strings.ReplaceAll(c.page, "\n", "\r\n")
			assert.Equal(tt, c.want, told(tt, []byte(crlf)), "CR LF")
		})
	}
}

func TestReaderTableParity(t *testing.T) {
	const heading = "| A | Name | Value |\n| --- | --- | --- |\n"
	const headHTML = "<table><thead><tr><th>A</th><th>Name</th><th>Value</th></tr></thead><tbody>"
	const endHTML = "</tbody></table>"
	for _, trial := range []struct {
		name, md, html string
	}{
		{"empty cells", "| BC′ | | 4 |\n| DE′ | Long name | 9 |\n",
			"<tr>\n<td>BC&#x2032;</td>\n<td></td><td>4</td></tr><tr><td>DE′</td><td>Long name</td><td>9</td></tr>"},
		{"wide", "| " + strings.Repeat("W", 40) + " | wide | end |\n",
			"<tr><td>" + strings.Repeat("W", 40) + "</td><td>wide</td><td>end</td></tr>"},
		{"window seam", strings.Repeat("| BC′ | Long name | 1234567890 |\n", 580),
			strings.Repeat("<tr>\n<td>BC′</td><td>Long name</td>\n<td>1234567890</td></tr>\n", 580)},
	} {
		t.Run(trial.name, func(t *testing.T) {
			md := viewed(t, spectrum, "TABLE.MD", []byte(heading+trial.md))
			file := []byte(headHTML + trial.html + endHTML)
			html := viewed(t, spectrum, "TABLE.HTM", file)
			fresh := viewed(t, spectrum, "TABLE.HTM", file)
			require.Empty(t, rowsDiffer(pixels(md), pixels(html)), "first page")
			for _, key := range []byte{keyPageDown, keyUp, keyDown, keyEnd, keyUp, keyPageUp} {
				took(t, md, key)
				took(t, html, key)
				item, skip := screenPosition(t, html)
				runFromWait(t, fresh, "setPosition", byte(skip), item)
				require.Empty(t, rowsDiffer(pixels(md), pixels(html)), "Markdown vs HTML after key %d", key)
				require.Empty(t, rowsDiffer(pixels(fresh), pixels(html)), "redraw after key %d", key)
			}
		})
	}
}

func TestReaderTableFrame(t *testing.T) {
	const md = "| qgp | Адрес | Value |\n| --- | --- | --- |\n| 1 | Long name | 4 |\n| 2 | | `qqq` |\n"
	const html = "<table><tr><th>qgp</th><th>Адрес</th><th>Value</th></tr>" +
		"<tr><td>1</td><td>Long name</td><td>4</td></tr><tr><td>2</td><td></td><td><code>qqq</code></td></tr></table>"
	for _, file := range []struct {
		name, source string
	}{{"TABLE.MD", md}, {"TABLE.HTM", html}} {
		t.Run(file.name, func(t *testing.T) {
			p := pixels(viewed(t, spectrum, file.name, []byte(file.source)))
			ink := func(x, y int) bool { return p[y*32+x/8]&(0x80>>(x&7)) != 0 }
			const gap = 4
			header, bottom := pitch+1+gap, 3*pitch+2+2*gap
			for y := 0; y <= bottom; y++ {
				require.True(t, ink(textLeft, y), "left edge on row %d", y)
				require.True(t, ink(textRight+1, y), "right edge on row %d", y)
				full := true
				for x := textLeft; x <= textRight+1; x++ {
					full = full && ink(x, y)
				}
				require.Equal(t, y == 0 || y == header || y == bottom, full, "horizontal edge on row %d", y)
			}
			for _, y := range []int{header - 1, bottom - 1} {
				count := 0
				for x := textLeft; x <= textRight+1; x++ {
					if ink(x, y) {
						count++
					}
				}
				require.Equal(t, 4, count, "only the vertical edges one row before the rule")
			}
			require.False(t, ink(textLeft, bottom+1), "the frame ends at the table")
		})
	}
}

// A page whose text ends inside its table is shown as the page with the table closed.
func TestReaderTableNotClosed(t *testing.T) {
	const prose = "This column has several words that need more room than any of the others."
	const row = "<tr><td>Name</td><td>Value</td>"
	for _, c := range []struct{ name, open, rest string }{
		{"in a row", "<table>" + row + "</tr><tr><td>Long name</td><td>4", "</td></tr></table>"},
		{"past a cell", "<table>" + row, "</tr></table>"},
		{"past a row", "<table>" + row + "</tr>\n", "</table>"},
		{"in a tag", "<table>" + row + "</tr></ta", "ble>"},
		{"wrapped", "<table>" + row + "</tr><tr><td>" + prose + "</td><td>" + prose, "</td></tr></table>"},
	} {
		for _, before := range []string{"", "<p>A paragraph.</p>\n"} {
			t.Run(c.name+" "+before, func(t *testing.T) {
				page := before + c.open
				require.Equal(t, pixels(viewed(t, spectrum, "TABLE.HTM", []byte(page+c.rest))),
					pixels(viewed(t, spectrum, "TABLE.HTM", []byte(page))))
			})
		}
	}
}

// A page with no line ends is shown whole: its long lines go on, no word of them cut or lost.
func TestPageLongLine(tt *testing.T) {
	var words []string
	for i := range 900 {
		words = append(words, fmt.Sprintf("слово%d", i))
	}
	var page strings.Builder
	page.WriteString("<p>")
	for i, w := range words {
		if i%7 == 3 {
			w = "<b class=\"" + strings.Repeat("x", i%50) + "\">" + w + "</b>"
		}
		page.WriteString(w + " ")
	}
	list := told(tt, []byte(page.String()))
	require.Greater(tt, len(list), 5, "one line of the file")
	text := strings.Join(list, " ")
	for _, code := range []string{"{1}", "{0}", "+"} {
		text = strings.ReplaceAll(text, code, "")
	}
	require.Equal(tt, strings.Join(words, " "), strings.Join(strings.Fields(text), " "))
}

// The same page is told alike wherever its tags, entities and comments fall on the seam of the file's windows.
func TestPageWindowSeam(tt *testing.T) {
	const page = "<p class=\"a\">Снег <b>идёт</b>&nbsp;&mdash; <a href='b.htm'>тут</a><br/>\r\n<!-- x --><blockquote>q</blockquote>" +
		"<table><tr><td>a</td><td>b</td></tr></table>end"
	want := told(tt, []byte(page))
	for cut := range len(page) {
		pad := 16*1024 - cut
		list := told(tt, []byte("<!--"+strings.Repeat(strings.Repeat("-", 99)+"\n", pad/100-1)+
			strings.Repeat("=", pad-(pad/100-1)*100-7)+"-->"+page))
		require.Equal(tt, want, list, "the seam %d bytes into the page", cut)
	}
}

// randomPage is a page of size bytes at least, its parts in a random order.
func randomPage(random *rand.Rand, size int) []byte {
	words := []string{"ёж", "Узор", "ГЛАВА", "строка", "text", "<b>снег</b>", "<i>wind</i>", "<code>код</code>",
		"<a href=\"page.htm\">link</a>", "&laquo;x&raquo;", "a &lt; b", "<img src=x alt=\"alt text\">", "&nbsp;"}
	var page strings.Builder
	page.WriteString("<html><head><title>x</title><style>\nb { }\n</style></head>\n<body>\n")
	for page.Len() < size {
		var text strings.Builder
		for range 4 + random.Intn(30) {
			text.WriteString(words[random.Intn(len(words))])
			text.WriteByte(" \n"[random.Intn(8)/7])
		}
		line := text.String()
		switch random.Intn(12) {
		case 0:
			fmt.Fprintf(&page, "<ul>\n<li>%s</li>\n<li>x<ol><li>%s<li>y</ol></ul>\n", line, line)
		case 1:
			fmt.Fprintf(&page, "<blockquote><p>%s</p></blockquote>", line)
		case 2:
			fmt.Fprintf(&page, "<pre>\n%s\n  ld a,b\n\n</pre>\n", line)
		case 3:
			fmt.Fprintf(&page, "<table>\n<tr><th>A</th><th>B</th></tr>\n<tr>\n<td>%s</td>\n<td>%s</td>\n</tr></table>", line, line)
		case 4:
			page.WriteString("<p>" + strings.Repeat(strings.ReplaceAll(line, "\n", " "), 5) + "</p>")
		case 5:
			page.WriteString("<p>" + strings.Repeat("W", 500+random.Intn(20)) + " end</p>")
		case 6:
			fmt.Fprintf(&page, "<h%d>%s</h2>\n", 1+random.Intn(4), words[random.Intn(5)])
		case 7:
			page.WriteString("<script>\n" + strings.Repeat("if (a < b) c();\n", random.Intn(60)) + "</script>\n<hr>")
		case 8:
			fmt.Fprintf(&page, "%s<br>%s<br><br>\n", line, line)
		default:
			fmt.Fprintf(&page, "<p>%s</p>\n<div>%s</div>", line, line)
		}
	}
	return []byte(page.String())
}

// Each key leaves the screen a fresh drawing of the same place gives: small and large pages, the seams of the windows.
func TestPageNavigation(tt *testing.T) {
	tags, err := os.ReadFile("testdata/tags.htm")
	require.NoError(tt, err)
	keys := []byte{keyPageDown, keyPageDown, keyPageUp, keyDown, keyDown, keyUp, keyPageDown, keyUp, keyEnd, keyUp,
		keyPageUp, keyPageUp, keyDown, keyStart, 'c', keyPageDown, 'c', 'c'}
	for _, page := range []struct {
		name string
		text []byte
	}{
		{"tags", tags},
		{"4K", randomPage(rand.New(rand.NewSource(1)), 4*1024)},
		{"40K", randomPage(rand.New(rand.NewSource(2)), 40*1024)},
	} {
		tt.Run(page.name, func(tt *testing.T) {
			h, fresh := viewed(tt, spectrum, "PAGE.HTM", page.text), viewed(tt, spectrum, "PAGE.HTM", page.text)
			random := rand.New(rand.NewSource(3))
			for step := range 60 {
				key := keys[random.Intn(len(keys))]
				if step < len(keys) {
					key = keys[step]
				}
				took(tt, h, key)
				if got, want := mem(tt, h, "coding")[0], mem(tt, fresh, "coding")[0]; got != want {
					took(tt, fresh, 'c')
				}
				readerRedrawCheck(tt, h, fresh, fmt.Sprintf("step %d, key %02x", step, key))
			}
		})
	}
}

// A page that is not UTF-8 is read as Windows-1251; C goes through UTF-8, Windows-1251 and cp866.
func TestPageCodings(tt *testing.T) {
	h := viewed(tt, spectrum, "PAGE.HTM", []byte("<p>\xCF\xF0\xE8\xE2\xE5\xF2, \xB8\xE6 \xAB\xB9\xBB \x97\x85</p>"))
	assert.Contains(tt, status(h), " WIN ")
	win := pixels(h)
	utf := viewed(tt, spectrum, "PAGE.HTM", []byte("<p>Привет, ёж «№» —…</p>"))
	assert.Contains(tt, status(utf), " UTF ")
	assert.Empty(tt, rowsDiffer(pixels(utf), win))
	took(tt, h, 'c')
	assert.Contains(tt, status(h), " DOS ")
	assert.NotEmpty(tt, rowsDiffer(pixels(h), win))
	took(tt, h, 'c')
	assert.Contains(tt, status(h), " UTF ")
	took(tt, h, 'c')
	assert.Contains(tt, status(h), " WIN ")
	assert.Empty(tt, rowsDiffer(pixels(h), win))
}

// Both formats have a fixed budget for eight page turns, with a fifth more time for HTML parsing.
func TestPageSpeed(tt *testing.T) {
	var md, page strings.Builder
	for i := range 60 {
		fmt.Fprintf(&md, "# Part %d\n\nA paragraph of **plain** text with a [link](page.htm) and\n`code` in its lines, long enough "+
			"to wrap twice on the screen.\n\n- one item\n- another item\n\n", i)
		fmt.Fprintf(&page, "<h1>Part %d</h1>\n\n<p>A paragraph of <b>plain</b> text with a <a href=\"page.htm\">link</a> and\n"+
			"<code>code</code> in its lines, long enough to wrap twice on the screen.</p>\n\n<ul>\n<li>one item</li>\n"+
			"<li>another item</li>\n</ul>\n\n", i)
	}
	var ticks [2]uint64
	pages := func(h *testkit.Host) (sum uint64) {
		for range 8 {
			sum += took(tt, h, keyPageDown)
		}
		return sum
	}
	ticks[0] = pages(viewed(tt, spectrum, "PAGE.MD", []byte(md.String())))
	ticks[1] = pages(viewed(tt, spectrum, "PAGE.HTM", []byte(page.String())))
	tt.Logf("8 Page Downs: markdown %d, HTML %d", ticks[0], ticks[1])
	const markdownBudget = 7_939_424
	assert.LessOrEqual(tt, ticks[0], markdownBudget+uint64(testkit.Spectrum128Ticks))
	assert.LessOrEqual(tt, ticks[1], markdownBudget*12/10+uint64(testkit.Spectrum128Ticks))
}
