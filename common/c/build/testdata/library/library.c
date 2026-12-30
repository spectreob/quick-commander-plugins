// SPDX-License-Identifier: MIT (see LICENSE)
//
// The C kit's test plugin: the variables at the start, SDCC's library and QC's calls, each result left where the
// test reads it.

#include <string.h>

#include "plugin.h"

pluginHeader(KindView, FlagCovers | FlagTurbo, MachineSecondScreen, DeviceMouse, 0, 300);

unsigned preset = 0x1234;
unsigned char cleared[300];
unsigned char dirty;
char moved[] = "abcdefgh";
char copied[9];
unsigned long quotient;
int order;

unsigned pages, unknown = 0x5555, readLength = 300, assetLength = 100;
unsigned char errors[14];
unsigned char record[2] = {1, 2}, loaded[2], other[3] = {7, 7, 7};
unsigned char block[1024];
QcRegisters registers = {0x1111, 0x2222, 0x3333};

int main(void)
{
	volatile unsigned length = 5;

	for (unsigned i = 0; i < sizeof cleared; i++)
		dirty |= cleared[i];
	memmove(moved + 1, moved, length);
	memcpy(copied, "12345678", length + 4);
	quotient = (0x10000ul * length + 123456ul) / 1000;
	order = strcmp(copied, "12345679");

	errors[0] = qcGet(ValPages, &pages);
	errors[1] = qcGet(99, &unknown);
	errors[2] = qcPut(ValTurbo, 1);
	errors[3] = qcPage(1);
	qcWindow[0] = 0x5A;
	errors[4] = qcPage(200);
	unsigned to = ((unsigned)block + 255) & 0xFF00;
	errors[5] = qcRead(1, &readLength, to >> 8);
	errors[6] = qcSaveSettings("TESTC   ", record, sizeof record);
	errors[7] = qcLoadSettings("TESTC   ", loaded, sizeof loaded);
	errors[8] = qcLoadSettings("TESTC   ", other, sizeof other);
	errors[9] = qcSaveSettings("TESTC   ", record, 7);
	errors[10] = qcLoadAsset("TESTC   FNT", &assetLength, 1);
	errors[11] = qcCall(FnMouse, &registers);
	errors[12] = qcSaveSettings("TESTC   ", block, 0x101);
	errors[13] = qcLoadSettings("TESTC   ", other, 0x102);
	qcExit(qcPage(0) ? ReasonError : ReasonNext);
}
