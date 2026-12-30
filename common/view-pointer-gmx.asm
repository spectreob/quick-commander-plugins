; SPDX-License-Identifier: MIT (see LICENSE)
;
; GMX's 80-byte raster wraps after 200 rows.
MouseRasterDown
        ld a,e
        add a,80
        ld e,a
        jr nc,mouseGmxCheck
        inc d
mouseGmxCheck
        ld a,d
        cp high (#C000+80*200)
        ret c
        jr nz,mouseGmxWrap
        ld a,e
        cp low (#C000+80*200)
        ret c
mouseGmxWrap
        push hl
        ld hl,-80*200
        add hl,de
        ex de,hl
        pop hl
        ret
