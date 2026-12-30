package snake

import (
	"bytes"
	"image"
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

const (
	screen = 0x4000
	pitch  = 64
	spawn  = 21*pitch + 3
)

var (
	rightHead = [8]byte{0, 14, 29, 31, 29, 14, 0, 0}
	upHead    = [8]byte{0, 14, 21, 31, 31, 14, 14, 14}
	leftHead  = [8]byte{0, 14, 23, 31, 23, 14, 0, 0}
	downHead  = [8]byte{14, 14, 31, 31, 21, 14, 0, 0}
)

func TestSnakeHead(t *testing.T) {
	for _, tt := range []struct {
		name string
		keys string
		cell uint16
		rows [8]byte
		body [8]byte
	}{
		{"right", "", spawn, rightHead, [8]byte{}},
		{"up", "7", spawn - pitch, upHead, [8]byte{14, 14, 14, 14, 14, 0, 0, 0}},
		{"left", "75", spawn - pitch - 1, leftHead, [8]byte{0, 0, 30, 30, 30, 14, 14, 14}},
		{"down", "756", spawn - 1, downHead, [8]byte{0, 0, 15, 15, 15, 14, 14, 14}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			// Grow at each turn, so the former head must also become a body segment.
			for _, target := range []uint16{spawn - pitch, spawn - pitch - 1, spawn - 1} {
				food(h, int(target/pitch), int(target%pitch), 31)
			}
			waitForSnake(t, h, label)
			previous := uint16(spawn)
			for _, key := range []byte(tt.keys) {
				previous = h.M.Word(label("head"))
				h.Key(key)
				require.NoError(t, h.Run(10))
			}
			require.Equal(t, tt.cell, h.M.Word(label("head")))
			require.Equal(t, tt.rows, snakePixels(h, tt.cell))
			if len(tt.keys) != 0 {
				require.Equal(t, tt.body, snakePixels(h, previous))
			}
		})
	}
}

func TestSnakeBodyThickness(t *testing.T) {
	for _, tc := range []struct {
		name   string
		key    byte
		stride int
		want   [8]byte
	}{
		{"horizontal", '8', 1, [8]byte{0, 0, 31, 31, 31, 0, 0, 0}},
		{"vertical", '7', -pitch, [8]byte{14, 14, 14, 14, 14, 14, 14, 14}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h, label := snakeHost(t)
			for i := 1; i <= 3; i++ {
				cell := spawn + i*tc.stride
				food(h, cell/pitch, cell%pitch, 31)
			}
			waitForSnake(t, h, label)
			h.Key(tc.key)
			require.NoError(t, h.Run(30))
			require.Equal(t, tc.want, snakePixels(h, uint16(spawn+tc.stride)))
		})
	}
}

func TestSnakeHeadRotation(t *testing.T) {
	var heads [4][5]byte
	for dir, keys := range []string{"7", "", "756", "75"} {
		h, label := snakeHost(t)
		for _, cell := range []int{spawn - pitch, spawn - pitch - 1, spawn - 1} {
			food(h, cell/pitch, cell%pitch, 31)
		}
		waitForSnake(t, h, label)
		for _, key := range []byte(keys) {
			h.Key(key)
			require.NoError(t, h.Run(10))
		}
		rows := snakePixels(h, h.M.Word(label("head")))
		copy(heads[dir][:], rows[1:6])
	}
	for dir, shape := range heads {
		var rotated [5]byte
		for y, row := range shape {
			for x := 0; x < 5; x++ {
				if row&(16>>x) != 0 {
					rotated[x] |= 1 << y
				}
			}
		}
		require.Equal(t, heads[(dir+1)%4], rotated, "clockwise rotation from direction %d", dir)
	}
	require.Equal(t, byte(14), heads[0][4], "the three-pixel rear edge is centered")
}

