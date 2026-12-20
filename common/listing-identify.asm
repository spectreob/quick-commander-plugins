; SPDX-License-Identifier: MIT (see LICENSE)
;
; A look at at most the first 1024 bytes in the file window. CF when a format is recognized.
listingSample
        ld a,(ix+plugin.BlockLength+2)
        ld bc,1024
        or a
        ret nz
        ld a,(ix+plugin.BlockLength+1)
        cp high 1024
        ret nc
        ld b,a
        ld c,(ix+plugin.BlockLength)
        ret

IdentifyXas
        call listingSample
        ld a,b
        or a
        jr nz,xasHeaderReady
        ld a,c
        cp 37
        jr c,xasDecline
xasHeaderReady
        ld a,(#C000+30)         ;high byte of the editor's saved pointer
        cp #C0
        jr c,xasDecline
        ld a,(#C000+33)
        or a
        ret nz
        ld a,(#C000+35)
        cp 1
        scf
        ret z
xasDecline
        or a
        ret

IdentifyZasm
        call listingSample
        ld hl,#C000
        ld d,0                  ;bit 0 token, bit 1 padding, bit 2 line end
zasmProbeByte
        ld a,b
        or c
        ret z
        ld a,(hl)
        inc hl
        dec bc
        cp 13
        jr z,zasmProbeLine
        cp 32
        jr nc,zasmProbeByte
        cp 7
        jr z,zasmProbeByte      ;the apostrophe after AF
        cp 2
        jr c,zasmDecline
        cp 7
        jr nc,zasmDecline
        ld e,a
        ld a,b
        or c
        ret z
        ld a,e
        cp 6
        ld a,(hl)
        inc hl
        dec bc
        jr nz,zasmProbeToken
        cp #80
        jr c,zasmDecline
        set 1,d
        jr zasmProbeDone
zasmProbeToken
        cp #20
        jr c,zasmDecline
        cp #CD
        jr nc,zasmDecline
        set 0,d
        jr zasmProbeDone
zasmProbeLine
        set 2,d
zasmProbeDone
        ld a,d
        cp 7
        jr nz,zasmProbeByte
        scf
        ret
zasmDecline
        or a
        ret
