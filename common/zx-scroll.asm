; SPDX-License-Identifier: MIT (see LICENSE)
;
; The Spectrum screen's character rows moved a row up or down, their pixels and attributes, for a text scrolled a line:
; the text viewer (QView) and the editor (Ted) then draw only the row uncovered. Ldi32 copies 32 bytes (Ldi16 and the
; others fewer); NextLine and prevLine step DE a pixel line down or up the screen.
Ldi32
        ldi
Ldi31
        ldi
        ldi
Ldi29
        dup 13
        ldi
        edup
Ldi16
        ldi
        ldi
Ldi14
        ldi
        ldi
Ldi12
        ldi
        ldi
Ldi10
        ldi
Ldi9
        ldi
Ldi8
        ldi
Ldi7
        ldi
Ldi6
        ldi
Ldi5
        dup 3
        ldi
        edup
ldi2
        ldi
        ldi
LdiRet
        ret

        ifndef ZX_LDI_ONLY
NextLine
        inc d
        ld a,d
        and 7
        ret nz
        ld a,e
        add a,#20
        ld e,a
        ret c
        ld a,d
        sub 8
        ld d,a
        ret

prevLine
        ld a,d
        dec d
        and 7
        ret nz
        ld a,e
        sub #20
        ld e,a
        ret c
        ld a,d
        add a,8
        ld d,a
        ret

        ifndef WIDE_VIEW
        ifndef WIDE_EDIT
; ZxScrollUp moves rows 1..B a row up (row 0's lost, row B's left as it was). Spoils AF, BC, DE, HL and BC', DE', HL'.
ZxScrollUp
        exx
        ld hl,#5800+32
        ld de,#5800
        exx
        ld hl,#4020
        ld de,#4000
zxUpRow
        push bc
        ld bc,#21*8
        exx
        call Ldi32
        exx
zxUpLine
        push de
        push hl
        call Ldi32
        pop de
        call NextLine
        ex de,hl
        pop de
        call NextLine
        dec c
        jr nz,zxUpLine
        pop bc
        djnz zxUpRow
        ret

; zxScrollDown rows: rows rows-1..0 a row down (row rows' lost, row 0's left as it was), through ZxRowsDown. Spoils as
; ZxScrollUp.
        macro zxScrollDown rows
        ld hl,#5800+(rows-1)*32
        ld de,#5800+(rows)*32
        exx
        ld hl,#4700+((rows)-1&#18)*256+((rows)-1&7)*32
        ld de,#4700+((rows)&#18)*256+((rows)&7)*32
        ld b,rows
        call ZxRowsDown
        endm
ZxRowsDown
        push bc
        ld bc,#21*8
        exx
        call Ldi32
        ld bc,-#40
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        exx
zxDownLine
        push de
        push hl
        call Ldi32
        pop de
        call prevLine
        ex de,hl
        pop de
        call prevLine
        dec c
        jr nz,zxDownLine
        pop bc
        djnz ZxRowsDown
        ret
        endif
        endif
        endif
