; SPDX-License-Identifier: MIT (see LICENSE)
;
; PSG, a QC plugin playing 50 Hz logs of AY register writes, with the shared music view. It holds the file in
; plugin pages when it fits in up to 64K, or streams 16K windows as needed.
; Build: just build in plugins/, or sjasmplus playpsg/playpsg.asm (writes PSG).

        device ZXSPECTRUM128
        include "../plugin.asm"

File            equ #C000       ;the file's window
WindowBytes     equ #4000
ShortHeader     equ 4
LongHeader      equ 16
FrameMark       equ #FF
WaitMark        equ #FE
EndMark         equ #FD
AyRegisters     equ 14          ;the sound registers, through the envelope's shape
StackRoom       equ 96          ;the view's calls and the ROM's interrupt

        module ports
AyRegister      equ #FFFD
AyData          equ #BFFD
        endmodule

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module psg
Start
        assert Start == plugin.Entry
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (fileLength),hl
        ld (remaining),hl
        ld a,(ix+plugin.BlockLength+2)
        ld (fileLength+2),a
        ld (remaining+2),a
        or h
        jr nz,signature
        ld a,l
        cp ShortHeader+1
        jr c,fileCut
signature
        ld hl,(File)
        ld de,"P"+256*"S"
        or a
        sbc hl,de
        jr nz,notMine
        ld hl,(File+2)
        ld de,"G"+256*#1A
        or a
        sbc hl,de
        jr nz,notMine
        call windowSize         ;HL: bytes in the first window
        ld de,ShortHeader
        ld a,(File+ShortHeader)
        cp WaitMark
        jr nc,headerEnd         ;the short form starts with a frame or a wait
        ld e,LongHeader
headerEnd
        or a
        sbc hl,de
        jr c,fileCut
        jr z,fileCut
        ld hl,File
        add hl,de
        ld a,(hl)
        cp WaitMark
        jr c,notMine
        ld a,e
        cp LongHeader
        jr nz,headerValid
        ld a,(File+4)
        cp 10
        jr c,headerValid
        ld a,(File+5)           ;from version 10: 0 means the default rate
        or a
        jr z,headerValid
        cp 50
        jr nz,notMine
headerValid
        ld a,e
        ld (headerBytes),a
        ld a,(ix+plugin.BlockEsx)
        ld (FileEsx),a
        call loadPages
        call countPositions
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
fileCut                         ;the format's own file cut, or too short for any
        ld hl,incompleteText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
incompleteText
        db "Incomplete file.",0

; ShowFormat prints the file's name and makes the position bar follow the offset in the log.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        call ShowFileName
        ld hl,0
        ld (PositionListAt),hl
        ld hl,positionCount
        ld (PositionCountAt),hl
        ret

formatText
        db "PSG   : "

        define CHECK_SOURCE_AFTER_PAUSE
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "../common/pages.asm"
        include "player.asm"
        endmodule

CodeEnd
        module psg
        align 256
Bars
        ds #100
NoteTable
        ds 96*2
        align 256
NameText
        ds #100
        endmodule
Size            equ $+StackRoom-plugin.At
        assert Size <= #A300-plugin.At
        savebin "PLAYPSG",plugin.At,CodeEnd-plugin.At
