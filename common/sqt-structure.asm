; SPDX-License-Identifier: MIT (see LICENSE)
;
; SQ-Tracker module structure within the file, shared by its player and the music detector: every offset
; the check follows lies within StructureLimit, the file's bytes in the window (../common/structure.asm).
; The files of common/ have no module of their own: a plugin includes them in its module.

; SQT: size, then the table addresses in order. The samples' table follows the size and addresses, so its address
; less 10 is the module's base (zero for a relocated file). Each position needs seven bytes.
CheckSqtStructure
        ld hl,(StructureWindow)
        ld de,19
        or a
        sbc hl,de
        jp c,StructureBad
        ld hl,(StructureLimit)
        ld de,(StructureWindow)
        or a
        sbc hl,de
        jp c,StructureBad
        ld hl,(StructureWindow+2)
        ld de,10
        or a
        sbc hl,de
        jp c,StructureBad
        ld b,h
        ld c,l                  ;the module's base
        ld hl,(StructureWindow+2)
        ld de,(StructureWindow+4)
        or a
        sbc hl,de
        jp nc,StructureBad
        ex de,hl
        ld de,(StructureWindow+6)
        or a
        sbc hl,de
        jp nc,StructureBad
        ex de,hl
        ld de,(StructureWindow+8)
        or a
        sbc hl,de
        jp nc,StructureBad
        ld hl,(StructureWindow+10)
        or a
        sbc hl,de
        jp c,StructureBad        ;loop before the list
        ld hl,(StructureWindow+10)
        or a
        sbc hl,bc
        ld de,6
        add hl,de
        jp c,StructureBad
        ld de,(StructureWindow)
        or a
        sbc hl,de
        ret                     ;the loop's whole position inside the first module
