; SPDX-License-Identifier: MIT (see LICENSE)
; void *memcpy(void *to, const void *from, size_t length)
; void *memmove(void *to, const void *from, size_t length)
;
; SDCC's own two take the return address in IY, which the ROM's interrupt needs. These keep IY.

	.module memory

	.area	_CODE
_memcpy::
___memcpy::
_memmove::
	ex	de, hl			; HL from, DE to
	pop	bc			; the return address
	ex	(sp), hl		; HL the length
	push	bc
	ld	b, h
	ld	c, l
	pop	hl
	ex	(sp), hl		; HL from, the return address on the stack
	ld	a, b
	or	c
	ret	z
	push	de
	sbc	hl, de			; the carry is clear
	add	hl, de
	jr	c, backwards
	ldir
	pop	de
	ret
backwards:
	dec	bc
	add	hl, bc
	ex	de, hl
	add	hl, bc
	ex	de, hl
	inc	bc
	lddr
	pop	de
	ret
