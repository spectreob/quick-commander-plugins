package testkit

import (
	"net/url"
	"path"
	"strings"

	"github.com/mtrisic/gozilog/z80"
)

func (h *Host) sector(s *z80.State) byte {
	if h.Host48 || !h.ExtendedServices {
		return ErrNotAllowed
	}
	mode, page, n, first := byte(s.DE), int(s.DE>>8), int(s.BC), int(s.HL)
	if mode > 3 {
		return ErrParameter
	}
	image := h.DriveImages[mode>>1]
	if image == nil {
		return ErrNotAllowed
	}
	if n == 0 || n%256 != 0 || first+n/256 > 4096 ||
		page+(n-1)/0x4000 >= h.Pages || mode&1 != 0 && first < 16 && (first != 0 || n != 4096) {
		return ErrParameter
	}
	start := first * 256
	if start+n > len(image) {
		if mode&1 != 0 {
			return ErrWrite
		}
		return ErrRead
	}
	for offset := 0; offset < n; offset += 0x4000 {
		disk := image[start+offset : start+min(offset+0x4000, n)]
		window := h.Page(page + offset/0x4000)
		if mode&1 != 0 {
			copy(disk, window)
		} else {
			copy(window, disk)
		}
	}
	return 0
}

func (h *Host) prompt(s *z80.State) byte {
	if h.Host48 {
		return ErrUnknown
	}
	n, mode := int(s.BC), byte(s.DE)
	if mode > 2 || n == 0 || n > 50 || !h.pluginRange(s.HL, n, true) {
		return ErrParameter
	}
	h.print(s.HL, byte(n), 23, 0)
	if mode != 0 {
		key := byte('n')
		if len(h.keys) != 0 {
			key, h.keys = h.keys[0], h.keys[1:]
		}
		if mode == 1 {
			s.HL = uint16(key)
		}
	}
	return 0
}

func (h *Host) findLink(s *z80.State) byte {
	if h.Host48 {
		return ErrUnknown
	}
	if !h.ExtendedServices {
		return ErrNotAllowed
	}
	n := int(s.BC)
	if !h.pluginRange(s.HL, n, true) {
		return ErrParameter
	}
	link := string(h.M.Bytes(s.HL, n))
	if i := strings.IndexAny(link, "#?"); i >= 0 {
		link = link[:i]
	}
	name, err := url.PathUnescape(link)
	if err != nil || len(name) == 0 || strings.IndexFunc(name, func(c rune) bool {
		return c < ' ' || strings.ContainsRune(":/\\", c)
	}) >= 0 {
		return ErrNotFound
	}
	if byte(s.DE) != 0 {
		var cp866 []byte
		for _, c := range strings.ToUpper(name) {
			switch {
			case c < 0x80:
				cp866 = append(cp866, byte(c))
			case c >= 'А' && c <= 'Я':
				cp866 = append(cp866, byte(c-'А'+0x80))
			case c == 'Ё':
				cp866 = append(cp866, 0xf0)
			default:
				return ErrNotFound
			}
		}
		name = string(cp866)
	}
	if len(name) > 255 {
		return ErrNotFound
	}
	want := linkUpper(name)
	for filename := range h.Volumes[0] {
		if path.Dir(filename) == path.Clean(h.folders[0]) && linkUpper(path.Base(filename)) == want {
			return 0
		}
	}
	return ErrNotFound
}

func linkUpper(name string) string {
	b := []byte(name)
	for i, c := range b {
		switch {
		case c >= 'a' && c <= 'z', c >= 0xa0 && c <= 0xaf:
			b[i] = c - 0x20
		case c >= 0xe0 && c <= 0xef:
			b[i] = c - 0x50
		case c == 0xf1:
			b[i] = 0xf0
		}
	}
	return string(b)
}
