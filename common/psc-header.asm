; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Sound Creator header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

PscHeaderModule    equ #C000
PscHeaderPositions equ #47

; CF for the PSC player's signature, nonempty positions and their loop in the window.
CheckPscHeader
        ld hl,PscHeaderModule
        ld de,PscHeaderId
        ld b,PscHeaderIdLength
pscHeaderIdByte
        ld a,(de)
        cp (hl)
        jr nz,pscHeaderBad
        inc hl
        inc de
        djnz pscHeaderIdByte
        ld a,(PscHeaderModule+PscHeaderPositions+1)
        cp #40
        jr nc,pscHeaderBad
        ld hl,(PscHeaderModule+PscHeaderPositions)
        ld de,PscHeaderModule+1
        add hl,de               ;the first position's rows' count
        jr c,pscHeaderBad       ;past the window
        ld a,(hl)
        inc a
        jr z,pscHeaderBad       ;no positions: the loop's mark first
        ld b,h
        ld c,l
        ld de,8
pscHeaderPosition
        add hl,de
        jr c,pscHeaderBad       ;no loop's mark in the window
        ld a,(hl)
        inc a
        jr nz,pscHeaderPosition
        push hl                 ;the mark
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ;the loop's offset
        bit 7,h
        jr z,pscHeaderBadPop    ;past the window
        ld hl,PscHeaderModule+1
        add hl,de               ;the loop's position's rows' count
        or a
        sbc hl,bc
        jr c,pscHeaderBadPop    ;before the positions
        ld a,l
        and 7
        jr nz,pscHeaderBadPop   ;not a position's start
        add hl,bc
        pop de
        sbc hl,de               ;(CF 0: ADD's)
        ret                     ;CF when the loop points before the end marker
pscHeaderBadPop
        pop hl
pscHeaderBad
        or a
        ret

PscHeaderId
        db "PSC V1."
PscHeaderIdLength        equ $-PscHeaderId
