; SPDX-License-Identifier: MIT (see LICENSE)
;
; PSC, a QC plugin playing Pro Sound Creator's modules (.psc, 1.00-1.07): the player player.asm, the view ../common/ (as
; PlayPT3's). The module is the file's start, at #C000: "PSC V1." its start and its positions in the file's window, a
; position at least, the loop onto one of the positions before the mark; another file is QC's (plugin.ReasonNotMine).
; Line 22 shows the format and the module's name, line 23 its author and the modes (a name all spaces: the file's name
; on line 22).
;
; Build: just build in the plugins' folder, or sjasmplus playpsc/playpsc.asm (writes the file PSC).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module psc
Start
        assert Start == plugin.Entry
        call StructureLimitSet  ;the module's tables within the file, then its header
        call CheckPscStructure
        call c,CheckPscHeader
        jr nc,notMine
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "PSC   : " and the module's name, line 23 "Author: " and its author (20
; characters each, past "PSC V1.0x COMPILATION OF " and " BY "); the name all spaces: the file's name
; (../common/name.asm); the position bar's places: the positions' numbers from 0 (CurrentPosition's), their count
; PositionCount.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        ld hl,Module+headerName
        ld b,namePart
nameBlank
        ld a,(hl)
        inc hl
        cp " "+1
        jr nc,nameThere
        djnz nameBlank
        call ShowFileName
        jr positionsSet
nameThere
        ld hl,Module+headerName
        ld de,22*256+8*CharWidth
        ld b,namePart
        call Print
        ld hl,textAuthor
        ld de,23*256
        ld b,8
        call Print
        ld hl,Module+headerAuthor
        ld de,23*256+8*CharWidth
        ld b,namePart
        call Print
positionsSet
        ld hl,0
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        ret

headerName      equ #19         ;"PSC V1.0x COMPILATION OF " (25), the name, " BY ", the author (20 each)
headerAuthor    equ #31
namePart        equ 20
formatText
        db "PSC   : "
textAuthor
        db "Author: "

        include "../common/psc-header.asm"
        include "../common/structure.asm"
        include "../common/psc-structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/ascnotes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module psc
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;ASC Sound Master's periods, Pro Sound Creator's too (../common/ascnotes.asm), a page's
        ds 96*2                 ;start (channelOut)
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low psc.Bars == 0 && low psc.NoteTable == 0

Size            equ psc.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYPSC",plugin.At,CodeEnd-plugin.At
