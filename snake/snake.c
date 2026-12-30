// SPDX-License-Identifier: MIT (see LICENSE)

//go:build ignore

// The line above keeps Go off this file: the tests in Go lie in the same folder.

// Snake: the snake eats the names on QC's panels.

#include <string.h>

#include "plugin.h"

pluginHeader(KindUnset, FlagCovers, 0, 0, 0, 160);

#define SCREEN ((unsigned char *)0x4000)
#define ATTRIBUTES ((unsigned char *)0x5800)
#define SCREEN_SIZE 6912

// The field's cells are 5 pixels wide and 8 high. A row takes 64 cells in memory, so a cell's number has the row
// in its high bits and the column in its low six.
#define PITCH 64
#define COLUMNS 40
#define ROWS 21
#define DIVIDER 20 // columns 20 and 21 cover the scroll bar between the panels
#define DOOR_ROW 11
#define GAP_CELL (DIVIDER + 1) // one pixel narrower than the others
#define GAP_X (2 + (GAP_CELL - 1) * 5)

// What a cell holds: the pixels of food in it, or the snake with the direction to its next segment, or a wall.
#define WALL 0xFF
#define BODY 0x80

enum { UP, RIGHT, DOWN, LEFT, NO_LINK, JOIN_CENTER, TAIL_UP };

#define FIRST_DELAY 10 // frames a cell
#define LAST_DELAY 4
#define PHASES 4

// QC's scroll bar: its caps' lines and what is between them.
#define SCROLL_TOP (SCREEN + 0x20 + 12)
#define SCROLL_BOTTOM (SCREEN + 0x1000 + 5 * 32 + 7 * 256 + 12)
#define SCROLL_CAP 0x1E
#define SCROLL_NO_THUMB 0xF3 // the mask of the bar's bytes with no thumb

__sfr __banked __at(0x001F) kempston;

typedef struct {
	unsigned char *at;
	unsigned char bytes[16];
} Under;

static const int deltas[4] = {-PITCH, 1, PITCH, -1};

static const unsigned char headShapes[4][8] = {
	{0x00, 0x70, 0xA8, 0xF8, 0xF8, 0x70, 0x70, 0x70}, // up
	{0x00, 0x70, 0xE8, 0xF8, 0xE8, 0x70, 0x00, 0x00}, // right
	{0x70, 0x70, 0xF8, 0xF8, 0xA8, 0x70, 0x00, 0x00}, // down
	{0x00, 0x70, 0xB8, 0xF8, 0xB8, 0x70, 0x00, 0x00}, // left
};

static const unsigned char bodyArms[7][8] = {
	{0x70, 0x70, 0x70, 0x70, 0x70, 0x00, 0x00, 0x00}, // UP
	{0x00, 0x00, 0x78, 0x78, 0x78, 0x00, 0x00, 0x00}, // RIGHT
	{0x00, 0x00, 0x70, 0x70, 0x70, 0x70, 0x70, 0x70}, // DOWN
	{0x00, 0x00, 0xF0, 0xF0, 0xF0, 0x00, 0x00, 0x00}, // LEFT
	{0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}, // NO_LINK
	{0x00, 0x00, 0x70, 0x70, 0x70, 0x00, 0x00, 0x00}, // JOIN_CENTER
	{0x70, 0x70, 0x70, 0x70, 0x70, 0x70, 0x00, 0x00}, // TAIL_UP
};

// The pixels a sprite has moved after each phase, for an ordinary cell and for the narrow one.
static const unsigned char steps[4] = {0, 1, 3, 4};
static const unsigned char gapSteps[4] = {0, 1, 2, 3};

static const char recordName[] = "SNAKE   ";
static char scoreText[] = "Score 00000   Best 00000";
static const char helpText[] = "QAOP / 5-8 / Arrows   Edit: exit";
static const char gameOverText[] = "Game over. Key: retry   Edit: exit";

unsigned char original[SCREEN_SIZE];
unsigned char field[(ROWS + 2) * PITCH];
unsigned head, tail, target;
unsigned score, best;
unsigned char bestPending;
unsigned char direction, moveDirection, pending;
unsigned char hasDivider, meal, eaten;
unsigned char frames, delay, phaseClock, phase;
unsigned char moving, tailMoves, headJoint;
unsigned char joystickReady, joystickLast;
unsigned char bodyRows[8];
Under headUnder, tailUnder;

// The two places the game waits at. The tests stop at their HALT.
void frame(void) __naked
{
	__asm__("halt\nret");
}

void retry(void) __naked
{
	__asm__("halt\nret");
}

