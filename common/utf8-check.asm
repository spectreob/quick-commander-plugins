; SPDX-License-Identifier: MIT (see LICENSE)
;
; PageUtf8 checks the bytes from HL to BC (BC past the last) as UTF-8: CF if a sequence is wrong, NC if 16 sequences
; (or all up to BC) are right; a sequence cut by BC counts as right. Spoils AF, DE, HL.
PageUtf8
        ld e,16
pageLead
        ld a,(hl)
        cp #80
        ifdef UTF8_ASCII_UNROLL
        jr c,pageAsciiTry
        else
        jr c,pageAscii
        endif
        cp #C2
        ret c
        cp #F5
        ccf
        ret c
        ld d,-1
pageOnes
        add a,a
        jr nc,pageGoesOn
        inc d
        jr pageOnes
pageGoesOn
        call pageStep
        ret z
        ld a,(hl)
        xor #80
        cp #40
        ccf
        ret c
        dec d
        jr nz,pageGoesOn
        dec e
        ret z
pageAscii
        call pageStep
        jr nz,pageLead
        ret

pageStep
        inc hl
        ld a,l
        cp c
        ret nz
        ld a,h
        cp b
        ret


        ifdef UTF8_ASCII_UNROLL
; At a group boundary, read a block of bytes in a page before the final (possibly partial) page.
AsciiChunk      equ 32
pageAsciiTry
        ld a,l
        and AsciiChunk-1
        jr nz,pageAscii
        ld a,h
        cp b
        jr z,pageAscii
        assert AsciiChunk%UTF8_ASCII_UNROLL == 0
        if UTF8_ASCII_UNROLL < AsciiChunk
        ld d,AsciiChunk/UTF8_ASCII_UNROLL
        endif
        xor a
pageAsciiBlock
        dup UTF8_ASCII_UNROLL
        or (hl)
        inc hl
        edup
        if UTF8_ASCII_UNROLL < AsciiChunk
        dec d
        jr nz,pageAsciiBlock
        or a                    ;test the accumulated bytes after counting blocks
        endif
        jp m,pageAsciiMixed
        ld a,h
        cp b
        jp nz,pageLead
        ld a,l
        cp c
        jp nz,pageLead
        ret

pageAsciiMixed
        ld a,l
        sub AsciiChunk
        ld l,a
        jr nc,pageAscii
        dec h
        jr pageAscii
        endif