func TestSnakeBodyCorners(t *testing.T) {
	h, label := snakeHost(t)
	for _, cell := range []int{spawn - pitch, spawn - 2*pitch, spawn - 3*pitch,
		spawn - 3*pitch + 1, spawn - 2*pitch + 1} {
		food(h, cell/pitch, cell%pitch, 31)
	}
	waitForSnake(t, h, label)
	h.Key('7')
	require.NoError(t, h.Run(30))
	require.EqualValues(t, spawn-3*pitch, h.M.Word(label("head")))
	for _, cell := range []uint16{spawn - pitch, spawn - 2*pitch} {
		require.Equal(t, [8]byte{14, 14, 14, 14, 14, 14, 14, 14}, snakePixels(h, cell))
	}
	h.Key('8')
	require.NoError(t, h.Run(10))
	require.Equal(t, [8]byte{0, 0, 15, 15, 15, 14, 14, 14}, snakePixels(h, spawn-3*pitch))
	h.Key('6')
	require.NoError(t, h.Run(9))
	require.Equal(t, [8]byte{0, 0, 30, 30, 30, 14, 14, 14}, snakePixels(h, spawn-3*pitch+1))
}

func TestSnakeVerticalPhases(t *testing.T) {
	h, label := snakeHost(t)
	for row := 18; row <= 20; row++ {
		food(h, row, 3, 31)
	}
	waitForSnake(t, h, label)
	h.Key('7')
	require.NoError(t, h.Run(30))
	require.EqualValues(t, spawn-3*pitch, h.M.Word(label("head")))

	lastFrame := 0
	for i, frame := range []int{2, 5, 7, 10} {
		require.NoError(t, h.Run(frame-lastFrame))
		lastFrame = frame
		phase := i + 1
		for row := 16; row <= 21; row++ {
			for line, bits := range snakePixels(h, uint16(row*pitch+3)) {
				y := row*8 + line
				nose, rear := 18*8+1-2*phase, 21*8+4-2*phase
				require.Equal(t, y >= nose && y <= rear, bits&4 != 0,
					"center pixel at y=%d, phase %d", y, phase)
				if y > rear {
					require.Zero(t, bits, "tail pixels at y=%d, phase %d", y, phase)
				}
			}
		}
	}
}

func TestSnakeCornerPhases(t *testing.T) {
	h, label := snakeHost(t)
	for row := 18; row <= 20; row++ {
		food(h, row, 3, 31)
	}
	waitForSnake(t, h, label)
	h.Key('7')
	require.NoError(t, h.Run(30))
	for _, key := range []byte("86") {
		h.Key(key)
		lastFrame := 0
		for i, frame := range []int{2, 5, 7, 10} {
			require.NoError(t, h.Run(frame-lastFrame))
			lastFrame = frame
			requireConnectedSnake(t, h, image.Rect(10, 17*8, 24, 22*8), key, i+1)
		}
	}
}

// With all the food eaten, the playfield contains one connected sprite.
func requireConnectedSnake(t *testing.T, h *testkit.Host, area image.Rectangle, key byte, step int) {
	t.Helper()
	type dot struct{ x, y int }
	ink := make(map[dot]bool)
	var first dot
	for y := area.Min.Y; y < area.Max.Y; y++ {
		for x := area.Min.X; x < area.Max.X; x++ {
			if snakePixel(h, x, y) {
				first = dot{x, y}
				ink[first] = true
			}
		}
	}
	require.NotEmpty(t, ink)
	visit := []dot{first}
	delete(ink, first)
	for i := 0; i < len(visit); i++ {
		p := visit[i]
		for _, next := range [...]dot{{p.x - 1, p.y}, {p.x + 1, p.y}, {p.x, p.y - 1}, {p.x, p.y + 1}} {
			if ink[next] {
				delete(ink, next)
				visit = append(visit, next)
			}
		}
	}
	require.Empty(t, ink, "isolated pixels moving with %c, step %d", key, step)
}

