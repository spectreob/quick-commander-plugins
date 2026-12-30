; SPDX-License-Identifier: MIT (see LICENSE)
;
; Track the Kempston counters and draw a reversible pointer. MousePlace holds Y in H and X in L.
MouseInit
        ld a,plugin.FnMouse
        call plugin.Call
        ret c
        ld (mouseCounters),hl
        ld a,1
        ld (mouseActive),a
        ret

MousePoll
        ld a,(mouseActive)
        or a
        ret z
        ld a,plugin.FnMouse
        call plugin.Call
        ret c
        ld de,(mouseCounters)
        ld (mouseCounters),hl
        ld a,l
        sub e
        ld e,a
        ld a,h
        sub d
        ld d,a
        or e
        ret z
        ld a,1
        ld (MouseVisible),a
        ld hl,(MousePlace)
        ld a,l
        add a,e
        bit 7,e
        jr z,mouseXEdge
        ccf
mouseXEdge
        jr nc,mouseXSet
        ld a,255
        jr z,mouseXSet
        xor a
mouseXSet
        ld l,a
        ld a,h
        add a,d
        bit 7,d
        jr z,mouseYEdge
        ccf
mouseYEdge
        jr nc,mouseYBound
        ld a,191
        jr z,mouseYSet
        xor a
        jr mouseYSet
mouseYBound
        cp 192
        jr c,mouseYSet
        ld a,191
mouseYSet
        ld h,a
        ld (MousePlace),hl
        ret

; The tip is at (1,1). A set mask bit keeps the screen's pixel.
        macro MouseArrowRows emitRow
        emitRow #00,#1F
        emitRow #40,#0F
        emitRow #60,#07
        emitRow #70,#03
        emitRow #78,#01
        emitRow #7C,#01
        emitRow #70,#01
        emitRow #58,#03
        emitRow #18,#03
        emitRow #00,#C3
        endm
MouseArrowLines equ 10

        ifndef CELL_MOUSE
; Toggle the QC arrow. Its saved position and bytes belong to the drawn frame.
MousePointer
        ld a,(MousePointerLines)
        or a
        jp nz,mouseRestore
        ld hl,(MouseHeld)       ;a held button scrolls: the pointer stays off the screen till its release
        dec h                   ;MouseVisible
        ld a,h
        or l
        ret nz
        ld hl,(MousePlace)
        ld a,h
        or l
        ret z
        ld a,l
        sub 1
        adc a,0
        ld c,a
        ld a,h
        sub 1
        adc a,0
        call #22B0              ;BASIC PIXEL-ADD after its bounds check: HL address, B row, A shift
        ld (mouseScreen),hl
        ex de,hl
        ld c,a
        ld a,192
        sub b
        cp MouseArrowLines
        jr c,mouseLines
        ld a,MouseArrowLines
mouseLines
        ld (MousePointerLines),a
        push af
        ld a,7
        sub c
        ld (mouseRotateAt),a
        ld b,c
        inc b
        ld a,#FF
        jr mouseMaskTest
mouseMask
        srl a
mouseMaskTest
        djnz mouseMask
        ld (mouseLeftBits),a
        cpl
        ld (mouseRightBits),a
        pop af
        ld b,a
        ld hl,MouseArrow
        ifdef MOUSE_SPLIT_ZX
        jp mouseDrawRow
        endif

        macro MouseZxDraw
mouseDrawRow
        push bc
        ld a,(hl)
        inc hl
        call mouseRotate
        ld c,a
        ld a,(hl)
        inc hl
        call mouseRotate
        ld b,a
        ld a,(de)
        ld (hl),a
        and b
        or c
        xor (hl)
mouseLeftBits equ $+1
        and 0
        xor (hl)
        ld (de),a
        inc hl
        inc e
        ld a,e
        and 31
        jr z,mouseDrawNext
        ld a,(de)
        ld (hl),a
        and b
        or c
        xor (hl)
mouseRightBits equ $+1
        and 0
        xor (hl)
        ld (de),a
mouseDrawNext
        inc hl
        dec e
        ifdef MOUSE_NEXT_LINE
        call MOUSE_NEXT_LINE
        else
        call mouseNextLine
        endif
        pop bc
        djnz mouseDrawRow
        ret
        ifndef MOUSE_NEXT_LINE
mouseNextLine
        inc d
        ld a,d
        and 7
        ret nz
        ld a,e
        add a,32
        ld e,a
        ret c
        ld a,d
        sub 8
        ld d,a
        ret
        endif
        endm

        macro MouseZxRestore
mouseRestore
        ld b,a
        xor a
        ld (MousePointerLines),a
mouseScreen equ $+1
        ld de,0
        ld hl,MouseArrow+2
mouseRestoreRow
        ld a,(hl)
        ld (de),a
        inc hl
        inc e
        ld a,e
        and 31
        jr z,mouseRestoreNext
        ld a,(hl)
        ld (de),a
mouseRestoreNext
        inc hl
        inc hl
        inc hl
        dec e
        ifdef MOUSE_NEXT_LINE
        call MOUSE_NEXT_LINE
        else
        call mouseNextLine
        endif
        djnz mouseRestoreRow
        ret

        endm

; Each row has ink, a keep mask and two saved screen bytes.
        macro MouseZxRow ink,keep
        db ink,keep,0,0
        endm

        macro MouseZxShape
mouseRotate
mouseRotateAt equ $+1
        jr mouseRotateBits
mouseRotateBits
        dup 7
        rrca
        edup
        ret

MouseArrow
        MouseArrowRows MouseZxRow
        assert ($-MouseArrow)/4 == MouseArrowLines
        endm

        ifndef MOUSE_SPLIT_ZX
        MouseZxDraw
        MouseZxRestore
        MouseZxShape
        endif
MousePointerLines db 0
        endif
mouseActive     db 0
        ifndef MOUSE_WORK_FIELDS
MouseHeld       db 0            ;the command of the held button, 0 none
MouseVisible    db 0            ;right after MouseHeld (MousePointer)
        endif
mouseCounters   dw 0
MousePlace      dw 96*256+128
