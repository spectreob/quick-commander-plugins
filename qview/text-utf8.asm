; SPDX-License-Identifier: MIT (see LICENSE)
;
; Decode UTF-8 while parsing and rendering text lines.
codingWays
        dec a
        ld (coding),a
        ld hl,parseWrap
        ld de,textAt
        jr z,codingSet
        ld hl,parseUtf8
        ld de,utf8Line
codingSet
        ld (parseWrapAt),hl
        ld (lineTextAt),de

        ret

        include "../common/utf8-check.asm"
        include "../common/utf8-lookup.asm"

signOf
        push bc
        push hl
        ld a,(de)
        ld c,a
        cp #D0
        jr z,signD0
        cp #D1
        jr nz,signLead
        call peekNext
        xor #80
        cp #10
        jr nc,signD1Other
        add a,#E0
        jr signTake
signD1Other
        cp #40
        jr nc,signAsIs
        call signByte
        ld b,a
        jr sign2
signD0
        call peekNext
        xor #80
        sub #10
        cp #40-#10
        jr nc,signLead
        add a,#80
signTake
        call signByte
        jr signDone

signLead
        ld a,c
        cp #C2
        jr c,signAsIs
        cp #F5
        jr nc,signAsIs
        call signContinuation
        ld b,a
        jr nc,signAsIs
        ld a,c
        cp #E0
        jr nc,sign3

sign2
        ld a,c
        rrca
        rrca
        ld c,a
        and #C0
        or b
        ld b,a
        ld a,c
        and 7
        ld c,a
        jr signFind

sign3
        cp #F0
        jr nc,sign4
        call signContinuation
        jr nc,signUnknown
        exa
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,b
        rrca
        rrca
        ld b,a
        and #0F
        or c
        ld c,a
        ld a,b
        and #C0
        ld b,a
        exa
        or b
        ld b,a
        jr signFind

sign4
        call signContinuation
        call c,signContinuation
signUnknown
        ld a,"?"
        jr signDone
signAsIs
        ld a,c
signDone
        pop hl
        pop bc
        ret

signFind
        signLookup signDone,signUnknown

signContinuation
        call peekNext
        xor #80
        cp #40
        ret nc
signByte
        inc e
        ret nz
        push af
signBlock equ $+1
        call parseBlock
        pop af
        ret

nextBlock
        inc d
        ret nz
        jp nextTextPage


parseUtf8
        ld hl,parseBlock
        ld (signBlock),hl
utf8ParseByte
        ld a,(de)
        cp #D+1
        jr c,utf8Control
        cp #80
        jr nc,utf8Sign
utf8Column
        dec c
        jr z,utf8Full
utf8ParseNext
        inc e
        jp nz,utf8ParseByte
        call parseBlock
        jp utf8ParseByte
utf8Control
        call parseControl
        jr c,utf8ParseNext
        jr utf8Column
utf8Sign
        push de
        ld a,(nextPage)
        push af
        call signOf
        or a
        jr z,utf8Nothing
        dec a
        jr nz,utf8One
        ld a,c
        cp 3
        jr c,utf8Wider
        dec c
        dec c
utf8One
        pop af
        pop af
        jr utf8Column
utf8Nothing
        pop af
        pop af
        jr utf8ParseNext
utf8Wider
        pop af
        pop de
        call windowBefore
        call offsetOf
        call closeLine
        jp utf8ParseByte
utf8Full
        call peekNext
        cp #14+1
        jr nc,utf8Wrap
        inc c
        jr utf8ParseNext
utf8Wrap
        ld a,(textModes)
        and 3
        dec a
        call nz,findWordBreak
        call offsetAfter
        call closeLine
        jr utf8ParseNext

utf8Line
        call textAt
        push bc
        ld hl,nextBlock
        ld (signBlock),hl
        ld hl,LineBuffer
        ifdef WIDE_VIEW
        ld bc,(wideRowLength)
        ld a,b
        ld (utf8LeftHigh),a
        ld b,c
        or b
        else
        dec b
        endif
        jr z,lineMade
lineByte
        ld a,(de)
        cp #80
        jr nc,lineSign
linePut
        ld (hl),a
        inc l
lineByteNext
        ld a,l
        cp low (LineBuffer+lineBufferSize-3)
        jr nc,lineMade
        inc e
        call z,nextBlock
        ifdef WIDE_VIEW
        ld a,1
        call utf8Consume
        jr nz,lineByte
        else
        djnz lineByte
        endif
lineMade
        ld a,l
        sub low LineBuffer
        inc a
        pop bc
        ld b,a
        ld de,LineBuffer
        ret
lineSign
        cp #D2
        jr nc,lineSlow
        cp #D0
        jr c,lineSlow
        ld c,a
        ld a,b
        cp 2
        jr c,lineSlow
        inc e
        jr z,lineBack
        ld a,(de)
        bit 0,c
        jr nz,lineD1
        sub #90
        cp #30
        jr nc,lineBack
        add a,#80
        dec b
        jr linePut
lineD1
        sub #80
        cp #10
        jr nc,lineBack
        add a,#E0
        dec b
        jr linePut
lineBack
        dec e
        ld a,c
lineSlow
        ld c,e
        call signOf
        push af
        ld a,e
        sub c
        ifdef WIDE_VIEW
        ld c,a
        ld a,(utf8LeftHigh)
        or a
        ld a,c
        jr nz,lineConsumeSign
        cp b
        jr nc,lineCut
lineConsumeSign
        call utf8Consume
        else
        cp b
        jr nc,lineCut
        neg
        add a,b
        ld b,a
        endif
        pop af
        or a
        jr z,lineByteNext
        dec a
        jr z,lineDots
        inc a
        jr linePut
lineDots
        ld (hl),"."
        inc l
        ld (hl),"."
        inc l
        ld a,"."
        jr linePut
lineCut
        pop af
        jr lineMade

        ifdef WIDE_VIEW
; Consume A bytes of a wide UTF-8 row. B holds the low byte of what remains.
utf8Consume
        ld c,a
        ld a,b
        sub c
        ld b,a
        ld a,(utf8LeftHigh)
        sbc a,0
        ld (utf8LeftHigh),a
        or b
        ret
wideRowLength    dw 0
utf8LeftHigh    db 0
        endif

        include "../common/utf8-signs.asm"
