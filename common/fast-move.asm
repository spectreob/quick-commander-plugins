; SPDX-License-Identifier: MIT (see LICENSE)
;
; FastMove: LDIR, faster: the same registers in and out, A spoiled.
FastMove
        xor a
        sub c
        and 15
        jr z,movePiece
        add a,a
        ld (moveInto),a
moveInto equ $+1
        jr $
movePiece
        dup 16
        ldi
        edup
        jp pe,movePiece
        ret
