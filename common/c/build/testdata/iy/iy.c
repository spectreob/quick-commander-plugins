// SPDX-License-Identifier: MIT (see LICENSE)
//
// A plugin that must not be built: its insert takes IY, which the ROM's interrupt writes through.

#include "plugin.h"

pluginHeader(KindUnset, 0, 0, 0, 0, 128);

int main(void)
{
	__asm
		ld	iy, #0
	__endasm;
	return ReasonEnd;
}
