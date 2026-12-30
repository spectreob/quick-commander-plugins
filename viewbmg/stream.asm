; SPDX-License-Identifier: MIT (see LICENSE)
;
; BMP rows to the same colour pairs as PNG. RAM page 0 is restored before every QC call.
        module stream
        define BmpPrepareOwn
PageLine        equ 4
PageKeep        equ 5
PagesNeeded     equ 6
Window          equ #C000
StackRoom       equ bmg.StackRoom
Image           equ bmg.Image
WorkSize        equ #3900
WorkChanged     equ #3200
Weights         equ #3200
Quarters        equ #3500
PairLevels      equ #3600
GmxMode         equ bmg.GmxMode
GmxScrollLow    equ bmg.GmxScrollLow
GmxScrollHigh   equ bmg.GmxScrollHigh
GmxShown        equ bmg.GmxShown
PagePort        equ #7FFD
PagePortRam0    equ #1FFD
PagePortHigh    equ #DFFD
PixelPlane      equ #39
ColourPlane     equ #79
Pitch           equ bmg.Pitch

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
        call MemoryIn
        xor a
        call WorkPage
        call BmpHead
        push af
        call MemoryBack
        pop af
        ret

; MemoryIn: QC's part of page 0 to PageKeep, the plugin's from PageLine. MemoryBack: the other way round, QC's paging
MemoryIn
        di
        ld a,PageKeep
        call WorkPage
        ld hl,0
        ld de,Window
        ld bc,WorkSize
        call FastMove
        ld a,PageLine
        call WorkPage
        ld hl,Window
        ld de,0
        ld bc,WorkSize
        jp FastMove
MemoryBack
        ld a,PageLine
        call WorkPage
        ld hl,0
        ld de,Window
        ld bc,WorkChanged
        call FastMove
        ld a,PageKeep
        call WorkPage
        ld hl,Window
        ld de,0
        ld bc,WorkSize
        call FastMove
        xor a
        call plugin.PageIn      ;RAM page 0 out too
        ld iy,#5C3A
        ei
        ret

; WorkPage: the work page A at #C000, RAM page 0 at #0000. Keeps BC, DE, HL, IX, IY
WorkPage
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

        include "../common/bmp-stream.asm"
        include "../common/gmx-pairs.asm"
        module slideshow
Start           equ bmg.slideshow.Start
Toggle          equ bmg.slideshow.Toggle
RawKey          equ bmg.slideshow.RawKey
Expired         equ bmg.slideshow.Expired
ExitKey         equ bmg.slideshow.ExitKey
        endmodule

BmpRow          equ #0000
BmpRowMost      equ #2000
PicturePalette  equ #2000
PictureTaps     equ #2300
PictureLine     equ #2600
Pixels          equ (Image+255)&#FF00
Attributes      equ Pixels+256
        assert PictureLine+ScreenWide*3 < WorkChanged
        assert Attributes+Pitch+StackRoom <= plugin.At+bmg.Size
        endmodule
