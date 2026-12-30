; SPDX-License-Identifier: MIT (see LICENSE)
;
; PNG viewer for the Scorpion's GMX: the screen of 640x200 with an attribute a byte, a picture's pixel two of the
; screen's, so 320x200 fill it. The picture is made smaller to the screen and shown from the top down while it is
; unpacked (common/png.asm, common/png-view.asm).
;
; The colours: a byte of the screen has 4 of the picture's pixels in two Spectrum colours. Their mean gives the two
; (pairs.asm): the darker one and one with some channels more. How much of these channels a pixel has tells which of the
; two it takes, by a pattern of 8x4 screen pixels.
;
; The memory while the picture is unpacked, the interrupts off:
;   #0000   RAM page 0: the row, the tables, the input's buffer (below). QC's own bytes there wait in PageKeep and are
;           back for each call of QC (MemoryBack); the plugin's then wait in PageLine
;   #8000   the plugin
;   #C000   the ring's page, the file's, PageLine or the screen's
;
; Build: just build in the plugins' folder, or sjasmplus viewpng/viewpng.asm (writes the file VIEWPNG).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module png

StackRoom       equ 192
PngInPages      equ 3           ;the work pages: the file's, then
PngRing         equ PngInPages  ;2 of them
PageLine        equ PngRing+2
PageKeep        equ PageLine+1
PagesNeeded     equ PageKeep+1

PngMemory       equ #0000
PngMemorySize   equ #1E00
InflateTables   equ #1E00
InflateInput    equ #2D00
InflateInputEnd equ #3200
Weights         equ #3200       ;3 pages: by the byte its part of the colour's light: blue 1/6, green 3/6, red 2/6
Quarters        equ #3500       ;a quarter of the byte
PairLevels      equ #3600       ;3 pages: by a sum of 4 quarters its level's part of the place in pairs
WorkSize        equ #3900
WorkChanged     equ InflateInputEnd     ;the tables after it stay as they are made
        define PngLinePage PageLine
PngLineAt       equ #C000+WorkSize

GmxMode         equ #7EFD       ;bit 3 the GMX graphics, bit 7 turbo, bits 6-4 the Flash bank
GmxScrollLow    equ #7AFD       ;read: the page at #C000 in bits 6-0
GmxScrollHigh   equ #7CFD
GmxShown        equ #88         ;the graphics and turbo
PagePort        equ #7FFD       ;the page's bits 2-0, the BASIC 48 ROM
PagePortRam0    equ #1FFD       ;bit 4: the page's bit 3, bit 0: RAM page 0 at #0000
PagePortHigh    equ #DFFD       ;the page's bits 6-4
PixelPlane      equ #39         ;the screen's pages
ColourPlane     equ #79
Pitch           equ 80          ;a line's bytes on each
Window          equ #C000
Machine         equ plugin.MachineGmxVideo|plugin.MachineDirectPaging

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,Machine,0,PagesNeeded
Start
        assert Start == plugin.Entry
        jp PngView
; Prepare: the pages' numbers on the board. CF 0
Prepare
        ld de,Physical
pageNext
        push de
        ld a,e
        sub low Physical
        call plugin.PageIn
        pop de
        ld bc,GmxScrollLow
        in a,(c)
        and #7F
        ld (de),a
        inc e
        ld a,e
        cp low Physical+PagesNeeded
        jr nz,pageNext
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ld a,h
        and #F0
        ld (Mode),a
        ret

; MemoryIn: QC's part of page 0 to PageKeep, the plugin's from PageLine. MemoryBack: the other way round, QC's paging
MemoryIn
        di
        ld a,PageKeep
        call PngPage
        ld hl,0
        ld de,Window
        ld bc,WorkSize
        call PngMove
        ld a,PageLine
        call PngPage
        ld hl,Window
        ld de,0
        ld bc,WorkSize
        jp PngMove
MemoryBack
        ld a,PageLine
        call PngPage
        ld hl,0
        ld de,Window
        ld bc,WorkChanged
        call PngMove
        ld a,PageKeep
        call PngPage
        ld hl,Window
        ld de,0
        ld bc,WorkSize
        call PngMove
        xor a
        call plugin.PageIn      ;RAM page 0 out too
        ld iy,#5C3A
        ei
        ret

; PngPage: the work page A at #C000, RAM page 0 at #0000. Keeps BC, DE, HL, IX, IY
PngPage
        push hl
        ld h,high Physical
        add a,low Physical
        ld l,a
        ld a,(hl)
        pop hl
; BoardPage: the board's page A
BoardPage
        push hl
        push bc
        ld h,a
        rrca
        rrca
        rrca
        rrca
        and 7
        ld bc,PagePortHigh
        out (c),a
        ld a,h
        and 8
        add a,a
        inc a
        ld b,high PagePortRam0
        out (c),a
        ld a,h
        and 7
        or #10
        ld b,high PagePort
        out (c),a
        pop bc
        pop hl
        ret

PictureLine     equ PngLineAt
PicturePlace    equ PngPlace
PictureOn       equ PngOn
PictureTop      equ PngTop
PictureLeft     equ PngLeft
PictureWide     equ PngWide
ScreenHigh      equ PngScreenHigh
FastMove        equ PngMove
WorkPage        equ PngPage
PngLine         equ DrawLine

        include "../common/gmx-pairs.asm"

        include "../common/slideshow.asm"
        include "../common/png.asm"
        include "../common/png-view.asm"
Image
Pixels          equ (Image+255)&#FF00
Attributes      equ Pixels+256
Size            equ Attributes+Pitch+StackRoom-plugin.At
 display "size ",/d,Size,", file ",/d,Image-plugin.At
        savebin "VIEWPNG",plugin.At,Image-plugin.At
        endmodule
