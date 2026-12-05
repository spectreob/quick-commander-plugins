; SPDX-License-Identifier: MIT (see LICENSE)
;
; Gigascreen viewer, a QC plugin for 13824-byte files (.img).
;
; A gigascreen picture is two ordinary screens of 6912 bytes. Shown in turn, one each frame, they blend into colours the
; Spectrum can't show at once. The first screen goes to the main screen, the second to page 7; then the plugin flips the
; screens right after each interrupt. L switches the slideshow on or off. Enter, 0 and the slideshow advance to the
; next file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus giga/giga.asm (writes the file 13824).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module giga

Screen          equ #4000
ScreenSize      equ 6912
File            equ #C000       ;the picture: the first screen, then the second
StackRoom       equ 64          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeaderCovers Size
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;its length alone (13824: a link of an extension may send another file)
        or a
        jp nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,-13824
        add hl,de
        ld a,h
        or l
        jr nz,notMine
        ld hl,File+ScreenSize   ;page 7 replaces the file at #C000, so the second screen goes there through the main
        ld de,Screen            ;screen
        ld bc,ScreenSize
        ldir
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,Screen
        ld de,File
        ld bc,ScreenSize
        ldir
        ld l,0                  ;the file's page
        ld a,plugin.FnPage
        call plugin.Call
        ld hl,File
        ld de,Screen
        ld bc,ScreenSize
        ldir
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcons
        ld e,0                  ;the screen shown
frame
        ei
        halt
        ld a,e
        xor 1
        ld e,a
        add a,plugin.FnScreenMain ;FnScreenSecond for 1 (Call keeps DE)
        call plugin.Call
        call slideshow.RawKey
        jr z,noKey
        cp "l"
        jr nz,leaveKey
        push de
        call slideshow.Toggle
        call swapIcons
        pop de
        jr frame
noKey
        call slideshow.Expired
        jr nc,frame
        ld a,13                 ;same as Enter
leaveKey
        push af
        ld a,plugin.FnScreenMain
        call plugin.Call        ;the main screen back
        pop af
        jp slideshow.ExitKey
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

swapIcons
        ld de,slidecell.Main
        ld hl,originalMain
        call slidecell.Swap
        ld a,plugin.FnPage7
        call plugin.Call
        ld de,slidecell.Second
        ld hl,originalSecond
        call slidecell.Swap
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call

        include "../common/slideshow.asm"
originalMain
        slideGlyph
originalSecond
        slideGlyph
Image
Size            equ Image-plugin.At+StackRoom

        savebin "13824",plugin.At,Image-plugin.At
        endmodule
