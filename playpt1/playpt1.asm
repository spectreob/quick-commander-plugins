; SPDX-License-Identifier: MIT (see LICENSE)
;
; PT1, a QC plugin playing Pro Tracker 1's modules (.pt1): the player player.asm, the view ../common/ (as PlayPT3's).
; The module is the file's start, at #C000: its positions (a byte each, #FF past the last) right before its patterns'
; table, some, the loop's one of them, in the file's window; another file is QC's (plugin.ReasonNotMine). Line 22
; shows the format and the module's name or, without one, the file's name; line 23 the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playpt1/playpt1.asm (writes the file PT1).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module pt1
Start
        assert Start == plugin.Entry
        call StructureLimitSet  ;the module's tables within the file, then its header
        call CheckPt1Structure
        call c,CheckPt1Header
        jr nc,notMine
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call TablesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "PT1   : " and the module's name (30 characters) or, its name all spaces, the
; file's name (../common/name.asm); the position bar's places: the positions' numbers from 0 (CurrentPosition's), their
; count PositionCount.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        ld hl,Module+HeaderName
        ld b,nameLength
nameBlank
        ld a,(hl)
        inc hl
        cp " "+1
        jr nc,nameThere
        djnz nameBlank
        call ShowFileName
        jr positionsSet
nameThere
        ld hl,Module+HeaderName
        ld de,22*256+8*CharWidth
        ld b,nameLength
        call Print
positionsSet
        ld hl,0
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        ret

nameLength      equ 30
formatText
        db "PT1   : "

        include "../common/pt1-header.asm"
        include "../common/structure.asm"
        include "../common/pt1-structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "../common/volumes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module pt1
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Pro Tracker 1's periods (player.asm's TablesMake), a page's start (channelOut)
        ds 96*2
VolumeTable                     ;the volumes' table (TablesMake), past the periods (channelOut's notes past them)
        ds 16*16
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low pt1.Bars == 0 && low pt1.NoteTable == 0
        assert pt1.VolumeTable == pt1.NoteTable+96*2

Size            equ pt1.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYPT1",plugin.At,CodeEnd-plugin.At
