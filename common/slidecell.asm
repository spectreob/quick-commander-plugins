; SPDX-License-Identifier: MIT (see LICENSE)
;
; The slideshow icon occupies the cell beside the .bsc warning symbol.
        macro slideGlyph
        db #00,#42,#62,#72,#62,#42,#00,#00,#45
        endm

        module slidecell

Main            equ #50FE       ;line 23, column 30; the attributes' address is #5AFE
Second          equ Main+#8000

; Swap exchanges the eight rows and the attribute at DE with the buffer at HL.
Swap
        ld b,9
swapByte
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc d
        dec b
        ret z
        ld a,b
        dec a
        jr nz,swapByte
        inc d
        inc d
        jr swapByte

        endmodule