func TestSnakeRoundedRear(t *testing.T) {
	for _, tt := range []struct {
		name, keys string
		head, body uint16
		rear       [8]byte
	}{
		{"right", "8", spawn + 1, spawn, [8]byte{0, 0, 1, 1, 1, 0, 0, 0}},
		{"up", "7", spawn - pitch, spawn, [8]byte{14}},
		{"left", "75", spawn - pitch - 1, spawn - pitch, [8]byte{0, 0, 16, 16, 16, 0, 0, 0}},
		{"down", "756", spawn - 1, spawn - pitch - 1, [8]byte{0, 0, 0, 0, 0, 0, 0, 14}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			for _, target := range []uint16{spawn + 1, spawn - pitch, spawn - pitch - 1, spawn - 1} {
				food(h, int(target/pitch), int(target%pitch), 31)
			}
			waitForSnake(t, h, label)
			for _, key := range []byte(tt.keys) {
				h.Key(key)
				require.NoError(t, h.Run(10))
			}
			require.Equal(t, tt.head, h.M.Word(label("head")))
			head, body := snakePixels(h, tt.head), snakePixels(h, tt.body)
			switch tt.name {
			case "right":
				for y, want := range tt.rear {
					require.Equal(t, want, head[y]>>4)
					require.Equal(t, want, body[y]&1)
				}
			case "left":
				for y, want := range tt.rear {
					require.Equal(t, want, (head[y]&1)<<4)
					require.Equal(t, want, body[y]&16)
				}
			case "up":
				require.Equal(t, tt.rear[0], head[7])
				require.Equal(t, head[7], body[0])
			case "down":
				require.Equal(t, tt.rear[7], head[0])
				require.Equal(t, head[0], body[7])
			}
		})
	}
}

func TestSnakeCellTempo(t *testing.T) {
	for _, tt := range []struct {
		name  string
		delay int
		steps [4]int
	}{
		{"10", 10, [4]int{2, 5, 7, 10}},
		{"9", 9, [4]int{2, 4, 7, 9}},
		{"8", 8, [4]int{2, 4, 6, 8}},
		{"7", 7, [4]int{2, 3, 5, 7}},
		{"6", 6, [4]int{1, 3, 4, 6}},
		{"5", 5, [4]int{1, 2, 4, 5}},
		{"4", 4, [4]int{1, 2, 3, 4}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			waitForSnake(t, h, label)
			h.M.Poke(label("eaten"), byte(4*(10-tt.delay)))
			require.NoError(t, h.Run(10))
			const start = spawn + 1
			require.EqualValues(t, start, h.M.Word(label("head")))
			h.Key('7')
			var want [16]byte
			stationary := snakePixels(h, start)
			copy(want[8:], stationary[:])
			// Compare actual screen pixels across the two cells each frame.
			phase := 0
			for frame := 1; frame <= tt.delay; frame++ {
				require.NoError(t, h.Run(1))
				if frame == tt.steps[phase] {
					phase++
					want = [16]byte{}
					copy(want[8-2*phase:], upHead[:])
				}
				top, bottom := snakePixels(h, start-pitch), snakePixels(h, start)
				require.Equal(t, want[:], append(top[:], bottom[:]...), "raster at frame %d", frame)
				wantHead := uint16(start)
				if frame == tt.delay {
					wantHead -= pitch
				}
				require.Equal(t, wantHead, h.M.Word(label("head")), "cell at frame %d", frame)
			}
			t.Logf("%d frames per cell, raster changes at %v", tt.delay, tt.steps)
		})
	}
}

