; SPDX-License-Identifier: MIT (see LICENSE)
;
; A BMP's rows through the shared shrinker to DrawLine. WorkPage, Ready and Finish belong to the screen.
        ifndef BmpPrepareOwn
Prepare         equ BmpHead
        endif
PictureDecode
        call PicturePoll        ;the keys are up: one pressed from now on is taken
        ld hl,BmpRow
        ld (RowPixels),hl
        ld hl,(BmpRowBytes)
        call rowRoom
        ld a,(BmpBits)
        cp 4
        jr nz,decodeSizes
        ld hl,(BmpRowBytes)     ;the unpacked indices follow the packed row
        ld de,BmpRow
        add hl,de
        ld (RowPixels),hl
        ld de,(FileWide)
        add hl,de
        inc hl
        ld de,BmpRow
        or a
        sbc hl,de
        call rowRoom
decodeSizes
        call ShrinkSizes
        ld a,(BmpLength+2)
        or a
        jr nz,decodeParts
        call BmpWhole
        jr c,decodeDamaged
decodeParts
        call Ready
        call PicturePoll
        ld hl,0
        ret c
        ex de,hl
decodeLine
        ld (lineNumber),de
        ld bc,(TapAt+2)
        call BmpTake
        jr c,decodeDamaged
        call ShrinkNext
        ld a,(BmpBits)
        cp 4
        call z,rowSpread
        ld a,(PixelBytes)
        dec a
        push af
        call z,SamplePalette
        pop af
        call nz,SampleColours
        ld de,(lineNumber)
        call DrawLine
        call PicturePoll
        ld hl,0
        ret c
        ld de,(lineNumber)
        inc de
        ld hl,(PictureHigh)
        or a
        sbc hl,de
        jr nz,decodeLine
        call Finish
        or a
        ret
decodeDamaged
        ld hl,textDamaged
        scf
        ret
rowRoom                         ;HL the bytes needed for the row
        ld de,BmpRowMost+1
        or a
        sbc hl,de
        ret c
        pop hl
        ld hl,textWide
        scf
        ret
textDamaged     db "The picture is damaged.",0
textWide        db "The picture is too wide.",0

rowSpread
        ld de,(RowPixels)
        ld hl,BmpRow
        ld bc,(BmpRowBytes)
spreadNext
        ld a,(hl)
        inc hl
        push af
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (de),a
        inc de
        pop af
        and 15
        ld (de),a
        inc de
        dec bc
        ld a,b
        or c
        jr nz,spreadNext
        ret

lineNumber      dw 0
RowPixels       dw 0
        include "fast-move.asm"
        include "bmp-file.asm"
        include "shrink.asm"
        include "picture.asm"
