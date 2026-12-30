package qreader

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestReaderOversizeInlineMarkers(tt *testing.T) {
	wait := testkit.Sym(tt, "qreader.sym", "rd.waitKey")
	for _, tc := range []struct {
		name, input string
	}{
		{"backticks 256", "Before " + strings.Repeat("`", 256) + " after"},
		{"backticks 257", "Before " + strings.Repeat("`", 257) + " after"},
		{"after short backtick", "Before `ordinary " + strings.Repeat("`", 257) + " after"},
		{"after short emphasis", "Before *ordinary " + strings.Repeat("*", 258) + " after"},
		{"asterisks", "Before " + strings.Repeat("*", 256) + " after"},
		{"underscores", "Before " + strings.Repeat("_", 256) + " after"},
		{"backticks on the next line", "Before `ordinary\nanother " + strings.Repeat("`", 257) + " after"},
		{"emphasis on the next line", "Before *ordinary\nanother " + strings.Repeat("*", 258) + " after"},
	} {
		tt.Run(tc.name, func(tt *testing.T) {
			h := started(tt, spectrum, "TEXT.MD", []byte(tc.input))
			done := false
			h.M.Trace = func(pc uint16) {
				if pc == wait {
					done = true
					h.M.Stop()
				}
			}
			require.NoError(tt, h.Run(120))
			h.M.Trace = nil
			require.True(tt, done, "the reader finished the line")
			ref := viewed(tt, spectrum, "TEXT.TXT", []byte(strings.ReplaceAll(tc.input, "\n", " ")))
			require.Empty(tt, rowsDiffer(pixels(h), pixels(ref)), "oversize delimiters render as literal text")
		})
	}
}

// A code fence ends on the same delimiter, at least as long, followed only by spaces.
func TestReaderMatchingFence(tt *testing.T) {
	for _, tc := range []struct {
		name, opening, closing string
		want                   byte
	}{
		{"wrong character", "````lang", "~~~~", 2},
		{"short", "````lang", "```", 2},
		{"text after", "````lang", "```` extra", 2},
		{"matching", "````lang", "  ````  ", 1},
		{"longer", "~~~lang", "~~~~~", 1},
		{"255 before 256", strings.Repeat("`", 256), strings.Repeat("`", 255), 2},
		{"257 after 256", strings.Repeat("~", 256), strings.Repeat("~", 257), 1},
	} {
		tt.Run(tc.name, func(tt *testing.T) {
			text := tc.opening + "\n" + tc.closing + "\n# Heading\n"
			h := viewed(tt, spectrum, "FENCE.MD", []byte(text))
			require.Equal(tt, tc.want, mem(tt, h, "lineKind")[0])
		})
	}
}

// An escaped delimiter stays literal and cannot close an emphasis span.
func TestReaderEscapedEmphasisCloser(tt *testing.T) {
	for _, tc := range [][2]string{
		{`*unclosed \*`, `\*unclosed \*`},
		{`_unclosed \_`, `\_unclosed \_`},
		{"*unclosed\nword \\*", "\\*unclosed\nword \\*"},
	} {
		h := viewed(tt, spectrum, "EM.MD", []byte(tc[0]))
		want := viewed(tt, spectrum, "EM.MD", []byte(tc[1]))
		require.Empty(tt, rowsDiffer(pixels(want), pixels(h)), "%q", tc[0])
	}

	h := viewed(tt, spectrum, "EM.MD", []byte(`*paired \\*`))
	line := string(mem(tt, h, "Line"))
	require.Equal(tt, "\x12paired \\\x10", line[:strings.IndexByte(line, 0)])
}

// A delimiter followed by a space at the start of a line is literal.
func TestReaderEmphasisAtLineStartIsLiteral(tt *testing.T) {
	h := viewed(tt, spectrum, "EM.MD", []byte("a **b\n** c"))
	want := viewed(tt, spectrum, "EM.MD", []byte("a \\*\\*b\n\\*\\* c"))
	require.Empty(tt, rowsDiffer(pixels(want), pixels(h)))
}

