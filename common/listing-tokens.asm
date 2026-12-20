; SPDX-License-Identifier: MIT (see LICENSE)
;
; Tables use the high bit on the last character of each word. An empty entry is #80.
LookupToken
        push bc
        ld l,a
        ld h,0
        add hl,hl
        ld bc,Tokens
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        pop bc
        ret

PrintToken
        ld a,(hl)
        cp #80
        ret z
printTokenChar
        ld a,(hl)
        inc hl
        bit 7,a
        push af
        and #7F
        call ListingPut
        pop af
        jr z,printTokenChar
        ret
