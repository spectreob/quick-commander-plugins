; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcLoadSettings(const char *name, void *data, unsigned size)
; unsigned char qcSaveSettings(const char *name, const void *data, unsigned size)

	.module settings
	.include "plugin.inc"
	.globl	firstPiece

	.area	_CODE
_qcLoadSettings::
	push	de
	ld	de, #firstPiece
	ld	bc, #8
	ldir
	ld	hl, #firstPiece
	ld	a, #FnSettings		; BC = 0 reads
	call	Call
	ld	b, l			; the record's length, 1..6
	pop	de			; the data's place
	pop	hl			; the return address
	ex	(sp), hl		; HL the size asked for
	ret	c
	ld	c, b
	ld	b, #0
	sbc	hl, bc
	ld	a, #ErrEnd		; a record of another length isn't the caller's
	ret	nz
	ld	hl, #firstPiece+8
	ldir
	xor	a
	ret

_qcSaveSettings::
	push	de
	ld	de, #firstPiece
	ld	bc, #8
	ldir				; DE the buffer's data
	pop	hl
	pop	bc			; the return address
	ex	(sp), hl		; HL the size, the data's address on the stack
	dec	hl
	ld	a, h
	or	a
	ld	a, #6
	jr	nz, sizeKnown
	ld	a, l
sizeKnown:
	pop	hl
	push	bc
	cp	#6
	ld	c, a
	ld	a, #ErrParameter
	ret	nc
	inc	c
	ld	b, #0
	push	bc
	ldir
	pop	bc
	inc	b
	ld	hl, #firstPiece
	ld	a, #FnSettings
	call	Call
	ret	c
	xor	a
	ret