func TestSnakeTailMotion(t *testing.T) {
	h, label := snakeHost(t)
	food(h, 20, 3, 31)
	waitForSnake(t, h, label)
	h.M.Poke(label("eaten"), 24)
	h.Key('7')
	require.NoError(t, h.Run(9))
	require.Zero(t, h.M.Word(label("score")), "the fourth phase awards the meal")
	require.EqualValues(t, spawn, h.M.Word(label("tail")), "eating keeps the tail in place")
	require.NoError(t, h.Run(1))
	require.EqualValues(t, 5, h.M.Word(label("score")))

	for phase := 1; phase <= 4; phase++ {
		require.NoError(t, h.Run(1))
		tail := uint16(spawn)
		if phase == 4 {
			tail -= pitch
		}
		require.Equal(t, tail, h.M.Word(label("tail")), "tail cell at phase %d", phase)
		var want [24]byte
		// The body reaches the sliding tail's rear from the back of the head.
		for i := 8 - 2*phase; i <= 20-2*phase; i++ {
			want[i] = 14
		}
		copy(want[8-2*phase:], upHead[:])
		top, middle, bottom := snakePixels(h, spawn-2*pitch), snakePixels(h, spawn-pitch), snakePixels(h, spawn)
		var got [24]byte
		copy(got[:8], top[:])
		copy(got[8:16], middle[:])
		copy(got[16:], bottom[:])
		require.Equal(t, want, got, "tail and head raster at phase %d", phase)
	}
}

func TestSnakeHorizontalMotion(t *testing.T) {
	for _, tt := range []struct {
		name       string
		x, y       int
		cell       uint16
		head       [8]byte
		increments [4]int
	}{
		{"ordinary", 12, 168, spawn, rightHead, [4]int{1, 3, 4, 5}},
		{"divider-right", 102, 88, 11*pitch + 21, rightHead, [4]int{1, 2, 3, 4}},
		{"divider-left", 106, 88, 11*pitch + 22, leftHead, [4]int{-1, -2, -3, -4}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			if tt.name != "ordinary" {
				h.M.Poke(testkit.PixelLine(8)+12, 0x1e)
				h.M.Poke(testkit.PixelLine(175)+12, 0x1e)
			}
			waitForSnake(t, h, label)
			switch tt.name {
			case "divider-right":
				h.Key('7')
				require.NoError(t, h.Run(100))
				h.Key('8')
				require.NoError(t, h.Run(180))
			case "divider-left":
				h.Key('7')
				require.NoError(t, h.Run(100))
				h.Key('8')
				require.NoError(t, h.Run(200))
				for _, key := range []byte("657") {
					h.Key(key)
					require.NoError(t, h.Run(10))
				}
				h.Key('5')
			}
			require.Equal(t, tt.cell, h.M.Word(label("head")))
			lastFrame := 0
			for i, frame := range []int{2, 5, 7, 10} {
				require.NoError(t, h.Run(frame-lastFrame))
				lastFrame = frame
				for y, line := range tt.head {
					for x := tt.x - 6; x < tt.x+11; x++ {
						at := testkit.PixelLine(tt.y+y) + uint16(x/8)
						dot := x - (tt.x + tt.increments[i])
						want := dot >= 0 && dot < 5 && line&(16>>dot) != 0
						got := h.M.Peek(at)&(128>>(x%8)) != 0
						require.Equal(t, want, got, "pixel %d,%d at frame %d", x, tt.y+y, frame)
					}
				}
			}
		})
	}
}

func TestSnakeQueuedTurn(t *testing.T) {
	h, label := snakeHost(t)
	waitForSnake(t, h, label)
	require.NoError(t, h.Run(5))
	h.Key('7')
	require.NoError(t, h.Run(5))
	require.EqualValues(t, spawn+1, h.M.Word(label("head")), "finish the in-flight rightward move")
	require.NoError(t, h.Run(9))
	require.EqualValues(t, spawn+1, h.M.Word(label("head")))
	require.NoError(t, h.Run(1))
	require.EqualValues(t, spawn+1-pitch, h.M.Word(label("head")), "then take the queued turn")
}

