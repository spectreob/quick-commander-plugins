; SPDX-License-Identifier: MIT (see LICENSE)
;
; Ted's screen: the Spectrum's, through QC's FnPrint (its font, 51 characters a line): rows 0..21 the text, white on
; blue, 22 the status line and 23 the keys, black on yellow; the cursor its cell's 5 pixels inverted.

CharWidth       equ 5
Pixels          equ #4000
Attributes      equ #5800
TextColour      equ #0F         ;white on blue
BarColour       equ #30         ;black on yellow
QuestionBorder  equ 1           ;QC's question over this screen: the text's blue

        include "../common/zx-scroll.asm"

; screenPrepare: any machine's (NC). screenOff: nothing (QC's question and its end over this screen).
screenPrepare
        or a
screenOff
        ret

; screenOn: the pixels off, the text's lines white on blue, the status and keys' lines black on yellow.
screenOn
        ld hl,Pixels
        ld de,Pixels+1
        ld bc,6144-1
        ld (hl),0
        ldir
        ld hl,Attributes
        ld de,Attributes+1
        ld bc,Rows*32-1
        ld (hl),TextColour
        ldir
        inc hl
        inc de
        ld (hl),BarColour
        ld bc,2*32-1
        ldir
        ret

; zxGlyph: A as QC's font has it: cp866's ASCII, А..п and р..я kept, Ё and ё as Е and е, another "?" (QC's font has
; no pseudographics, and its codes #F0..#FF are QC's own signs). Keeps all but AF.
zxGlyph
        cp #B0
        ret c
        cp #E0
        jr c,zxGlyphNone
        cp #F0
        ret c
        jr z,zxGlyphYo
        cp #F1
        jr nz,zxGlyphNone
        ld a,#A5                ;ё: е
        ret
zxGlyphYo
        ld a,#85                ;Ё: Е
        ret
zxGlyphNone
        ld a,"?"
        ret

; rowPrint prints Columns characters from HL on row D (QC's FnPrint). Spoils AF, BC, DE, HL.
rowPrint
        ld a,d
        cp KeysLine
        jr nz,rowGlyphs
        push hl
        ld hl,Attributes+KeysLine*32
        ld b,32
barCell
        ld (hl),BarColour
        inc hl
        djnz barCell
        pop hl
rowGlyphs
        ld e,0
        ld b,Columns
        ld a,plugin.FnPrint
        jp plugin.Call

; shiftRows shifts the text's rows a row up (A 1) or down (-1), the cursor off, by the text viewer's moves
; (common/zx-scroll.asm); the row uncovered is drawRow. Spoils AF, BC, DE, HL and BC', DE', HL'.
shiftRows
        or a
        jp m,zxShiftDown
        ld b,Rows-1
        call ZxScrollUp
        ld a,Rows-1
        jr zxShifted
zxShiftDown
        zxScrollDown Rows-1
        xor a
zxShifted
        ld (drawRow),a
        xor a
        ld (step),a
        ret

; cursorFlip inverts the cursor's cell: 5 pixels at its column, the 8 lines of row cursorRow. Spoils AF, BC, DE, HL.
cursorFlip
        ld a,(cursorColumn)
        ld e,a
        add a,a
        add a,a
        add a,e                 ;its first pixel: x 5
        ld e,a
        ld a,(cursorRow)
        ld d,a
        and #18
        or high Pixels
        ld h,a
        ld a,d
        and 7
        rrca
        rrca
        rrca
        ld l,a
        ld a,e
        rrca
        rrca
        rrca
        and #1F
        or l
        ld l,a
        ld a,e
        and 7
        ld b,a
        ld de,#F800             ;the cell's 5 pixels
        jr z,flipMask
flipShift
        srl d
        rr e
        djnz flipShift
flipMask
        ld b,8
flipLine
        ld a,(hl)
        xor d
        ld (hl),a
        inc l
        ld a,(hl)
        xor e
        ld (hl),a
        dec l
        inc h
        djnz flipLine
        ret
