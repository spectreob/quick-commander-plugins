package testkit

import (
	"bytes"
	"path"
	"strings"

	"github.com/mtrisic/gozilog/z80"
)

const (
	fileRead     = 0
	fileWrite    = 1
	fileSeek     = 2
	fileClose    = 4
	fileCopy     = 5
	fileOpen     = 8
	fileUnlink   = 10
	fileRename   = 11
	fileChDir    = 14
	fileReadOnly = 1
	fileNew      = 6
	fileGotek    = 2
)

type openFile struct {
	name   string
	volume byte
	pos    int
	write  bool
}

// fileRange translates IX in the declared first chunk or the current work page.
func (h *Host) fileRange(at uint16) int {
	if at >= 0xc000 {
		for page := range h.Pages {
			if h.M.Slot == pagePhysical(page) {
				return 0x10000 - int(at)
			}
		}
		return 0
	}
	if at < At {
		return 0
	}
	return max(0, min(At+h.size, 0xa300)-int(at))
}

func (h *Host) fileName(at uint16, place byte) (string, byte) {
	record := h.M.Bytes(at, min(h.fileRange(at), 384))
	end := bytes.IndexByte(record, 0)
	if end < 0 {
		return "", ErrParameter
	}
	if end == 0 {
		return "", 0
	}
	name := strings.ToUpper(string(record[:end]))
	if strings.HasPrefix(name, "/") {
		return path.Clean(name), 0
	}
	return path.Join(h.folders[place], name), 0
}

func (h *Host) hasFolder(place byte, name string) bool {
	if name == "/" {
		return true
	}
	for member := range h.Volumes[place] {
		if strings.HasPrefix(member, name+"/") {
			return true
		}
	}
	return false
}

func (h *Host) draftOpen() bool { return h.Created != nil && !h.Published }

func (h *Host) fileIO(s *z80.State) byte {
	if h.Host48 {
		return ErrUnknown
	}
	op, place := byte(s.HL>>8), byte(s.HL)
	if op >= fileOpen {
		return h.namedFile(s, op, place)
	}
	if place >= byte(len(h.handles)) || h.handles[place].name == "" {
		return ErrParameter
	}
	f := &h.handles[place]
	data := h.Volumes[f.volume][f.name]
	switch op {
	case fileClose:
		*f = openFile{}
	case fileSeek:
		f.pos = int(min(uint32(s.BC)<<16|uint32(s.DE), uint32(len(data))))
	case fileRead, fileWrite:
		n := int(s.BC)
		if s.IX == 0 && op == fileWrite && f.volume == fileGotek {
			if !f.write {
				return ErrNotAllowed
			}
			if n == 0 || n%512 != 0 || f.pos%512 != 0 {
				return ErrParameter
			}
			if end := f.pos + n; end > len(data) {
				h.Volumes[f.volume][f.name] = append(data, make([]byte, end-len(data))...)
			}
			f.pos += n
			break
		}
		if n == 0 || n > h.fileRange(s.IX) {
			return ErrParameter
		}
		if op == fileRead {
			n = min(n, len(data)-f.pos)
			h.M.Load(s.IX, data[f.pos:f.pos+n])
			f.pos += n
			s.BC = uint16(n)
		} else {
			if !f.write {
				return ErrNotAllowed
			}
			h.writeFile(f, h.M.Bytes(s.IX, n))
		}
	case fileCopy:
		to, n := byte(s.DE), int(s.BC)
		if to >= byte(len(h.handles)) || h.handles[to].name == "" || n == 0 ||
			n%256 != 0 || n > h.Pages*0x4000 {
			return ErrParameter
		}
		dest := &h.handles[to]
		total := min(n, len(data)-f.pos)
		for offset := 0; offset < total; offset += 0x4000 {
			copy(h.Page(offset/0x4000), data[f.pos+offset:f.pos+min(offset+0x4000, total)])
		}
		f.pos += total
		if total != n {
			return ErrRead
		}
		if !dest.write {
			return ErrNotAllowed
		}
		h.writeFile(dest, data[f.pos-total:f.pos])
	default:
		return ErrParameter
	}
	return 0
}

func (h *Host) namedFile(s *z80.State, op, place byte) byte {
	if place >= byte(len(h.Volumes)) || h.Volumes[place] == nil {
		return ErrParameter
	}
	name, err := h.fileName(s.IX, place)
	if err != 0 {
		return err
	}
	volume := h.Volumes[place]
	_, exists := volume[name]
	switch op {
	case fileOpen:
		if h.draftOpen() {
			return ErrParameter
		}
		slot := 0
		for slot < len(h.handles) && h.handles[slot].name != "" {
			slot++
		}
		if slot == len(h.handles) {
			return ErrFull
		}
		mode := byte(s.BC >> 8)
		if mode != fileReadOnly && mode != fileNew {
			return ErrParameter
		}
		if name == "" || !h.hasFolder(place, path.Dir(name)) {
			return ErrNotFound
		}
		if mode == fileNew {
			if exists || h.hasFolder(place, name) {
				return ErrExists
			}
			volume[name] = []byte{}
		} else if !exists {
			return ErrNotFound
		}
		h.handles[slot] = openFile{name: name, volume: place, write: mode == fileNew}
		s.HL = uint16(slot)
	case fileUnlink:
		if !exists {
			return ErrNotFound
		}
		delete(volume, name)
	case fileRename:
		newName, err := h.fileName(s.DE, place)
		if err != 0 {
			return err
		}
		if !exists || newName == "" || !h.hasFolder(place, path.Dir(newName)) {
			return ErrNotFound
		}
		if _, taken := volume[newName]; taken {
			return ErrExists
		}
		volume[newName] = volume[name]
		delete(volume, name)
	case fileChDir:
		if name == "" {
			return 0
		}
		if !h.hasFolder(place, name) {
			return ErrNotFound
		}
		h.folders[place] = name
	default:
		return ErrParameter
	}
	return 0
}

