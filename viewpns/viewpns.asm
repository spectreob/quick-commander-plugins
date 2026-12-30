; SPDX-License-Identifier: MIT (see LICENSE)
;
; PNG viewer for TS-Conf: the screen of 320x200 in 256 colours. The picture is made smaller to the screen and shown
; from the top down while it is unpacked (common/png.asm, common/png-view.asm).
;
; The colours: the palette is the same for every picture, 240 colours of 6 levels of red, 8 of green and 5 of blue, the
; shades between them by a pattern of 4x4 pixels. The palette's last 16 are the Spectrum's, untouched.
;
; The memory while the picture is unpacked, the interrupts off:
;   #4000   the page PageWork: the row, the tables, the input's buffer (below); QC's system page is back for each call
;           of QC (MemoryBack)
;   #8000   the plugin
;   #C000   the ring's page, the file's or the screen's
;
; Build: just build in the plugins' folder, or sjasmplus viewpns/viewpns.asm (writes the file VIEWPNS).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module pns

StackRoom       equ 192
PngInPages      equ 3           ;the work pages: the file's, then
PageWork        equ PngInPages
PngRing         equ PngInPages+1        ;2 of them
PagesNeeded     equ PngRing+2

PngMemory       equ #4000
PngMemorySize   equ #1E00
InflateTables   equ #5E00
InflateInput    equ #6D00
InflateInputEnd equ #7C00
PngLineAt       equ #7C00

VConfig         equ #00AF       ;bits 7-6 the size, bit 4 no tiles and sprites, bits 1-0 the mode
VPage           equ #01AF       ;the screen's first page
GXOffset        equ #02AF       ;#02AF-#05AF: the screen's X and Y offsets
Page1           equ #11AF       ;the page at #4000 (writes only)
Page3           equ #13AF       ;and at #C000
FMaps           equ #15AF       ;bit 4 on: the palette in the 4K at bits 3-0 (writes only)
ScreenMode      equ #52         ;320x200, no tiles and sprites, 256 colours
Plane           equ #F0         ;the screen's pages #F0-#F6: a line 512 bytes, 32 lines a page
PlanePages      equ 7
SystemPage      equ 5           ;at #4000 for QC
Window          equ #C000
Reds            equ 6           ;the levels, the darkest 0
Greens          equ 8
Blues           equ 5
Brightest       equ 24          ;of the palette's 5 bits
Machine         equ plugin.MachineTsVideo|plugin.MachineDirectPaging

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,Machine,0,PagesNeeded
Start
        assert Start == plugin.Entry
        jp PngView
; Prepare: CF not this machine
Prepare
        ld hl,romRam
        ld a,plugin.ValRomRam
        jp plugin.Get

MemoryIn
        di
        ld a,(romRam+plugin.RomRamPages+PageWork)
        ld bc,Page1
        out (c),a
        ret
MemoryBack
        ld a,SystemPage
        ld bc,Page1
        out (c),a
        ld iy,#5C3A
        ei
        ret

; PngPage: the work page A at #C000. Keeps BC, DE, HL, IX, IY
PngPage
        push hl
        push bc
        add a,low (romRam+plugin.RomRamPages)
        ld l,a
        adc a,high (romRam+plugin.RomRamPages)
        sub l
        ld h,a
        ld a,(hl)
        ld bc,Page3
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
FastMove        equ PngMove
PngLine         equ DrawLine

        include "../common/ts240.asm"

romRam          ds plugin.RomRamSize
        assert $ <= #A300       ;ValRomRam's record

        include "../common/slideshow.asm"
        include "../common/png.asm"
        include "../common/png-view.asm"
Image
Levels          equ (Image+255)&#FF00   ;3 pages
Size            equ Levels+3*256+StackRoom-plugin.At
 display "size ",/d,Size,", file ",/d,Image-plugin.At
        savebin "VIEWPNS",plugin.At,Image-plugin.At
        endmodule
