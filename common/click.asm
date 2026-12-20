; SPDX-License-Identifier: MIT (see LICENSE)
;
; Click the beeper with the border black when the host's ControlClick bit is set.
; The caller supplies click (zero or ControlClick). Spoils AF, BC.
Beep
        ld a,(Click)
        or a
        ret z
        ld b,9
        ld a,8
beepWave
        ld c,8
        out (#FE),a
        xor #10
beepWait
        dec c
        jr nz,beepWait
        djnz beepWave
        ret
