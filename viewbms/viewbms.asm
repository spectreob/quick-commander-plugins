; SPDX-License-Identifier: MIT (see LICENSE)
;
; BMP viewer for TS-Conf: 4, 8 and 24 bits, read in parts and shrunk to 320x200 in 240 colours.
; A 4-bit picture that fits 320x240 is shown in its own 16 colours on the least screen it fits.
;
; Build: just build in the plugins' folder, or sjasmplus viewbms/viewbms.asm (writes the file VIEWBMS).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bms

Window          equ #C000       ;the file's first 16K
StackRoom       equ 192
VConfig         equ #00AF       ;bits 7-6 the size, bit 4 no tiles and sprites, bits 1-0 the mode (1: 16 colours)
VPage           equ #01AF       ;the screen's first page
GXOffset        equ #02AF       ;#02AF-#05AF: the screen's X and Y offsets
PalSel          equ #07AF       ;bits 3-0: the palette's 16 colours of the 16-colour mode and of the Spectrum's
Page3           equ #13AF       ;the page at #C000
FMaps           equ #15AF       ;bit 4 on: the palette in the 4K at bits 3-0 (writes only)
Plane           equ #F0         ;the screen's pages #F0-#F3: a line 256 bytes, 64 lines a page
Modes           equ #11         ;16 colours, no tiles and sprites; 256x192 (#11), 320x200 (#51), 320x240 (#91)

headerFlags     equ plugin.FlagCovers|plugin.FlagTurbo
        org plugin.At
        pluginHeader Size,plugin.KindView,headerFlags,plugin.MachineTsVideo|plugin.MachineDirectPaging,0,5
Start
        assert Start == plugin.Entry
        ld a,(Window+28)
        cp 4
        jp nz,stream.PictureView
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,stream.PictureView
        ld hl,(Window+18)
        ld de,320+1
        or a
        sbc hl,de
        jp nc,stream.PictureView
        ld hl,(Window+22)
        ld de,240+1
        or a
        sbc hl,de
        jp nc,stream.PictureView
        jp BmpLegacyStart

; Prepare chooses the least screen the picture fits. NC.
Prepare
        ld hl,sizes
size
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (ScreenWidth),de
        ld a,(hl)
        inc hl
        ld (ScreenHeight),a
        ld a,(hl)
        inc hl
        ld (mode),a
        cp Modes+#80
        ret z                   ;(NC: CP's) the largest
        push hl
        ld hl,(BmpWidth)
        scf
        sbc hl,de
        jr nc,larger
        ld a,(ScreenHeight)
        ld e,a
        ld d,0
        ld hl,(BmpHeight)
        scf
        sbc hl,de
larger
        pop hl
        jr nc,size
        xor a
        ret
sizes
        dw 256
        db 192,Modes
        dw 320
        db 200,Modes+#40
        dw 320
        db 240,Modes+#80

; Show puts the picture on the screen, then the palette, and shows them.
Show
        call BmpLines           ;(the file's window at #C000)
        ld bc,FMaps
        ld a,#10|(Window>>12)
        out (c),a
        ld hl,BmpPalette
        ld de,Window            ;the palette's colours: a word each, red bits 14-10, green 9-5, blue 4-0
colour
        ld a,(hl)
        call level
        ld c,a
        inc hl
        ld a,(hl)
        call level
        ld b,a
        inc hl
        ld a,(hl)
        call level
        inc hl
        inc hl
        add a,a
        add a,a
        push af
        ld a,b
        rrca
        rrca
        rrca                    ;green's bits 4-3 in bits 1-0, its bits 2-0 in bits 7-5
        ld b,a
        and #E0
        or c
        ld (de),a
        inc e
        ld a,b
        and 3
        pop bc
        or b
        ld (de),a
        inc e
        ld a,(BmpColours)       ;the file's colours alone: CRAM's others as they were
        add a,a
        cp e
        jr nz,colour
        ld bc,FMaps
        xor a
        out (c),a
        ld b,high GXOffset      ;the offsets 0
        out (c),a
        inc b
        out (c),a
        inc b
        out (c),a
        inc b
        out (c),a
        ld b,high PalSel
        out (c),a
        ld b,high VPage
        ld a,Plane
        out (c),a
        ld b,high VConfig
        ld a,(mode)
        out (c),a
        ret

; level: A's 0..255 to the palette's 0..24 (24 the brightest of TS-Conf's 5 bits). Spoils F.
level
        push bc
        srl a
        srl a
        ld c,a
        add a,a
        add a,c
        add a,4
        rrca
        rrca
        rrca
        and 31
        pop bc
        ret

Hide
        ld bc,VConfig
        xor a
        out (c),a
        ld b,high VPage
        ld a,5
        out (c),a
        ld b,high PalSel
        ld a,#0F
        out (c),a
        ret

; LineOut puts Line on the screen's line A. Spoils AF, BC, DE, HL.
LineOut
        ld e,a
        rlca
        rlca
        and 3
        add a,Plane
        ld bc,Page3
        out (c),a
        ld a,e
        and 63
        add a,high Window
        ld d,a
        ld e,0
        ld hl,Line
        ld bc,LineSize
        ldir
        ret

        include "../common/bmp.asm"
        include "../common/bmp-legacy.asm"
ScreenWidth     dw 0
ScreenHeight    dw 0
mode            db 0
        include "stream.asm"
Image
Line            equ (Image+255)&#FF00
Size            equ stream.ResultEnd+StackRoom-plugin.At
        assert Size <= 8960

        savebin "VIEWBMS",plugin.At,Image-plugin.At
        endmodule
