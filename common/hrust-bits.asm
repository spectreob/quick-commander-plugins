; SPDX-License-Identifier: MIT (see LICENSE)
;
; Bit buffers for the Hrust 1 and Hrust 2 token readers.

; bits1 shifts the stream's bits into A till a 0 falls out of its top: as many as the place of A's highest zero bit.
; Keeps Z.
bits1
        add ix,ix
        djnz bitsGot1
        call word
bitsGot1
        rla
        jr c,bits1
        ret

; word: IX = the stream's next word of bits, B = 16. Keeps AF.
word
        push af
        ld a,(InputEnd+1)
        cp h
        jr z,wordNear
        ld a,l
        inc a
        jr z,wordNear
        ld a,(hl)
        inc hl
        ld ixl,a
        ld a,(hl)
        inc hl
        jr wordReady
wordNear
        call wordByte
        ld ixl,a
        call wordByte
wordReady
        ld ixh,a
        ld b,16
        pop af
        ret

; Hrust 1 fetches its next bit word eagerly. Its end code can consume the last bit of the last word, with no
; next word in the block. Return that bit without the speculative read; a subsequent request for bits fails.
wordByte
        ld a,(InputEnd+1)
        cp h
        jr nz,wordRead
        ld a,(InputEnd)
        cp l
        jr nz,wordRead
        push hl
        ld hl,(BytesLeft)
        ld a,h
        or l
        pop hl
        jr nz,wordRefill
        ld a,(WordTail)
        or a
        jp nz,Broken
        inc a
        ld (WordTail),a
        ld b,a                  ;the next bit request calls word again, and fails
        ld ix,0
        pop af                  ;discard wordByte's return address
        pop af                  ;return the flags from the bit already read
        ret
wordRefill
        call Refill
wordRead
        ld a,(hl)
        inc hl
        ret

; getBit returns the next bit of the stream in CF (the places the bits are read in less often).
getBit
        sla c
        ret nz
readBits2
        push af
        call ReadByte
        ld c,a
        pop af                  ;the sentinel bit from SLA C
        rl c                    ;its first bit to CF, the marker bit in
        ret
