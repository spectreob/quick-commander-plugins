; SPDX-License-Identifier: MIT (see LICENSE)
;
; TedTS's screen: TS-Conf's text mode, 80x25 (as the text viewer's QViewTS): rows 0..22 the text, white on blue, 23 the
; status line and 24 the keys, black on yellow, in the ATM Turbo 2 font (qviewgmx/font.asm, cp866, put in the font's
; page tsFontPage); the cursor its cell's colours swapped. The text page tsTextPage (a row 256 bytes: its codes, then
; from #80 its colours) mapped at #C000 for a row, restoring the previous page after drawing.

tsTextPage      equ #F6
tsFontPage      equ tsTextPage^1
tsPagePort      equ #13AF
tsVConfig       equ #00AF
tsVPage         equ #01AF
tsYOffset       equ #04AF
tsTextMode      equ #53         ;320x200 text, sprite and tile layers disabled
TextColour      equ #17         ;TS-Conf's colours, the paper in the high nibble (QViewTS's tsColour): white on blue
BarColour       equ #60         ;black on yellow
CursorFlip      equ #77         ;the ink and the paper swapped (QViewTS's pointer's)

; screenPrepare: CF 0.
screenPrepare
        or a
        ret

; screenOn: the font in its page (a character's 8 lines together), the text page shown
; in the text mode from its first row.
screenOn
        ld hl,tsShown
        ld a,(hl)
        ld (hl),1
        dec a
        ret z
        ld a,tsFontPage
        call tsMap
        ld de,#C000
        ld c,0
tsFontGlyph
        ld b,high GmxFont
tsFontRaster
        ld a,(bc)
        ld (de),a
        inc de
        inc b
        ld a,b
        cp high GmxFontEnd
        jr nz,tsFontRaster
        inc c
        jr nz,tsFontGlyph
        call tsRestorePage
        halt                    ;the text's first row from the frame's start
        ld bc,tsVPage
        ld a,tsTextPage
        out (c),a
        ld b,high tsYOffset
        xor a
        out (c),a
        inc b
        out (c),a
        ld b,high tsVConfig
        ld a,tsTextMode
        out (c),a
        ret

; screenCover: before QC writes the file. QC leaves the text mode on and takes it off itself for a question on a disk
; error. screenOn comes after the write.
screenCover
        ld a,2
        ld (tsShown),a
        ret

; screenOff: the Spectrum's screen with QC's panels.
screenOff
        ld a,(tsShown)
        or a
        ret z
        xor a
        ld (tsShown),a
        ld bc,tsVConfig
        out (c),a
        ld b,high tsYOffset
        out (c),a
        inc b
        out (c),a
        ld b,high tsVPage
        ld a,5
        out (c),a
        ret

; rowPrint prints Columns characters from HL on row D: their codes, then the row's colours. Spoils AF, BC, DE, HL.
rowPrint
        ld a,tsTextPage
        call tsMap
        ld a,d
        add a,#C0
        ld d,a
        ld e,0
        push de
        ld bc,Columns
        ldir
        pop hl
        ld l,#80
        ld a,h
        cp #C0+Rows
        ld a,TextColour
        jr c,tsRowColour
        ld a,BarColour
tsRowColour
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        ld bc,Columns-1
        ldir
        jr tsRestorePage

; shiftRows shifts the text's rows a row up (A 1) or down (-1), the cursor off. Their colours are uniform, so only
; the codes are copied; the row uncovered is drawRow, drawn from the text after the text page is restored. Spoils AF,
; BC, DE, HL.
shiftRows
        push af
        ld a,tsTextPage
        call tsMap
        pop af
        ld hl,#C100
        ld de,#C000
        jp m,tsShiftDown
        ld a,Rows-1
tsShiftUpRow
        ld bc,Columns
        ldir
        ld l,b
        ld e,b
        inc h
        inc d
        dec a
        jr nz,tsShiftUpRow
        ld a,Rows-1
        jr tsShifted
tsShiftDown
        ld hl,#C000+(Rows-2)*256
        ld de,#C000+(Rows-1)*256
        ld a,Rows-1
tsShiftDownRow
        ld bc,Columns
        ldir
        ld l,b
        ld e,b
        dec h
        dec d
        dec a
        jr nz,tsShiftDownRow
tsShifted
        ld (drawRow),a
        xor a
        ld (step),a
        jr tsRestorePage

; cursorFlip swaps the cursor's cell's colours (cursorRow, cursorColumn). Spoils AF, BC, HL.
cursorFlip
        ld a,tsTextPage
        call tsMap
        ld a,(cursorRow)
        add a,#C0
        ld h,a
        ld a,(cursorColumn)
        or #80
        ld l,a
        ld a,(hl)
        xor CursorFlip
        ld (hl),a
; tsRestorePage: the page there before tsMap's at #C000 again. Spoils AF, BC.
tsRestorePage
        ld bc,tsPagePort
        ld a,(tsSavedPage)
        out (c),a
        ret
; tsMap: TS-Conf's page A at #C000, the one there kept (tsSavedPage). Spoils AF, BC.
tsMap
        push af
        ld bc,tsPagePort
        in a,(c)
        ld (tsSavedPage),a
        pop af
        out (c),a
        ret

tsShown         db 0            ;1 the text mode on, 2 QC may have taken it off (screenCover)
tsSavedPage     db 0

        include "../qviewgmx/font.asm"
