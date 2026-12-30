; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcLoadAsset(const char *name, unsigned *length, unsigned char page)

	.module loadasset
	.include "plugin.inc"
	.globl	firstPiece

	.area	_CODE
_qcLoadAsset::
	pop	bc			; the return address
	dec	sp
	pop	af			; A the page
	push	bc
	push	de
	ld	de, #firstPiece
	ld	bc, #11
	ldir
	pop	hl
	push	hl
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ld	hl, #firstPiece
	ld	d, a
	ld	a, #FnLoadAsset
	call	Call
	pop	hl
	ret	c
	ld	(hl), c
	inc	hl
	ld	(hl), b
	xor	a
	ret
