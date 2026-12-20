; SPDX-License-Identifier: MIT (see LICENSE)
;
; PageUtf8 checks the bytes from HL to BC (BC past the last) as UTF-8: CF if a sequence is wrong, NC if 16 sequences
; (or all up to BC) are right; a sequence cut by BC counts as right. Spoils AF, DE, HL.
PageUtf8
        ld e,16
pageLead
        ld a,(hl)
        cp #80
        jr c,pageAscii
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
