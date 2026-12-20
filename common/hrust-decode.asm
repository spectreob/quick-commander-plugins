; SPDX-License-Identifier: MIT (see LICENSE)
;
; Token readers for Hrust 1 and Hrust 2. ReadByte, takeByte and Refill supply the stream.
; The caller defines the output routines and handles the stream's end.

CopyLiteral
        takeByte
        exx
        ld (de),a
        inc e
        call z,OutNext
CopyDone
        exx
nextToken
        sla c                   ;the next bit
        jr nz,tokenBit
        call readBits2
tokenBit
        jr c,CopyLiteral

        ld b,1                  ;B = base of the current group: 1, 4, 7, 10, 13, 16
lengthGroup
        ld a,%01000000          ;marker: read 2 bits
lengthBit
        sla c
        jr nz,lengthBitGot
        call readBits2
lengthBitGot
        rla
        jr nc,lengthBit
        cp e                    ;GroupMore
        jr c,lengthCode
        add a,b                 ;next group: B + 3
        ld b,a
        xor d                   ;GroupEnd
        jr nz,lengthGroup
lengthCode ;code 1..3, 5..16 = length 1..3, 4..15; code 4 (B = 4): runOrLongLength
        add a,b
        cp 4
        jr z,runOrLongLength
        adc a,#FF               ;above 4: one less

checkLength
        cp 2
setLength
        exx
        ld c,a                  ;alternate BC = length (B is 0 or set by runOrLongLength)
        ld h,#FF                ;offset high byte, unless a long offset sets it
        exx
        jr c,oneByteMatch       ;length 1 (B = 1): offset in 3 bits
        jr z,readOffsetLow      ;length 2: offset -256..-1 in one byte
        call getBit
        jr c,readOffsetLow      ;bit 1: the same one-byte offset
        ld a,%01111111          ;bit 0: long offset, its high byte starts with 2 bits
        ld b,2
        jr getBits

runOrLongLength ;B = 4. Bit 0: a literal run; bit 1: a length byte (0 = end, 1..15 = high byte of a longer length)
        call getBit
        ld a,d                  ;%00010000: read 4 bits
        jr nc,getBits
        call ReadByte
        cp d                    ;16..255: the length itself
        jr nc,checkLength
        or a
        jp z,Finish
        exx
        ld b,a
        exx
        call ReadByte           ;its low byte: a length of 256 and more
        or a                    ;setLength's long path needs NC
        inc b                   ;NZ (B: 4), NC (OR A): on as a length of 3 and more
        jr setLength

oneByteMatch
        ld a,%00111111          ;read 3 bits: offset %11111xxx = -8..-1
getBits ;shift bits into A until the marker falls out; then by B: 1 = oneByteMatch, 2 = longOffset, 4 = literalRun
        sla c
        jr nz,getBitsGot
        call readBits2
getBitsGot
        rla
        jr nc,getBits
        djnz longOffset
        jr copyMatch

longOffset
        djnz literalRun         ;B was 4: we came from runOrLongLength
        ld b,a                  ;-4..-1: the number of bits that follow
        sbc a,a                 ;A = #FF (CF is set)
offsetHighBit
        sla c
        jr nz,offsetBitGot
        call readBits2
offsetBitGot
        rla
        dec a
        inc b
        jr nz,offsetHighBit
        cp WholeHighByte
        jr nz,setOffsetHigh
        call ReadByte
setOffsetHigh
        exx
        ld h,a
        exx
readOffsetLow
        call ReadByte
copyMatch
        exx
copyAlt                         ;the same, the alternate set in already
        ld l,a
        ifdef HrustCheckedOutput
        call MatchFar
        jr copyEnd
        else
        add hl,de               ;HL = output + offset (negative)
        jr nc,copyFar           ;before the page
        ld a,h
        cp high Window
        jr c,copyFar            ;before the page
        ld a,e
        add a,c
        ld a,d
        adc a,b
        jr c,copyFar            ;to the page's end or past it (past the data's end: Finish, OutNext)
        ldir
        endif
copyEnd
CopyTarget equ $+1
        jp CopyDone             ;Hrust 1: CopyBack

        ifndef HrustCheckedOutput
copyFar                         ;a match from a page before or to its page's end: by places
        or a
        sbc hl,de               ;the offset again
        call MatchFar
        jr copyEnd
        endif

