; SPDX-License-Identifier: MIT (see LICENSE)
;
; A BMP's rows by parts of the file: 4, 8 and 24 bits a pixel, no compression, the rows from the bottom up. The includer
; gives shrink.asm's names, picture.asm's PictureRead, fast-move.asm, WorkPage (the work page A at #C000, all else kept)
; and
;   BmpRow          BmpRowMost bytes: a row, in one piece
; The file's parts are read to the work pages 0..3.
; BmpHead: IX the file's block, the file's start at #C000. Out: CF not such a picture; else FileWide, FileHigh, BmpBits,
; PixelBytes, BmpRowBytes and PicturePalette (black past the file's colours). Spoils all but IX, IY.
; BmpWhole: a file under 64K whole to memory. Out: CF a read error. Spoils all.
; BmpTake: the row BC, 0 the top one, to BmpRow. Out: CF a read error or the file ends too early. Spoils all.
BmpWindow       equ #C000
bmpHeaderSize   equ 14+40       ;the file's header and the shortest picture's
bmpPart         equ #FE00       ;the bytes read at once: whole sectors

bmpBad
        scf
        ret
BmpHead
        ld hl,(BmpWindow)
        ld de,-("B"+"M"*256)
        add hl,de
        ld a,h
        or l
        jr nz,bmpBad
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        ld (BmpLength),hl
        ld (BmpLength+2),a
        or a
        jr nz,headLong
        ld de,bmpHeaderSize
        sbc hl,de               ;(CF 0)
        ret c
headLong
        ld hl,bmpZeros
        ld b,bmpZerosEnd-bmpZeros
        ld d,high BmpWindow
headZero
        ld e,(hl)
        inc hl
        ld a,(de)
        or a
        jr nz,bmpBad
        djnz headZero
        ld a,(BmpWindow+14)     ;the picture's header's size, the palette is after it
        cp bmpHeaderSize-14
        ret c
        add a,14                ;(under 256: the largest known one is 124)
        ret c
        ld (bmpPaletteAt),a
        ld hl,(BmpWindow+18)
        ld (FileWide),hl
        ld a,h
        or l
        jr z,bmpBad
        ld hl,(BmpWindow+22)
        ld (FileHigh),hl
        ld a,h
        or l
        jr z,bmpBad
        ld hl,(BmpWindow+10)
        ld (bmpData),hl

        ld de,(FileWide)
        ld a,(BmpWindow+28)
        ld (BmpBits),a
        ld h,d
        ld l,e
        ld c,3
        cp 24
        jr z,headThree
        ld c,1
        cp 8
        jr z,headRow
        cp 4
        jr nz,bmpBad
        inc hl                  ;half a byte a pixel
        ld a,h
        or l
        jr z,headWide
        srl h
        rr l
        jr headRow
headThree
        add hl,de
        jr c,headWide
        add hl,de
        jr c,headWide
headRow
        ld a,c
        ld (PixelBytes),a
        ld (BmpRowBytes),hl
        ld de,3                 ;the rows are of whole double words
        add hl,de
        jr c,headWide
        ld a,l
        and #FC
        ld l,a
        ld (bmpStride),hl
        ld b,h
        ld c,l
        ld de,(FileHigh)
        call Multiply           ;the rows' end; a file that ends before it is for BmpTake to tell
        ld bc,(bmpData)
        add hl,bc
        jr nc,headEnd
        inc de
headEnd
        ld a,d
        or a
        jr nz,headBad
        jr headPalette
headWide                        ;such a row is for BmpRowMost to refuse
        ld hl,#FFFF
        ld (BmpRowBytes),hl
headPalette
        ld hl,PicturePalette
        ld de,PicturePalette+1
        ld bc,3*256-1
        ld (hl),0
        ldir
        ld a,(BmpBits)
        cp 24
        ret z                   ;(NC)
        ld de,16
        cp 4
        jr z,headMost
        ld de,256
headMost
        ld hl,(BmpWindow+46)    ;the colours that are used, 0: all
        ld a,h
        or l
        jr nz,headColours
        ld h,d
        ld l,e
headColours
        ex de,hl
        or a
        sbc hl,de
        ret c
        ld a,e                  ;(0: 256)
        ld (BmpColours),a
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        ld bc,(bmpPaletteAt)
        add hl,bc
        ex de,hl
        ld hl,(BmpLength)
        ld a,(BmpLength+2)
        or a
        jr nz,headColoursIn
        sbc hl,de               ;(CF 0)
        ret c
headColoursIn
        ld h,high BmpWindow
        ld l,c
        ld a,(BmpColours)
        ld b,a
        ld de,PicturePalette
headColour
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        ld a,(hl)
        ld (de),a
        inc hl
        inc hl
        dec d
        dec d
        inc e
        djnz headColour
        or a
        ret
headBad
        scf
        ret
bmpZeros                        ;the bytes that are 0: the high words of the rows' start, of the header's size, the
        db 12,13,15,16,17       ;width and the height (a negative one, the rows from the top, isn't taken), the bits'
        db 20,21,24,25,29       ;high byte, the compression, the colours' high word
        db 30,31,32,33,48,49
bmpZerosEnd

BmpWhole
        ld hl,(BmpLength)
        ld bc,-#4000
        add hl,bc
        jr nc,wholeIn
        ld a,h
        or l
        jr z,wholeIn
        ld b,h
        ld c,l
        ld hl,#4000/256
        ld d,1
        call PictureRead
        ret c
wholeIn
        ld hl,(BmpLength)
        ld (partBytes),hl
        ld hl,0
        ld (partAt),hl
        ld (partAt+1),hl        ;(NC)
        ret

BmpTake
        ld hl,(FileHigh)
        scf
        sbc hl,bc
        ex de,hl
        ld bc,(bmpStride)
        call Multiply
        ld bc,(bmpData)
        add hl,bc
        jr nc,takeAt
        inc de
takeAt                          ;EHL its place in the file
        push hl
        push de
        call takeInPart
        pop de
        pop bc
        jr nc,takeCopy
        ld h,b                  ;the part of the file that ends with the row
        ld l,c
        push bc
        push de
        ld bc,(BmpRowBytes)
        dec bc
        add hl,bc
        jr nc,takeEnd
        inc e
takeEnd
        ld a,h                  ;its last sector's number *2, from its end the part's bytes back
        or 1
        ld l,a
        ld h,e
        ld bc,-(bmpPart/256-1)
        add hl,bc
        jr c,takeFrom
        ld hl,0
takeFrom
        ld (partAt+1),hl
        xor a
        ld (partAt),a
        ld bc,bmpPart
        ld d,a
        call PictureRead
        ld (partBytes),bc
        pop de
        pop hl
        ret c
        call takeInPart
        ret c
takeCopy                        ;HL the row's place in the part
        ld de,BmpRow
        ld bc,(BmpRowBytes)
        ld a,h
        rlca
        rlca
        and 3
        set 7,h
        set 6,h
copyPage
        ld (copyFrom),a
        call WorkPage
        push bc
        xor a                   ;BC: the page's bytes left, 0 - HL
        sub l
        ld c,a
        sbc a,a
        sub h
        ld b,a
        ex (sp),hl
        or a
        sbc hl,bc
        jr c,copyLast           ;all in this page
        ex (sp),hl
        call FastMove
        pop bc                  ;the bytes in the next page
        ld a,b
        or c
        ret z
        ld h,high BmpWindow
copyFrom equ $+1
        ld a,0
        inc a
        jr copyPage
copyLast
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        call FastMove
        or a
        ret
; takeInPart: HL the place in the part of the row at EHL in the file. Out: CF it isn't there whole. Spoils AF, BC, DE
takeInPart
        ld bc,(partAt)
        or a
        sbc hl,bc
        ld a,(partAt+2)
        ld c,a
        ld a,e
        sbc a,c
        ret c
        scf
        ret nz
        push hl
        ld bc,(BmpRowBytes)
        add hl,bc
        jr c,takeOut
        ex de,hl
        ld hl,(partBytes)
        or a
        sbc hl,de
takeOut
        pop hl
        ret

BmpLength       ds 3
bmpData         dw 0
bmpStride       dw 0
bmpPaletteAt    dw 0
BmpRowBytes     dw 0            ;without the bytes that make it whole double words
BmpBits         db 0
BmpColours      db 0            ;the palette's, 0: 256
FileWide        dw 0
FileHigh        dw 0
PixelBytes      db 0            ;a pixel's bytes, 1 for less than 8 bits
partAt          ds 3            ;the part of the file in memory
partBytes       dw #4000
