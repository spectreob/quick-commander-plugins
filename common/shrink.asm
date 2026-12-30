; SPDX-License-Identifier: MIT (see LICENSE)
;
; A picture made smaller to the screen: PictureWide x PictureHigh pixels, ScreenWide x ScreenHigh at most with the
; sides' proportion kept, a smaller picture as it is. A pixel is the mean of 2 of the file's, side by side; a line is
; one of the file's rows. The includer gives FileWide, FileHigh and PixelBytes (a pixel's bytes in the row), and
;   RowPixels       (a word) where the row's first pixel is
;   PictureTaps     ScreenWide*2 bytes: for each of the result's pixels the address of its first one in the row
;   PictureLine     the line made, ScreenWide*3 bytes: blue, green and red of each pixel
;   PicturePalette  from an address #xx00: 256 bytes of blue by the pixel's byte, of green, of red
;   TapsFromLast, by define: a colour of 3 bytes and more is told from its last byte back
; ShrinkSizes: the sizes, the steps and the taps; TapAt+2 is the file's row for the first line. ShrinkNext: for the next
; one. They keep IY. SamplePalette, SampleColours: the row to PictureLine, the interrupts off. They keep IX, IY.
ScreenWide      equ 320
ScreenHigh      equ 200

ShrinkSizes
        ld bc,(FileWide)        ;by the width or by the height
        ld de,ScreenHigh
        call Multiply
        push de
        push hl
        ld bc,(FileHigh)
        ld de,ScreenWide
        call Multiply
        pop bc                  ;width*200 against height*320
        ld a,c
        sub l
        ld a,b
        sbc a,h
        pop bc
        ld a,c
        sbc a,e
        ld a,b
        sbc a,d
        jr nc,sizeByWidth
        ld hl,(FileHigh)        ;by the height
        ld de,ScreenHigh
        call sizeSmaller
        jr nc,sizeSame
        ld (PictureHigh),de
        ld bc,(FileWide)
        call sizeOther
        ld (PictureWide),hl
        jr sizeSteps
sizeByWidth
        ld hl,(FileWide)
        ld de,ScreenWide
        call sizeSmaller
        jr nc,sizeSame
        ld (PictureWide),de
        ld bc,(FileHigh)
        call sizeOther
        ld (PictureHigh),hl
        jr sizeSteps
sizeSame
        ld hl,(FileWide)
        ld (PictureWide),hl
        ld hl,(FileHigh)
        ld (PictureHigh),hl
sizeSteps
        ld hl,(FileHigh)
        ld bc,(PictureHigh)
        call sizeStep           ;the step from line to line, the first at its half
        ld (tapStep),hl
        ld (tapStep+2),de
        call sizeHalf
        ld (TapAt),hl
        ld (TapAt+2),de

        ld hl,(FileWide)
        ld bc,(PictureWide)
        call sizeStep
        ld (tapAcross),hl
        ld (tapAcross+2),de
        call sizeHalf
        push de
        push hl
        ld a,(PixelBytes)       ;the second one's distance: half of the step rounded,
        ld b,a
        ld de,#4000             ;up from 3/4: less than one and a half, so within the row
        add hl,de
        pop hl
        pop de
        push de
        push hl
        ld hl,0
        adc hl,de
        ex de,hl
        ld hl,0
distancePixel
        add hl,de
        djnz distancePixel
        ld (tapPair),hl
        pop hl
        pop de
        call sizeHalf
        ld ix,PictureTaps
        ld bc,(PictureWide)
tapPixel
        push bc
        call tapPlace
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,tapPixel
        ret
; tapPlace: the address of the pixel DE to IX, DEHL (the fraction in HL) to the next
tapPlace
        push hl
        push de
        ld a,(PixelBytes)
        ld b,a
        ld hl,(RowPixels)
