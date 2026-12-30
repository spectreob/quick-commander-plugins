; SPDX-License-Identifier: MIT (see LICENSE)
;
; FXM, a QC plugin playing Fuxoft AY Language's modules (.fxm): the player player.asm, the view ../common/ (as
; PlayPT3's). The file is "FXSM", the address its module was at and the module (its three channels' rows' addresses
; first), at #C000; another file is QC's (plugin.ReasonNotMine). Line 22 shows the format and the file's name (the
; module has none); line 23 the modes; no position bar on line 21 (no positions).
;
; Build: just build in the plugins' folder, or sjasmplus playfxm/playfxm.asm (writes the file FXM).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module fxm
Start
        assert Start == plugin.Entry
        call StructureLimitSet
        ld de,-12               ;"FXSM", the module's address, its three channels' words
        add hl,de
        jr nc,notMine           ;a file shorter
        ld (rowsEnd),hl
        ld hl,(File)
        ld de,"F"+"X"*256
        or a
        sbc hl,de
        jr nz,notMine
        ld hl,(File+2)
        ld de,"S"+"M"*256
        sbc hl,de
        jr nz,notMine
        ld hl,Module            ;the displacement: the module's place less its address
        ld de,(File+4)
        sbc hl,de
        ld (displacement),hl
        push ix                 ;the file's block (the view's ShowFileName reads its name)
        ld ix,Module
        ld b,3
channelsCheck                   ;the channels' rows past the header, in the file
        ld l,(ix+0)
        ld h,(ix+1)
        ld de,(displacement)
        add hl,de
        ld de,Module+6
        or a
        sbc hl,de
        jr c,notMine
rowsEnd equ $+1
        ld de,0                 ;the file's bytes in the window less 12 (QC loads it alone: past it the window as was)
        sbc hl,de
        jr nc,notMine
        inc ix
        inc ix
        djnz channelsCheck
        pop ix
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "FXM   : " and the file's name (../common/name.asm: the module has none); no
; position bar (the module has no positions: its pattern 0, CurrentPosition 0 before the list at 1: no mark).
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        call ShowFileName
        ld hl,1
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        xor a
        ld (PositionPattern),a
        ret

formatText
        db "FXM   : "

        include "../common/structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module fxm
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Fuxoft AY Language's periods (player.asm's NotesMake), a page's start (channelOut)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low fxm.Bars == 0 && low fxm.NoteTable == 0

Size            equ fxm.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYFXM",plugin.At,CodeEnd-plugin.At
