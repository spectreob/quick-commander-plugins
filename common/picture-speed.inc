; SPDX-License-Identifier: MIT (see LICENSE)
;
; Request a speed in IM 1. Older hosts may reject TurboExact; the measured frame selects the fallback.
        macro picture_speed mode
        ld hl,mode
        ld a,plugin.ValTurbo
        call plugin.Put
        endm