func TestSnakeEyes(t *testing.T) {
	for _, tt := range []struct {
		name, keys string
		eyes       [][2]int
	}{
		{"right", "", [][2]int{{3, 2}, {3, 4}}},
		{"up", "7", [][2]int{{1, 2}, {3, 2}}},
		{"left", "75", [][2]int{{1, 2}, {1, 4}}},
		{"down", "756", [][2]int{{1, 4}, {3, 4}}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			// Leave room for the turn back down after the two corners.
			for _, target := range []uint16{spawn - pitch, spawn - pitch - 1} {
				food(h, int(target/pitch), int(target%pitch), 31)
			}
			waitForSnake(t, h, label)
			for _, key := range []byte(tt.keys) {
				h.Key(key)
				require.NoError(t, h.Run(10))
			}
			rows := snakePixels(h, h.M.Word(label("head")))
			var eyes [][2]int
			// The eyes are the empty pixels with ink on all four sides.
			for y := 1; y < len(rows)-1; y++ {
				for x := 1; x < 4; x++ {
					bit := byte(16 >> x)
					sides := bit<<1 | bit>>1
					if rows[y]&bit == 0 && rows[y]&sides == sides && rows[y-1]&bit != 0 && rows[y+1]&bit != 0 {
						eyes = append(eyes, [2]int{x, y})
					}
				}
			}
			require.Equal(t, tt.eyes, eyes)
		})
	}
}

func TestSnakeCursorKeys(t *testing.T) {
	for _, tt := range []struct {
		name string
		key  byte
		path string
		cell uint16
	}{
		{"CapsShift5", 8, "7", spawn - pitch - 1},
		{"CapsShift6", 10, "75", spawn - 1},
		{"CapsShift7", 11, "", spawn - pitch},
		{"CapsShift8", 9, "7", spawn - pitch + 1},
	} {
		t.Run(tt.name, func(t *testing.T) {
			h, label := snakeHost(t)
			headAt := label("head")
			waitForSnake(t, h, label)
			for _, key := range []byte(tt.path) {
				h.Key(key)
				require.NoError(t, h.Run(10))
			}
			h.Key(tt.key)
			require.NoError(t, h.Run(10))
			require.Equal(t, tt.cell, h.M.Word(headAt))
		})
	}
}

func TestSnakeBeeper(t *testing.T) {
	h, label := snakeHost(t)
	h.M.Poke(0x5c48, 0x38) // QC's BORDCR is white even when the port sets a black border.
	food(h, 21, 4, 1)
	var writes []byte
	var ticks []uint64
	h.M.OnOut = func(port uint16, value byte) {
		if byte(port) == 0xfe {
			writes = append(writes, value)
			ticks = append(ticks, h.M.Ticks)
		}
	}
	check := func(event string) uint64 {
		t.Helper()
		require.GreaterOrEqual(t, len(writes), 4, event)
		t.Run(event, func(t *testing.T) {
			require.Equal(t, 0, len(writes)%2)
			for i, value := range writes {
				require.Equal(t, byte(((i+1)%2)<<4), value, "port #FE write %d", i+1)
			}
		})
		require.Less(t, ticks[len(ticks)-1]-ticks[0], h.M.FrameLength)
		return ticks[1] - ticks[0]
	}
	waitForSnake(t, h, label)
	require.Empty(t, writes)
	require.NoError(t, h.Run(10))
	require.EqualValues(t, spawn+1, h.M.Word(label("head")))
	meal := check("meal")
	require.EqualValues(t, 10, h.M.Peek(label("frames")))
	writes, ticks = nil, nil
	require.NoError(t, h.Run(10))
	require.EqualValues(t, spawn+2, h.M.Word(label("head")))
	require.Empty(t, writes, "moving across an empty cell is silent")
	require.NoError(t, h.Run(359))
	require.NotContains(t, h.Screen()[23], "Game over", "the wall hit waits for the last phase")
	require.Empty(t, writes)
	require.NoError(t, h.Run(1))
	require.Contains(t, h.Screen()[23], "Game over")
	require.Greater(t, check("game-over"), meal, "a collision has a lower pitch than a meal")
}

