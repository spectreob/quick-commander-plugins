// SPDX-License-Identifier: MIT (see LICENSE)

//go:build ignore

// The line above keeps Go off this file: the test in Go lies in the same folder.

// The example to begin a plugin with: prints the file's name in the bottom line and waits for a key. hello.asm is the
// same plugin in assembler, step by step.

#include <string.h>

#include "plugin.h"

pluginHeader(KindUnset, 0, 0, 0, 0, 160);

int main(void)
{
	char line[51]; // characters in a line of QC's font

	// the whole bottom line, so nothing of QC's is left in it
	memset(line, ' ', sizeof line);
	// the file's name and extension
	memcpy(line + 1, "File:", 5);
	memcpy(line + 7, qcFile->name, sizeof qcFile->name);
	memcpy(line + 16, qcFile->extension, sizeof qcFile->extension);
	// line 23 from its left edge
	qcPrint(23, 0, line, sizeof line);
	// its colours: bright white on black
	memset((char *)0x5AE0, 0x47, 32);
	// wait for a key, looking once a frame
	while (qcKey() == 0)
		qcFrame();
	return ReasonEnd;
}
