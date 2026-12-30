; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcPage7(void), qcScreenMain(void), qcScreenSecond(void)

	.module screens
	.include "plugin.inc"

	.area	_CODE
_qcPage7::
	ld	a, #FnPage7
	jr	_qcFast
_qcScreenMain::
	ld	a, #FnScreenMain
	jr	_qcFast
_qcScreenSecond::
	ld	a, #FnScreenSecond
_qcFast::
	call	Call
	ret	c
	xor	a
	ret
