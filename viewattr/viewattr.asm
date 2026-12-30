; SPDX-License-Identifier: MIT (see LICENSE)
;
; Attribute screen viewer, a QC plugin for 768-byte files of the extensions 53C and ATR (the link ATR: MENU.INI): the
; file is a screen's 768 attributes alone; the pixels are a checkerboard (#55 on even lines, #AA on odd ones), so each
; cell shows its ink and its paper mixed. L switches the slideshow. Enter, 0 and the slideshow advance to the next file.
; Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewattr/viewattr.asm (writes the file 53C).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module atr

Pixels          equ #4000
Attributes      equ #5800
File            equ #C000       ;the attributes
FileSize        equ 768
StackRoom       equ 64          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;its length alone (768: a link of an extension may send another file)
        or a
        jr nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,-FileSize
        add hl,de
        ld a,h
        or l
        jr nz,notMine
        ld hl,Pixels
checker
        ld a,h                  ;H's bit 0: the line's parity (a cell's lines in H's bits 0..2)
        rrca
        sbc a,a
        xor #55                 ;#55 even, #AA odd
        ld (hl),a
        inc hl
        ld a,h
        cp high Attributes
        jr c,checker
        ld hl,File
        ld de,Attributes
        ld bc,FileSize
        ldir
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcon
waitIn
        call slideshow.WaitPageIn
waitFrame
        ei
        halt
        call slideshow.RawKey
        jr z,noKey
        call slideshow.WaitPageOut
        cp "l"
        jp nz,slideshow.ExitKey
        call slideshow.Toggle
        call swapIcon
        jr waitIn
noKey
        call slideshow.Expired
        jr nc,waitIn
        ld a,13
        jp slideshow.ExitKey
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

swapIcon
        ld de,slidecell.Main
        ld hl,originalCell
        jp slidecell.Swap

        include "../common/slideshow.asm"
originalCell
        slideGlyph
Image
Size            equ Image-plugin.At+StackRoom

        savebin "VIEWATTR",plugin.At,Image-plugin.At
        endmodule
