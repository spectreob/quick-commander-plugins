; SPDX-License-Identifier: MIT (see LICENSE)
;
; Multicolour 8x1 viewer, a QC plugin for 12288-byte files (Multiartist's .mlt: the pixels as the screen has them, 6144
; bytes, then an attribute for each 8 pixels of each line, 192 lines of 32, top to bottom).
; A standard screen has one attribute per 8x8 cell. Pick the two colours most used in each cell for ink and
; paper. Treat bright colours separately and black as one colour. Map the other pixels to the closer choice
; by the number of differing blue, red, green and brightness bits, taking the first on a tie. L switches the
; slideshow. Enter, 0 and the slideshow advance to the next file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus mlt/mlt.asm (writes the file 12288).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module mlt

ScreenAttrs     equ #5800
Pixels          equ #C000       ;the file: the pixels (the screen's #4000 at #C000: H's bit 7 the difference)
Attrs           equ #D800       ;then the lines' attributes, 32 a line
FileSize        equ 12288
StackRoom       equ 64          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeaderCovers Size
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;its length alone (12288: a link of an extension may send another file)
        or a
        jr nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,-FileSize
        add hl,de
        ld a,h
        or l
        jr nz,notMine
        call tables
        ld hl,0                 ;the cell: L its place in the third, H the third (0..2)
cellNext
        push hl
        call cell
        pop hl
        inc l
        jr nz,cellNext
        inc h
        ld a,h
        cp 3
        jr c,cellNext
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcon
waitFrame
        ei
        halt
        call slideshow.RawKey
        jr z,noKey
        cp "l"
        jp nz,slideshow.ExitKey
        call slideshow.Toggle
        call swapIcon
        jr waitFrame
noKey
        call slideshow.Expired
        jr nc,waitFrame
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

; cell shows the cell L of the third H (the screen's order): its colours counted (count), the two most (topTwo), its 8
; lines' pixels to them (each line's ink and paper the nearer of the two) and its attribute. Spoils all but IY.
cell
        ld a,l
        ld (attrPlace),a        ;its attribute: #5800 + H*256 + L
        ld a,h
        add a,high ScreenAttrs
        ld (attrPlace+1),a
        ld a,h                  ;its pixels' first line: #C000 + H*#800 + L
        add a,a
        add a,a
        add a,a
        add a,high Pixels
        ld (pixelsAt+1),a
        ld a,l
        ld (pixelsAt),a
        and 31                  ;its lines' attributes: #D800 + (H*8 + L/32)*256 + L mod 32, 32 apart
        ld (attrsAt),a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        ld e,a
        ld a,h
        add a,a
        add a,a
        add a,a
        add a,e
        add a,high Attrs
        ld (attrsAt+1),a
        ld hl,counts            ;the counts none
        ld b,16
countsClear
        ld (hl),0
        inc hl
        djnz countsClear
        call lines              ;the counts
        defb 0
        ld hl,counts            ;the most: first
        call most
        ld (first),a
        ld e,a
        ld d,0
        ld hl,counts
        add hl,de
        ld (hl),0               ;(its count gone: the next most)
        ld hl,counts
        call most
        ld hl,counts
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        or a
        ld a,(first)
        jr z,secondSet          ;one colour alone: both the first
        ld a,e
secondSet
        ld (second),a
        call lines              ;the pixels to them
        defb 1
        ld a,(first)            ;the attribute: ink the first, paper the second, bright the first's (black's: the
        ld e,a                  ;second's)
        and 7
        ld a,e
        jr nz,brightOf
        ld a,(second)
brightOf
        and 8
        add a,a
        add a,a
        add a,a                 ;bit 6
        ld d,a
        ld a,(second)
        and 7
        add a,a
        add a,a
        add a,a
        or d
        ld d,a
        ld a,e
        and 7
        or d
attrPlace equ $+1
        ld (0),a
        ret

; lines goes through the cell's 8 lines: the byte past its CALL 0, each line's ink's count of pixels and its paper's
; added (count); 1, the line's pixels to the screen (#4000 on: Pixels' bit 7 off) as the first and the second colours
; take them (remap). Spoils AF, BC, DE, HL, IX.
lines
        ex (sp),hl
        ld a,(hl)
        inc hl
        ex (sp),hl
        ld (linesMode),a
