; SPDX-License-Identifier: MIT (see LICENSE)
;
; The hex dump renders 16 bytes at a time through the same viewer and virtual file as text.
dumpRowBytes    equ 16
digitTable      equ LineBuffer+#F0
        assert low digitTable == #F0
dumpLineLength  equ 6+1+4+dumpRowBytes*2+2+1+dumpRowBytes+2
        assert dumpLineLength <= lineBufferSize && low LineBuffer+dumpLineLength <= 256
addressColour   equ 6
groupColour     equ 8
groupColour2    equ 5
charsColour     equ 4

dumpToText
        ld de,digitTable
digitMake
        ld a,e
        call hexDigit
        jr nz,digitMake
        ret

dumpCoding
        ld a,4
        call patchColorMode
        xor a
        ld (coding),a
        ld a,#C3
        ld (parseWrapAt-1),a
        ld hl,dumpParse
        ld (parseWrapAt),hl
        ld hl,dumpLine
        ld (lineTextAt),hl
        ld hl,dumpColour
        ld (lineColourAt),hl
        ld a,#C9
        ld (hardStart),a
        ret

dumpParse
        ld hl,(lineBegin)
        ld a,(lineBegin+2)
        ld bc,dumpRowBytes
        add hl,bc
        adc a,b
        ld c,a
        ld a,(textBytes+2)
        inc a
        jr nz,dumpKnown
        push hl
        ld a,c
        ex de,hl
        call textIn
        pop hl
dumpKnown
        push hl
        ld de,(textBytes)
        or a
        sbc hl,de
        ld a,(textBytes+2)
        ld b,a
        ld a,c
        sbc a,b
        pop hl
        ld a,c
        jp nc,textEnds
        call closeLine
        jr dumpParse

dumpColour
        ld c,addressColour
        ret

dumpLine
        dec b
        ld a,b
        ld (rowBytes),a
        push bc
        call textAt
        push de
        ld de,LineBuffer
        ld a,(lineOffset+2)
        call hex2
        ld a,(lineOffset+1)
        call hex2
        ld a,(lineOffset)
        call hex2
        ld a," "
        ld (de),a
        inc e
        pop hl
        push hl
        ld b,high digitTable
groupStart
        ld a,l
        and 4
        ld a,groupColour
        jr z,groupColourSet
        ld a,groupColour2
groupColourSet
        ld (de),a
        inc e
        dup 4
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        or low digitTable
        ld c,a
        ld a,(bc)
        ld (de),a
        inc e
        ld a,(hl)
        or low digitTable
        ld c,a
        ld a,(bc)
        ld (de),a
        inc e
        inc l
        edup
        ld a,l
        and dumpRowBytes-1
        jr nz,groupStart
        ld a,(rowBytes)
        cp dumpRowBytes
        call c,blankHex
        ld a," "
        ld (de),a
        inc e
        ld (de),a
        inc e
        ld a,charsColour
        ld (de),a
        inc e
        pop hl
rowBytes equ $+1
        ld b,0
dumpChar
        ld a,(hl)
        cp " "
        jr nc,dumpCharPut
        ld a,"."
dumpCharPut
        ld (de),a
        inc e
        inc l
        djnz dumpChar
        ld a,addressColour
        ld (de),a
        inc e
        ld a,#D
        ld (de),a
        inc e
        ld a,e
        sub low LineBuffer-1
        pop bc
        ld b,a
        ld de,LineBuffer
        ret

blankHex
        ld h,d
        ld l,e
        ld b,a
        ld c,dumpRowBytes
blankByte
        dec c
        dec hl
        ld (hl)," "
        dec hl
        ld (hl)," "
        ld a,c
        and 3
        jr nz,blankNext
        dec hl
blankNext
        ld a,c
        cp b
        jr nz,blankByte
        ret

hex2
        push af
        rrca
        rrca
        rrca
        rrca
        call hexDigit
        pop af
hexDigit
        and #F
        add a,#90
        daa
        adc a,#40
        daa
        ld (de),a
        inc e
        ret
