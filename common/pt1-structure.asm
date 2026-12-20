; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Tracker 1 module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; PT1: positions end in #FF immediately before the pattern table. The loop and the patterns used by every
; position must fit in their tables.
CheckPt1Structure
        ld hl,#64
        call StructureOffsetIn
        ret nc
        ld hl,(StructureWindow+#43)
        ld de,#64
        or a
        sbc hl,de
        jr c,pt1StructureBad
        ld a,h
        or a
        ret nz
        or l
        ret z
        ld b,l
        ld a,(StructureWindow+2)
        cp b
        jr nc,pt1StructureBad
        add hl,de
        call StructureOffsetIn
        ret nc
        ld hl,StructureWindow+#63
        ld c,0
pt1StructurePosition
        ld a,(hl)
        bit 7,a
        jr nz,pt1StructureBad
        cp c
        jr c,pt1StructurePositionNext
        ld c,a
pt1StructurePositionNext
        inc hl
        djnz pt1StructurePosition
        ld a,(hl)
        inc a
        jr nz,pt1StructureBad
        inc bc                  ;highest pattern plus one
        ld h,b
        ld l,c
        add hl,hl
        add hl,bc
        add hl,hl
        ld de,(StructureWindow+#43)
        add hl,de
        dec hl
        jp StructureOffsetIn
pt1StructureBad
        jp StructureBad