func TestReaderMarkdownComments(t *testing.T) {
	for _, sample := range []struct {
		name, input, visible string
		plain                bool
	}{
		{"between paragraphs", "First.\n\n<!-- only comment -->\n\nLast.\n", "First.\n\n\nLast.\n", false},
		{"inside paragraph", "First\n<!-- hidden\n# hidden\n-->\nsecond.\n", "First\nsecond.\n", false},
		{"beside words", "First a<!-- hidden -->b\n<!-- hide -->and <!-- one --><!-- two -->last.\n", "First ab\nand last.\n", false},
		{"multiline beside words", "First <!-- hidden\n\n# hidden\n--> second.\n", "First\nsecond.\n", false},
		{"unclosed", "First. <!-- hidden\n# hidden\n", "First.\n", false},
		{"escaped", "\\<!-- literal -->\n", "<!-- literal -->\n", true},
		{"double dash", "First<!-- hidden --->last.\n", "Firstlast.\n", false},
		{"short empty", "a <!--> b", "a  b", false},
		{"three dashes", "a <!---> b", "a  b", false},
		{"four dashes", "a <!----> b", "a  b", false},
	} {
		t.Run(sample.name, func(t *testing.T) {
			got := viewed(t, spectrum, "COMMENTS.MD", []byte(sample.input))
			ext := "COMMENTS.MD"
			if sample.plain {
				ext = "COMMENTS.TXT"
			}
			want := viewed(t, spectrum, ext, []byte(sample.visible))
			require.Empty(t, rowsDiffer(pixels(want), pixels(got)))
		})
	}
	for _, sample := range []struct {
		name, input string
	}{
		{"inline", "A `<!-- literal -->`\n"},
		{"inline continued", "A `before\n<!-- literal -->`\n"},
		{"fenced", "```\n<!-- literal -->\n"},
		{"indented", "    <!-- literal -->\n"},
	} {
		t.Run(sample.name, func(t *testing.T) {
			h := viewed(t, spectrum, "COMMENTS.MD", []byte(sample.input))
			line, _, _ := strings.Cut(string(mem(t, h, "Line")), "\x00")
			require.Contains(t, line, "literal")
		})
	}
}

func TestReaderMarkdownWebAddresses(t *testing.T) {
	longURL := "https://example.test/" + strings.Repeat("long", 44)
	for _, sample := range []struct {
		name, input, visible string
	}{
		{"angle", "<https://example.test/a>", "[https://example.test/a](unused)"},
		{"space", "See http://example.test/a here.", "See [http://example.test/a](unused) here."},
		{"punctuation", "See (https://example.test/a).", "See ([https://example.test/a](unused))."},
		{"several", "http://example.test http://other.test; and <https://last.test>", "[http://example.test](unused) [http://other.test](unused); and [https://last.test](unused)"},
		{"wrap", longURL + "! More.", "[" + longURL + "](unused)! More."},
		{"within bold", "**http://example.test**", "**[http://example.test](unused)**"},
		{"table", "| A | B |\n| --- | --- |\n|https://test.dev| plain |\n|http://test.dev text|http://other.dev|\n", "| A | B |\n| --- | --- |\n|[https://test.dev](x)| plain |\n|[http://test.dev](x) text|[http://other.dev](x)|\n"},
	} {
		t.Run(sample.name, func(t *testing.T) {
			got := viewed(t, spectrum, "LINKS.MD", []byte(sample.input))
			want := viewed(t, spectrum, "LINKS.MD", []byte(sample.visible))
			require.Empty(t, rowsDiffer(pixels(want), pixels(got)))
		})
	}
	for _, sample := range []string{"`<http://example.test>`", "`http://example.test`", "```\nhttp://example.test\n"} {
		h := viewed(t, spectrum, "CODE.MD", []byte(sample))
		line, _, _ := strings.Cut(string(mem(t, h, "Line")), "\x00")
		require.Contains(t, line, "http://example.test", "a code span or block")
	}
}
