; SPDX-License-Identifier: MIT (see LICENSE)
;
; Map the shared pointer coordinates to columns 0..79 and rows 0..24.
; floor(y*25/192) = floor((y + floor(y/24))/8); floor(x*80/256) = floor(x*5/16).
wideMouseCoords
        ld hl,(MousePlace)
        ld a,h
        ld b,-1
atmMouseBand
        inc b
        sub 24
        jr nc,atmMouseBand
        ld a,h
        add a,b
        srl a
        srl a
        srl a
        ld d,a
        ld h,0
        ld c,l
        ld b,h
        add hl,hl
        add hl,hl
        add hl,bc
        ld a,l
        and #F0
        or h
        rrca
        rrca
        rrca
        rrca
        ld e,a
        ret
