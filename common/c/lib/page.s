; SPDX-License-Identifier: MIT (see LICENSE)
; unsigned char qcPage(unsigned char page)

	.module page
	.include "plugin.inc"

	.area	_CODE
_qcPage::
	ld	l, a
	ld	a, #FnPage
	call	Call
	ret	c
	xor	a
	ret
