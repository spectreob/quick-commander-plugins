; SPDX-License-Identifier: MIT (see LICENSE)
;
; A module's structure within the file, shared by the players and the music detector: the limit the structure checks
; (common/*-structure.asm) take, the file's bytes in the window, and the tests of an offset against it. A table past
; the file's end is no module: QC loads the file alone, the window past it holds what was there before.
; The files of common/ have no module of their own: a plugin includes them in its module.

StructureWindow equ #C000       ;the file's first 16K

; StructureLimitSet takes the file's bytes in the window from its block (IX): its length, 16K at most. Spoils AF, HL.
; (The music detector sets StructureLimit itself.)
        ifused StructureLimitSet
StructureLimitSet
        ld hl,#4000
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,structureLimitTaken
        ld a,(ix+plugin.BlockLength+1)
        cp #40
        jr nc,structureLimitTaken
        ld h,a
        ld l,(ix+plugin.BlockLength)
structureLimitTaken
        ld (StructureLimit),hl
        ret
        endif

; CF if the word at offset HL (StructureWordIn) or the byte there (StructureOffsetIn) fits. Keep HL, BC; DE is the
; limit.
StructureWordIn
        ld a,h
        cp #40
        jp nc,StructureBad
        inc hl
        call StructureOffsetIn
        dec hl
        ret
StructureOffsetIn
        ld de,(StructureLimit)
        or a
        sbc hl,de
        add hl,de
        ret
StructureBad
        or a
        ret

StructureLimit                  ;the file's bytes in the window
        dw 0
