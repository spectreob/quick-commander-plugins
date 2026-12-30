; SPDX-License-Identifier: MIT (see LICENSE)
; void qcPrint(unsigned char line, unsigned char x, const char *text, unsigned char length)

	.module print
	.include "plugin.inc"

	.area	_CODE
_qcPrint::
	ld	d, a
	ld	e, l
	pop	bc			; the return address
	pop	hl			; the text
	dec	sp
	pop	af			; A the length
	push	bc
	ld	b, a
	ld	a, #FnPrint
	jp	Call
