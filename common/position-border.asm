; SPDX-License-Identifier: MIT (see LICENSE)
;
; The position bar's geometry. Line21 and PixelLine are supplied by the view.

PositionCell    equ plugin.InfoCell
PositionWidth   equ plugin.InfoCells
PositionSteps   equ PositionWidth*8-8 ;the mark's places past the first one: the mark and the gap take 8 pixels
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
