; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker Pro module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; STP: positions followed by the pattern, ornament and sample tables, then the file's end. The loop is a
; position number, and the pattern table starts immediately after all position entries.
CheckStpStructure
        ld a,(StructureWindow)
        or a
        ret z
        ld hl,(StructureWindow+1)
        ld de,10
        sbc hl,de
        jr c,stpStructureBad
        add hl,de
        call StructureWordIn
        ret nc
        ld de,StructureWindow
        add hl,de
        ld a,(hl)
        ld c,a
        ld b,0
        inc hl
        ld a,(hl)
        cp c
        jr nc,stpStructureBad
        inc hl
        add hl,bc
        jr c,stpStructureBad
        add hl,bc
        jr c,stpStructureBad
        ld de,-StructureWindow
        add hl,de
        ld de,(StructureWindow+3)
        or a
        sbc hl,de
        jr nz,stpStructureBad
        ld hl,(StructureWindow+5)
        or a
        sbc hl,de
        jr c,stpStructureBad
        ld bc,6                 ;at least one three-channel pattern
        sbc hl,bc
        jr c,stpStructureBad
        ld hl,(StructureWindow+7)
        ld de,(StructureWindow+5)
        or a
        sbc hl,de
        jr c,stpStructureBad
        jr z,stpStructureBad
        add hl,de
        jp StructureWordIn
stpStructureBad
        jp StructureBad
