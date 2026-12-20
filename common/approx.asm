; SPDX-License-Identifier: MIT (see LICENSE)
;
; The "approximately equal" sign in a screen's bottom right cell (row 23, column 31), white on black: the picture there
; is near enough, not exact (the .bsc viewer's border, the multicolour and tricolour viewers). The slideshow's icon is
; the cell before it (slidecell.asm).

; ApproxSign puts the sign on the screen whose high address byte is H (#40, #C0 for the second screen in page 7).
; Spoils AF, B, DE, HL.
ApproxSign
        ld a,h
        add a,#1A               ;the attributes' last line
        ld h,a
        ld l,#FF
        ld (hl),#47             ;bright white on black
        sub #1A-#10             ;the bottom third: its first pixel line
        ld d,a
        ld e,#FF                ;row 23 (7*32), column 31
        ld hl,approxPixels
        ld b,8
approxLine
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz approxLine
        ret
        if low $ > 256-8        ;the 8 bytes within one page: their users index them by L alone
        ds 256-low $
        endif
approxPixels
        db %00000000
        db %00110010
        db %01001100
        db %00000000
        db %00110010
        db %01001100
        db %00000000
        db %00000000
