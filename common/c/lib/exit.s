; SPDX-License-Identifier: MIT (see LICENSE)
; _Noreturn void qcExit(unsigned char reason)

	.module exit
	.include "plugin.inc"

	.area	_CODE
_qcExit::
	jp	Exit
