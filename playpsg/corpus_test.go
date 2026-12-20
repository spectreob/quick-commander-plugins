package playpsg

import (
	"crypto/sha256"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"qc/plugins/testkit"

	"github.com/stretchr/testify/require"
)

// silenceFrames is the music view's song end: that many frames with every volume 0 after a sound.
const silenceFrames = 250

// TestPsgCorpus compares the player's event writes with an independent decode of the music base, up to the song's end
// by silence.
func TestPsgCorpus(tt *testing.T) {
	root := os.Getenv("PLUGINS_MUSIC")
	if root == "" {
		root = testkit.Folder("..", "..", "Music")
	}
	if _, err := os.Stat(root); os.IsNotExist(err) {
		tt.Skip("the music base is unavailable")
	} else {
		require.NoError(tt, err)
	}
	seen := map[[32]byte]bool{}
	total := 0
	err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || !strings.EqualFold(filepath.Ext(path), ".psg") {
			return err
		}
		file, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		hash := sha256.Sum256(file)
		if seen[hash] {
			return nil
		}
		seen[hash] = true
		var registers, values []byte
		frames := 0
		require.Greater(tt, len(file), 4, path)
		startAt := 4
		if file[startAt] != 0xFF && file[startAt] != 0xFE {
			startAt = 16
		}
		require.Greater(tt, len(file), startAt, path)
		var volumes [3]byte
		heard, quiet := false, 0
		// passed counts n frames' ends: the player's song end at 250 quiet frames after a sound (the view's).
		passed := func(n int) bool {
			for range n {
				frames++
				if volumes[0]|volumes[1]|volumes[2] != 0 {
					heard, quiet = true, 0
				} else if heard {
					if quiet++; quiet == silenceFrames {
						return true
					}
				}
			}
			return false
		}
	decode:
		for i := startAt; i < len(file); {
			reg := file[i]
			i++
			if reg == 0xFD {
				break
			}
			if reg == 0xFF {
				if frames > 0 && passed(1) {
					break decode
				} else if frames == 0 {
					frames++
				}
				continue
			}
			require.Less(tt, i, len(file), path)
			value := file[i]
			i++
			if reg == 0xFE {
				if passed(4 * int(value)) {
					break decode
				}
			} else if reg < 14 {
				if reg >= 8 && reg <= 10 {
					volumes[reg-8] = value & 0x1F
				}
				if reg == 7 {
					value |= 0xC0
				}
				if reg == 13 {
					value &= 15
				}
				registers = append(registers, reg)
				values = append(values, value)
			}
		}
		h := start(tt, file, false)
		h.Music = testkit.MusicNoLoop
		stream := streamWrites(tt, h)
		require.NoError(tt, h.Run(frames+100), path)
		require.Equal(tt, testkit.ReasonNext, h.Reason, path)
		musicWrites(tt, h)
		writes := *stream
		require.Len(tt, writes, len(registers), path)
		for index, w := range writes {
			if w.Reg != registers[index] || w.Value != values[index] {
				tt.Fatalf("%s: event %d got R%d=%d, want R%d=%d", path, index, w.Reg, w.Value, registers[index], values[index])
			}
		}
		total += len(writes)
		return nil
	})
	require.NoError(tt, err)
	if len(seen) == 0 {
		tt.Skip("no PSG files in the music base")
	}
	tt.Logf("%d unique PSG files, %d ordered AY writes checked", len(seen), total)
}
