; SPDX-License-Identifier: MIT (see LICENSE)
;
; BMP rows to the same 240-colour screen as PNG.
        module stream
Plane           equ bms.Plane
Page3           equ bms.Page3
Window          equ bms.Window
FMaps           equ bms.FMaps
GXOffset        equ bms.GXOffset
VPage           equ bms.VPage
VConfig         equ bms.VConfig
StackRoom       equ bms.StackRoom
Image           equ bms.Image

Page1           equ #11AF
PageWork        equ 4
PagesNeeded     equ 5
        define BmpPrepareOwn
Prepare
        ld hl,RomRam
        ld a,plugin.ValRomRam
        call plugin.Get
        ret c
        jp BmpHead

PlanePages      equ 7
ScreenMode      equ #52
Reds            equ 6
Greens          equ 8
Blues           equ 5
Brightest       equ 24

MemoryIn
        di
        ld a,(RomRam+plugin.RomRamPages+PageWork)
        ld bc,Page1
        out (c),a
        ret
MemoryBack
        ld a,5
        ld bc,Page1
        out (c),a
        ld iy,#5C3A
        ei
        ret
WorkPage
        push hl
        push bc
        add a,low (RomRam+plugin.RomRamPages)
        ld l,a
        adc a,high (RomRam+plugin.RomRamPages)
        sub l
        ld h,a
        ld a,(hl)
        ld bc,Page3
        out (c),a
        pop bc
        pop hl
        ret

RomRam          ds plugin.RomRamSize
        assert $ <= #A300
        include "../common/bmp-stream.asm"
        include "../common/ts240.asm"
        module slideshow
Start           equ bms.slideshow.Start
Toggle          equ bms.slideshow.Toggle
RawKey          equ bms.slideshow.RawKey
Expired         equ bms.slideshow.Expired
ExitKey         equ bms.slideshow.ExitKey
        endmodule

Levels          equ (Image+255)&#FF00
PictureLine     equ Levels+3*256
PicturePalette  equ (PictureLine+ScreenWide*3+255)&#FF00
PictureTaps     equ PicturePalette+3*256
ResultEnd       equ PictureTaps+ScreenWide*2
BmpRow          equ #4000
BmpRowMost      equ #3F00
        assert BmpRowMost >= 640*3
        endmodule
