package testkit

import (
	"bytes"
	"compress/zlib"
	"encoding/binary"
	"hash/crc32"
)

// PNG is a picture for MakePNG.
type PNG struct {
	Wide, High int
	Bits, Kind byte
	Filter     func(y int) byte   // a row's filter
	Row        func(y int) []byte // its bytes before the filter, whole
	Palette    []byte             // red, green, blue
	Clear      []byte             // the palette's opacities
	Level      int                // compress/zlib's: 0 stored blocks, 1..9, -2 Huffman's codes alone
	Chunk      int                // the most bytes of an IDAT chunk
}

// MakePNG is the file of p.
func MakePNG(p PNG) []byte {
	samples := map[byte]int{0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[p.Kind]
	back := max(1, samples*int(p.Bits)/8)
	var raw []byte
	before := make([]byte, (p.Wide*samples*int(p.Bits)+7)/8)
	for y := range p.High {
		row, kind := p.Row(y), p.Filter(y)
		raw = append(raw, kind)
		for i, v := range row {
			left, corner := 0, 0
			if i >= back {
				left, corner = int(row[i-back]), int(before[i-back])
			}
			raw = append(raw, v-byte(pngGuess(kind, left, int(before[i]), corner)))
		}
		before = row
	}
	var packed bytes.Buffer
	z, err := zlib.NewWriterLevel(&packed, p.Level)
	if err != nil {
		panic(err)
	}
	z.Write(raw)
	z.Close()
	file := []byte("\x89PNG\r\n\x1a\n")
	chunk := func(name string, data []byte) {
		body := append([]byte(name), data...)
		file = binary.BigEndian.AppendUint32(file, uint32(len(data)))
		file = binary.BigEndian.AppendUint32(append(file, body...), crc32.ChecksumIEEE(body))
	}
	head := binary.BigEndian.AppendUint32(nil, uint32(p.Wide))
	head = binary.BigEndian.AppendUint32(head, uint32(p.High))
	chunk("IHDR", append(head, p.Bits, p.Kind, 0, 0, 0))
	chunk("tEXt", []byte("Comment\x00made by a test"))
	if p.Palette != nil {
		chunk("PLTE", p.Palette)
	}
	if p.Clear != nil {
		chunk("tRNS", p.Clear)
	}
	for data := packed.Bytes(); len(data) > 0; {
		n := min(p.Chunk, len(data))
		chunk("IDAT", data[:n])
		data = data[n:]
	}
	chunk("IEND", nil)
	return file
}

// pngGuess is the filter's guess of a byte by the ones to the left, above and above to the left.
func pngGuess(kind byte, left, up, corner int) int {
	switch kind {
	case 1:
		return left
	case 2:
		return up
	case 3:
		return (left + up) / 2
	case 4:
		far := func(v int) int { return max(v, -v) }
		toLeft, toUp, toCorner := far(up-corner), far(left-corner), far(left+up-2*corner)
		if toLeft <= toUp && toLeft <= toCorner {
			return left
		}
		if toUp <= toCorner {
			return up
		}
		return corner
	}
	return 0
}
