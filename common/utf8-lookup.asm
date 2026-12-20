; SPDX-License-Identifier: MIT (see LICENSE)
;
; signLookup: A the character of the code point C (high byte), B (low byte) as BoxDrawing and Signs give it, then a
; jump to done; none, to unknown. Keeps B, DE. Spoils F, C, HL. A macro: each plugin's own exits.
        macro signLookup done,unknown
        ld a,c
        cp #25
        jr nz,searchSigns
        push bc
        ld a,b
        ld hl,BoxDrawing
        ld bc,48
        cpir
        ld a,#DF
        jr nz,notBoxDrawing
        sub c
        pop bc
        jr done

notBoxDrawing
        pop bc
searchSigns
        ld hl,Signs
signGroup
        ld a,c
        cp (hl)
        inc hl
        ld a,(hl)
        inc hl
        jr c,unknown
        jr z,groupSigns
        add a,a
        add a,l
        ld l,a
        jr nc,signGroup
        inc h
        jr signGroup

groupSigns
        ld c,a
nextSign
        ld a,b
        cp (hl)
        inc hl
        jr z,signFound
        inc hl
        dec c
        jr nz,nextSign
        jr unknown

signFound
        ld a,(hl)
        jr done
        endm
