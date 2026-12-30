; SPDX-License-Identifier: MIT (see LICENSE)
;
; FTC, a QC plugin playing Fast Tracker's modules (.ftc): the player player.asm, the view ../common/ (as PlayPT3's). The
; module is the file's start, at #C000: its positions (2 bytes each, #FF past the last) some, the loop's one of them,
; its patterns' table past them, the highest pattern's entry in the file; another file is QC's
; (plugin.ReasonNotMine). Line 22 shows the format and the module's name or, without one, the file's name; line 23 the
; modes.
;
; Build: just build in the plugins' folder, or sjasmplus playftc/playftc.asm (writes the file FTC).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module ftc
Start
        assert Start == plugin.Entry
        call StructureLimitSet
        ld hl,Module+headerPositions
        ld bc,0                 ;B their count, C their highest pattern
positionsCheck
        ld a,(hl)
        cp #FF
        jr z,positionsEnd
        or a
        jp m,notMine            ;past pattern 127
        cp c
        jr c,positionLower
        ld c,a
positionLower
        inc hl
        inc hl
        inc b
        jp p,positionsCheck     ;under 128
        jr notMine
positionsEnd
        ld a,b
        or a
        jr z,notMine
        ld (PositionCount),a
        ld a,(Module+headerLoop)
        cp b
        jr nc,notMine
        ld de,-Module
        add hl,de               ;HL the #FF's offset
        call StructureOffsetIn
        jr nc,notMine           ;past the file (QC loads it alone: the window past it as it was)
        ex de,hl
        ld hl,(Module+headerPatterns)
        or a
        sbc hl,de
        jr c,notMine
        jr z,notMine            ;not past the positions
        add hl,de
        ex de,hl                ;DE the patterns' table's offset
        ld b,0
        ld h,b
        ld l,c
        add hl,hl
        add hl,bc
        add hl,hl               ;the highest pattern's entry in it (3 words a pattern)
        ld bc,5
        add hl,bc
        add hl,de               ;its last byte
        jr c,notMine
        call StructureOffsetIn
        jr nc,notMine           ;past the file
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call TablesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; ShowFormat (the view's): line 22 "FTC   : " and the module's name (42 characters past "Module: ") or, its name all
; spaces, the file's name (../common/name.asm); the position bar's places: the positions' numbers from 0
; (CurrentPosition's), their count PositionCount.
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

nameLength      equ 42
formatText
        db "FTC   : "

        include "../common/structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "../common/volumes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module ftc
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Fast Tracker's periods (player.asm's TablesMake), a page's start (channelOut)
        ds 96*2
        ds 24                   ;zeroes (TablesMake): a note past the periods reads them, then the volumes
VolumeTable                     ;the volumes' table (TablesMake)
        ds 16*16
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low ftc.Bars == 0 && low ftc.NoteTable == 0
        assert ftc.VolumeTable == ftc.NoteTable+96*2+24

Size            equ ftc.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYFTC",plugin.At,CodeEnd-plugin.At
