; SPDX-License-Identifier: MIT (see LICENSE)
;
; The converter recognises the ALASM header and validates the first line before streaming.
AlasmHeaderLength equ #40

AlasmStreamHeader
        call AlasmSignature
        ret nz
        ld a,(Window+AlasmHeaderLength)
        or a
        jr z,alasmShort
        ld e,a
        ld d,0
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,alasmHeaderOk
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld bc,-AlasmHeaderLength-1
        add hl,bc
        jr nc,alasmShort
        or a
        sbc hl,de
        jr c,alasmShort
alasmHeaderOk
        xor a
        ret
alasmShort
        or 1
        ret

AlasmSignature
        ld a,(Window+8)
        sub "H"
        ret nz
        ld hl,Window+#28
        ld d,8
alasmSignatureByte
        add a,(hl)
        inc hl
        dec d
        jr nz,alasmSignatureByte
        cp #80
        ret
