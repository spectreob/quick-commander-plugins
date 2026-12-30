; SPDX-License-Identifier: MIT (see LICENSE)
;
; Find where a BASIC program ends in the unpacked data, for its TR-DOS catalogue entry: START is the program with its
; variables, LENGTH the program. The data goes through a page at a time as it is written. A line is its number (the high
; byte below #40, high byte first), its length and its text with #0D last. The variables follow. TR-DOS then writes #80
; #AA and the autostart line's number, and code may come after that. Loaders often keep false line lengths or code among
; the lines, so the entry comes from what can be told, the surest first:
;   - whole lines to the file's end, or whole variables past them to #80 #AA or to the file's end;
;   - the first #80 #AA with a line's number after it, not far past the whole lines: START and LENGTH both;
;   - the file's length, if it is not of whole sectors: it was packed or copied without the rest of its last one;
;   - the whole lines.
programNumbers  equ #40         ;a line number's high byte is below it
programTail     equ #AA         ;after the variables' #80
programFar      equ 2048        ;a later mark is some code's
programMost     equ #FF00       ;a TR-DOS file's bytes
programNoMark   equ #FFFF

; Z if the output's name, as the user has left it, is a BASIC program's: B alone. Spoils A, HL.
programType
        ld hl,Name+9
        ld a,"B"
        cp (hl)
        ret nz
        inc hl
        ld a," "
        cp (hl)
        ret nz
        inc hl
        cp (hl)
        ret

; Look through BC bytes (1..#4000) of the current page, at Window. Keeps BC. Spoils AF, DE, HL.
ProgramPage
        call programType
        ret nz
        push bc
        call programResume
        pop bc
        push bc
        call programMarks
        pop bc
        ld hl,(programBase)
        add hl,bc
        ld (programBase),hl
        ret nc
        ld a,1
        ld (programLong),a
        ret
programResume
        ld hl,Window
        ld de,(programAt)
        push de
        ret

; The next byte in A. At the page's end the call is left to be made again on the next page. HL: the data, BC: the
; bytes left in the page. Spoils F, DE. The callers keep nothing on the stack.
programByte
        pop de
        ld a,b
        or c
        jr z,programTurn
        push de
        ld a,(hl)
        inc hl
        dec bc
        ret
programTurn
        dec de
        dec de
        dec de
programWait                     ;go on at DE with the next page
        ld (programAt),de
programDone
        ret

; Pass programSkip bytes, then go to programNext.
programPass
        ld de,(programSkip)
        ld a,d
        or e
        jr z,programPassed
        ld a,b
        or c
        ld de,programPass
        jr z,programWait
        ld de,(programSkip)
        push hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        jr c,programPassOn
        ld b,h
        ld c,l
        pop hl
        add hl,de
programPassed
        ld de,(programNext)
        push de
        ret
programPassOn                   ;past the page: HL less the bytes still to pass
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld (programSkip),hl
        pop hl
        ld de,programPass
        jr programWait

programFirst                    ;the file's first byte
        call programByte
        cp programNumbers
        jr c,programNumber
        ld (programNot),a       ;not 0: no program
        jr programStop
programLine
        call programByte
        cp programNumbers
        jr nc,programVariable
programNumber
        call programByte
        call programByte
        ld (programSkip),a
        call programByte
        ld (programSkip+1),a
        ld de,(programSkip)
        ld a,d
        or e
        jr z,programStop
        dec de                  ;its #0D is looked at
        ld (programSkip),de
        ld de,programLineEnd
        ld (programNext),de
        jr programPass
programLineEnd
        call programByte
        cp 13
        jr nz,programStop
        call programPlace
        ld (programEnd),de
        jr programLine
programStop
        ld de,programDone
        jp programWait

; A variable by its first byte, in A.
programVariable
        cp #80
        jr z,programVarsEnd
        and #E0
        ld e,5
        cp #60                  ;a number of a letter's name
        jr z,programPassE
        cp #A0                  ;of a longer one
        jr z,programName
        ld e,18
        cp #E0                  ;a loop's
        jr z,programPassE
        cp #40
        jr c,programStop        ;no variable
        call programByte        ;a string, an array: its length
        ld (programSkip),a
        call programByte
        ld (programSkip+1),a
        jr programPassVar
programName
        call programByte
        rla
        jr nc,programName
        ld e,5
programPassE
        ld d,0
        ld (programSkip),de
programPassVar
        ld de,programVarNext
        ld (programNext),de
        jp programPass
programVarNext
        call programByte
        jr programVariable
programVarsEnd
        call programByte
        cp programTail
        jr nz,programStop
        call programPlace
        dec de
        dec de
        ld (programFull),de
        jr programStop

; DE: the place in the file of the byte at HL. Keeps the others.
programPlace
        push hl
        ld de,(programBase)
        add hl,de
        ld de,-Window
        add hl,de
        ex de,hl
        pop hl
        ret

; The first #80 #AA with a line's number after it, programFar bytes past the whole lines at most, in the page of BC
; bytes: programMark. programSeen has a bit for each of its four bytes that may be begun. Spoils AF, BC, DE, HL.
programMarks
        ld hl,(programEnd)
programLooked equ $+1           ;the whole lines' end the search is from
        ld de,0
        or a
        sbc hl,de
        jr z,programMarkOn      ;HL: from the page's start on
        add hl,de               ;the lines have gone on: search again, past them
        ld (programLooked),hl
        ld de,programNoMark
        ld (programMark),de
        ld de,programFar+4
        ld (programLeft),de
        xor a
        ld (programSeen),a
        ld de,(programBase)
        sbc hl,de               ;(CF 0: XOR's)
programMarkOn
        ld de,(programMark)
        inc de
        ld a,d
        or e
        ret nz                  ;found
        ld a,c
        sub l
        ld c,a
        ld a,b
        sbc a,h
        ld b,a
        ld de,Window
        add hl,de
        push hl
        ld hl,(programLeft)
        or a
        sbc hl,bc
        jr nc,programMarkRoom
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
programMarkRoom
        ld (programLeft),hl
        pop hl
programSeen equ $+1
        ld e,0
programMarkNext
        ld a,b
        or c
        ld a,e
        ld (programSeen),a
        ret z
        dec bc
        ld a,(hl)
        inc hl
        ld d,%0101
        cp #80
        jr z,programMarkByte
        ld d,%0110
        cp programTail
        jr z,programMarkByte
        ld d,%1100
        cp programNumbers
        jr c,programMarkByte
        ld d,%0100              ;the number's low byte may be any
programMarkByte
        ld a,e
        add a,a
        inc a
        and d
        ld e,a
        cp 8
        jr c,programMarkNext
        call programPlace
        ld hl,-4
        add hl,de
        ld (programMark),hl
        ret

; Registers for FnClose: E = 2, HL = START, IX = LENGTH for a program that is one TR-DOS file, else E = 0. D = 0.
ProgramClose
        ld de,0
        call programType
        ret nz
        ld a,(programNot)
        ld hl,programLong
        or (hl)
        ret nz
        ld hl,(programBase)
        ld bc,programMost+1
        or a
        sbc hl,bc
        ret nc
        ld bc,(programEnd)
        ld a,b
        or c
        jr z,programByMark
        ld hl,(programFull)
        ld a,h
        or l
        jr nz,programEntry
        ld hl,(programAt)       ;the file ends with a whole line or variable
        ld de,programLine
        sbc hl,de               ;(CF 0: the OR's)
        jr z,programToEnd
        ld hl,(programAt)
        ld de,programVarNext
        or a
        sbc hl,de
        jr z,programToEnd
programByMark
        ld hl,(programMark)
        inc hl
        ld a,h
        or l
        dec hl
        jr nz,programSame
        ld hl,(programBase)
        ld a,l
        or a
        jr nz,programSame
        ld h,b
        ld l,c
        ld de,0
        ld a,b
        or c
        ret z
programSame                     ;LENGTH as START
        ld b,h
        ld c,l
        jr programEntry
programToEnd
        ld hl,(programBase)
programEntry
        push bc
        pop ix
        ld de,2
        ret

programAt       dw programFirst ;where the next page goes on
programBase     dw 0            ;the bytes before the page
programLong     db 0            ;not 0: 64K of them or more
programNot      db 0
programSkip     dw 0
programNext     dw 0
programEnd      dw 0            ;past the last whole line, 0: none
programFull     dw 0            ;past the variables with #80 #AA after them, 0: not found
programMark     dw programNoMark
programLeft     dw programFar+4 ;the bytes still to search
