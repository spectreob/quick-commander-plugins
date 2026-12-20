; SPDX-License-Identifier: MIT (see LICENSE)
;
; Screen and font viewer. The supported lengths use the same layouts as QC's Picture viewer; a ULAplus screen (6976:
; 6912 and its palette) is shown as the screen alone. Timex hi-res is reduced to 256x192.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module scr

Screen          equ #4000
Pixels          equ #1800
Attributes      equ Screen+Pixels
AttrSize        equ #300
ScreenSize      equ Pixels+AttrSize
File            equ #C000
Font96          equ 96*8
Font256         equ 256*8
Memory48        equ #C000       ;the file is the 48K RAM, starting with the screen
UlaPlusPalette  equ 64          ;a ULAplus screen's palette past its 6912 bytes
WhiteOnBlack    equ #07
BlackOnWhite    equ #38
StackRoom       equ 64

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,notMine
        ld a,(ix+plugin.BlockLength)
        cp 1
        jr z,timex
        cp UlaPlusPalette
        jr nz,lengthWhole
        ld a,(ix+plugin.BlockLength+1)
        cp high ScreenSize      ;ULAplus's: a screen and its palette, shown without it
        jp z,screen
        jr notMine
lengthWhole
        or a
        jr nz,notMine
        ld a,(ix+plugin.BlockLength+1)
        cp high Font96
        jp z,font
        cp high Font256
        jp z,font
        cp high Pixels
        jp z,screen
        cp high ScreenSize
        jp z,screen
        cp high Memory48
        jp z,screen
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

timex
        ld a,(ix+plugin.BlockLength+1)
        cp high (2*Pixels+1)
        jr nz,notMine
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "S"
        jr nz,notMine
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jr nz,notMine
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "R"
        jr nz,notMine
        call timexPixels
        ld a,1
        ld (hiRes),a
        ld a,high ScreenSize
        jr screen

; A byte from each bank supplies eight consecutive high-resolution pixels.
; Retain the ink if either pixel of a pair is set.
timexPixels
        ld hl,File
        ld de,File+Pixels
timexByte
        push hl
        ld a,(hl)
        call halfByte
        rlca
        rlca
        rlca
        rlca
        ld c,a
        ld a,(de)
        call halfByte
        or c
        pop hl
        ld (hl),a
        inc hl
        inc de
        ld a,h
        cp high (File+Pixels)
        jr c,timexByte
        ld a,(de)
        rrca
        rrca
        rrca
        and 7
        ld c,a
        xor 7
        rlca
        rlca
        rlca
        or c
        or #40
        ld (hl),a
        ld de,File+Pixels+1
        ld bc,AttrSize-1
        ldir
        ret

halfByte
        ld l,a
        ld h,high pairs
        ld a,(hl)
        ret

screen
        ld (lengthHigh),a
        xor a
        ld (colour),a
        call picture
        jr startWait

font
        push af
        ld a,WhiteOnBlack
        call fillAttributes
        ld hl,Screen
        ld de,Screen+1
        ld bc,Pixels-1
        ld (hl),0
        ldir
        pop af
        ld hl,File
        ld de,#4860             ;row 11, column 0 (96 characters)
        cp high Font96
        jr z,charLine
        push hl
        ld de,Screen
        ld bc,Font256
        ldir                    ;the raw bytes of the 256-character font at the top
        pop hl
        ld de,#5000             ;its glyphs start on row 16
charLine
        push af
        ld c,32
character
        ld b,8
        push de
charByte
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz charByte
        pop de
        inc e
        dec c
        jr nz,character
        pop af
        dec a
        jr nz,charLine
        xor a
        ld (lengthHigh),a      ;fonts only use the exit and slideshow keys

startWait
        xor a
        ld (lHeld),a
        call slideshow.Start
icon
        call slideshow.Once
        call nz,swapIcon
frame
        ei
waitKey
        halt
        ld a,#BF               ;the keyboard row with L
        in a,(#FE)
        bit 1,a
        jr z,held
        xor a
        ld (lHeld),a
held
        ld a,plugin.FnKey
        call plugin.Call
        jr z,idle
        cp "l"
        jr nz,key
        ld a,(lHeld)
        or a
        jr nz,idle
        inc a
        ld (lHeld),a
        call slideshow.Once
        call nz,swapIcon
        call slideshow.Toggle
        jr icon
idle
        call slideshow.Expired
        jr nc,frame
        ld a,13
key
        push af
        call slideshow.Once
        call nz,swapIcon
        pop af
        ld hl,lengthHigh
        inc (hl)
        dec (hl)
        jr z,done              ;a font has no alternate colours
        cp " "
        jr z,nextColour
        cp "a"
        jr z,nextColour
        cp plugin.KeyMouse|plugin.MouseLeft
        jr nz,done
nextColour
        ld a,(colour)
        inc a
        cp 3
        jr c,newColour
        ld a,(lengthHigh)
        cp high Pixels
        ld a,0
        jr nz,newColour
        inc a                   ;pixels only: the file's colours are already white on black
newColour
        ld (colour),a
        call picture
        jr icon
done
        jp slideshow.ExitKey

picture
        call drawScreen
        ld a,(hiRes)
        or a
        ret z
        ld h,high Screen
        jp ApproxSign

drawScreen
        ld hl,File
        ld de,Screen
        ld bc,ScreenSize
        ld a,(lengthHigh)
        cp high Pixels
        jr nz,copyScreen
        ld b,high Pixels
copyScreen
        ldir
        ld a,(colour)
        dec a
        ld a,BlackOnWhite
        jr z,fillAttributes
        ld a,WhiteOnBlack
        jp m,ownColours
fillAttributes
        ld hl,Attributes
        ld de,Attributes+1
        ld bc,AttrSize-1
        ld (hl),a
        ldir
        ret
ownColours
        ld a,(lengthHigh)
        cp high Pixels
        ret nz
        ld a,WhiteOnBlack
        jr fillAttributes
swapIcon
        ld de,slidecell.Main
        ld hl,slideBuffer
        jp slidecell.Swap

lengthHigh      db 0
colour          db 0
lHeld           db 0
hiRes           db 0
        include "../common/slideshow.asm"
slideBuffer
        slideGlyph
        include "../common/approx.asm"
        align 256
pairs
        dup 256,k
        db (((k|(k>>1))&#40)>>3)|(((k|(k>>1))&#10)>>2)|(((k|(k>>1))&4)>>1)|((k|(k>>1))&1)
        edup
Image
Size            equ Image-plugin.At+StackRoom
        savebin "VIEWSCR",plugin.At,Image-plugin.At
        endmodule
