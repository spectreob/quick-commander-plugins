; SPDX-License-Identifier: MIT (see LICENSE)
;
; SQT, a QC plugin playing SQ-Tracker's modules (.sqt): the player player.asm, the view ../common/ (as PlayPT3's). The
; module is the file's start, at #C000: its tables' addresses in their order and its positions in the file's window;
; another file is QC's (plugin.ReasonNotMine). A TurboSound file (two modules, "SQT!" size1 "SQT!" size2 "02TS" at its
; end, the file in the window) plays the second module on the second AY if one answers, else the first alone.
; Line 22 shows the format and the file's name; line 23 the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playsqt/playsqt.asm (writes the file SQT).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

Module          equ #C000       ;the module, the first of TurboSound's two

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module sqt
Start
        assert Start == plugin.Entry
        call StructureLimitSet  ;the module's tables within the file, then its header
        call CheckSqtStructure
        ld hl,Module
        call c,CheckSqtHeader
        ld a,plugin.ReasonNotMine
        jp nc,plugin.Exit
        xor a                   ;no kinds; no TurboSound, or the first module alone
        ld (Kind),a
        ld (TurboMark),a
        ld (IsTurboSound),a
        ld de,signSqt
        call PairTail
        jr nz,turboSet
        ld (secondModule),hl
        call SecondIn
        call CheckSqtHeader
        push af
        call FirstIn
        pop af
        jr nc,turboSet
        ld a,"1"
        ld (TurboMark),a
        call TwoAys
        jr nz,turboSet
        ld a,"2"
        ld (TurboMark),a
        ld (IsTurboSound),a
turboSet
        call NotesMake
        jp View

signSqt
        db "SQT!"

; Init, Play, Mute (the view's): the module's; with TurboSound (IsTurboSound) the second's too, on the second AY, its
; variables swapped in (swapModules), the first AY chosen at the end. The song's end (setup's bit 7, the loop point) is
; the first module's, as PTSPlay's: the second plays on from its loop.
Init
        ld hl,Module
        call InitModule
        call turboSwap
        ret z
        call SecondIn
        ld hl,(secondModule)
        call InitModule
        jr secondDone
Play
        call PlayModule
        call turboSwap
        ret z
        call SecondIn
        ld a,(Setup)
        push af
        call PlayModule
        pop af
        ld (Setup),a            ;the second's loop point not the song's end
secondDone
        call FirstIn
        call swapModules
        ld a,#FF
        jr chooseAy
Mute
        call MuteChip
        ld a,(IsTurboSound)
        or a
        ret z
        call chooseSecond
        call MuteChip
        ld a,#FF
        jr chooseAy

; turboSwap: Z with one module; else the second's variables swapped in, the second AY chosen (NZ). Spoils AF, BC, DE,
; HL.
turboSwap
        ld a,(IsTurboSound)
        or a
        ret z
        call swapModules
chooseSecond
        ld a,#FE
; chooseAy: the AY A (#FF the first, #FE the second; its register A with one AY). Out: NZ. Spoils BC.
chooseAy
        ld bc,ports.AyRegister
        out (c),a
        or a
        ret

; swapModules swaps the player's variables (swapped, swapSize bytes) with the other module's (other). Spoils AF, BC,
; DE, HL.
swapModules
        ld hl,swapped
        ld de,other
        ld bc,swapSize
swapByte
        ld a,(de)
        ldi
        dec hl
        ld (hl),a
        inc hl
        jp pe,swapByte
        ret

secondModule
        dw 0

; ShowFormat (the view's): line 22 "SQT   : " and the file's name (../common/name.asm: the module has none); the
; position bar's places: the positions' numbers from 0 (CurrentPosition's), their count PositionCount.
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
        db "SQT   : "

        include "../common/sqt-header.asm"
        include "../common/structure.asm"
        include "../common/sqt-structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/turbo.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
        include "../common/name.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table and the name's buffer past it in its memory
        module sqt
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;SQ-Tracker's periods (player.asm's NotesMake), a page's start (channelOut)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
other                           ;TurboSound's other module's variables (swapModules)
        ds swapSize
Bounce                          ;a file in the pages: the pair's tail, its second module moved (../common/move.asm)
        ds #100
        endmodule
        assert low sqt.Bars == 0 && low sqt.NoteTable == 0

Size            equ sqt.Bounce+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYSQT",plugin.At,CodeEnd-plugin.At
