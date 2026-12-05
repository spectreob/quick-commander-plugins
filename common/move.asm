; SPDX-License-Identifier: MIT (see LICENSE)
;
; Bytes moved within the plugin's pages by their places in a file laid in them (ReasonAs's data, BlockEsx InPages:
; its byte N in page N/16384 at #C000 plus N mod 16384; 64K at most, a place a word, its page its top 2 bits), and from
; them into the plugin's memory. 256 bytes at most a time; from a page to another through Bounce (the plugin's 256
; bytes below #C000). The plugin's module gives Bounce and includes ../common/pages.asm (PageIn). The files of common/
; have no module of their own: a plugin includes them in its module.

; Forward copies BC bytes (1 at least) from place HL to place DE, from the first: a copy down (DE before HL) or an
; unpacker's match (DE past HL: the bytes it writes read again, as LDIR's). Out: HL and DE past them, the page of the
; last byte written in. Spoils AF, BC.
Forward
        ld (moveLeft),bc
forwardNext
        call chunkOf
        push hl
        push de
        push bc
        ld a,h
        xor d
        and #C0
        jr nz,forwardTwo        ;two pages: through Bounce
        ld a,d
        call placePage
        call placesAt
        ldir
        jr forwardOn
forwardTwo
        ld a,h
        call placePage
        call placesAt
        ld de,Bounce
        ldir
        pop bc
        pop de
        push de
        push bc
        ld a,d
        call placePage
        call placesAt
        ld hl,Bounce
        ldir
forwardOn
        pop bc
        pop de
        pop hl
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        call moveLess
        jr nz,forwardNext
        ret

; Backward copies BC bytes (1 at least) from place HL to place DE, from the last: a copy up over itself (DE past HL).
; Out: the page of the first byte written in. Spoils AF, BC, DE, HL.
Backward
        ld (moveLeft),bc
        dec bc
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl                ;the last bytes' places
backwardNext
        call chunkBack
        push hl
        push de
        push bc
        ld a,h
        xor d
        and #C0
        jr nz,backwardTwo       ;two pages: through Bounce
        ld a,d
        call placePage
        call placesAt
        lddr
        jr backwardOn
backwardTwo
        dec bc                  ;the chunk's first bytes: HL and DE less BC-1
        or a
        sbc hl,bc
        ex de,hl
        sbc hl,bc               ;(CF 0: within the page)
        ex de,hl
        inc bc
        ld a,h
        call placePage
        push de
        push bc
        call placesAt
        ld de,Bounce
        ldir
        pop bc
        pop de
        ld a,d
        call placePage
        call placesAt
        ld hl,Bounce
        ldir
backwardOn
        pop bc
        pop de
        pop hl
        or a
        sbc hl,bc
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        call moveLess
        jr nz,backwardNext
        ret

; Fetch copies BC bytes (1 at least) from place HL to DE in the plugin's memory (below #C000). Out: HL past them, DE
; past them; the page of the last byte in. Spoils AF, BC.
Fetch
        ld (moveLeft),bc
fetchNext
        call chunkOf
        push hl
        push bc
        ld a,h
        call placePage
        ld a,h
        or #C0
        ld h,a
        ldir
        pop bc
        pop hl
        add hl,bc
        call moveLess
        jr nz,fetchNext
        ret

; placesAt: HL and DE the places' addresses at #C000 (their pages' offsets). Spoils AF.
placesAt
        ld a,h
        or #C0
        ld h,a
        ld a,d
        or #C0
        ld d,a
        ret

; placePage pages in the page of the place whose high byte is A. Keeps BC, DE, HL; spoils AF.
placePage
        rlca
        rlca
        and 3
        jp PageIn

; moveLess: moveLeft less BC; NZ if bytes are left. Keeps BC, DE, HL; spoils AF.
moveLess
        push hl
        ld hl,(moveLeft)
        or a
        sbc hl,bc
        ld (moveLeft),hl
        ld a,h
        or l
        pop hl
        ret

; chunkOf: BC the next chunk forward, 1..256: within the page of place HL and of DE (at most the bytes from them to
; their pages' ends), moveLeft at most. chunkBack the same backward (the bytes from their pages' starts to them).
; Spoils AF.
chunkOf
        ld c,#FF                ;C the chunk less 1
        ld a,h
        or #C0
        inc a
        jr nz,chunkDestination  ;HL not in its page's last 256 bytes
        ld a,l
        cpl
        ld c,a
chunkDestination
        ld a,d
        or #C0
        inc a
        jr nz,chunkLeft
        ld a,e
        cpl
        jr chunkLess
chunkBack
        ld c,#FF
        ld a,h
        and #3F
        jr nz,chunkBackDestination ;HL not in its page's first 256 bytes
        ld c,l
chunkBackDestination
        ld a,d
        and #3F
        jr nz,chunkLeft
        ld a,e
chunkLess
        cp c
        jr nc,chunkLeft
        ld c,a
chunkLeft
        push hl
        ld hl,(moveLeft)
        dec hl
        ld a,h
        or a
        jr nz,chunkSet
        ld a,l
        cp c
        jr nc,chunkSet
        ld c,a
chunkSet
        pop hl
        ld b,0
        inc bc
        ret

moveLeft                        ;the bytes still to copy
        dw 0
