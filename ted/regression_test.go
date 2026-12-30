package ted

import (
	"testing"

	"github.com/stretchr/testify/require"

	"qc/plugins/testkit"
)

func TestTedCRLFJoin(t *testing.T) {
	h := edited(t, testkit.Pentagon512, []byte("a\rb\nc"), keyDown, keyRight, keyDelete)
	require.Equal(t, "a\r\nc", string(text(t, h)))
	require.Contains(t, row(h, 22), "L    2 C    1")
	press(t, h, "x")
	require.Equal(t, "a\r\nxc", string(text(t, h)))
}

func TestTedFindNewQueryAtCursor(t *testing.T) {
	h := edited(t, testkit.Pentagon512, []byte("a one one"))
	find := func(query string) {
		h.Answers = []string{query}
		before := len(h.Prompts)
		press(t, h, keyExtend, "f")
		if len(h.Prompts) == before {
			press(t, h, query, keyEnter)
		}
	}
	find("one")
	require.Contains(t, row(h, 22), "L    1 C    3")
	find("on")
	require.Contains(t, row(h, 22), "L    1 C    3")
	find("")
	require.Contains(t, row(h, 22), "L    1 C    7")
}

func TestTedEnterBeforeLF(t *testing.T) {
	h := edited(t, testkit.Pentagon512, []byte("a\rb\nc"), keyDown, keyRight, keyEnter)
	require.Equal(t, "a\rb\r\nc", string(text(t, h)))
	press(t, h, "x")
	require.Equal(t, "a\rb\r\nxc", string(text(t, h)))
}

func TestTedUTF8Join(t *testing.T) {
	h := edited(t, testkit.Pentagon512, []byte("\xd0x\xb0"), keyExtend, "c", keyRight, keyRight, keyDelete)
	require.Equal(t, "а", string(text(t, h)))
	press(t, h, "q")
	require.Equal(t, "аq", string(text(t, h)))
}

func TestTedFindCyrillicUTF8(t *testing.T) {
	h := edited(t, testkit.Pentagon512, []byte("раз два"))
	h.Answers = []string{cp866("два")}
	press(t, h, keyExtend, "f")
	if len(h.Prompts) == 0 {
		press(t, h, keyExtend, "ldf", keyEnter)
	}
	require.Contains(t, row(h, 22), "L    1 C    5")
}
