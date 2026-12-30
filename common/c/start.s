; SPDX-License-Identifier: MIT (see LICENSE)
;
; The start of a plugin in C, right past the header: clears the variables, gives them their initial values, calls
; main and ends the plugin with main's result as the reason. SP, IM 1 and IY are QC's and stay as they are.

	.module start
	.include "plugin.inc"
	.globl	_main
	.globl	s__DATA, l__DATA, s__INITIALIZER, l__INITIALIZER, s__INITIALIZED	; the linker's

; The memory's order. The file ends with _INITIALIZER, the rest is the plugin's memory up to the stack.
	.area	_CODE
	.area	_HOME
	.area	_GSINIT
	.area	_GSFINAL
	.area	_INITIALIZER
	.area	_DATA
	.area	_INITIALIZED
	.area	_BSEG
	.area	_BSS
	.area	_HEAP
	.area	_END

	.area	_CODE
	call	gsinit
	call	_main
	ld	a, e
	jp	Exit

; FnSettings and FnLoadAsset take their name and data in the plugin's first piece (#8000..#A2FF). This code always
; lies there and runs once, so the calls in lib/ use its bytes as their buffer after that.
firstPiece::
	ld	hl, #s__DATA		; not empty: _qcFile at least
	ld	de, #s__DATA+1
	ld	bc, #l__DATA-1
	ld	(hl), #0
	ldir
	ld	(_qcFile), ix
	ld	hl, #s__INITIALIZER
	ld	de, #s__INITIALIZED
	ld	bc, #l__INITIALIZER
	ld	a, b
	or	c
	ret	z
	ldir
	ret

	.area	_GSINIT
gsinit:
	call	firstPiece
	.area	_GSFINAL
	ret

	.area	_DATA
_qcFile::
	.ds	2

	.area	_END
_memoryEnd::
