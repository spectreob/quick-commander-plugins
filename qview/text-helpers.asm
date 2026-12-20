; SPDX-License-Identifier: MIT (see LICENSE)
;
; Offset arithmetic and drawing helpers for the text and hex views.
copyOffset
        ld bc,offsetSize
        ldir
        ret

offsetAt
        push de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ex de,hl
        pop de
        ret
divide
        ld a,b
        or c
        ret z
        ld a,#10
        ld hl,0
divideStep
        rl e
        rl d
        rl l
        rl h
        sbc hl,bc
        jr nc,divideKeep
        add hl,bc
divideKeep
        ccf
        dec a
        jr nz,divideStep
        rl e
        rl d
        ret

        include "../common/zx-scroll.asm"
lengthShown
        ld hl,(ShownLength)
        ld a,(ShownLength+2)
        inc a
        jr z,lengthUnknown
        dec a
        jp z,printNumber5
        ld c,a
        cp #0F
        jr c,lengthBytes
        ld l,h
        ld h,c
        srl h
        rr l
        srl h
        rr l
        call printNumber5
        ld a,"K"
        call printOne
        ret
lengthBytes
        call div10
        push af
        call div10
        push af
        call printNumber4
        pop af
        add a,"0"
        call printOne
        pop af
        add a,"0"
        call printOne
        ret
lengthUnknown
        ld a,"?"
        call printOne
        ret
div10
        ld b,24
        xor a
div10Bit
        add hl,hl
        rl c
        rla
        cp 10
        jr c,div10Next
        sub 10
        inc l
div10Next
        djnz div10Bit
        ret

printNumber5
        ld de,10000
        call digit
printNumber4
        ld de,1000
        call digit
printNumber3
        ld de,100
        call digit
printNumber2
        ld de,10
        call digit
        ld a,dot-leadingZero-2
        ld (leadingZero+1),a
        ld a,l
        add a,"0"
        call printOne
        ret

digit
        ld a,-1
        or a
subtractPower
        sbc hl,de
        inc a
        jr nc,subtractPower
        add hl,de
leadingZero
        jr z,dot
        add a,"0"
        call printOne
        xor a
        ld (leadingZero+1),a
        ret

dot
        ld a,#F3
        call printOne
        ret