// beep plays an even count of half-waves, delay their length. The loop is in assembler: its time is the tone, which
// must not depend on the compiler. The border stays black.
static void beep(unsigned char count, unsigned char wave) __naked
{
	(void)count;
	(void)wave;
	__asm
		ld	b, a
		ld	d, l
		xor	a
	00001$:
		xor	a, #0x10
		out	(0xFE), a
		ld	c, d
	00002$:
		dec	c
		jr	nz, 00002$
		djnz	00001$
		ret
	__endasm;
}

// The screen's byte with the pixel x, y.
static unsigned char *pixelAt(unsigned char y, unsigned char x)
{
	unsigned char high = 0x40 | (y >> 3 & 0x18) | (y & 7);
	unsigned char low = (unsigned char)(y << 2) & 0xE0 | x >> 3;

	return (unsigned char *)((unsigned)high << 8 | low);
}

static unsigned char *nextLine(const unsigned char *at)
{
	at += 256;
	if (((unsigned)at >> 8 & 7) == 0) { // past the character's last line
		if ((unsigned char)(unsigned)at >= 0xE0)
			at -= 0xE0; // the next third of the screen
		else
			at -= 0x800 - 32;
	}
	return (unsigned char *)at;
}

static unsigned char cellX(unsigned cell)
{
	unsigned char column = (cell & (PITCH - 1)) - 1;
	unsigned char x = 2 + column * 5;

	return column > DIVIDER ? x - 1 : x;
}

static unsigned char cellY(unsigned cell)
{
	return (unsigned char)(cell >> 6) << 3;
}

static void saveSprite(Under *under)
{
	const unsigned char *at = under->at;
	unsigned char *save = under->bytes;
	unsigned char n = 8;

	do {
		*save++ = at[0];
		*save++ = at[1];
		at = nextLine(at);
	} while (--n != 0);
}

// Draws the 8 rows at x, y over the pixels in mask, 0 to add the ink. Keeps the bytes under the sprite.
static void drawSprite(const unsigned char *rows, unsigned char mask, unsigned char y, unsigned char x, Under *under)
{
	unsigned char shift = x & 7;
	unsigned char *at = pixelAt(y, x);
	unsigned keep = ~((unsigned)(mask << 8) >> shift);
	unsigned char n = 8;

	under->at = at;
	saveSprite(under);
	do {
		unsigned ink = (unsigned)*rows++ << 8 >> shift;

		at[0] = at[0] & keep >> 8 | ink >> 8;
		at[1] = at[1] & (unsigned char)keep | (unsigned char)ink;
		at = nextLine(at);
	} while (--n != 0);
}

static void restoreSprite(const Under *under)
{
	unsigned char *at = under->at;
	const unsigned char *save = under->bytes;
	unsigned char n = 8;

	do {
		at[0] = *save++;
		at[1] = *save++;
		at = nextLine(at);
	} while (--n != 0);
}

static void clearCell(unsigned cell)
{
	static const unsigned char empty[8];
	unsigned char x = cellX(cell);

	drawSprite(empty, x == GAP_X ? 0xF0 : 0xF8, cellY(cell), x, &tailUnder);
}

// Draws a segment of the body from its two arms.
static void drawBody(unsigned cell, unsigned char first, unsigned char second)
{
	const unsigned char *a = bodyArms[first], *b = bodyArms[second];
	unsigned char x = cellX(cell);
	unsigned char mask = x == GAP_X ? 0xF0 : 0xF8;

	for (unsigned char n = 0; n < 8; n++)
		bodyRows[n] = (a[n] | b[n]) & mask;
	drawSprite(bodyRows, mask, cellY(cell), x, &tailUnder);
}

// The place of a cell's sprite moved in the direction by the phase.
static unsigned char movedX(unsigned cell, unsigned char to)
{
	unsigned char x = cellX(cell);

	if (to == RIGHT)
		return x + (x == GAP_X ? gapSteps : steps)[phase];
	if (to == LEFT)
		return x - (x == GAP_X + 4 ? gapSteps : steps)[phase];
	return x;
}

static unsigned char movedY(unsigned cell, unsigned char to)
{
	unsigned char y = cellY(cell);

	if (to == DOWN)
		return y + phase * 2;
	if (to == UP)
		return y - phase * 2;
	return y;
}

static void drawHead(void)
{
	drawSprite(headShapes[direction], 0xF8, cellY(head), cellX(head), &headUnder);
}

static void printStatus(unsigned char line, const char *text, unsigned char length)
{
	unsigned char *at = SCREEN + 0x1000 + (line - 16) * 32;

	for (unsigned char n = 8; n != 0; n--) {
		memset(at, 0, 32);
		at += 256;
	}
	memset(ATTRIBUTES + line * 32, 0x47, 32);
	qcPrint(line, 5, text, length);
}

