; SPDX-License-Identifier: MIT (see LICENSE)
;
; TedGMX's screen: GMX's 640x200 (Scorpion GMX 2 MB), as the text viewer's QViewGMX: rows 0..22 the text, white on blue,
; 23 the status line and 24 the keys, black on yellow, in the ATM Turbo 2 character generator (qviewgmx/font.asm,
; cp866); the cursor its cell's colours complemented. The planes lie in GMX's own memory (common/gmx-planes.asm), paged
; in at #C000 for a row and the text's page put back.
gmxPitch        equ Columns*8   ;a row: 8 lines of 80 bytes, a byte each of 8 pixels (its colour a byte too)
gmxFrame        equ gmxPitch*(Rows+2)
TextColour      equ #0F         ;white on blue
BarColour       equ #30         ;black on yellow
CursorFlip      equ #3F         ;the ink and the paper swapped, their brightness kept (QViewGMX's pointer's)

; screenPrepare: #7EFD's user bits kept (gmxMode). CF 0.
screenPrepare
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ld a,h
        and #F0
        ld (gmxMode),a
        ret

; screenOn: GMX's graphics shown with turbo (#7EFD D7 and D3, QViewGMX's), its scroll at 0; the first time the planes
; blank (no pixels, the text's colour), later as they were.
screenOn
        ld hl,gmxShown
        ld a,(hl)
        ld (hl),1
        dec a
        ret z
        jp p,gmxShow            ;2: hidden
        call GmxPixels
        ld hl,#C000
        ld bc,gmxFrame
        xor a
        call gmxFill
        call GmxAttributes
        ld hl,#C000
        ld bc,gmxFrame
        ld a,TextColour
        call gmxFill
        call gmxBackPage
gmxShow
        ld a,plugin.FnScreenMain
        call plugin.Call
        ld a,#88
        jr gmxModeOut

; screenCover: before QC writes the file. QC leaves the graphics on and takes them off itself for a question on a disk
; error.
screenCover
        ld a,2
        ld (gmxShown),a
        ret

; screenOff: the Spectrum's screen with QC's panels.
screenOff
        ld hl,gmxShown
        ld a,(hl)
        or a
        ret z
        ld (hl),2
        xor a
gmxModeOut                      ;A: #88 GMX's graphics with turbo, 0 the Spectrum's screen at the user's speed
        ld hl,gmxMode
        or (hl)
        ld bc,#7EFD
        out (c),a
        ld b,#7A                ;the scroll at 0
        xor a
        out (c),a
        ld b,#7C
        out (c),a
        ret
gmxFill                         ;A over BC bytes from HL
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        dec bc
        ldir
        ret

; gmxBackPage: the text's page (0) at #C000 again. Keeps BC, DE, HL.
gmxBackPage
        push hl
        ld hl,0
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

; rowPrint prints Columns characters from HL on row D: each one's 8 lines from the font, then the row's colours.
; Spoils AF, BC, DE, HL.
rowPrint
        push hl
        call gmxRowAt
        call GmxPixels
        pop de
        ld b,Columns
gmxRowCodes
        push bc
        push hl
        ld a,(de)
        inc de
        push de
        ld c,a
        ld b,high GmxFont
        ld de,Columns
gmxRowRaster
        ld a,(bc)
        ld (hl),a
        add hl,de
        inc b
        ld a,b
        cp high GmxFontEnd
        jr nz,gmxRowRaster
        pop de
        pop hl
        inc hl
        pop bc
        djnz gmxRowCodes
        ld a,c
        cp Rows
        ld a,TextColour
        jr c,gmxRowColour
        ld a,BarColour
gmxRowColour
        push af
        ld d,c
        call gmxRowAt
        call GmxAttributes
        pop af
        ld bc,gmxPitch
        call gmxFill
        jr gmxBackPage
; gmxRowAt: HL row D's first byte at #C000 (D x 640), C = D. Spoils AF.
gmxRowAt
        ld c,d
        ld a,d
        add a,a
        add a,a
        add a,d
        srl a                   ;D x 2.5: its high byte, CF a half
        ld h,a
        ld a,0
        rra
        ld l,a
        set 7,h
        set 6,h
        ret
        assert gmxPitch == 640 && gmxFrame <= #4000

; shiftRows shifts the text's rows a row up (A 1) or down (-1), the cursor off: their pixels alone, the colours being
; the same; the row uncovered is drawRow. Spoils AF, BC, DE, HL.
shiftRows
        push af
        call GmxPixels
        pop af
        ld bc,(Rows-1)*gmxPitch
        or a
        jp m,gmxShiftDown
        ld hl,#C000+gmxPitch
        ld de,#C000
        ldir
        ld a,Rows-1
        jr gmxShifted
gmxShiftDown
        ld hl,#C000+(Rows-1)*gmxPitch-1
        ld de,#C000+Rows*gmxPitch-1
        lddr
        xor a
gmxShifted
        ld (drawRow),a
        xor a
        ld (step),a
        jp gmxBackPage

; cursorFlip complements the cursor's cell's colours, its 8 lines (cursorRow, cursorColumn). Spoils AF, BC, DE, HL.
cursorFlip
        ld a,(cursorRow)
        ld d,a
        call gmxRowAt
        ld a,(cursorColumn)
        add a,l
        ld l,a
        jr nc,gmxCursorAt
        inc h
gmxCursorAt
        call GmxAttributes
        ld de,Columns
        ld b,8
gmxCursorLine
        ld a,(hl)
        xor CursorFlip
        ld (hl),a
        add hl,de
        djnz gmxCursorLine
        jp gmxBackPage

gmxShown        db 0            ;0 not yet, 1 shown, 2 hidden or QC's to hide
gmxMode         db 0            ;#7EFD's bits the user's (D4..D7 but D7 and D3 ours while shown)

        include "../common/gmx-planes.asm"
        include "../qviewgmx/font.asm"
