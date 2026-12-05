; SPDX-License-Identifier: MIT (see LICENSE)
;
; The volumes' table of the music plugins whose players take a sample's volume through the channel's (PT1, FTC): the
; compiled modules' players' table, byte for byte.

; VolumesMake makes the table at HL: 16 rows of 16, the sample's volume v (0-15) at the channel's x (0-15):
; (x*17+(x>7))*v/256 rounded. Spoils AF, BC, DE, HL.
VolumesMake
        ld bc,0                 ;B the channel's volume, C its step: x*17+(x>7)
volumesRow
        ld de,#80               ;the sum: rounded
        push bc
        ld b,16
volumesColumn
        ld (hl),d
        inc hl
        ld a,e
        add a,c
        ld e,a
        adc a,d
        sub e
        ld d,a
        djnz volumesColumn
        pop bc
        ld a,c
        add a,17
        ld c,a
        inc b
        ld a,b
        cp 8
        jr nz,volumeStep
        inc c                   ;past 7: one more
volumeStep
        cp 15
        jr c,volumesRow
        xor a                   ;15: the step 256, the sample's volume itself
volumesLast
        ld (hl),a
        inc hl
        inc a
        cp 16
        jr c,volumesLast
        ret
