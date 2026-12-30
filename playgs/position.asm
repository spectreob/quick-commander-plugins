; SPDX-License-Identifier: MIT (see LICENSE)
;
; The MOD position bar. #60 is the order, #61 its row, #62 the order's two low bits and the row at once.

; positionReply takes a valid order in A. The first mark and boards without row queries use the order alone.
positionReply
        ld hl,positionLength
        cp (hl)
        jp nc,disablePosition
        ld hl,positionOrder
        cp (hl)
        jr nc,positionAhead
        push af
        ld a,1
        ld (ModuleEnded),a      ;back to an earlier order: the module's end (the card plays it on from there)
        pop af
positionAhead
        ld (hl),a
        ld a,(positionCandidate)
        ld c,a
        ld a,#FF
        ld (positionCandidate),a
        jr nz,positionCoarse
        ld a,c
        cp 64
        jp c,drawRow             ;the two full order replies enclose the row sample
positionCoarse
        ld a,(rowsEnabled)
        or a
        jr z,drawPosition
        ld a,(positionShown)
        inc a
        ret nz
drawPosition
        ld a,(positionOrder)
        ld hl,positionShown
        cp (hl)
        ret z
        ld (hl),a
        push af
        xor a
        ld (fractionShown),a
        ld a,#AA
        call PositionBorder
        pop af
        ld l,a
        ld h,0
        ld a,(positionLength)
        dec a
        jr nz,positionCounted
        inc a
positionCounted
        or a                    ;the shared code takes NC
        include "../common/position.asm"
        ret

disablePosition
        xor a
        ld (positionLength),a
        jp restorePositionLine

disableRows
        xor a
        ld (rowsEnabled),a
        call restorePositionLine
        jr drawPosition

; rowReply keeps #61's row. checkRow keeps #62's snapshot only if it agrees and the row has not wrapped.
rowReply
        cp 64
        jr nc,disableRows
        ld (positionRow),a
        ret
checkRow
        ld b,a
        ld a,(positionOrder)
        rrca
        rrca
        xor b
        and #C0
        ret nz
        ld a,b
        and #3F
        ld hl,positionRow
        cp (hl)
        ret c                   ;likely the next pattern, even when the low two order bits match
        ld (positionCandidate),a
        ret

drawRow
        ld c,a                  ;the row in the snapshot
        ld a,(positionOrder)
        ld l,a
        ld h,0
        inc a
        ld b,a
        ld a,(positionLength)
        cp b
        jr nz,scalePosition
        ld a,c
        cp 63
        ld a,PositionSteps+1
        jr z,drawFraction       ;last row of the last order: the right edge
scalePosition
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,l
        or c
        ld l,a
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de               ;5 * (order*64+row), at most 40955
        ex de,hl
        ld a,(positionLength)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ex de,hl                ;divide by length*8, PositionSteps pixels over all the orders
        assert PositionSteps == 5*8
        xor a
positionFraction
        sbc hl,de
        inc a
        jr nc,positionFraction
drawFraction
        ld hl,fractionShown
        cp (hl)
        ret z
        ld (hl),a
        push af
        ld a,#AA
        call PositionBorder
        pop af
        jp PositionMark

        include "../common/position-border.asm"

savePositionLine
        ld hl,PositionBar
        ld de,positionSaved
        ld bc,PositionWidth
        ldir
        ret

restorePositionLine
        ld a,(positionShown)
        inc a
        ret z
        ld a,#FF
        ld (positionShown),a
        ld hl,positionSaved
        ld de,PositionBar
        ld bc,PositionWidth
        ldir
        ret

positionLength  db 0
positionOrder   db 0
ModuleEnded     db 0            ;the order went back: the module's end (frameIdle's)
positionRow     db 0
positionCandidate db #FF
positionShown   db #FF
fractionShown   db 0
positionSaved   ds PositionWidth
