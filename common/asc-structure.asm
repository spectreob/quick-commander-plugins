; SPDX-License-Identifier: MIT (see LICENSE)
;
; ASC Sound Master module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; ASC1 and ASC0: the patterns follow the positions (and the optional 63-byte title). The samples and ornaments
; have 32 offsets each. Both tables start with an offset of 64, to their first entry's data.
CheckAscStructure
        ld a,(StructureWindow)
        or a
        ret z
        ld ix,StructureWindow+2
        ld b,9
        call ascStructureVersion
        ret c
        dec ix
        ld b,8
ascStructureVersion
        ld a,(ix+6)             ;position count
        or a
        ret z
        ld l,a
        ld h,0
        ld e,b
        ld d,h
        add hl,de
        ld e,(ix)
        ld d,(ix+1)
        sbc hl,de
        jr z,ascStructureTables
        ld de,63
        add hl,de
        ld a,h
        or l
        ret nz
ascStructureTables
        ld l,(ix+2)
        ld h,(ix+3)             ;sample table
        ld e,(ix)
        ld d,(ix+1)
        or a
        sbc hl,de
        jp c,StructureBad
        jp z,StructureBad
        add hl,de
        call ascStructureTable
        ret nc
        ld l,(ix+4)
        ld h,(ix+5)             ;ornament table
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        jp c,StructureBad
        ld de,64
        sbc hl,de
        jp c,StructureBad
        ld l,(ix+4)
        ld h,(ix+5)
ascStructureTable
        push hl
        ld de,64
        add hl,de
        jr c,ascStructureTableEnd
        call StructureOffsetIn
        jr nc,ascStructureTableEnd
        pop hl
        ld de,StructureWindow
        add hl,de
        ld a,(hl)
        cp 64
        jp nz,StructureBad
        inc hl
        ld a,(hl)
        sub 1
        ret                     ;CF when the high byte is zero
ascStructureTableEnd
        pop hl
        jp StructureBad
