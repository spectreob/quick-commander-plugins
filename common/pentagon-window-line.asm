; SPDX-License-Identifier: MIT (see LICENSE)
;
; Copy 16 attributes to a window in 224 T-states. The caller patches the two stack addresses.

ExactLineCode
        ld sp,0                 ;the next line's window in Attrs
        pop af
        pop bc
        pop de
        pop hl
        exx
        ex af,af'
        pop af
        pop bc
        pop de
        pop hl
        ld sp,0                 ;past its place on the screen
        push hl
        push de
        push bc
        push af
        exx
        ex af,af'
        push hl
        push de
        push bc
        push af
        ds 5                    ;NOPs: 224 T-states
ExactLineSize equ $-ExactLineCode
        assert ExactLineSize == 31