placePixel
        add hl,de
        djnz placePixel
        ifdef TapsFromLast
        cp 3
        jr c,placeFirst         ;3 and 4 bytes: from the last one back
        dec a
        ld c,a
        add hl,bc
placeFirst
        endif
        ld (ix+0),l
        ld (ix+1),h
        inc ix
        inc ix
        pop de
        pop hl
        ld bc,(tapAcross)
        add hl,bc
        ex de,hl
        ld bc,(tapAcross+2)
        adc hl,bc
        ex de,hl
        ret
sizeSmaller                     ;CF: HL more than DE
        ld a,e
        sub l
        ld a,d
        sbc a,h
        ret
sizeOther                       ;HL = BC*DE/the side HL held, 1 at least
        push hl
        call Multiply
        pop bc
        call Divide
        ld a,h
        or l
        ret nz
        inc l
        ret
sizeStep                        ;DEHL = HL*65536/BC
        ex de,hl
        ld hl,0
        jp Divide
sizeHalf                        ;DEHL = its half
        srl d
        rr e
        rr h
        rr l
        ret
; Multiply: DEHL = BC*DE. Spoils A
Multiply
        ld hl,0
        ld a,16
multiplyBit
        add hl,hl
        rl e
        rl d
        jr nc,multiplyNone
        add hl,bc
        jr nc,multiplyNone
        inc de
multiplyNone
        dec a
        jr nz,multiplyBit
        ret
; Divide: DEHL = DEHL/BC. Spoils A
Divide
        ld a,32
        exx
        ld hl,0
        exx
divideBit
        add hl,hl
        rl e
        rl d
        push bc
        exx
        pop de
        adc hl,hl
        jr c,divideTakes
        or a
        sbc hl,de
        jr nc,divideTaken
        add hl,de
        exx
        jr divideNext
divideTakes
        or a
        sbc hl,de
divideTaken
        exx
        inc l
divideNext
        dec a
        jr nz,divideBit
        ret

; the samples of a row: SP the pixels' addresses, HL' the result's line
        macro sampleMean        ;the mean of a channel of DE's and HL's pixels
        ld a,(de)
        add a,(hl)
        rra
        exx
        ld (hl),a
        inc hl
        exx
        endm
        macro sampleStart
        ld (sampleStack),sp
        ld bc,(PictureWide)
        ld a,c
        or a
        jr z,.full
        inc b
.full
        ld d,b
        ld b,c
        ld hl,PictureLine
        exx
        ld bc,(tapPair)
        ld sp,PictureTaps
        endm
        macro samplePair        ;DE, HL the two pixels
        pop de
        ld h,d
        ld l,e
        add hl,bc
        endm
        macro sampleEnd again
        exx
        djnz .again
        dec d
        jp z,sampleDone
.again
        exx
        jp again
        endm

SampleColours                   ;3 bytes a pixel in the line's order, or the other way round (TapsFromLast)
        sampleStart
coloursNext
        samplePair
        sampleMean
        dup 2
        ifdef TapsFromLast
        dec hl
        dec de
        else
        inc hl
        inc de
        endif
        sampleMean
        edup
        sampleEnd coloursNext

SamplePalette
        sampleStart
paletteNext
        samplePair
        ld l,(hl)
        ld a,(de)
        ld e,a
        ld h,high PicturePalette
        ld d,h
        sampleMean
        inc h
        inc d
        sampleMean
        inc h
        inc d
        sampleMean
        sampleEnd paletteNext

sampleDone
        exx
sampleStack equ $+1
        ld sp,0
        ret

ShrinkNext
        ld hl,TapAt
        ld de,(tapStep)
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ld de,(tapStep+2)
        ld a,(hl)
        adc a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        ret

PictureWide     dw 0            ;the result's size
PictureHigh     dw 0
TapAt           ds 4            ;the row of the next line, the fraction first
tapStep         ds 4
tapAcross       ds 4            ;and from pixel to pixel
tapPair         dw 0
