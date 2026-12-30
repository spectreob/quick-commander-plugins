; SPDX-License-Identifier: MIT (see LICENSE)

; Divide C:HL by 10. Quotient in C:HL, remainder in A. Spoils B and flags.
Div10
        ld b,24
        xor a
Div10Bits
        add hl,hl
        rl c
        rla
        cp 10
        jr c,div10Next
        sub 10
        inc l
div10Next
        djnz Div10Bits
        ret