func TestSnakeRound(t *testing.T) {
	h, label := snakeHost(t)
	// One pixel in the first cell, five in the next, then two more to grow a body.
	food(h, 21, 4, 0x10)
	food(h, 21, 5, 0x1f)
	food(h, 20, 5, 0x1f)
	food(h, 19, 5, 0x1f)
	start := h.M.Bytes(screen, 6912)
	run := func(frames int) { require.NoError(t, h.Run(frames)) }
	head := func() uint16 { return h.M.Word(label("head")) }

	waitForSnake(t, h, label)
	require.Equal(t, start, h.M.Bytes(label("original"), len(start)))
	for y := 0; y < 22*8; y++ {
		at := testkit.PixelLine(y)
		offset := at - screen
		want := bytes.Clone(start[offset : offset+32])
		if y >= 21*8 {
			// Only the snake's starting cell, x=12..16, is changed.
			dots := rightHead[y-21*8]
			want[1] |= dots >> 1
			want[2] |= dots << 7
		}
		require.Equal(t, want, h.M.Bytes(at, 32), "raster %d", y)
	}

	stepTo := func(want uint16) {
		t.Helper()
		old := head()
		for n := 0; n < 11 && head() == old; n++ {
			run(1)
		}
		require.Equal(t, want, head())
	}
	h.Key('5') // cannot reverse into the tail
	stepTo(spawn + 1)
	require.Contains(t, h.Screen()[22], "Score 00001   Best 00001")
	stepTo(spawn + 2)
	require.Contains(t, h.Screen()[22], "Score 00006   Best 00006")
	h.Key('7')
	stepTo(spawn + 2 - pitch)
	stepTo(spawn + 2 - 2*pitch)
	require.Equal(t, byte(9), h.M.Peek(label("frames")), "the fourth meal speeds up the snake")
	h.Key('o')
	stepTo(spawn + 1 - 2*pitch)
	h.Key('a')
	stepTo(spawn + 1 - pitch)
	h.Key('p')
	run(11)
	require.Contains(t, h.Screen()[23], "Game over", "turning back into its body ends the round")
	run(2)
	h.Key(testkit.Enter)
	run(48)
	require.Contains(t, h.Screen()[22], "Score 00006   Best 00016", "the fresh field scores again and keeps the best")
	h.Key(testkit.KeyEdit)
	require.NoError(t, h.Run(2))
	require.Equal(t, testkit.ReasonEnd, h.Reason)
	require.Empty(t, h.Broken)
	for _, call := range h.Done {
		if call.Point == testkit.Get { // the machine's pages, for the wait's own
			require.Contains(t, []byte{testkit.ValScreens, testkit.ValPages}, call.A)
			continue
		}
		require.Equal(t, uint16(testkit.Call), call.Point)
		require.Contains(t, []byte{testkit.FnKey, testkit.FnPrint, testkit.FnSettings}, call.A)
	}
}

