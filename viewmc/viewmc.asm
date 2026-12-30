; SPDX-License-Identifier: MIT (see LICENSE)
;
; Multicolour 8x1 viewer, a QC plugin for 12288-byte files (the links 12288 and MC: MENU.INI): Multiartist's .mlt, the
; pixels as the screen has them, 6144 bytes, then an attribute for each 8 pixels of each line, 192 lines of 32, top to
; bottom; a .mc (The Viewer's) has its pixels' lines in order, top to bottom, too: put in the screen's order first
; (toScreen); a 12288-byte .scr (Timex's hi-colour) has its attributes as the screen has its pixels: put in the lines'
; order first (toScreenAt).
; A standard screen has one attribute per 8x8 cell. Pick the two colours most used in each cell for ink and
; paper. Treat bright colours separately and black as one colour. Map the other pixels to the closer choice
; by the number of differing blue, red, green and brightness bits, taking the first on a tie. On a Pentagon the 16
; columns where the attributes change most are exact, rewritten for each line as the beam goes
; (../common/multicolour-exact.asm). The "approximately equal" sign in the bottom right corner tells a picture not
; exact everywhere (../common/approx.asm). L switches the slideshow. Enter, 0 and the slideshow advance to the next
; file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewmc/viewmc.asm (writes the file VIEWMC).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/picture-speed.inc"
        module mlt

ScreenAttrs     equ #5800
Pixels          equ #C000       ;the file: the pixels (the screen's #4000 at #C000: H's bit 7 the difference)
Attrs           equ #D800       ;then the lines' attributes, 32 a line
FileSize        equ 12288
StackRoom       equ 64          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;its length alone (12288: a link of an extension may send another file)
        or a
        jp nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,-FileSize
        add hl,de
        ld a,h
        or l
        jp nz,notMine
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "S"
        jr z,timexScr
        cp "M"
        jr nz,screenOrder
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jr nz,screenOrder
        ld a,(ix+plugin.BlockExtension+2)
        cp " "+1
        call c,toScreen         ;.mc: its lines in order
        jr screenOrder
timexScr                        ;.scr: Timex's hi-colour, the attributes as the screen has them: to the lines' order
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jr nz,screenOrder
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "R"
        ld a,high Attrs
        call z,toScreenAt
screenOrder
        call MulticolourTables
        call ExactPrepare
        push af
        call Multicolour
        pop af
        or a
        ld h,#40
        call nz,ApproxSign
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcon
        call ExactSpeed
framesOn
        call ExactOn
        ld hl,waitUnpaged
        ld de,ExactFrame
        jr nz,waitSet           ;the exact display needs its interrupt table in the window
        ld hl,slideshow.WaitPageIn
        ld de,slideshow.WaitPageOut
waitSet
        ld (waitBefore),hl
        ld (waitAfter),de
waitNext
waitBefore equ $+1
        call waitUnpaged
waitFrame
        ei
        halt
waitAfter equ $+1
        call ExactFrame          ;the exact display starts at the same time after HALT
        call slideshow.RawKey
        jr z,noKey
        push af
        call ExactOff
        pop af
        cp "l"
        jp nz,slideshow.ExitKey
        call slideshow.Toggle
        call swapIcon
        jr framesOn
noKey
        call slideshow.Expired
        jr nc,waitNext
        call ExactOff
        ld a,13
        jp slideshow.ExitKey
waitUnpaged
        ret
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; toScreen: a .mc's pixels, their 192 lines in order, to the screen's order in place. In each third (2K) the line k of
; character row c lies at c*256+k*32, the screen's at k*256+c*32: the third's 8x8 lines of 32 bytes turned over the
; diagonal. Spoils AF, BC, DE, HL.
toScreen
        ld a,high Pixels
; toScreenAt turns the 6K from A*256 so (the turn its own inverse: a Timex .scr's attributes to the lines' order).
toScreenAt
        ld c,a
        add a,#18
        ld (thirdsEnd),a
        ld a,c
toThird
        ld (thirdAt),a
        ld c,0                  ;the row c
toRow
        ld b,c                  ;the line k past it
toLine
        inc b
        bit 3,b
        jr nz,toRowNext
        ld a,(thirdAt)
        ld d,a
        add a,c
        ld h,a
        ld a,b
        rrca
        rrca
        rrca
        ld l,a                  ;HL: row c's line k
        ld a,d
        add a,b
        ld d,a
        ld a,c
        rrca
        rrca
        rrca
        ld e,a                  ;DE: row k's line c
        push bc
        ld b,32
toSwap
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz toSwap
        pop bc
        jr toLine
toRowNext
        inc c
        bit 3,c
        jr z,toRow
        ld a,(thirdAt)
        add a,8
thirdsEnd equ $+1
        cp 0
        jr c,toThird
        ret
thirdAt
        db 0

swapIcon
        ld de,slidecell.Main
        ld hl,originalCell
        jp slidecell.Swap

        define SLIDESHOW_LOCAL_FRAMES   ;IM 2 while the frame code runs: no FRAMES
        include "../common/slideshow.asm"
originalCell
        slideGlyph

        include "../common/multicolour.asm"
        include "../common/multicolour-exact.asm"
        include "../common/pentagon-frame.asm"
        include "../common/approx.asm"
        endmodule
CodeEnd
        module mlt
        align 256               ;the tables: past the file's code, in the plugin's memory alone
Inks
        ds 256
Papers
        ds 256
Ones
        ds 256
Counts
        ds 16
        ds #20-16
ExactCounts
        ds 32
ExactCode
        ds ExactCodeSize
        assert Inks+256 == Papers && Papers+256 == Ones && low Counts == 0
        endmodule
DataEnd
Size            equ DataEnd-plugin.At+mlt.StackRoom

        savebin "VIEWMC",plugin.At,CodeEnd-plugin.At
