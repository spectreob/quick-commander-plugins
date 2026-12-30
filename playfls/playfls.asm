; SPDX-License-Identifier: MIT (see LICENSE)
;
; FLS, a QC plugin playing Flash Tracker's modules (.fls): the player player.asm, the view ../common/ (as STC's). The
; module is the file's start, at #C000; its pointers are its compiled place's (zxart's Voxon's #C000, Ay_Emul's saved
; ones 0): the place found by the module's own shape (Start's search) and the pointers moved to #C000; none found, or
; no positions: QC's file (plugin.ReasonNotMine). Line 22 shows the format and the file's long name (plugin.ValLongName; none: its 8.3
; name, the block's), line 23 the modes alone (Flash Tracker keeps no name nor author).
;
; Build: just build in the plugins' folder, or sjasmplus playfls/playfls.asm (writes the file FLS).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

PatternsMost    equ 64          ;the search's: 6+6*64+15*2 bytes of pointers before the samples' table, 210 words

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module fls

; Start: the module's compiled place (moduleBase) by its shape: the ornaments' table past the header (6 bytes) and the
; patterns' (6 bytes each, at least one), so each count of patterns tells a base; the first that fits: the first
; sample's rows 32 bytes past the last ornament's (no ornaments: not checked), in the file, and the first pattern's
; channel A in the file past the positions' end (a 0 before it). Its pointers then moved to #C000 (Module): the
; header's, the patterns', the ornaments' and the samples' (each sample's third and fourth bytes).
Start
        assert Start == plugin.Entry
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,lengthWindow
        ld a,h
        cp high #4000
        jr c,lengthTaken
lengthWindow
        ld hl,#4000             ;the window's 16K at most
lengthTaken
        dec hl
        ld (fileLast),hl
        ld hl,(Module+HeaderSamples)
        ld de,(Module+HeaderOrnaments)
        or a
        sbc hl,de               ;the ornaments' table: 2 bytes each, 15 at most
        ld a,h
        or a
        jp nz,notMine
        ld a,l
        cp 15*2+1
        jp nc,notMine
        rrca
        jp c,notMine
        ld (ornamentBytes),hl
        ld hl,(Module+HeaderPositions)
        ld de,(Module+HeaderSamples)
        sbc hl,de               ;the samples' table: 4 bytes each, 1 to 16 (CF 0 from the RRCA's NC)
        ld a,h
        or a
        jp nz,notMine
        ld a,l
        cp 16*4+1
        jp nc,notMine
        or a
        jp z,notMine
        and 3
        jp nz,notMine
        ld (sampleBytes),hl
        ld bc,6+6               ;the ornaments' table's place with one pattern
search
        ld hl,(Module+HeaderOrnaments)
        or a
        sbc hl,bc
        ld (moduleBase),hl
        ld hl,Module+HeaderPatterns
        call placeOf            ;the first pattern's channel A
        jr c,searchNext
        ld a,d
        or e
        jr z,searchNext
        ld hl,Module-1
        add hl,de
        ld a,(hl)
        or a                    ;the positions' end before it
        jr nz,searchNext
        ld hl,(Module+HeaderSamples)
        ld de,(moduleBase)
        or a
        sbc hl,de
        ld de,Module+2
        add hl,de
        call placeOf            ;the first sample's rows
        jr c,searchNext
        ld hl,(ornamentBytes)
        ld a,l
        or a
        jr z,found              ;no ornaments
        push de
        add hl,bc
        ld de,Module-2
        add hl,de
        call placeOf            ;the last ornament's notes
        pop hl
        jr c,searchNext
        or a
        sbc hl,de               ;the first sample's rows less them: 32
        ld a,h
        or a
        jr nz,searchNext
        ld a,l
        cp 32
        jr z,found
searchNext
        ld hl,6
        add hl,bc
        ld b,h
        ld c,l
        ld de,6+6*PatternsMost+1
        or a
        sbc hl,de
        jr c,search
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
found
        ld hl,Module            ;the pointers moved by Module less base
        ld de,(moduleBase)
        or a
        sbc hl,de
        ex de,hl                ;DE: the move
        ld hl,(Module+HeaderPositions)
        add hl,de
        inc hl                  ;past the delay
        ld a,(hl)
        or a
        jr z,notMine            ;no positions (the player would take the patterns' bytes for them; the window as given)
        ld hl,(ornamentBytes)
        add hl,bc
        srl h
        rr l
        ld b,l                  ;the words before the samples' table (210 at most)
        ld hl,Module
movePointer
        call pointerMoved
        inc hl
        djnz movePointer
        ld a,(sampleBytes)
        rrca
        rrca
        ld b,a
moveSample
        inc hl
        inc hl
        call pointerMoved
        inc hl
        djnz moveSample
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View

; placeOf: DE the word at HL less base (its place in the file), CF if past the file (fileLast). Spoils AF, HL.
placeOf
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld de,(moduleBase)
        or a
        sbc hl,de
        ex de,hl
        ld hl,(fileLast)
        or a
        sbc hl,de               ;(a word below the base goes high: past the file)
        ret
; pointerMoved: the word at HL plus DE, HL at its high byte.
pointerMoved
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        ret

moduleBase
        dw 0
fileLast                        ;the file's last byte's place (16K at most: the window's)
        dw 0
ornamentBytes
        dw 0
sampleBytes
        dw 0

; ShowFormat (the view's): line 22 "FLS   : " and the file's name (../common/name.asm); the position bar's places:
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
        db "FLS   : "
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars and the name's buffer past it in its memory alone
        module fls
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Sound Tracker's periods (../common/stnotes.asm's NotesMake), in a page (the analyzer's search)
        ds 96*2
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low fls.Bars == 0

Size            equ fls.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYFLS",plugin.At,CodeEnd-plugin.At