pixelsAt equ $+1
        ld hl,0
attrsAt equ $+2
        ld ix,0
        ld b,8
lineNext
        push bc
        ld e,(ix+0)             ;the line's ink's colour D and paper's E (inks, papers)
        ld d,high inks
        ld a,(de)
        inc d
        ld e,(ix+0)
        ex de,hl
        ld l,(hl)
        ex de,hl
        ld d,a
linesMode equ $+1
        ld a,0
        or a
        call z,count
        call nz,remap
        inc h
        ld bc,32
        add ix,bc
        pop bc
        djnz lineNext
        ret

; count adds the line's (HL) set pixels to the count of colour D, its others to E's. Keeps DE, HL; spoils AF, BC.
; Out: Z.
count
        ld c,(hl)
        ld b,high ones
        ld a,(bc)               ;the set pixels
        push hl
        ld h,high counts
        ld l,d
        ld c,a
        add a,(hl)
        ld (hl),a
        ld l,e
        ld a,8
        sub c
        add a,(hl)
        ld (hl),a
        pop hl
        xor a                   ;Z: no remap
        ret

; remap puts the line's (HL) pixels on the screen: those whose colour (D set, E not) is nearer the first colour set,
; the second's not. Keeps DE, HL; spoils AF, BC.
remap
        ld a,d
        call nearFirst          ;CF: the first
        sbc a,a
        and (hl)                ;the set pixels of the first's
        push af
        ld a,e
        call nearFirst
        sbc a,a
        ld b,a
        ld a,(hl)
        cpl
        and b                   ;the others of the first's
        pop bc
        or b
        res 7,h
        ld (hl),a
        set 7,h
        ret

; nearFirst: CF if colour A is the first or the nearer to it than to the second (by bits differing: ones' first 16, a
; tie the first's). Keeps DE, HL; spoils AF, BC.
nearFirst
        push de
        ld e,a
        ld b,high ones
        ld a,(first)
        xor e
        ld c,a
        ld a,(bc)
        ld d,a                  ;the first's distance
        ld a,(second)
        xor e
        ld c,a
        ld a,(bc)               ;the second's
        cp d                    ;CF: the second nearer
        ccf
        pop de
        ret

; tables makes inks and papers (an attribute's colours: inkOf, its paper's as its ink's) and ones (a byte's bits set).
; Spoils AF, BC, DE, HL.
tables
        ld hl,inks
tableNext
        ld a,l
        call inkOf
        ld (hl),a
        inc h
        ld a,l                  ;its paper as an ink: bits 3-5 to 0-2, bright kept
        rrca
        rrca
        rrca
        and 7
        ld b,a
        ld a,l
        and #40
        or b
        call inkOf
        ld (hl),a
        inc h
        ld c,l                  ;ones
        ld b,8
        xor a
tableBit
        rl c
        adc a,0
        djnz tableBit
        ld (hl),a
        dec h
        dec h
        inc l
        jr nz,tableNext
        ret

; inkOf: A = the ink's colour of attribute A (0..15: bright in bit 3; black 0, either bright). Spoils F.
inkOf
        push de
        ld e,a
        and 7
        jr z,inkBlack
        ld d,a
        ld a,e
        and #40
        rrca
        rrca
        rrca
        or d
inkBlack
        pop de
        ret

; most: A = the colour (0..15) of the most count at HL's 16 (the first of equal ones). Spoils F, BC, DE, HL.
most
        ld bc,16*256            ;B the colours, C the most
        ld de,0                 ;E its colour, D the colour looked at
mostNext
        ld a,(hl)
        inc hl
        cp c
        jr c,mostLess
        jr z,mostLess
        ld c,a
        ld e,d
mostLess
        inc d
        djnz mostNext
        ld a,e
        ret

first
        db 0
second
        db 0
        endmodule
CodeEnd
        module mlt
        align 256               ;the tables: past the file's code, in the plugin's memory alone
inks
        ds 256
papers
        ds 256
ones
        ds 256
counts
        ds 16
        assert inks+256 == papers && papers+256 == ones && low counts == 0
        endmodule
DataEnd
Size            equ DataEnd-plugin.At+mlt.StackRoom

        savebin "12288",plugin.At,CodeEnd-plugin.At
