; SPDX-License-Identifier: MIT (see LICENSE)
;
; ASC, a QC plugin playing ASC Sound Master's modules (.asc): the player player.asm, the view ../common/ (as PlayPT3's).
; The module is the file's start, at #C000: ASC1 (Sound Master 1.x) or ASC0 (0.x), told by its header; another file is
; QC's (plugin.ReasonNotMine). Line 22 shows the format and the module's title (its "ASM COMPILATION OF" text) or,
; without one, the file's name; line 23 the title's author and the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playasc/playasc.asm (writes the file ASC).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module asc
Start
        assert Start == plugin.Entry
        call StructureLimitSet  ;the module's tables within the file, then its header
        push ix
        call CheckAscStructure
        pop ix
        call c,CheckAscHeader
        jr nc,notMine
        ld (Version),a
        ld a,b
        ld (titled),a
        ld hl,Module-AscTitleLength
        add hl,de
        ld (titleAt),hl         ;right before the patterns' table (if titled)
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
; ShowFormat (the view's): line 22 "ASC   : " and the title's name, line 23 "Author: " and its author (the title:
; "ASM COMPILATION OF " or "ASM 1.13+ COMPILER:", the name, " BY ", the author, 20 characters each); no title, or its
; name all spaces: the file's name (../common/name.asm); the position bar's places: the positions' numbers from 0 (CurrentPosition's), their count
; PositionCount.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        ld a,(titled)
        or a
        jr z,showFile
        ld hl,(titleAt)
        ld de,titleName
        add hl,de
        push hl
        ld b,titlePart
nameBlank
        ld a,(hl)
        inc hl
        cp " "+1
        jr nc,nameThere
        djnz nameBlank
        pop hl                  ;the name all spaces: the file's
        jr showFile
nameThere
        pop hl
        ld de,22*256+8*CharWidth
        ld b,titlePart
        call Print
        push hl
        ld hl,textAuthor
        ld de,23*256
        ld b,8
        call Print
        pop hl
        ld de,titleAuthor-titleName-titlePart
        add hl,de
        ld de,23*256+8*CharWidth
        ld b,titlePart
        call Print
        jr positionsSet
showFile
        call ShowFileName
positionsSet
        ld hl,0
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        ret

titleName       equ 19
titleAuthor     equ 43
titlePart       equ 20
titled
        db 0
titleAt
        dw 0
formatText
        db "ASC   : "
textAuthor
        db "Author: "

        include "../common/asc-header.asm"
        include "../common/structure.asm"
        include "../common/asc-structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module asc
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;ASC Sound Master's tones (../common/ascnotes.asm's NotesMake), a page's start (toneOf)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low asc.Bars == 0 && low asc.NoteTable == 0

Size            equ asc.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYASC",plugin.At,CodeEnd-plugin.At