func TestSnakeDoor(t *testing.T) {
	for _, layout := range []string{"two", "one"} {
		t.Run(layout, func(t *testing.T) {
			h, label := snakeHost(t)
			// Leave food on the left throughout. With one panel the center remains food as well.
			food(h, 21, 4, 0x1f)
			if layout == "two" {
				h.M.Poke(testkit.PixelLine(8)+12, 0x1e)
				h.M.Poke(testkit.PixelLine(175)+12, 0x1e)
				h.M.Poke(testkit.PixelLine(11*8+2)+12, 0x2d)
			} else {
				food(h, 11, 20, 0x1f)
			}
			headAt := label("head")
			waitForSnake(t, h, label)
			field := label("field")
			door := field + 11*pitch + 20
			if layout == "two" {
				require.Zero(t, h.M.Peek(door))
				require.Zero(t, h.M.Peek(door+1))
				require.Zero(t, h.M.Peek(testkit.PixelLine(11*8+2)+12), "the opening is visible")
				for _, col := range []uint16{0, 1} {
					require.EqualValues(t, 0xff, h.M.Peek(door+col-pitch))
					require.EqualValues(t, 0xff, h.M.Peek(door+col+pitch))
				}
			} else {
				require.EqualValues(t, 5, h.M.Peek(door))
			}
			h.Key('q')
			require.NoError(t, h.Run(100))
			h.Key('8')
			require.NoError(t, h.Run(190))
			require.EqualValues(t, 11*pitch+22, h.M.Word(headAt), "the snake crosses the divider")
			require.EqualValues(t, 5, h.M.Peek(field+spawn+1), "left panel food remains")
			if layout == "two" {
				require.NoError(t, h.Run(200))
				require.Contains(t, h.Screen()[23], "Game over")
				h.Key(testkit.Enter)
				require.NoError(t, h.Run(20))
				require.Zero(t, h.M.Peek(door), "retry opens the door again")
				require.Zero(t, h.M.Peek(door+1))
				require.Zero(t, h.M.Peek(testkit.PixelLine(11*8+2)+12))
			}
		})
	}
}

func TestSnakeDoorBody(t *testing.T) {
	for _, tc := range []struct {
		name       string
		start, end int
		key        byte
	}{
		{"right", 19, 22, '8'},
		{"left", 22, 19, '5'},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h, label := snakeHost(t)
			for y := 8; y <= 175; y++ {
				dots := byte(0x2d)
				if y == 8 || y == 175 {
					dots = 0x1e
				}
				h.M.Poke(testkit.PixelLine(y)+12, dots)
			}
			for row := 11; row <= 15; row++ {
				food(h, row, tc.start, 31)
			}
			waitForSnake(t, h, label)
			step := func(key byte, row, column, cells int) {
				t.Helper()
				h.Key(key)
				for range cells {
					require.NoError(t, h.Run(int(h.M.Peek(label("delay")))))
				}
				require.EqualValues(t, row*pitch+column, h.M.Word(label("head")))
			}
			if tc.key == '5' {
				step('7', 11, 3, 10)
				step('8', 11, 25, 22)
				step('6', 16, 25, 5)
				step('5', 16, tc.start, 3)
			} else {
				step('8', 21, tc.start, tc.start-3)
				step('7', 16, tc.start, 5)
			}
			step('7', 11, tc.start, 5)
			door := image.Rect(92, 11*8, 111, 12*8)
			for _, key := range []byte{tc.key, tc.key, tc.key, '6'} {
				h.Key(key)
				frames := int(h.M.Peek(label("delay")))
				for frame := 1; frame <= frames; frame++ {
					require.NoError(t, h.Run(1))
					requireConnectedSnake(t, h, door, key, frame)
				}
			}
			require.EqualValues(t, 12*pitch+tc.end, h.M.Word(label("head")))
			for y := door.Min.Y; y < door.Max.Y; y++ {
				for x := 97; x <= 105; x++ {
					require.Equal(t, y >= door.Min.Y+2 && y <= door.Min.Y+4, snakePixel(h, x, y), "body at %d,%d", x, y)
				}
			}
			step('6', 17, tc.end, 5)
			for y := 11 * 8; y < 12*8; y++ {
				for x := 92; x <= 110; x++ {
					require.False(t, snakePixel(h, x, y), "tail left a pixel at %d,%d", x, y)
				}
			}
		})
	}
}

