; SPDX-License-Identifier: MIT (see LICENSE)
;
; STC, a QC plugin playing Sound Tracker's modules (.stc): the player player.asm, the view ../common/ (as PlayPT3's).
; The module is the file's start, at #C000: a delay, its offsets in the file past its header, ornament 0 and each
; position's pattern in their lists within the file (Init's and the positions' searches end there); another file is QC's
; (plugin.ReasonNotMine). Line 22 shows the format and the file's long name (plugin.ValLongName; none:
; its 8.3 name, the block's), line 23 the modes alone (Sound Tracker keeps no author).
;
; Build: just build in the plugins' folder, or sjasmplus playstc/playstc.asm (writes the file STC).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module stc
Start
        assert Start == plugin.Entry
        ld hl,#4000             ;the file's length, its window's at most
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,lengthTaken
        ld e,(ix+plugin.BlockLength)
        ld d,(ix+plugin.BlockLength+1)
        sbc hl,de
        add hl,de
        jr c,lengthTaken
        ex de,hl
lengthTaken
        call CheckStcHeader
        jr nc,notMine
        ld hl,pastTable         ;(B 0)
pastZero
        ld (hl),b               ;0 (QC loads the file alone: the memory past it as it was)
        inc hl
        ld a,l
        cp low pastModule
        jr nz,pastZero
        ex de,hl
        ld hl,Module
        ld bc,35
        ldir
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "STC   : " and the file's name (../common/name.asm); the position bar's places:
; the positions' numbers from 0 (CurrentPosition's), their count PositionCount.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        call ShowFileName
        ld hl,0
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        ret

formatText
        db "STC   : "
        include "../common/stc-header.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars and the name's buffer past it in its memory alone
        module stc
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Sound Tracker's periods (../common/stnotes.asm's NotesMake), in a page (the analyzer's search)
        ds 96*2
pastTable                       ;the notes past the table (a note and its addition past 95 or below 0) as the original
        ds 29                   ;reads them: its own code's last 29 bytes (0 here, Start's), then the module's first 35
pastModule
        ds 35
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low stc.Bars == 0 && stc.pastModule+35 == stc.NoteTable+#100

Size            equ stc.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYSTC",plugin.At,CodeEnd-plugin.At
