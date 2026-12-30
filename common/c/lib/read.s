; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcRead(unsigned block, unsigned *length, unsigned char to)

	.module read
	.include "plugin.inc"

	.area	_CODE
_qcRead::
	pop	bc			; the return address
	dec	sp
	pop	af			; A the place
	push	bc
	push	de
	ex	de, hl
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ex	de, hl
	ld	d, a
	ld	a, #FnRead
	call	Call
	pop	hl
	ret	c
	ld	(hl), c
	inc	hl
	ld	(hl), b
	xor	a
	ret
