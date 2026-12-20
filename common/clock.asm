; SPDX-License-Identifier: MIT (see LICENSE)
;
; A viewer's read-only CMOS clock. ClockInit takes QC's detected interface and lock value.
; ClockDraw writes HH:MM:SS at DE (D row, E column as used by the viewer's print routine).
ClockInit
        ld a,plugin.ValMachine
        call plugin.Get
        ret c
        bit 0,h
        ret z
        ld a,1                 ;SMUC
        bit 1,h
        jr z,clockSet
        ld a,h
        and #FC                ;Gluk's unlocked port value
clockSet
        ld (clockInterface),a
        ret

ClockDraw
        ld a,(clockInterface)
        or a
        ret z
        push de
        ld l,#0A
        call clockRead
        rlca                    ;the chip is updating
        jr c,clockNotReady
        ld l,#0B
        call clockRead
        ld (clockMode),a
        ld l,0
        call clockRead
        push af
        ld de,clockText
        ld l,4
clockPart
        call clockRead
        bit 2,l
        jr z,clockNumber
        ld b,a
        ld a,(clockMode)
        rrca
        rrca                    ;carry: 24-hour time
        ld a,b
        jr c,clockNumber
        and #7F                 ;12-hour time, high bit is PM
        call clockBinary
        cp 12
        jr nz,clockHalfDay
        xor a
clockHalfDay
        bit 7,b
        jr z,clockDigits
        add a,12
        jr clockDigits
clockNumber
        call clockBinary
clockDigits
        ld b,"0"
clockTens
        sub 10
        jr c,clockOnes
        inc b
        jr clockTens
clockOnes
        add a,10+"0"
        push af
        ld a,b
        ld (de),a
        inc de
        pop af
        ld (de),a
        inc de
        inc de                  ;skip the colon
        dec l
        dec l
        jp p,clockPart
        ld l,0
        call clockRead
        ld b,a
        pop af
        cp b
        jr nz,clockNotReady     ;a rollover while we read, try on the next frame
        pop de
        ld hl,clockText
        ld b,8
        ifdef WIDE_VIEW
        jp WidePrint
        else
        ld a,plugin.FnPrint
        jp plugin.Call
        endif
clockNotReady
        pop de
        ret

; Register B bit 2 selects binary. Convert packed BCD to binary if needed.
clockBinary
        push bc
        ld c,a
        ld a,(clockMode)
        bit 2,a
        ld a,c
        jr nz,clockConverted
        and #F0
        rrca
        rrca                    ;the upper digit times 4
        ld b,a
        rrca                    ;the digit times 2
        add a,b
        add a,b
        ld b,a
        ld a,c
        and #0F
        add a,b
clockConverted
        pop bc
        ret

; Read register L. Keep DE and HL. SMUC ports need the TR-DOS ROM.
clockRead
        ld a,(clockInterface)
        dec a
        jr z,clockSmuc
        inc a
        include "gluk-cmos.asm"
clockSmuc
        push hl
        ld a,l
        ld bc,#DFBA
        ld hl,#3FF0
        call clockDos
        ld b,#FF
        ld a,#F7
        call clockDos
        ld b,#DF
        ld l,#F3
        call clockDos
        push af
        ld b,#FF
        ld l,#F0
        ld a,#77
        call clockDos
        pop af
        pop hl
        ret
clockDos
        push hl
        jp #3D2F

clockInterface  db 0
clockMode       db 0
clockText       db "00:00:00"
