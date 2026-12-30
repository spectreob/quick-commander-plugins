; SPDX-License-Identifier: BSD-3-Clause (see unzx0/LICENSE)
;
; ZX0 v2 standard forward decoder, Einar Saukas and Urusergi.
; HL is the packed parser, DE its fixed slot.

        macro ReaderUnpacker
unpackPageParser
        ld bc,#FFFF             ;the last offset: 1 to start with
        push bc
        inc bc
        ld a,#80
parserLiterals
        call parserElias              ;the length
        ldir                    ;the literals
        add a,a                 ;from the last offset or a new one?
        jr c,parserOffset
        call parserElias              ;the length
parserCopy
        ex (sp),hl              ;the offset, the stream kept
        push hl
        add hl,de               ;the destination less the offset
        ldir
        pop hl
        ex (sp),hl              ;the offset kept, the stream
        add a,a                 ;parserLiterals or a new offset?
        jr nc,parserLiterals
parserOffset
        pop bc                  ;the last offset dropped
        ld c,#FE                ;its high part, negative
        call parserEliasLoop
        inc c
        ret z                   ;the end
        ld b,c
        ld c,(hl)               ;its low part
        inc hl
        rr b                    ;its last bit: the length's first
        rr c
        push bc                 ;the new offset
        ld bc,1                 ;the length
        call nc,parserEliasBacktrack
        inc bc
        jr parserCopy

parserElias                           ;BC = a length (B = 0, C = 0 or #FE: its start)
        inc c
parserEliasLoop
        add a,a                 ;the bits, interlaced: a data bit after each 0
        jr nz,parserEliasSkip
        ld a,(hl)               ;the next 8 bits
        inc hl
        rla
parserEliasSkip
        ret c
parserEliasBacktrack
        add a,a
        rl c
        rl b
        jr parserEliasLoop
        endm
