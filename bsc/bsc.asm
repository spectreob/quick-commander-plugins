; SPDX-License-Identifier: MIT (see LICENSE)
;
; .bsc viewer with the border, a QC plugin for 11136-byte files.
;
; A .bsc is a screen with a picture of the border around it. The plugin shows the screen, paints the border in its most
; common colour while it builds code that draws the border picture cell by cell (border.asm), then runs that code every
; frame until a key or the slideshow advances (show.asm). L switches the slideshow on or off. If the machine's timing is
; unknown, the border stays in one colour and a small "approximately equal" sign appears in the bottom right corner; the
; same sign shows when a picture has more colour changes than the code can make in time.
;
; Memory, 8960 bytes from #8000:
;
;   #8000   the header, a JP to main, show.asm, then runCode: the frame code is moved here over main and the
;           generator, which are not needed any more
;   #9F00   the generator's variables
;   #A000   the IM 2 table (257 bytes), the timing, the handler at #A1A1
;   #A1A4   the stack, up to #A2FF
;
; Build: just build in the plugins' folder, or sjasmplus bsc/bsc.asm (writes the file 11136).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bsc

Screen          equ #4000
ScreenSize      equ 6912
Attributes      equ #5800
AttributesSize  equ 768
Line23          equ #50E0       ;the bottom character line
Columns         equ 32
ULA             equ #FE
ModelByte       equ #0B53       ;a byte of the BASIC 48 ROM, bit 0 clear on the +2A/+3

opNop           equ #00
opLdB           equ #06         ;LD B,n
opJr            equ #18
opJrNz          equ #20
opDecL          equ #2D         ;DEC L, DEC LX after #DD
opLdLN          equ #2E         ;LD L,n, LD LX,n after #DD
opRet           equ #C9
opRetC          equ #D8
opJp            equ #C3
opCall          equ #CD
opDd            equ #DD         ;the IX prefix
opEd            equ #ED         ;the prefix of OUT (C),r

Window          equ #C000       ;the file
borderScreenSize equ ScreenSize+4224 ;11136: the screen, then the border picture
Size            equ #A300-plugin.At
Table           equ plugin.At+Size-#300
StackRoom       equ plugin.At+Size-((high Table+1)*#101+3)
        assert low Table == 0 && StackRoom >= 256

        org plugin.At
        pluginHeaderCovers Size
Start
        assert Start == plugin.Entry
        jp main
        include "show.asm"

main
        ld a,(ix+plugin.BlockLength+2) ;its length alone (11136: a link of an extension may send another file)
        or a
        jr nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,-11136
        add hl,de
        ld a,h
        or l
        jr nz,notMine
        ld hl,Window
        ld de,Screen
        ld bc,ScreenSize
        ldir
        call borderColour
        call makeBorder
        jr c,mainPlain          ;unknown timing
        ld hl,(inexact)
        ld a,h
        or l
        call nz,borderSign      ;some changes didn't make it
        jp ShowBorder
mainPlain
        call borderSign
        jp WaitKey
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; borderColour paints the border in the colour most of the border picture's 8448 cells have. The counts use the
; generator's variables, which are free until makeBorder. Spoils AF, BC, DE, HL.
borderCounts    equ colourRegs  ;8 words
        assert low borderCounts == 0
borderColour
        ld hl,borderCounts+8*2
clearBorderCounts
        dec l
        ld (hl),0
        jr nz,clearBorderCounts
        ld de,Window+borderScreenSize-1 ;the picture's bytes from the last one down
countBorderCells
        ld a,(de)
        call countBorderCell    ;bits 0-2
        ld a,(de)
        rrca
        rrca
        rrca
        call countBorderCell    ;bits 3-5
        dec de
        ld a,d
        cp high (Window+ScreenSize-1)
        jr nz,countBorderCells
        ld de,0                 ;D: the most common colour so far, E: the colour counted
        ld l,e                  ;HL = borderCounts
        ld b,d                  ;BC: its count
        ld c,e
findMostColour
        ld a,(hl)
        inc l
        push hl
        ld h,(hl)
        ld l,a
        or a
        sbc hl,bc
        jr c,fewerCells
        add hl,bc
        ld b,h
        ld c,l
        ld d,e
fewerCells
        pop hl
        inc l
        inc e
        bit 3,e
        jr z,findMostColour
        ld a,d
        ld (exitColour),a
        out (ULA),a
        ret
countBorderCell                 ;A: a cell's colour in bits 0-2, H = high borderCounts
        and 7
        add a,a
        ld l,a
        inc (hl)
        ret nz
        inc l
        inc (hl)
        ret

; borderSign puts the "approximately equal" sign in the screen's bottom right corner, white on black, so that the
; viewer knows the border isn't exactly as the picture has it. Spoils AF, B, DE, HL.
borderSign
        ld hl,signPixels
        ld de,Line23+Columns-1
        ld b,8
signLine
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz signLine
        ld a,#47                ;bright white on black
        ld (Attributes+AttributesSize-1),a
        ret
signPixels
        db %00000000
        db %00110010
        db %01001100
        db %00000000
        db %00110010
        db %01001100
        db %00000000
        db %00000000

        include "border.asm"
Image
        assert Image <= colourRegs

        savebin "11136",plugin.At,Image-plugin.At
        endmodule
