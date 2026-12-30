; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcGet(unsigned char value, unsigned *result)
; unsigned char qcPut(unsigned char value, unsigned data)

	.module value
	.include "plugin.inc"

	.area	_CODE
_qcGet::
	push	de
	ex	de, hl			; HL the address, for the values that take a buffer's
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	ex	de, hl
	call	Get
	pop	de
	ret	c
	ex	de, hl
	ld	(hl), e
	inc	hl
	ld	(hl), d
	xor	a
	ret
_qcPut::
	ex	de, hl
	call	Put
	ret	c
	xor	a
	ret
