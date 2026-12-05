; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

StcHeaderModule       equ #C000
StcHeaderPositions    equ 1
StcHeaderOrnaments    equ 3
StcHeaderPatterns     equ 5
StcHeaderSamples      equ 27
StcHeaderOrnamentSize equ 33
StcHeaderPatternSize  equ 7

; CF for the STC player's header, ornament zero and patterns used by its positions.
; In: HL the number of bytes of the file in the window. Out on success: B zero.
CheckStcHeader
        ld (stcHeaderLength),hl
        ld a,(StcHeaderModule)
        or a
        jr z,stcHeaderBad       ;no delay
        ld hl,(StcHeaderModule+StcHeaderOrnaments)
        call stcHeaderOffsetIn
        jr c,stcHeaderBad
        xor a
        ld bc,StcHeaderOrnamentSize
        call stcHeaderItemIn    ;ornament 0 (Init's)
        jr c,stcHeaderBad
        ld hl,(StcHeaderModule+StcHeaderPatterns)
        call stcHeaderOffsetIn
        jr c,stcHeaderBad
        ld (stcHeaderPatternsAt),hl
        ld hl,(StcHeaderModule+StcHeaderPositions)
        call stcHeaderOffsetIn
        jr c,stcHeaderBad
        ld de,StcHeaderModule
        add hl,de
        call stcHeaderAddressIn
        jr c,stcHeaderBad
        ld b,(hl)               ;the positions less 1
        inc b
stcHeaderPosition               ;each position's pattern in the patterns' list
        inc hl
        inc hl
        call stcHeaderAddressIn ;its transposition in the file
        jr c,stcHeaderBad
        dec hl
        ld a,(hl)
        inc hl
        push hl
        push bc
stcHeaderPatternsAt equ $+1
        ld hl,0
        ld bc,StcHeaderPatternSize
        call stcHeaderItemIn
        pop bc
        pop hl
        jr c,stcHeaderBad
        djnz stcHeaderPosition
        scf
        ret
stcHeaderBad
        or a
        ret

; stcHeaderOffsetIn: CF if the module's offset HL is in its header or past the file. Spoils DE.
stcHeaderOffsetIn
        ld de,StcHeaderSamples
        or a
        sbc hl,de
        add hl,de               ;CF: below it
        ret c
        ld de,(stcHeaderLength)
        sbc hl,de
        add hl,de
        ccf
        ret

; stcHeaderAddressIn: CF if the module's place HL is past the file. Spoils DE.
stcHeaderAddressIn
        push hl
        ld de,StcHeaderModule
        or a
        sbc hl,de
stcHeaderLength equ $+1
        ld de,0
        or a
        sbc hl,de
        ccf
        pop hl
        ret

; stcHeaderItemIn: CF if the BC-byte items from offset HL up to the file's end lack number A in their first byte.
; Spoils DE, HL.
stcHeaderItemIn
        ld de,StcHeaderModule
        add hl,de
stcHeaderItemNext
        call stcHeaderAddressIn
        ret c
        cp (hl)
        ret z
        add hl,bc
        jr nc,stcHeaderItemNext
        ret
