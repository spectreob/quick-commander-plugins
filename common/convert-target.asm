; SPDX-License-Identifier: MIT (see LICENSE)
;
; Check the destination panel before asking for a result name.
        macro checkConvertTarget refuse?
        xor a
        call savefile.Target
        ld hl,badOutput
        jp c,refuse?
        endm

        macro convertTargetText
badOutput
        db "Not into an SCL or a tape.",0
        endm