func (h *Host) writeFile(f *openFile, source []byte) {
	volume := h.Volumes[f.volume]
	data := volume[f.name]
	end := f.pos + len(source)
	if end > len(data) {
		data = append(data, make([]byte, end-len(data))...)
	}
	copy(data[f.pos:end], source)
	f.pos = end
	volume[f.name] = data
}

func (h *Host) draftIsFolder() bool {
	if h.Host48 || h.Volumes[h.draft] != nil || h.draft == 0 && h.Folder != "" {
		return true
	}
	field := PanelsMedium
	if h.draft != 0 {
		field = PanelsOtherMedium
	}
	return len(h.Panels) > field && h.Panels[field] == PanelFolder
}

func (h *Host) draftName(record []byte) string {
	name, ext := strings.TrimRight(string(record[1:9]), " "), strings.TrimRight(string(record[9:12]), " ")
	if ext != "" {
		name += "." + ext
	}
	return path.Join(h.folders[h.draft], strings.ToUpper(name))
}

func (h *Host) create(s *z80.State) byte {
	if h.draftOpen() || h.handles[0].name != "" || h.handles[1].name != "" ||
		!h.pluginRange(s.HL, 14, true) {
		return ErrParameter
	}
	if !h.Host48 && h.size >= 0x3e00 {
		return ErrNoMemory
	}
	record := h.M.Bytes(s.HL, 14)
	flags := record[0]
	if flags >= 8 || record[1] <= ' ' {
		return ErrParameter
	}
	h.draft = 0
	if !h.Host48 && flags&CreateHere == 0 &&
		(len(h.Panels) <= PanelsCan || h.Panels[PanelsCan]&PanelSinglePlace == 0) {
		h.draft = 1
	}
	if len(h.Panels) > PanelsCan {
		want := byte(PanelCanWrite)
		if h.draft == 1 {
			want = PanelOtherCanWrite
		}
		if h.Panels[PanelsCan]&want == 0 {
			return ErrNotAllowed
		}
	}
	if h.draftIsFolder() {
		for _, part := range []string{string(record[1:9]), string(record[9:12])} {
			part = strings.TrimRight(part, " ")
			if strings.ContainsAny(part, ` ./:\`) ||
				strings.IndexFunc(part, func(c rune) bool { return c < ' ' }) >= 0 ||
				h.Host48 && strings.ContainsAny(part, "\"*+,;<=>?[]|") {
				return ErrParameter
			}
		}
	}
	if h.CreateErr != 0 && (h.CreateErr != ErrExists || flags&CreateReplace == 0) {
		return h.CreateErr
	}
	if _, exists := h.Volumes[h.draft][h.draftName(record)]; exists && flags&CreateReplace == 0 {
		return ErrExists
	}
	h.Created, h.Written, h.Published, h.extended = record, []byte{}, false, false
	h.CreateSize = s.BC
	return 0
}

func (h *Host) write(s *z80.State, fn byte) byte {
	if fn == FnCreate {
		return h.create(s)
	}
	if !h.draftOpen() {
		return ErrParameter
	}
	mode, page, n := byte(s.DE), int(s.DE>>8), int(s.BC)
	folder := h.draftIsFolder()
	if fn == FnClose {
		switch {
		case mode == 1:
			h.Created, h.Written = nil, nil
		case mode == 0 || mode == 2 && !folder:
			if volume := h.Volumes[h.draft]; volume != nil {
				volume[h.draftName(h.Created)] = h.Written
			}
			h.Published = true
		default:
			return ErrParameter
		}
		return 0
	}
	if n == 0 || mode > WriteOffset || h.Host48 && mode != 0 || h.extended && mode != WriteExtend {
		return ErrParameter
	}
	if mode == WriteExtend {
		if !folder {
			return ErrNotAllowed
		}
		if len(h.Written)%512 != 0 {
			return ErrParameter
		}
		h.Written = append(h.Written, make([]byte, n*512)...)
		h.extended = true
		return 0
	}
	offset := 0
	if mode == WriteOffset {
		offset = int(s.HL)
		if !folder || page >= 0x80 || offset >= 0x4000 {
			return ErrParameter
		}
	}
	var from []byte
	if page >= 0x80 {
		at := uint16(page) << 8
		if !h.pluginRange(at, n, true) {
			return ErrParameter
		}
		from = h.M.Bytes(at, n)
	} else {
		last := (offset + n - 1) / 0x4000
		if page+last >= h.Pages || last != 0 && (!folder || mode == 1) {
			return ErrParameter
		}
		for left := n; left > 0; page++ {
			amount := min(left, 0x4000-offset)
			from = append(from, h.Page(page)[offset:offset+amount]...)
			left -= amount
			offset = 0
		}
	}
	if mode == 1 {
		at := int(s.HL) * 256
		if n != 256 || at+256 > len(h.Written) {
			return ErrParameter
		}
		copy(h.Written[at:], from)
	} else {
		h.Written = append(h.Written, from...)
	}
	return 0
}
