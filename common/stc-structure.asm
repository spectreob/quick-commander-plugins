; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; STC: sample data starts at 27. The ornaments start just after the counted two-byte positions. There is room for
; ornament zero (33 bytes), then at least one pattern (number and three channel offsets).
CheckStcStructure
        ld a,(StructureWindow)
        or a
        ret z
        ld hl,(StructureWindow+1)
        ld de,27
        sbc hl,de
        jp c,StructureBad
        add hl,de
        call StructureOffsetIn
        ret nc
        ld de,StructureWindow
        add hl,de
        ld a,(hl)               ;positions less one
        ld c,a
        ld b,0
        inc bc
        inc hl
        add hl,bc
        jp c,StructureBad
        add hl,bc
        jp c,StructureBad
        ld de,-StructureWindow
        add hl,de
        ld de,(StructureWindow+3)
        or a
        sbc hl,de
        jp nz,StructureBad
        ld hl,(StructureWindow+5)
        or a
        sbc hl,de
        jp c,StructureBad
        ld bc,33
        sbc hl,bc
        jp c,StructureBad
        ld hl,(StructureWindow+5)
        ld de,6
        add hl,de
        jp c,StructureBad
        jp StructureOffsetIn