static void decimal(char *to, unsigned value)
{
	static const unsigned places[5] = {10000, 1000, 100, 10, 1};

	for (unsigned char n = 0; n < 5; n++) {
		char digit = '0';

		while (value >= places[n]) {
			value -= places[n];
			digit++;
		}
		*to++ = digit;
	}
}

static void drawScore(void)
{
	decimal(scoreText + 6, score);
	decimal(scoreText + 19, best);
	printStatus(22, scoreText, sizeof scoreText - 1);
}

static void loadBest(void)
{
	if (qcLoadSettings(recordName, &best, sizeof best) != 0)
		best = 0;
}

static void saveBest(void)
{
	if (bestPending) {
		bestPending = 0;
		qcSaveSettings(recordName, &best, sizeof best);
	}
}

// The pixels set in 8 lines of a byte, those in mask.
static unsigned char countPixels(unsigned char mask, const unsigned char *at)
{
	unsigned char count = 0, lines = 8;

	do {
		unsigned char bits = *at & mask;

		while (bits != 0) {
			bits &= bits - 1;
			count++;
		}
		at += 256;
	} while (--lines != 0);
	return count;
}

// Fills the field: walls around, the pixels in each cell inside. The start of a round waits for it, so the cell's x
// goes along with the cell and its second byte is read only where the cell reaches it.
static void scanField(void)
{
	static const unsigned char left[8] = {0xF8, 0x7C, 0x3E, 0x1F, 0x0F, 0x07, 0x03, 0x01};
	static const unsigned char right[8] = {0, 0, 0, 0, 0x80, 0xC0, 0xE0, 0xF0};

	memset(field, WALL, sizeof field);
	for (unsigned char row = 1; row <= ROWS; row++) {
		const unsigned char *line = pixelAt(row * 8, 0);
		unsigned char *cell = field + row * PITCH + 1;
		unsigned char x = 2;

		for (unsigned char column = 1; column <= COLUMNS; column++) {
			if (!hasDivider || (column != DIVIDER && column != DIVIDER + 1)) {
				const unsigned char *at = line + (x >> 3);
				unsigned char shift = x & 7;
				unsigned char count = countPixels(left[shift], at);

				if (shift > 3)
					count += countPixels(right[shift], at + 1);
				*cell = count;
			}
			cell++;
			x += column == GAP_CELL ? 4 : 5;
		}
	}
}

// Clears the scroll bar's thumb and opens the door through the divider.
static void openDoor(void)
{
	unsigned char *at = SCROLL_TOP + 256;

	while (at != SCROLL_BOTTOM) {
		*at &= SCROLL_NO_THUMB;
		at = nextLine(at);
	}
	scanField();
	for (unsigned cell = DOOR_ROW * PITCH + DIVIDER; cell <= DOOR_ROW * PITCH + DIVIDER + 1; cell++) {
		field[cell] = 0;
		clearCell(cell);
	}
}

static void setDelay(unsigned char value)
{
	delay = frames = value;
	phaseClock = PHASES / 2;
	phase = 0;
}

static void newRound(void)
{
	memcpy(SCREEN, original, SCREEN_SIZE);
	score = 0;
	// With one panel on the screen the middle has no scroll bar.
	hasDivider = *SCROLL_TOP == SCROLL_CAP && *SCROLL_BOTTOM == SCROLL_CAP;
	if (hasDivider)
		openDoor();
	else
		scanField();
	head = tail = ROWS * PITCH + 3;
	field[head] = BODY;
	eaten = 0;
	direction = pending = RIGHT;
	drawHead();
	setDelay(FIRST_DELAY);
	drawScore();
	printStatus(23, helpText, sizeof helpText - 1);
}

static unsigned char link(unsigned cell)
{
	return field[cell] & 3;
}

// Chooses the head's next cell and redraws the segments the sprites leave.
static void prepareMotion(void)
{
	moving = tailMoves = 0;
	moveDirection = pending;
	target = head + deltas[moveDirection];
	meal = field[target];
	if (meal & BODY)
		return; // the collision is told at the end of the interval
	moving = 1;
	headJoint = NO_LINK;
	if (head == tail) {
		if (meal == 0) {
			clearCell(head);
			return;
		}
	} else {
		headJoint = direction ^ 2;
		if (meal == 0) {
			unsigned next = tail + deltas[link(tail)];

			tailMoves = 1;
			clearCell(tail);
			// The moving tail covers the arm its neighbour had towards it.
			if (next == head)
				headJoint = NO_LINK;
			else
				drawBody(next, link(next), NO_LINK);
		}
	}
	if (headJoint == NO_LINK)
		headJoint = JOIN_CENTER;
	drawBody(head, moveDirection, headJoint);
}

