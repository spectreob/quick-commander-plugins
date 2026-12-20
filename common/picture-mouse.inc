; SPDX-License-Identifier: MIT (see LICENSE)

; Read active-high Kempston buttons. A patched zero mask disables the input.
        macro pictureMouse mask?
        ld a,#FA
        in a,(#DF)
        cpl
mask? equ $+1
        and 0
        endm
