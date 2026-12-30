; SPDX-License-Identifier: MIT (see LICENSE)
;
; A full-screen plugin's screen by lines and cells. The user names Screen (#4000) and Attributes (#5800).
; AttrAt: HL = the attribute of line D's cell at x E. Spoils A.
AttrAt
        ld a,d
        rrca
        rrca
        rrca
        ld l,a
        and 3
        or high Attributes
        ld h,a
        ld a,l
        and #E0
        ld l,a
        ld a,e
        rrca
        rrca
        rrca
        and #1F
        or l
        ld l,a
        ret
; RowAt: HL = line A's pixel line B's first byte.
RowAt
        push af
        and #18
        or high Screen
        or b
        ld h,a
        pop af
        and 7
        rrca
        rrca
        rrca
        ld l,a
        ret
; ByteOf: A = the byte A of the table at HL. Spoils HL.
ByteOf
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
        ret
; Fill: B bytes C from HL. Out: HL past them.
Fill
        ld (hl),c
        inc hl
        djnz Fill
        ret
; Print: B characters from HL at line D, x E (FnPrint). Out: HL past them. Spoils AF, BC.
Print
        ld a,plugin.FnPrint
        jp plugin.Call
