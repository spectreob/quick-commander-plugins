; SPDX-License-Identifier: MIT (see LICENSE)
;
; ZX-Asm 3.x source. #02..#05 introduce dictionary words, #06 gives a run of spaces.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module zasm

        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0,0
Start
        call IdentifyZasm
        jp nc,ListingNotMine
        ld (ListingStack),sp
        call ListingOpen
nextChar
        call ListingByte
        jp c,ListingDone
        or a
        jp z,ListingDone
        cp 2
        jr c,emit
        cp 7
        jr nc,literal
        ld c,a
        call ListingByte
        jp c,ListingInvalid
        ld b,a
        ld a,c
        cp 6
        ld a,b
        jr nz,word
        and #7F
        jr z,nextChar
        ld b,a
        ld a,' '
spaces
        call ListingPut
        djnz spaces
        jr nextChar
literal
        cp 7
        jr nz,emit
        ld a,39
emit
        call ListingPut
        jr nextChar
word
        sub #20
        cp #CD-#20
        jp nc,ListingInvalid
        call LookupToken
wordChar
        ld a,(hl)
        inc hl
        bit 7,a
        push af
        and #7F
        bit 0,c
        jr nz,wordOut
        cp 'A'
        jr c,wordOut
        cp 'Z'+1
        jr nc,wordOut
        or #20
wordOut
        call ListingPut
        pop af
        jr z,wordChar
        ld a,c
        cp 4
        jr c,nextChar
        ld a,' '
        jr emit

        include "../common/listing-identify.asm"
        include "../common/listing-tokens.asm"
        include "tokens.asm"
        include "../common/listing.asm"
ImageEnd
        align 256
ListingPrefix   ds ListingPrefixSize
ListingPrefixEnd
Bounce          ds ListingReadSize
Size            equ $+96-plugin.At
        assert Size <= plugin.SizeMost
        savebin "VIEWZX",plugin.At,ImageEnd-plugin.At
        endmodule
