; SPDX-License-Identifier: MIT (see LICENSE)
;
; ASC Sound Master header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

AscHeaderModule equ #C000
AscTitleLength  equ 63          ;the optional compiler text, title and author

; CF for an ASC1 or ASC0 header. Out: A the version (1 or 0), B the title length (63 or 0),
; DE the patterns' table offset. Same header test for the ASC player and the music detector.
CheckAscHeader
; ASC1: the patterns follow the loop byte, positions and optional title
        ld de,(AscHeaderModule+2)
        ld a,(AscHeaderModule+8)
        ld c,9
        call ascHeaderIs
; the samples' table
        ld hl,(AscHeaderModule+4)
        ld a,1
        jr z,ascHeaderVersion
; ASC0: no loop's byte
        ld de,(AscHeaderModule+1)
        ld a,(AscHeaderModule+7)
        ld c,8
        call ascHeaderIs
        jr nz,ascHeaderBad
        ld hl,(AscHeaderModule+3)
        xor a
ascHeaderVersion
        ld c,a
        push de
        ld de,AscHeaderModule   ;the samples' table: 32 offsets, the first one its own size
        add hl,de
        ld a,(hl)
        cp 32*2
        jr nz,ascHeaderSampleBad
        inc hl
        ld a,(hl)
        or a
        jr nz,ascHeaderSampleBad
        pop de
        ld a,c
        scf
        ret
ascHeaderSampleBad
        pop de
ascHeaderBad
        or a
        ret

; ascHeaderIs: Z if DE (the patterns' table's offset) less A (the positions' count) is C (the positions' place) or
; C+63 (the title past them). Out: B the title's length (0: none). Spoils AF, HL.
ascHeaderIs
        push de
        ex de,hl
        ld e,a
        ld d,0
        or a
        sbc hl,de
        pop de
        ld b,0
        ld a,h
        or a
        ret nz
        ld a,l
        cp c
        ret z
        ld b,AscTitleLength
        sub b
        cp c
        ret
