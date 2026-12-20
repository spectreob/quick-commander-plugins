; SPDX-License-Identifier: MIT (see LICENSE)
;
; ACEdit's pictures. Its text ends with a zero byte and the picture rows follow, 288 bytes each: 8 pixel lines of
; 32 bytes, then 32 attributes. A line #FF, N, ... shows row N-#80, its first frame (the numbers with bit 7 set are an
; animation's frames). The text modes end at the zero; the dump shows the whole file.

; Find the zero once in the first page (AceTrim). Set the length for the selected mode. Spoils AF, BC, DE, HL.
aceLength
        ld a,(aceProbed)
        or a
        call z,aceProbe
        ld a,(aceCount)
        or a
        ret z
        call inDump
        ld hl,(aceFull)
        ld a,0
        jr nz,aceLengthSet
        ld hl,(aceBase)
        dec hl
        ld a,(aceCount)
aceLengthSet
        ld (aceShown),a
        ld (textBytes),hl
        ret

aceProbe
        inc a
        ld (aceProbed),a
        ld de,(textBytes)
        ld (aceFull),de
        ld a,(textBytes+2)
        call AceTrim
        ret nc
        inc de
        ld (aceBase),de
        ld hl,(aceFull)
        call AceRows
        ld (aceCount),a
        ret

        ifndef WIDE_VIEW
; printRow's line at lineOffset, A = aceShown, printRow's AF on the stack: a picture row is drawn and printRow
; returns. Spoils AF, BC, DE, HL.
aceRow
        ld c,a
        ld hl,lineOffset
        call textAt
        ld a,(de)
        inc a
        ret nz
        call aceNext
        sub #80
        ret c
        cp c
        ret nc
        ld l,a
        ld h,0
        ld d,a
        ld e,h
        dup 5
        add hl,hl
        edup
        add hl,de
        ld de,(aceBase)
        add hl,de
        dec hl                  ;aceNext steps first: no step past the file's last byte
        ld (aceAt),hl
        ld hl,aceAt
        call textAt
        ld hl,(rowScreen)
        ld c,9
aceLine
        push hl
        ld b,32
aceByte
        call aceNext
        ld (hl),a
        inc l
        djnz aceByte
        pop hl
        inc h
        dec c
        jr z,aceDrawn
        ld a,c
        dec a
        jr nz,aceLine
        ld a,(rowAttributes)
        ld h,a
        jr aceLine
aceDrawn
        pop af
        pop af                  ;printRow's AF: the row is done
        ret

; The next byte at DE in the window, crossing to the next page.
aceNext
        inc e
        jr nz,aceRead
        inc d
        call z,nextTextPage
aceRead
        ld a,(de)
        ret

aceAt           dw 0
                db 0
        endif

aceProbed       db 0
aceCount        db 0
aceBase         dw 0
aceFull         dw 0
