; SPDX-License-Identifier: MIT (see LICENSE)
;
; Draw the 6-pixel mark over the position bar. Included inline by the music plugins.
; In: HL the position, A the count minus one (at least 1), NC. The bar's address is in position-border.asm.

        ld e,a
        ld d,0
        sbc hl,de               ;NC on entry
        add hl,de               ;CF: before the last position
        ld a,57
        jr nc,PositionMark      ;the last or past it (a loop past the list): the bar's end
        ld a,e
        ld d,h
        ld e,l
        add hl,hl
        ld b,h
        ld c,l
        add hl,de
        add hl,bc
        add hl,bc
        add hl,hl
        add hl,hl
        add hl,hl               ;*56: the bar is 56 pixels long
        ld e,a
        xor a
        ld d,a
positionDivideStep
        sbc hl,de
        inc a
        jr nc,positionDivideStep
PositionMark
        ld hl,PositionBar-1 ;the position bar
        ld de,%0111111000000000 ;the mark: 6 pixels, from x 194 on (a gap from the scroll box)
positionCell
        inc l
        or a
        jr z,positionLast
        ld b,a
        sub 8
        jr nc,positionCell
positionShift
        srl d
        rr e
        djnz positionShift
positionLast
        ld a,(hl)
        or d
        ld (hl),a
        inc l
        ld a,(hl)
        or e
        ld (hl),a
