; SPDX-License-Identifier: MIT (see LICENSE)
;
; The music view's bars on lines 19 and 20. The caller supplies Bars at a page boundary.
PeakHold equ 15                 ;frames a peak stays

DrawBars
        ld hl,Bars              ;the bars, 4 bytes each: height, peak, peak time
        ld de,Line20+7*PixelLine+AnalyzerCell ;the bars' bottom
        ld c,%00110000          ;the first from the third pixel: a gap from the scroll box, as the panel's text
drawBar
        ld a,(hl)
        or a
        jr z,drawPeak
        dec (hl)
        push de
        call barUp
        pop de
drawPeak
        inc l
        ld a,(hl)               ;the peak: its pixel at row peak-1 up from the bottom (rows 8..15 in line 19), its
        or a                    ;address at once
        jr z,nextBar
        push de
        dec a
        cp 8
        jr c,peakRow
        ld b,a
        ld a,e
        sub Columns      ;line 19
        ld e,a
        ld a,b
        sub 8
peakRow
        neg
        add a,d
        ld d,a
        ld a,(de)
        or c
        ld (de),a
        pop de
        inc l
        dec (hl)                ;the peak time
        jr nz,peakHeld
        dec l
        ld a,(hl)
        dec (hl)                ;the peak goes down
        inc l
        srl a
        srl a
        jr nz,setPeakTime
        inc a
setPeakTime
        ld (hl),a
peakHeld
        dec l
nextBar
        rrc c
        rrc c
        jr nc,sameScreenByte
        inc e
sameScreenByte
        inc l
        inc l
        inc l
        ld a,l
        cp BarsShown*4
        jr c,drawBar
        ret


; ClearDots clears the analyzer's cells (lines 19 and 20, cells AnalyzerCell on: panel.ClearDots' in QC); ClearRows
; clears 8 pixel rows of B bytes from HL. Spoil AF, BC, HL.
ClearDots
        ld hl,Line19+AnalyzerCell
        ld b,32-AnalyzerCell
        call ClearRows
        ld hl,Line20+AnalyzerCell
        ld b,32-AnalyzerCell
ClearRows
        ld c,8
clearRow
        push hl
        push bc
clearByte
        ld (hl),0
        inc l
        djnz clearByte
        pop bc
        pop hl
        inc h
        dec c
        jr nz,clearRow
        ret

; barUp draws A (1..16) pixels of a bar (C its mask) up from DE, the last pixel line of line 20: those of line 20,
; then the rest in line 19, a pixel line up by DEC D.
; Spoils AF, B, DE.
barUp
        ld b,a
        sub 8
        jr c,barRows            ;within line 20
        jr z,barRows
        ld b,8
        push af
        call barRows
        pop af
        ld b,a
        ld a,e
        sub Columns      ;line 19's last pixel line: D as line 20's
        ld e,a
        ld d,high (Line20+7*PixelLine)
        assert high (Line19+7*PixelLine) == high (Line20+7*PixelLine)
barRows
        ld a,(de)
        or c
        ld (de),a
        dec d
        djnz barRows
        ret

AnalyzerCell    equ PositionCell ;the analyzer's and the position bar's first cell, the info panel's
BarsShown       equ (PositionWidth*8-2)/2 ;the bars, 2 pixels each from the panel's third pixel
