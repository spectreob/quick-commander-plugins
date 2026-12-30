// SPDX-License-Identifier: MIT (see LICENSE)

package main

import (
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
)

// The plugin's memory (../../../plugin.asm).
const (
	at           = 0x8000
	sizeMost     = 0x3F00
	headerLength = 12
	stackLeast   = 96
)

// readHex returns the bytes of an Intel HEX file from #8000 on. Bytes the file leaves out are zeros.
func readHex(text []byte) ([]byte, error) {
	var image []byte
	for _, line := range strings.Fields(string(text)) {
		record, err := hex.DecodeString(strings.TrimPrefix(line, ":"))
		if err != nil || len(record) < 5 || len(record) != int(record[0])+5 {
			return nil, fmt.Errorf("a wrong HEX line: %s", line)
		}
		if record[3] != 0 || record[0] == 0 {
			continue
		}
		start := int(binary.BigEndian.Uint16(record[1:])) - at
		data := record[4 : len(record)-1]
		if start < 0 || start+len(data) > sizeMost {
			return nil, fmt.Errorf("bytes at #%04X: a plugin's memory is #8000..#BEFF", start+at)
		}
		if missing := start + len(data) - len(image); missing > 0 {
			image = append(image, make([]byte, missing)...)
		}
		copy(image[start:], data)
	}
	return image, nil
}

// checkImage checks the plugin's header and returns its Size.
func checkImage(image []byte) (int, error) {
	if len(image) <= headerLength || string(image[:3]) != "QCP" {
		return 0, errors.New("no pluginHeader in the plugin's .c")
	}
	size := int(binary.LittleEndian.Uint16(image[5:]))
	if size > sizeMost {
		return 0, fmt.Errorf("the plugin takes %d bytes of memory, %d at most", size, sizeMost)
	}
	if size < len(image)+stackLeast {
		return 0, fmt.Errorf("a wrong Size in the header: %d for a file of %d bytes", size, len(image))
	}
	return size, nil
}
