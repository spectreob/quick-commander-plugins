; SPDX-License-Identifier: MIT (see LICENSE)
;
; RcsPixels copies 6144 RCS pixels from HL to a separate, page-aligned screen at DE.
; The input goes by third, column, character row and line within the character.
; Out: HL and DE past their pixels (at the attributes). Spoils AF, BC.
RcsPixels
        ld c,3
rcsCell
        ld b,8
rcsLine
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz rcsLine
        ld a,d
        sub 8
        ld d,a
        ld a,e
        add a,32                ;next character row in this column
        ld e,a
        jr nc,rcsCell
        inc e                   ;next column after the last row
        ld a,e
        cp 32
        jr c,rcsCell
        ld e,0
        ld a,d
        add a,8                 ;next screen third
        ld d,a
        dec c
        jr nz,rcsCell
        ret
