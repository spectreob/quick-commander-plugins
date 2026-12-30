; SPDX-License-Identifier: MIT (see LICENSE)
;
; Gigascreen viewer, a QC plugin for 13824-byte files (.img).
;
; A gigascreen picture is two ordinary screens of 6912 bytes. Shown in turn, one each frame, they blend into colours the
; Spectrum can't show at once. The first screen goes to the main screen, the second to page 7; then the plugin flips the
; screens right after each interrupt. On a Spectrum with one screen, Space switches between the two pictures.
; L switches the slideshow on or off. Enter, 0 and the slideshow advance to the next file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewgiga/viewgiga.asm (writes the file 13824).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/picture-mouse.inc"
        module giga

Screen          equ #4000
ScreenSize      equ 6912
File            equ #C000       ;the picture: the first screen, then the second
StackRoom       equ 64          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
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
        jp nz,notMine
        ; LCE happens to have the size of two SCRs, but lays out its data differently.
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "L"
        jr nz,render
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jr nz,render
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "E"
        jp z,notMine
render
        call SingleSpectrum
        jr c,renderDual
        jr nz,renderDual
        ld a,1
        ld (single),a
        call drawSingle
        jr ready
renderDual
        ld hl,File+ScreenSize+picture.Pixels
        ld de,secondAttributes
        ld bc,picture.AttributeBytes
        ldir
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
ready
        call slideshow.Start
        call picture.FindMouse
        call slideshow.Once
        call nz,swapIcons
        ld e,0                  ;the screen shown
waitIn
        call slideshow.WaitPageIn
frame
        ei
        halt
        ld a,(single)
        or a
        jr nz,frameKey
        ld a,e
        xor 1
        ld e,a
        add a,plugin.FnScreenMain ;FnScreenSecond for 1 (Call keeps DE)
        call plugin.Call
frameKey
        call slideshow.RawKey
        jr z,noKey
        call slideshow.WaitPageOut
        cp " "
        jr z,switchSingle
        cp "l"
        jr nz,leaveKey
        push de
        call slideshow.Toggle
        call swapIcons
        pop de
        jr waitIn
switchSingle
        ld a,(single)
        or a
        jr z,leaveSpace
        call slideshow.Once
        call nz,swapIcons
        ld a,(phase)
        xor 1
        ld (phase),a
        call drawSingle
        call slideshow.Once
        call nz,swapIcons
        jr waitIn
leaveSpace
        ld a," "
        jr leaveKey
noKey
        call picture.MouseKey
        jr z,timed
        call picture.Left
        jr nz,leaveMouse
        call slideshow.WaitPageOut
        push de
        call slideshow.Once
        call nz,swapIcons
        call changeColours
        call slideshow.Once
        call nz,swapIcons
        pop de
        jr waitIn
timed
        call slideshow.Expired
        jr nc,waitIn
        ld a,13                 ;same as Enter
leaveKey
        call mainScreen
        jp slideshow.ExitKey
leaveMouse
        call mainScreen
        jp picture.EndClick
mainScreen
        push af
        ld a,plugin.FnScreenMain
        call plugin.Call
        pop af
        ret
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

drawSingle
        call singleSource
        ld de,Screen
        ld bc,picture.Pixels
        ldir
        jp picture.Apply

singleSource
        ld hl,File
        ld a,(phase)
        or a
        ret z
        ld hl,File+ScreenSize
        ret

swapIcons
        ld de,slidecell.Main
        ld hl,originalMain
        call slidecell.Swap
        ld a,(single)
        or a
        ret nz
        ld a,plugin.FnPage7
        call plugin.Call
        ld de,slidecell.Second
        ld hl,originalSecond
        call slidecell.Swap
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call

changeColours
        call picture.NextColour
        ld a,(single)
        or a
        jr z,coloursDual
        call singleSource
        ld de,picture.Pixels
        add hl,de
        ld de,Screen+picture.Pixels
        jp picture.Apply
coloursDual
        ld hl,File+picture.Pixels
        ld de,Screen+picture.Pixels
        call picture.Apply
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,secondAttributes
        ld de,File+picture.Pixels
        call picture.Apply
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call

single          db 0
phase           db 0
        define SLIDESHOW_SPACE 1
        include "../common/slideshow.asm"
        include "../common/single-screen.asm"
        include "../common/picture-controls.asm"
originalMain
        slideGlyph
originalSecond
        slideGlyph
Image
secondAttributes equ Image
Size            equ secondAttributes+picture.AttributeBytes-plugin.At+StackRoom

        savebin "VIEWGIGA",plugin.At,Image-plugin.At
        endmodule
