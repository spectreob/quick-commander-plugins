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
        ld (mouseVisible),a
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

        ifndef CELL_MOUSE
; XOR the same pixels before redrawing or closing the viewer.
MousePointer
        ld a,(mouseVisible)
        or a
        ret z
        ld hl,(MousePlace)
        ld d,h
        ld e,l
        ld ix,mouseShape
        ld b,7
mouseRow
        ld a,d
        cp 192
        ret nc
        ld a,d
        and #C0
        rrca
        rrca
        rrca
        or #40
        ld h,a
        ld a,d
        and 7
        or h
        ld h,a
        ld a,d
        and #38
        rlca
        rlca
        ld l,a
        ld a,e
        rrca
        rrca
        rrca
        and #1F
        or l
        ld l,a
        ld a,e
        and 7
        ld c,0
        jr z,mousePixels
        push de
        ld d,a
        ld a,(ix)
mouseShift
        srl a
        rr c
        dec d
        jr nz,mouseShift
        pop de
        jr mouseLeftByte
mousePixels
        ld a,(ix)
mouseLeftByte
        xor (hl)
        ld (hl),a
        ld a,l
        and #1F
        cp #1F
        jr z,mouseNextRow
        inc l
        ld a,c
        xor (hl)
        ld (hl),a
mouseNextRow
        inc ix
        inc d
        djnz mouseRow
        ret

mouseShape      db #80,#C0,#E0,#F0,#F8,#D0,#88
        endif
mouseActive     db 0
MouseVisible equ mouseVisible

mouseVisible    db 0
mouseCounters   dw 0
MousePlace      dw 96*256+128
