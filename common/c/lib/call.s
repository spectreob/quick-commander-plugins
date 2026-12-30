; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcCall(unsigned char function, QcRegisters *registers)

	.module call
	.include "plugin.inc"

	.area	_CODE
_qcCall::
	push	de
	ex	de, hl
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	inc	hl
	push	de			; HL's value
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	inc	hl
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	pop	hl
	call	Call
	ex	(sp), hl		; the record; the flags and A stay the call's to the end
	inc	hl
	inc	hl
	ld	(hl), e
	inc	hl
	ld	(hl), d
	inc	hl
	ld	(hl), c
	inc	hl
	ld	(hl), b
	dec	hl
	dec	hl
	dec	hl
	dec	hl
	pop	de
	ld	(hl), d
	dec	hl
	ld	(hl), e
	ret	c
	xor	a
	ret