func TestSnakeScrollbar(t *testing.T) {
	h, label := snakeHost(t)
	for y := 8; y <= 175; y++ {
		dots := byte(0x2d) // sides (0x21) plus the thumb (0x0c)
		if y == 8 || y == 175 {
			dots = 0x1e
		}
		h.M.Poke(testkit.PixelLine(y)+12, dots)
	}
	waitForSnake(t, h, label)
	for y := 8; y <= 175; y++ {
		want := byte(0x21)
		switch {
		case y == 8 || y == 175:
			want = 0x1e
		case y/8 == 11:
			want = 0
		}
		require.Equal(t, want, h.M.Peek(testkit.PixelLine(y)+12), "raster %d", y)
	}
}

func TestSnakeWallsAndJoystick(t *testing.T) {
	for _, tc := range []struct {
		name string
		port func(frame int) byte
		want uint16
	}{
		{"absent", func(int) byte { return 0xff }, spawn + 1},
		{"stuck", func(int) byte { return 8 }, spawn + 1},
		{"fire", func(int) byte { return 16 }, spawn + 1},
		{"changing", func(n int) byte { return []byte{0, 8, 4}[n%3] }, spawn + 1},
		{"up", func(n int) byte {
			if n < 5 {
				return 0
			}
			return 8
		}, spawn + 1 - pitch},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h, label := snakeHost(t)
			samples := 0
			h.M.In = func(port uint16) byte {
				require.Equal(t, uint16(0x1f), port)
				samples++
				return tc.port(samples)
			}
			for h.M.Word(label("head")) != tc.want {
				require.NoError(t, h.Run(1))
				require.Less(t, h.M.Frame, 45)
			}
			require.NoError(t, h.Run(400))
			require.Contains(t, h.Screen()[23], "Game over", "running into the edge ends the round")
		})
	}

	t.Run("scrollbar", func(t *testing.T) {
		h, _ := snakeHost(t)
		h.M.Poke(testkit.PixelLine(8)+12, 0x1e)
		h.M.Poke(testkit.PixelLine(175)+12, 0x1e)
		require.NoError(t, h.Run(220))
		require.Contains(t, h.Screen()[23], "Game over")
	})
}

func snakeHost(t *testing.T) (*testkit.Host, func(string) uint16) {
	t.Helper()
	h := &testkit.Host{Plugin: testkit.Plugin(t, "SNAKE"), Frame: testkit.Spectrum128Ticks}
	require.NoError(t, h.Start())
	return h, func(name string) uint16 { return testkit.Sym(t, "snake.sym", "snake."+name) }
}

func waitForSnake(t *testing.T, h *testkit.Host, label func(string) uint16) {
	t.Helper()
	halt := label("frame") + 1
	ready := false
	h.M.Traps[halt] = func(m *testkit.Machine) {
		ready = true
		m.Stop()
	}
	require.NoError(t, h.Run(60))
	delete(h.M.Traps, halt)
	require.True(t, ready, "the round starts")
	require.NoError(t, h.Run(1)) // Stop at the first movement interrupt, before the countdown.
}

func snakePixel(h *testkit.Host, x, y int) bool {
	at := testkit.PixelLine(y) + uint16(x/8)
	return h.M.Peek(at)&(128>>(x%8)) != 0
}

func snakePixels(h *testkit.Host, cell uint16) (rows [8]byte) {
	column := int(cell%pitch) - 1
	x := 2 + column*5 - column/21
	for y := range rows {
		at := testkit.PixelLine(int(cell/pitch)*8+y) + uint16(x/8)
		pair := uint16(h.M.Peek(at))<<8 | uint16(h.M.Peek(at+1))
		rows[y] = byte(pair>>(11-x%8)) & 31
	}
	return rows
}

func food(h *testkit.Host, row, column int, dots byte) {
	x := 2 + (column-1)*5 - (column-1)/21
	at := testkit.PixelLine(row*8+3) + uint16(x/8)
	bits := uint16(dots) << (11 - x%8)
	h.M.Poke(at, h.M.Peek(at)|byte(bits>>8))
	h.M.Poke(at+1, h.M.Peek(at+1)|byte(bits))
}
