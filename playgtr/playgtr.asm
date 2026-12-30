; SPDX-License-Identifier: MIT (see LICENSE)
;
; GTR, a QC plugin playing Global Tracker's modules (.gtr, 1.0 and 1.1): the player player.asm, the view ../common/
; (as PlayPT3's). The module is the file's start, at #C000: "GTR" past its delay and some positions, the loop's one of
; them; another file is QC's (plugin.ReasonNotMine). Line 22 shows the format and the module's name or, without one,
; the file's name; line 23 the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playgtr/playgtr.asm (writes the file GTR).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module gtr
Start
        assert Start == plugin.Entry
        ld hl,(Module+headerId)
        ld de,"G"+"T"*256
        or a
        sbc hl,de
        jr nz,notMine
        ld a,(Module+headerId+2)
        cp "R"
        jr nz,notMine
        ld hl,(Module+headerPositionCount) ;L the positions' count, H the loop's
        ld a,l
        or a
        jr z,notMine
        ld a,h
        cp l
        jr nc,notMine
        call positionsIn
        jr nc,notMine
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake          ;Sound Tracker's periods but two of Global Tracker's own
        ld hl,#03FD
        ld (NoteTable+23*2),hl
        ld hl,#010A
        ld (NoteTable+46*2),hl
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
; positionsIn: CF if the positions and the channels' rows of the patterns they name lie in the file (its bytes in the
; window: QC loads the file alone, the window past it as it was). Spoils AF, BC, DE, HL.
positionsIn
        call StructureLimitSet
        ld a,(Module+headerPositionCount)
        ld b,a
        ld l,a
        ld h,0
        ld de,headerPositions-1
        add hl,de               ;the last position's offset
        call StructureOffsetIn
        ret nc
        ld hl,Module+headerPositions
positionIn
        push bc
        push hl
        ld l,(hl)               ;the pattern's place in its table (6 its number)
        ld h,0
        ld de,Module+headerPatterns
        add hl,de
        ld b,3
rowsIn
        ld e,(hl)
        inc hl
        ld d,(hl)               ;a channel's rows' address
        inc hl
        push hl
        ld hl,(Module+headerAddress)
        ex de,hl
        or a
        sbc hl,de               ;their offset (one below the module's address past #FFFF: out)
        call StructureOffsetIn
        pop hl
        jr nc,positionOut
        djnz rowsIn
        pop hl
        pop bc
        inc hl
        djnz positionIn
        scf
        ret
positionOut
        pop hl
        pop bc
        ret

; ShowFormat (the view's): line 22 "GTR   : " and the module's name (32 characters) or, its name all spaces, the
; file's name (../common/name.asm); the position bar's places: the positions' numbers from 0 (CurrentPosition's), their
; count the module's.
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
        ld hl,Module+headerPositionCount
        ld (PositionCountAt),hl
        ret

nameLength      equ 32
formatText
        db "GTR   : "

        include "../common/structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module gtr
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Global Tracker's periods (Start), a page's start (channelOut)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low gtr.Bars == 0 && low gtr.NoteTable == 0

Size            equ gtr.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYGTR",plugin.At,CodeEnd-plugin.At
