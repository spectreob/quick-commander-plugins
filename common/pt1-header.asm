; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Tracker 1 header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

Pt1HeaderModule    equ #C000
Pt1HeaderPatterns  equ #43
Pt1HeaderPositions equ #63
Pt1HeaderLoop      equ 2

; CF for the PT1 player's positions list, its terminator before the pattern table, and its loop.
CheckPt1Header
; the patterns' table follows the positions and #FF
        ld hl,(Pt1HeaderModule+Pt1HeaderPatterns)
        ld de,Pt1HeaderPositions+1
        or a
        sbc hl,de
        jr c,pt1HeaderBad
        jr z,pt1HeaderBad
        ld a,h
        or a
        jr nz,pt1HeaderBad      ;past 255
        ld b,l
        ld c,l
        ld hl,Pt1HeaderModule+Pt1HeaderPositions
pt1HeaderPosition
        bit 7,(hl)
        jr nz,pt1HeaderBad
        inc hl
        djnz pt1HeaderPosition
        ld a,(hl)
        inc a
        jr nz,pt1HeaderBad      ;no #FF past them
        ld a,(Pt1HeaderModule+Pt1HeaderLoop)
        cp c
        ret
pt1HeaderBad
        or a
        ret