literalRun                      ;A = 4 bits n (both formats'): 2*(n+6) = 12..42 bytes
        add a,6
        rla
        push bc
        push de
        ld c,a
        ld a,(InputEnd+1)
        cp h
        jr z,literalTail
        ld a,l
        add a,c
        jr c,literalTail        ;stay within the current input page
        ld a,c
        exx
        ld b,a
        add a,e
        jr c,literalTailAlt     ;stay within the current output page (OutNext checks its end)
        push de
        ld a,b
        ld b,0
        exx
        pop de
        ld b,0
        ld c,a
        ldir
        push de
        exx
        pop de
        exx
        pop de
        pop bc
        exx
        jp copyEnd
literalTailAlt
        exx
literalTail
        ld a,c
        pop de
        pop bc
        exx
        ld b,a                  ;alternate B: 0 again at the end
literalRunByte
        exx
        takeByte
        exx
        ld (de),a
        inc e
        call z,OutNext
        djnz literalRunByte
        jr copyEnd

; Hrust 1's offsets (Unpack1 below): A = the length's low byte (its high one in the alternate B); CF: length 1, Z: 2,
; NC NZ: 3 and more. Then: length 1, an offset in 3 bits; 2, 2 bits: %00 high byte #FD, %01 #FE, %10 #FF, %11 5 bits;
; 3 and more, 2 bits: %00 #FE, %01 #FF, %10 5 bits, %11 a long one (D's bits under ones). The offsets in bits are
; %111xxxxx (-32..-1) and %11111xxx (-8..-1); after a high byte, the low one from the stream.
length1
        ld c,a                  ;C and the alternate C = the length's low byte
        exx
        ld c,a
        exx
        ld a,%10111111          ;2 bits (bits1, A = %111111xx; RRCA: 3 bits)
        jr c,short1
        call bits1              ;(keeps Z)
        jr z,kind2
        inc a                   ;3 and more: %11 to 0, the rest to length 2's for the next one
        add a,d
        jr nc,long1             ;%11: D's bits
        sub d
kind2
        inc a                   ;%11 to 0
        jr nz,offsetHigh
        ld a,%11101111          ;RRCA: 5 bits
short1
        rrca
        cp a                    ;Z: A = the offset (its high byte #FF)
long1
        call bits1
offsetHigh                      ;Z: A = the offset's low byte, its high #FF; NZ: A = the high byte
        exx
        ld h,#FF
        jp z,copyAlt
        ld h,a
        exx
        add a,1                 ;CF: #FF, where a low byte from #E0 up isn't one (a pair, pair1, or widen)
        jp nc,readOffsetLow
        call ReadByte
        cp #E0
        jp c,copyMatch
        rlca                    ;RLCA, XOR the length's low byte, +1 (Hrumer's): 0 widens, else less 16 the low byte
        xor c                   ;of a pair's offset
        inc a
        jr nz,pairOffset
        rrc d                   ;the long offsets' high parts a bit more
        jr next1

; Unpack1 unpacks Hrust 1's block (HL = its stream, the first word of bits; alternate DE = the output, B = 0), as
; Hrumer's DEHRUST does. Registers: HL = stream, IX = the word of bits (ADD IX,IX), B = its bits left (word), D = how
; many bits a long offset's high part takes: its zero's place (bits1; 2 bits at first, RRC D one more), C and E counts;
; the alternate set as Hrust 2's.
Unpack1
        call word
        ld d,%10111111
literal1
        takeByte
        exx
        ld (de),a
        inc e
        call z,OutNext
CopyBack                        ;copyMatch's way on to Hrust 1's next token
        exx
next1
        add ix,ix               ;the next bit: 1 a literal (here as often as they come: no CALL but at a word's end)
        djnz bitGot1
        call word
bitGot1
        jr c,literal1
        ld e,1                  ;the tree of lengths, Hrust 2's (lengthGroup): E = the group's base
group1
        ld a,%10000000          ;2 bits
        call bits1
        cp GroupMore
        jr c,code1
        add a,e
        ld e,a
        xor GroupEnd
        jr nz,group1
code1                           ;code 1..3, 5..16 = length 1..3, 4..15; code 4: special1
        add a,e
        cp 4
        jr z,special1
        adc a,#FF               ;above 4: one less
        cp 2
toLength1
        jr length1

special1                        ;code 4 (E = 4, Z): %1 a pair by 4 bits, %01 a run of literals by 4 bits, %00 7 bits
        ld a,%01111111          ;1 bit (A = %1111111x), twice at most
special1Bit
        call bits1
        rra                     ;A = %01111111 again
        jr c,fourBits           ;the first bit Z: a pair; the second NZ: a run
        dec e
        bit 0,e
        jr nz,special1Bit       ;E = 3: the second bit
        ld a,%11111100          ;7 bits: 15 the end, 16..127 the length, 0..14 its high byte, the low one follows
        call bits1
        cp 15
        ifdef HrustCheckedOutput
        jp z,Finish
        else
        jr z,Finish
        endif
        jr nc,toLength1
        exx
        ld b,a
        exx
        call ReadByte
        ld c,a
        exx
        or b                    ;NC
        exx
        jr z,Finish             ;length 0, a broken block's (zeros): the end (the data's length then not the header's)
        ld a,c
        dec e                   ;NZ: a length of 3 and more
        jr toLength1

fourBits
        ld a,%11100000          ;4 bits n
        call bits1
        jp nz,literalRun
pairOffset
        sub 16                  ;a pair's offset: -16..-1
pair1                           ;A = the low byte of an offset (high #FF): a byte from there, one from the stream, one
        ld e,a                  ;from there again (2 bytes on)
        ld c,2
pairByte
        ld a,e
        exx
        ld h,#FF
        ld l,a
        ifdef HrustCheckedOutput
        ld bc,1
        call MatchFar
        else
        add hl,de
        ld a,h
        cp high Window
        jr c,pairFar            ;a page before
        ld a,(hl)
        ld (de),a
        inc e
        call z,OutNext
pairWritten
        endif
        exx
        dec c
        jr z,next1
        call ReadByte
        exx
        ld (de),a
        inc e
        call z,OutNext
        exx
        jr pairByte

        ifndef HrustCheckedOutput
pairFar                         ;the pair's byte from a page before: by places
        or a
        sbc hl,de               ;its offset
        ld bc,1
        call MatchFar
        jr pairWritten
        endif
