; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcSector(unsigned sector, unsigned length, unsigned char page, unsigned char flags)
; unsigned char qcExtend(unsigned blocks)

	.module sectors
	.include "plugin.inc"

	.area	_CODE
_qcSector::
	pop	bc			; the return address
	ex	(sp), hl		; L is the page, H is the flags
	ld	a, h
	ld	h, l
	ld	l, a
	ex	de, hl			; DE is the page and flags, HL is the length
	ex	(sp), hl		; HL is the sector
	pop	af			; the length, below the return address
	push	bc
	push	af
	pop	bc
	ld	a, #FnSector
	jr	transfer

_qcExtend::
	ld	b, h
	ld	c, l
	ld	de, #WriteExtend
	ld	a, #FnWrite
transfer:
	call	Call
	ret	c
	xor	a
	ret