static void restoreMotion(void)
{
	// The two may share bytes: the last drawn goes first.
	if (tailMoves)
		restoreSprite(&tailUnder);
	restoreSprite(&headUnder);
}

static void drawTail(void)
{
	unsigned char to = link(tail);
	unsigned char x = movedX(tail, to), y = movedY(tail, to);

	if (to == UP) { // one line higher, to reach the next segment's joint from the first phase
		y--;
		to = TAIL_UP;
	}
	drawSprite(bodyArms[to], 0, y, x, &tailUnder);
}

static void animate(void)
{
	if (++phase == 1)
		prepareMotion();
	else if (moving)
		restoreMotion();
	if (!moving)
		return;
	drawSprite(headShapes[moveDirection], 0xF8, movedY(head, moveDirection), movedX(head, moveDirection), &headUnder);
	if (headJoint != NO_LINK)
		drawSprite(bodyArms[headJoint], 0, cellY(head), cellX(head), &tailUnder);
	if (tailMoves)
		drawTail();
}

static void eat(void)
{
	score += meal;
	if (score > best) {
		best = score;
		bestPending = 1;
	}
	if (eaten != (FIRST_DELAY - LAST_DELAY) * 4)
		eaten++;
	drawScore();
	beep(20, 70);
}

static void commitMove(void)
{
	restoreMotion();
	direction = moveDirection;
	field[head] = BODY | direction;
	if (meal == 0) {
		unsigned next = tail + deltas[link(tail)];

		field[tail] = 0;
		tail = next;
	}
	head = target;
	field[head] = BODY;
	drawHead();
	if (meal)
		eat();
	setDelay(FIRST_DELAY - (eaten >> 2));
}

// The key pressed, 0 if none. Edit and Break leave the game.
static unsigned char key(void)
{
	unsigned char code = qcKey();

	if (code == KeyEdit) {
		saveBest();
		qcExit(ReasonEnd);
	}
	return code;
}

// The direction of a key, NO_LINK if it has none.
static unsigned char keyDirection(unsigned char code)
{
	switch (code >= 'A' ? code | 0x20 : code) {
	case 'q':
	case '7':
	case KeyUp:
		return UP;
	case 'p':
	case '8':
	case KeyRight:
		return RIGHT;
	case 'a':
	case '6':
	case KeyDown:
		return DOWN;
	case 'o':
	case '5':
	case KeyLeft:
		return LEFT;
	}
	return NO_LINK;
}

// The joystick's direction, NO_LINK without one. A port with no joystick reads as noise: only a port that has been
// neutral counts, and then only two equal readings with one bit set.
static unsigned char joystick(void)
{
	unsigned char bits = kempston;
	unsigned char last = joystickLast;

	joystickLast = bits;
	if (bits == 0)
		joystickReady = 1;
	if (joystickReady && bits == last) {
		switch (bits) {
		case 1:
			return RIGHT;
		case 2:
			return LEFT;
		case 4:
			return DOWN;
		case 8:
			return UP;
		}
	}
	return NO_LINK;
}

static void turn(unsigned char to)
{
	// During a move the turn follows the move's direction, not the one before it.
	unsigned char now = phase ? moveDirection : direction;

	if (to != now && to != (now ^ 2))
		pending = to;
}

static void gameOver(void)
{
	unsigned char code;

	saveBest();
	beep(16, 150);
	printStatus(23, gameOverText, sizeof gameOverText - 1);
	do
		qcFrame();
	while (key());
	do {
		retry();
		code = key();
	} while (code == 0 || code >= KeyMouse);
}

int main(void)
{
	unsigned screens, pages;

	memcpy(original, SCREEN, SCREEN_SIZE);
	loadBest();
	// The esxDOS browser finds an interrupted page only among banks 0 to 7.
	if (qcGet(ValScreens, &screens) == 0 && screens &&
	    qcGet(ValPages, &pages) == 0 && pages > 3)
		qcPage7();
	newRound();
	for (;;) {
		unsigned char stick, to;

		frame();
		stick = joystick();
		to = keyDirection(key());
		if (to == NO_LINK)
			to = stick;
		if (to != NO_LINK)
			turn(to);
		if (--frames != 0) {
			phaseClock += PHASES;
			if (phaseClock >= delay) {
				phaseClock -= delay;
				animate();
			}
		} else if (moving) {
			commitMove();
		} else {
			gameOver();
			newRound();
		}
	}
}
