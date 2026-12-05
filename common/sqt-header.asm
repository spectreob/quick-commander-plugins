; SPDX-License-Identifier: MIT (see LICENSE)
;
; SQ-Tracker header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

; CheckSqtHeader: CF if HL is an SQ-Tracker module: its samples' table below its ornaments', its patterns' below its
; positions, its address (the samples' table's less 10) at 0 or on, its positions within 16K of it. Spoils AF, BC, DE,
; HL.
CheckSqtHeader
        inc hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ;DE: the samples' table
        inc hl
        ld a,e
        sub (hl)
        inc hl
        ld a,d
        sbc a,(hl)              ;CF: the ornaments' above
        inc hl
        ret nc
        ld c,(hl)
        inc hl
        ld b,(hl)               ;BC: the patterns'
        inc hl
        ld a,c
        sub (hl)
        inc hl
        ld a,b
        sbc a,(hl)              ;CF: the positions above
        ret nc
        ld a,(hl)
        dec hl
        ld l,(hl)
        ld h,a                  ;the positions
        ex de,hl
        ld bc,10
        or a
        sbc hl,bc               ;the module's address
        ccf
        ret nc
        ex de,hl
        or a
        sbc hl,de               ;the positions' place in it
        ld a,h
        cp #40
        ret
