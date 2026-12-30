; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcFileIO(QcFileCall *registers)

	.module file
	.include "plugin.inc"

	.area	_CODE
_qcFileIO::
	push	ix
	push	hl
	push	hl
	pop	ix
	ld	l, 0 (ix)
	ld	h, 1 (ix)
	ld	e, 2 (ix)
	ld	d, 3 (ix)
	ld	c, 4 (ix)
	ld	b, 5 (ix)
	push	hl
	ld	l, 6 (ix)
	ld	h, 7 (ix)
	push	hl
	pop	ix
	pop	hl
	ld	a, #FnFile
	call	Call
	pop	de
	ex	de, hl
	jr	c, fileDone
	ld	(hl), e
	inc	hl
	ld	(hl), d
	inc	hl
	inc	hl
	inc	hl
	ld	(hl), c
	inc	hl
	ld	(hl), b
	xor	a
fileDone:
	pop	ix
	ret
