; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcKey(void)

	.module key
	.include "plugin.inc"

	.area	_CODE
_qcKey::
	ld	a, #FnKey
	jp	Call			; A is 0 without a key
