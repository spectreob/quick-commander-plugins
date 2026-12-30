; SPDX-License-Identifier: MIT (see LICENSE)
;
; STP, a QC plugin playing Sound Tracker Pro's modules (.stp): the player player.asm, the view ../common/ (as
; PlayPT3's). The module is the file's start, at #C000; a file whose positions don't make sense is QC's
; (plugin.ReasonNotMine). Line 22 shows the format and the module's name (its "KSA SOFTWARE COMPILATION OF" text) or,
; without one, the file's name; line 23 the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playstp/playstp.asm (writes the file STP).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module stp
Start
        assert Start == plugin.Entry
        call StructureLimitSet  ;the module's tables within the file, then its header
        call CheckStpStructure
        call c,CheckStpHeader
        jr nc,notMine
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "STP   : " and the module's name (past "KSA SOFTWARE COMPILATION OF ", 25
; characters) or, without it, the file's name (../common/name.asm); the position bar's places: the positions' numbers
; from 0 (CurrentPosition's), their count the positions' first byte.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        call ksaCheck
        jr nz,showFile
        ld de,22*256+8*CharWidth
        ld b,nameLength
        call Print
        jr positionsSet
showFile
        call ShowFileName
positionsSet
        ld hl,0
        ld (PositionListAt),hl
        ld hl,(Module+headerPositions)
        ld de,Module
        add hl,de
        ld (PositionCountAt),hl
        ret

; ksaCheck: Z if the module has the editor's text (all of it: Ay_Emul's), HL past it then. Spoils AF, B, DE.
ksaCheck
        ld hl,Module+HeaderName
        ld de,ksaText
        ld b,ksaLength
ksaByte
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz ksaByte
        ret

nameLength      equ 25
formatText
        db "STP   : "
ksaText
        db "KSA SOFTWARE COMPILATION OF "
ksaLength       equ $-ksaText

        include "../common/stp-header.asm"
        include "../common/structure.asm"
        include "../common/stp-structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module stp
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Sound Tracker's periods (../common/stnotes.asm's NotesMake), a page's start (channelOut)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low stp.Bars == 0 && low stp.NoteTable == 0

Size            equ stp.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYSTP",plugin.At,CodeEnd-plugin.At
