; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Sound Creator module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; PSC: the compiler's signature, at least one position and an end marker pointing back to a position.
CheckPscStructure
        ld hl,#4D
        call StructureOffsetIn
        ret nc
        ld hl,StructureWindow
        ld de,PscHeaderId
        ld b,PscHeaderIdLength
pscStructureIdByte
        ld a,(de)
        cp (hl)
        jp nz,StructureBad
        inc hl
        inc de
        djnz pscStructureIdByte
        ld hl,(StructureWindow+PscHeaderPositions)
        ld de,#4C
        or a
        sbc hl,de
        jp c,StructureBad
        add hl,de
        call StructureWordIn
        ret nc
        inc hl                  ;first position's row count (the second byte)
        ld de,StructureWindow
        add hl,de
        ld a,(hl)
        inc a
        jp z,StructureBad
        ld de,-StructureWindow
        add hl,de
pscStructureNext
        ld de,8
        add hl,de
        push hl
        inc hl
        inc hl
        call StructureOffsetIn
        pop hl
        ret nc
        ld de,StructureWindow
        add hl,de
        ld a,(hl)
        inc a
        jr z,pscStructureLoop
        ld de,-StructureWindow
        add hl,de
        jr pscStructureNext
pscStructureLoop
        push hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ;loop position's offset
        ld hl,(StructureWindow+PscHeaderPositions)
        ex de,hl
        or a
        sbc hl,de
        jr c,pscStructureBad
        ld a,l
        and 7
        jr nz,pscStructureBad
        add hl,de
        ld de,StructureWindow+1
        add hl,de
        jr c,pscStructureBad
        pop de                  ;end marker
        or a
        sbc hl,de
        ret
pscStructureBad
        pop hl
        jp StructureBad
