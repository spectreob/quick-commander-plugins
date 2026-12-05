; SPDX-License-Identifier: MIT (see LICENSE)
;
; The position bar's geometry. Line21 and PixelLine are supplied by the view.

PositionCell    equ 24
PositionWidth   equ 8
PositionBar     equ Line21+PixelLine+PositionCell

; PositionBorder fills the line with A, leaving out the first two pixels by the scroll box.
PositionBorder
        ld hl,PositionBar+PositionWidth-1
        ld b,PositionWidth
positionBorderByte
        ld (hl),a
        dec l
        djnz positionBorderByte
        inc l
        res 7,(hl)
        res 6,(hl)
        ret
