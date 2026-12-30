; SPDX-License-Identifier: MIT (see LICENSE)
;
; A PNG read in parts and made smaller on the way: neither the file nor the picture is ever whole in memory. Its
; colours: 8 bits of the types 0, 2, 3, 4 and 6, the greys (type 0) and the palette (type 3) of 1, 2 and 4 bits too.
; What is transparent goes to black. Interlaced pictures, 16 bits a channel and rows longer than PngRowMost bytes are refused (PngDecode).
;
; The result is PngWide x PngHigh pixels, PngScreenWide x PngScreenHigh at most with the sides' proportion kept, a
; smaller picture as it is, given line by line. A pixel is the mean of 2 of the file's, side by side; the rows between
; those are read for the filters alone, and not at all where the next filter needs none.
;
; The includer gives inflate.asm's InflateTables, InflateInput and InflateInputEnd, and:
;   PngPage         the work page A at #C000. Keeps BC, DE, HL, IX, IY
;   PngLoad         the file's next bytes into the pages from 0 on, PngInPages of them, the first time into page 0
;                   alone. Out: A the pages filled; CF a read error or the file's end. Keeps nothing
;   PngRing         the first of the ring's 2 pages. With InflateBoth: the page 0 of the ring, for PngPage
;   PngLineAt       the place of a line being made, PngScreenWide*3 bytes. PngLinePage, by define: the work page with
;                   it, if it is at #C000 (not with InflateBoth)
;   PngLine         the result's line DE is there: blue, green and red of each pixel; its page is in. Keeps nothing
;   PngPoll         called often while the picture is unpacked. Out: CF to stop. Keeps nothing
;   PngMemory       PngMemorySize bytes at an address #x000 for a row and the tables, InflateLens among them
; PngDecode: the interrupts off, IX and IY spoiled. Out: CF and A PngDamaged, PngUnknown, PngWideRow or
; PngStopped (by PngPoll).

PngDamaged      equ 0
PngUnknown      equ 1           ;not a PNG or a kind that is not read
PngWideRow      equ 2
PngStopped      equ 3
PngScreenWide   equ 320
PngScreenHigh   equ 200
pngRow          equ PngMemory+16        ;the previous row, then the row itself in its place; a pixel of 0 before it
PngRowMost      equ (PngMemorySize-768-PngScreenWide*2-512)/256*256-16
pngPalette      equ pngRow+PngRowMost   ;blue, green and red by the pixel's byte
pngTaps         equ pngPalette+768      ;for each of the result's pixels the address of its first one in the row
InflateLens     equ pngTaps+PngScreenWide*2
        assert ((pngRow+PngRowMost)&255) == 0

PngDecode
        ld (pngStack),sp
        ld a,-1
        ld (inPages),a
        ld hl,0
        ld (inAt),hl
        ld hl,pngSignature
        ld b,pngSignatureEnd-pngSignature
signatureByte
        call pngByte
        cp (hl)
        jr nz,pngUnknown
        inc hl
        djnz signatureByte
        call pngWord            ;the width
        ld a,h
        or l
        jr nz,pngUnknown
        call pngWord
        ld (pngWidth),hl
        ld a,h
        or l
        jr z,pngUnknown
        call pngWord
        ld a,h
        or l
        jr nz,pngUnknown
        call pngWord
        ld (pngHeight),hl
        ld a,h
        or l
        jr z,pngUnknown
        call pngByte
        ld (pngBits),a
        call pngByte
        ld (pngKind),a
        call pngByte
        ld b,a
        call pngByte
        or b
        ld b,a
        call pngByte
        or b
        jr nz,pngUnknown        ;another packing or interlaced
        call pngKinds
        call pngSizes
chunkNext                       ;the chunks before the picture; the CRC first
        call pngWord
        call pngWord
        call chunkHead
        jr z,chunkPicture
        ld hl,chunkType
        ld de,typePalette
        call typeSame
        jr z,chunkPalette
        ld de,typeClear
        call typeSame
        jr z,chunkClear
        call chunkSkip
        jr chunkNext
chunkPalette
        call readPalette
        call chunkSkip
        jr chunkNext
chunkClear
        call readClear
        call chunkSkip
        jr chunkNext
pngUnknown
        ld a,PngUnknown
        jr pngStop
pngDamaged
        xor a
pngStop
pngStack equ $+1
        ld sp,0
        scf
        ret
chunkPicture
        ld a,(pngNeedsPalette)
        or a
        jr nz,pngDamaged
        call chunkByte          ;zlib's header
        and 15
        cp 8
        jr nz,pngDamaged
        call chunkByte
        and #20
        jr nz,pngDamaged
        call pngBegin
        ld hl,InflateInputEnd
        call InflateMore
        jr c,pngDamaged
        call Inflate
        jr c,pngDamaged
        ld hl,(rowsLeft)
        ld a,h
        or l
        jr nz,pngDamaged        ;fewer rows than the header tells
        ret

pngSignature    db #89,"PNG",13,10,26,10,0,0,0,13,"IHDR"
pngSignatureEnd
typePicture     db "IDAT"
typePalette     db "PLTE"
typeClear       db "tRNS"

; pngByte: A the file's next byte. Keeps BC, DE, HL
pngByte
        push hl
        ld hl,(inAt)
        ld a,h
        or a
        call z,inNext
        ld a,(inPage)
        call PngPage
        ld a,(hl)
        inc hl
        ld (inAt),hl
        pop hl
        ret
; inNext: the next page of the file. Out: HL its start. Keeps BC, DE
inNext
        push bc
        push de
        ld a,(inPages)
        inc a
        jr z,inLoad             ;the first time
        dec a
        ld l,a
        ld a,(inPage)
        inc a
        cp l
        jr c,inSame
inLoad
        call PngLoad
        jr c,pngDamaged
        ld (inPages),a
        xor a
inSame
        ld (inPage),a
        ld hl,#C000
        pop de
        pop bc
        ret
pngWord                         ;HL two bytes, the high one first
        call pngByte
        ld h,a
        call pngByte
        ld l,a
        ret

; chunkHead: a chunk's length to chunkLeft and its type to chunkType. Out: Z for the picture's
chunkHead
        call pngWord
        ld (chunkLeft+2),hl
        call pngWord
        ld (chunkLeft),hl
        ld hl,chunkType
        ld b,4
headByte
        call pngByte
        ld (hl),a
        inc hl
        djnz headByte
        ld hl,chunkType
        ld de,typePicture
typeSame                        ;Z: DE's 4 bytes as HL's. Keeps HL
        push hl
        ld b,4
typeByte
        ld a,(de)
        cp (hl)
        jr nz,typeOther
        inc de
        inc hl
        djnz typeByte
typeOther
        pop hl
        ret
; chunkByte: a byte of the chunk, damaged data past its end. Keeps DE
chunkByte
        ld hl,(chunkLeft)
        ld a,h
        or l
        jr nz,chunkLow
        ld bc,(chunkLeft+2)
        ld a,b
        or c
        jp z,pngDamaged
        dec bc
        ld (chunkLeft+2),bc
chunkLow
        dec hl
        ld (chunkLeft),hl
        jp pngByte
chunkSkip                       ;the chunk's rest
        ld hl,(chunkLeft)
        ld bc,(chunkLeft+2)
        ld a,b
        or c
        or h
        or l
        ret z
        call chunkByte
        jr chunkSkip

readPalette
        ld de,pngPalette
paletteEntry
        ld hl,(chunkLeft)
        ld a,h
        or l
        ret z
        ld a,(pngKind)
        cp 3
        ret nz
        inc d
        inc d
        call chunkByte
        ld (de),a
        dec d
        call chunkByte
        ld (de),a
        dec d
        call chunkByte
        ld (de),a
        xor a
        ld (pngNeedsPalette),a
        inc e
        jr nz,paletteEntry
        ret
readClear                       ;the palette's colours by their opacity; a grey one that is transparent
        ld de,pngPalette
        ld a,(pngKind)
        or a
        jr z,clearGrey
        cp 3
        ret nz
clearEntry
        ld hl,(chunkLeft)
        ld a,h
        or l
        ret z
        call chunkByte
        ld c,a
        call clearColour
        inc e
        jr nz,clearEntry
        ret
clearGrey
        call chunkByte
        call chunkByte
        ld e,a
        ld c,0
clearColour                     ;the entry E by the opacity C
        ld d,high pngPalette
        ld b,3
clearChannel
        push bc
        ld a,(de)
        call pngFade
        ld (de),a
        inc d
        pop bc
        djnz clearChannel
        ld d,high pngPalette
        ret
; pngFade: A = A*C/255, the opacity C. Spoils B, HL
pngFade
        ld b,a
        ld a,c
        inc a
        ld a,b
        ret z
        ld l,c
        ld h,0
        inc hl                  ;1..255: *A/256
        push de
        ld e,l
        ld d,0
        ld hl,0
        ld b,8
fadeBit
        add hl,hl
        rla
        jr nc,fadeNone
        add hl,de
fadeNone
        djnz fadeBit
        ld a,h
        pop de
        ret

; pngKinds: what the type and the bits need, or not read
pngKinds
        xor a
        ld (pngNeedsPalette),a
        ld hl,pngPalette        ;the greys
greyByte
        ld (hl),l
        inc h
        ld (hl),l
        inc h
        ld (hl),l
        dec h
        dec h
        inc l
        jr nz,greyByte
        ld a,(pngBits)
        ld b,a
        ld a,(pngKind)
        ld c,1                  ;a pixel's bytes
        ld hl,samplePalette
        or a
        jr z,kindGrey
        cp 3
        jr z,kindPalette
        ld c,3
        ld hl,sampleRgb
        cp 2
        jr z,kindWhole
        ld c,2
        ld hl,sampleGrey
        cp 4
        jr z,kindWhole
        ld c,4
        ld hl,sampleRgba
        cp 6
        jp nz,pngUnknown
kindWhole
        ld a,b
        cp 8
        jp nz,pngUnknown
        jr kindSet
kindGrey                        ;of less than 8 bits: from 0 to 255 by equal steps
        ld a,b
        ld d,17
        cp 4
        jr z,greySteps
        ld d,85
        cp 2
        jr z,greySteps
        ld d,255
        dec a
        jr nz,kindWhole
greySteps
        xor a
        ld l,a
        ld h,high pngPalette
greyStep
        ld (hl),a
        inc h
        ld (hl),a
        inc h
        ld (hl),a
        dec h
        dec h
        inc l
        add a,d
        jr nc,greyStep
        ld hl,samplePalette
        jr kindSet
kindPalette
        ld (pngNeedsPalette),a
        ld a,b
        cp 8
        jr z,kindSet
        cp 4
        jr z,kindSet
        dec a
        cp 2
        jp nc,pngUnknown
kindSet
        ld a,c
        ld (pngPixel),a
        ld (sampleWay),hl
        ret

; pngSizes: the row's bytes, the result's size and the places of its pixels
pngSizes
        ld hl,(pngWidth)
        ld a,(pngPixel)
        ld b,a
        ld de,0
        ex de,hl
sizePixel
        add hl,de
        jp c,pngWideRow
        djnz sizePixel
        ld a,(pngBits)
        cp 8
        jr z,sizeWhole
        ld c,a                  ;1, 2 or 4 bits: also a byte for each pixel after the row
        push hl
sizeShift
        srl h
        rr l
        jr nc,sizeEven
        inc hl                  ;rounded up
sizeEven
        rlc c
        bit 3,c
        jr z,sizeShift
        ld de,pngRow
        ex de,hl
        add hl,de
        ld (pngWhole),hl
        ex de,hl
        ld (rowBytes),hl
        pop de
        add hl,de
        jp c,pngWideRow
        jr sizeRoom
sizeWhole
        ld (rowBytes),hl
        ld de,pngRow
        ld (pngWhole),de
sizeRoom
        ld de,PngRowMost+1
        or a
        sbc hl,de
        jp nc,pngWideRow

        ld bc,(pngWidth)        ;by the width or by the height
        ld de,PngScreenHigh
        call pngMultiply
        push de
        push hl
        ld bc,(pngHeight)
        ld de,PngScreenWide
        call pngMultiply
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
        ld hl,(pngHeight)       ;by the height
        ld de,PngScreenHigh
        call sizeSmaller
        jr nc,sizeSame
        ld (PngHigh),de
        ld bc,(pngWidth)
        call sizeOther
        ld (PngWide),hl
        jr sizeSteps
sizeByWidth
        ld hl,(pngWidth)
        ld de,PngScreenWide
        call sizeSmaller
        jr nc,sizeSame
        ld (PngWide),de
        ld bc,(pngHeight)
        call sizeOther
        ld (PngHigh),hl
        jr sizeSteps
sizeSame
        ld hl,(pngWidth)
        ld (PngWide),hl
        ld hl,(pngHeight)
        ld (PngHigh),hl
sizeSteps
        ld hl,(pngHeight)
        ld bc,(PngHigh)
        call sizeStep           ;the step from line to line, the first at its half
        ld (tapStep),hl
        ld (tapStep+2),de
        call sizeHalf
        ld (tapAt),hl
        ld (tapAt+2),de

        ld hl,(pngWidth)
        ld bc,(PngWide)
        call sizeStep
        ld (tapAcross),hl
        ld (tapAcross+2),de
        call sizeHalf
        push de
        push hl
        ld a,(pngPixel)         ;the second one's distance: half of the step rounded,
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
        ld ix,pngTaps
        ld bc,(PngWide)
tapPixel
        push bc
        call tapPlace
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,tapPixel
        ret
pngWideRow
        ld a,PngWideRow
        jp pngStop
; tapPlace: the address of the pixel DE to IX, DEHL (the fraction in HL) to the next
tapPlace
        push hl
        push de
        ld a,(pngPixel)
        ld b,a
        ld hl,(pngWhole)
placePixel
        add hl,de
        djnz placePixel
        cp 3
        jr c,placeFirst         ;3 and 4 bytes: from the last one back
        dec a
        ld c,a
        add hl,bc
placeFirst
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
        call pngMultiply
        pop bc
        call pngDivide
        ld a,h
        or l
        ret nz
        inc l
        ret
sizeStep                        ;DEHL = HL*65536/BC
        ex de,hl
        ld hl,0
        jp pngDivide
sizeHalf                        ;DEHL = its half
        srl d
        rr e
        rr h
        rr l
        ret
; pngMultiply: DEHL = BC*DE. Spoils A
pngMultiply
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
; pngDivide: DEHL = DEHL/BC. Spoils A
pngDivide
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

; the input: InflateMore moves the rest to the buffer's start and fills the buffer from the picture's chunks
InflateMore
        push bc
        ld de,(moreEnd)
        ld a,d
        or e
        jr z,moreGoes
        or a                    ;the picture's chunks have ended: 0 from moreEnd on
        ex de,hl
        sbc hl,de
        ex de,hl
        jp c,moreNone
        push hl
        ld hl,InflateInput
        add hl,de
        ld (moreEnd),hl
        pop hl
moreGoes
        ex de,hl
        ld hl,InflateInputEnd
        or a
        sbc hl,de
        ex de,hl
        ld b,d
        ld c,e
        ld de,InflateInput
        jr z,moreRoom
        ldir
moreRoom                        ;fills from DE on
        ld hl,InflateInputEnd
        or a
        sbc hl,de
        jr z,moreFull
        ld b,h
        ld c,l
        ld hl,(moreEnd)
        ld a,h
        or l
        jr nz,moreZeros
        ld hl,(chunkLeft)
        ld a,(chunkLeft+2)
        or a
        jr nz,moreLong          ;(a chunk of 16M and more: its first ones)
        ld a,h
        or l
        jr nz,moreChunk
        push de
        call pngWord            ;the CRC
        call pngWord
        call chunkHead
        pop de
        jr z,moreRoom
        ld (moreEnd),de
        jr moreRoom
moreZeros
        xor a
        ld (de),a
        inc de
        dec bc
        ld a,b
        or c
        jr nz,moreZeros
        jr moreFull
moreChunk
        sbc hl,bc               ;(CF 0)
        jr nc,moreLong
        add hl,bc
        ld b,h
        ld c,l
moreLong
        ld hl,(inAt)
        ld a,h
        or a
        call z,inNext
        ld (inAt),hl
        xor a                   ;the page's end
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        sbc hl,bc               ;(CF 1: H is not 0)
        inc hl
        jr nc,morePiece
        add hl,bc
        ld b,h
        ld c,l
morePiece
        ld hl,(chunkLeft)
        or a
        sbc hl,bc
        ld (chunkLeft),hl
        jr nc,moreCopy
        ld hl,(chunkLeft+2)
        dec hl
        ld (chunkLeft+2),hl
moreCopy
        ld a,(inPage)
        call PngPage
        ld hl,(inAt)
        call PngMove
        ld (inAt),hl
        jr moreRoom
moreFull
        ifdef InflateBoth
        ld a,PngRing
        call PngPage
        else
        ld a,(InflateRing)
        call InflatePage
        endif
        ld hl,InflateInput
        pop bc
        or a
        ret
moreNone
        pop bc
        scf
        ret
        ifndef InflateBoth
InflatePage
        add a,PngRing
        jp PngPage
        endif

; PngMove: LDIR, faster
PngMove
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

; the rows. pngBegin: before the first
pngBegin
        ld hl,pngRow-4
        ld de,pngRow-3
        ld bc,PngRowMost+3
        ld (hl),0
        ldir
        ld h,b
        ld l,b
        ld (moreEnd),hl
        ld (rowAt),hl
        ld (rowNumber),hl
        ld (lineNumber),hl
        ld hl,(pngHeight)
        ld (rowsLeft),hl
        ld a,(pngPixel)
        ld (singleSubBack),a
        ld (singleAverageBack),a
        ld (groupBack),a
        ld hl,paethEntries-2
        ld c,a
        add hl,bc
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld (paethPixel),hl
        ld (paethPixel2),hl
        ret

; InflateTaken: the rows that are whole in the ring, each once the next one's filter is there too
InflateTaken
        ifdef InflateBoth
        bit 7,b
        jr z,takenHere
        ld a,b
        and #3F
        ld b,a
        else
        ld hl,(InflateRing)
        ld a,b
        and #3F
        ld b,a
        bit 0,l
        jr z,takenHere
        set 6,b
        endif
takenHere
        ld (takenTo),bc
        call PngPoll
        jr c,takenStop
takenRow
        ld hl,(rowsLeft)
        ld a,h
        or l
        ret z
        dec hl
        ld a,h
        or l
        jr z,takenLast
        ld a,1
takenLast
        ld (rowMore),a
        ld de,(rowBytes)
        add a,e
        ld e,a
        jr nc,takenNeed
        inc d
takenNeed                       ;DE less 1 the bytes needed
        ld hl,(takenTo)
        ld bc,(rowAt)
        or a
        sbc hl,bc
        res 7,h
        or a
        sbc hl,de
        jr c,takenWait
        jr z,takenWait
        call rowTake
        ld hl,(rowAt)
        ld de,(rowBytes)
        add hl,de
        inc hl
        res 7,h
        ld (rowAt),hl
        ld hl,(rowNumber)
        inc hl
        ld (rowNumber),hl
        ld hl,(rowsLeft)
        dec hl
        ld (rowsLeft),hl
        ifndef InflateBoth
        ld a,(InflateRing)
        call InflatePage
        endif
        jr takenRow
takenWait
        ret
takenStop
        ld a,PngStopped
        jp pngStop

; ringByte: A the ring's byte HL, its page in. Out: HL the address
ringByte
        ifdef InflateBoth
        bit 6,h
        jr nz,ringHere
        ld a,h
        or #C0
        ld h,a
ringHere
        else
        ld a,h
        rlca
        rlca
        and 1
        call InflatePage
        ld a,h
        or #C0
        ld h,a
        endif
        ld a,(hl)
        ret

rowTake
        ld a,(rowMore)          ;the row after it needs it?
        or a
        jr z,rowNext
        ld hl,(rowAt)
        ld de,(rowBytes)
        add hl,de
        inc hl
        res 7,h
        call ringByte
        cp 2
        jr nc,rowWanted
rowNext
        call tapHere
        ret nz
rowWanted
        ld hl,(rowAt)
        call ringByte
        cp 5
        jp nc,pngDamaged
        cp 4
        jp z,rowPaeth
        add a,a
        add a,a
        ld l,a
        ld h,0
        ld de,rowFilters
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (runSingle),de
        ld (runSingle2),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (runGroups),de
        or a
        ld de,runBytes
        jr nz,rowRuns
        ld de,PngMove
rowRuns
        ld (runWay),de
        ld bc,(rowBytes)
        ld hl,(rowAt)
        inc hl
        ld de,pngRow
rowPiece                        ;BC bytes left from the ring's HL to DE
        res 7,h
        push bc
        call ringByte
        call pieceRoom
        push bc
runWay equ $+1
        call runBytes
        pop bc
        ex (sp),hl              ;the bytes left
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        pop hl
        jp z,rowDone
        ld a,(rowAt+1)          ;the piece ended at the page's end: the other page's start
        cpl
        and #40
        ld h,a
        ld l,0
        jr rowPiece
rowFilters
        dw 0,0, singleSub,groupsSub, singleUp,groupsUp, singleAverage,groupsAverage
pieceRoom                       ;BC no more than to the page's end from HL. Keeps DE, HL
        push hl
        push de
        ex de,hl
        set 7,d                 ;(either page of the ring)
        ld hl,0
        or a
        sbc hl,de
        sbc hl,bc               ;(CF 1)
        inc hl
        jr nc,pieceWhole
        add hl,bc
        ld b,h
        ld c,l
pieceWhole
        pop de
        pop hl
        ret

rowPaeth
        ld ix,0                 ;the pixel up and left
        ld iy,0
        ld hl,(rowAt)
        inc hl
        ld (paethFrom),hl
        ld hl,pngRow
        ld (paethTo),hl
        ld hl,(pngWidth)
        ld (paethLeft),hl
paethPiece
        ld hl,(paethFrom)
        res 7,h
        ld (paethFrom),hl
        call ringByte
        push hl
        ex de,hl
        set 7,d
        ld hl,0
        or a
        sbc hl,de
        ex de,hl
        call paethCount         ;DE the whole pixels before the page's end, A the bytes over
        ld (paethOver),a
        ld hl,(paethLeft)
        or a
        sbc hl,de
        jr nc,paethPart
        add hl,de               ;the row ends before
        ex de,hl
        ld hl,0
paethPart
        ld (paethLeft),hl
        ld b,d
        ld c,e
        pop de
        ld a,b
        or c
        jr z,paethWhole
        push de
        ld hl,(paethTo)
        call paethRun
        ld (paethTo),hl
        pop bc
        ex de,hl
        or a
        sbc hl,bc
        ld bc,(paethFrom)
        add hl,bc
        ld (paethFrom),hl
paethWhole
        ld hl,(paethLeft)
        ld a,h
        or l
        jr z,rowDone
        dec hl
        ld a,(paethOver)
        or a
        jr z,paethPiece
        ld (paethLeft),hl
        ld a,(pngPixel)         ;a pixel over the end: its bytes together
        ld b,a
        ld de,paethTogether
paethByte
        ld hl,(paethFrom)
        res 7,h
        push hl
        call ringByte
        ld (de),a
        inc de
        pop hl
        inc hl
        ld (paethFrom),hl
        djnz paethByte
        ld de,paethTogether
        ld bc,1
        ld hl,(paethTo)
        call paethRun
        ld (paethTo),hl
        ld hl,(paethLeft)
        ld a,h
        or l
        jp nz,paethPiece

rowDone
        call tapHere
        ret nz
        ld a,(pngBits)
        cp 8
        call nz,rowSpread
rowSample                       ;the row to a line of the result
        ifdef PngLinePage
        ld a,PngLinePage
        call PngPage
        endif
sampleWay equ $+1
        call 0
        ld hl,tapAt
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
        ld de,(lineNumber)
        push de
        call PngLine
        ifdef InflateBoth
        ld a,PngRing
        call PngPage
        endif
        pop hl
        inc hl
        ld (lineNumber),hl
        call tapHere
        ret nz
        jr rowSample

; tapHere: Z when the result's next line is from this row
tapHere
        ld hl,(lineNumber)
        ld de,(PngHigh)
        or a
        sbc hl,de
        jr nc,tapNone
        ld hl,(tapAt+2)
        ld de,(rowNumber)
        or a
        sbc hl,de
        ret
tapNone
        or 1
        ret

; runBytes: BC bytes of a filter: HL the filtered ones, DE the row. Out: DE past them
runBytes
runHead                         ;one by one to the row's address of 16
        ld a,e
        and 15
        jr z,runWhole
runSingle equ $+1
        call singleUp
        dec bc
        ld a,b
        or c
        jr nz,runHead
        ret
runWhole
        ld a,c
        and 15
        ld (runTail),a
        ld a,c
        dup 4
        srl b
        rra
        edup
        ld c,a
        or b
        jr z,runRest
        ld a,c
        or a
        jr z,runFull
        inc b
runFull
        ld iyl,c
        ld iyh,b
        ld (runStack),sp
        ld sp,hl
        ld h,d
        ld l,e
        ld a,e
groupBack equ $+1
        sub 0
        ld e,a
        jr nc,runBack
        dec d
runBack
runGroups equ $+1
        jp groupsUp
runEnd
        ex de,hl
        ld hl,0
        add hl,sp
runStack equ $+1
        ld sp,0
runRest
runTail equ $+1
        ld a,0
        or a
        ret z
        ld b,a
runLast
        push bc
runSingle2 equ $+1
        call singleUp
        pop bc
        djnz runLast
        ret

singleUp
        ld a,(de)
        add a,(hl)
        ld (de),a
        inc hl
        inc de
        ret
singleSub
        push hl
        ld h,d
        ld a,e
singleSubBack equ $+1
        sub 0
        ld l,a
        jr nc,singleSubHere
        dec h
singleSubHere
        ld a,(hl)
        pop hl
        add a,(hl)
        ld (de),a
        inc hl
        inc de
        ret
singleAverage
        push hl
        ld h,d
        ld a,e
singleAverageBack equ $+1
        sub 0
        ld l,a
        jr nc,singleAverageHere
        dec h
singleAverageHere
        ld a,(de)
        add a,(hl)
        rra
        pop hl
        add a,(hl)
        ld (de),a
        inc hl
        inc de
        ret

; the groups of 16 bytes: SP the filtered ones, HL the row, DE a pixel back, IY their number
        macro groupUp from
        ld a,(hl)
        add a,from
        ld (hl),a
        endm
        macro groupSub from
        ld a,(de)
        add a,from
        ld (hl),a
        inc de
        endm
        macro groupAverage from
        ld a,(de)
        add a,(hl)
        rra
        add a,from
        ld (hl),a
        inc de
        endm
        macro groupLoop kind,start
start
        dup 7
        pop bc
        kind c
        inc l
        kind b
        inc l
        edup
        pop bc
        kind c
        inc l
        kind b
        inc hl
        dec iyl
        jp nz,start
        dec iyh
        jp nz,start
        jp runEnd
        endm
groupsUp
        groupLoop groupUp,upLoop
groupsSub
        groupLoop groupSub,subLoop
groupsAverage
        groupLoop groupAverage,averageLoop

; paethCount: DE = DE/a pixel's bytes, A the bytes over. Keeps BC
paethCount
        ld a,(pngPixel)
        dec a
        ret z
        ex de,hl
        cp 2
        jr z,countThree
        srl h                   ;2 or 4
        rr l
        jr c,countOdd
        dec a
        jr z,countSet           ;2, none over
        srl h
        rr l
        ld a,0
        rla
        add a,a
        jr countSet
countOdd
        dec a
        ld a,1
        jr z,countSet
        srl h
        rr l
        ld a,0
        rla
        add a,a
        inc a
countSet
        ex de,hl
        ret
countThree
        push bc
        ld bc,16*256+3
        xor a
countBit
        add hl,hl
        rla
        cp c
        jr c,countNone
        sub c
        inc l
countNone
        djnz countBit
        pop bc
        ex de,hl
        ret

; paethRun: BC pixels from DE to the row HL. Out: HL, DE past them
paethRun
        push bc
        push de
        ld d,h
        ld a,(pngPixel)
        ld b,a
        ld a,l
        sub b
        ld e,a
        jr nc,paethBack
        dec d
paethBack
        exx
        pop hl
        pop bc
        ld a,c
        or a
        jr z,paethFull
        inc b
paethFull
        ld d,b
        ld b,c
        exx
paethPixel equ $+1
        jp 0
; a channel: A = left - up and left, and so on: whichever of the three is the nearest to left + up - up and left
        macro paethChannel keep
        ld a,keep               ;up and left
        cp (hl)
        jr z,.left              ;as up: left is the nearest
        ld b,(hl)               ;up
        ld keep,b
        ld c,a
        ld a,(de)               ;left
        sub c
        jr z,.up
        jr c,.leftLess
        ld a,b
        cp c
        jr c,.between
        ld a,(de)               ;both not less than C: the larger
        cp b
        jr nc,.found
.up
        ld a,b
        jr .found
.leftLess
        ld a,c
        cp b
        jr c,.between2
        ld a,(de)               ;both not more: the smaller
        cp b
        jr c,.found
        ld a,b
        jr .found
.between                        ;up < C < left
        ld a,c
        sub b
        ld b,a                  ;the distance to left
        ld a,(de)
        sub c                   ;to up
        jr .least
.between2                       ;left < C < up
        ld a,b
        sub c
        ld b,a
        ld a,(de)
        neg
        add a,c
.least
        sub b
        jr c,.upNear
        cp b
        ld a,(de)
        jr nc,.found
        ld a,c
        jr .found
.upNear
        neg
        ld b,a                  ;the distance to C
        ld a,(de)
        sub c
        jr nc,.upDistance
        neg
.upDistance
        cp b
        ld a,c
        jr z,.takeUp
        jr nc,.found
.takeUp
        ld a,keep
        jr .found
.left
        ld a,(de)
.found
        exx
        add a,(hl)
        inc hl
        exx
        ld (hl),a
        inc hl
        inc de
        endm
paeth4
        paethChannel ixl
paeth3
        paethChannel ixh
paeth2
        paethChannel iyl
paeth1
        paethChannel iyh
        exx
        djnz paethAgain
        dec d
        jr z,paethEnd
paethAgain
        exx
paethPixel2 equ $+1
        jp 0
paethEnd
        push hl
        exx
        pop de
        ret
paethEntries    dw paeth1,paeth2,paeth3,paeth4

; rowSpread: a byte for each pixel of 1, 2 or 4 bits after the row
rowSpread
        ld hl,pngRow
        ld de,(pngWhole)
        ld bc,(pngWidth)
        ld a,(pngBits)
        ld iyl,a
        ld iyh,1                ;a pixel's bits
        ld ixh,8                ;the pixels in a byte
        dec a
        jr z,spreadByte
        ld iyh,3
        ld ixh,4
        dec a
        jr z,spreadByte
        ld iyh,15
        ld ixh,2
spreadByte
        push bc
        ld c,(hl)
        inc hl
        ld ixl,ixh
spreadPixel
        ld b,iyl
        ld a,c
spreadBit
        rlca
        djnz spreadBit
        ld c,a
        and iyh
        ld (de),a
        inc de
        ex (sp),hl
        dec hl
        ld a,h
        or l
        ex (sp),hl
        jr z,spreadEnd
        dec ixl
        jr nz,spreadPixel
        pop bc
        jr spreadByte
spreadEnd
        pop bc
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
        ld bc,(PngWide)
        ld a,c
        or a
        jr z,.full
        inc b
.full
        ld d,b
        ld b,c
        ld hl,PngLineAt
        exx
        ld bc,(tapPair)
        ld sp,pngTaps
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

sampleRgb
        sampleStart
rgbNext
        samplePair
        sampleMean
        dec hl
        dec de
        sampleMean
        dec hl
        dec de
        sampleMean
        sampleEnd rgbNext

sampleRgba
        sampleStart
rgbaNext
        samplePair
        ld a,(de)
        and (hl)
        inc a
        jr nz,rgbaClear
        dup 3
        dec l
        dec e
        sampleMean
        edup
rgbaDone
        sampleEnd rgbaNext
rgbaClear
        ld a,(de)
        or (hl)
        jr nz,rgbaMixed
        exx                     ;both transparent
        dup 3
        ld (hl),a
        inc hl
        edup
        djnz rgbaBlack
        dec d
        jp z,sampleDone
rgbaBlack
        exx
        jp rgbaNext
rgbaMixed
        ld (sampleBack),sp
        ld sp,(sampleStack)
        call sampleFaded
        ld hl,sampleMixed
        dup 3
        ld a,(hl)
        inc hl
        exx
        ld (hl),a
        inc hl
        exx
        edup
        ld sp,(sampleBack)
        ld bc,(tapPair)
        jr rgbaDone

samplePalette
        sampleStart
paletteNext
        samplePair
        ld l,(hl)
        ld a,(de)
        ld e,a
        ld h,high pngPalette
        ld d,h
        sampleMean
        inc h
        inc d
        sampleMean
        inc h
        inc d
        sampleMean
        sampleEnd paletteNext

sampleGrey
        sampleStart
greyNext
        samplePair
        ld (sampleBack),sp
        ld sp,(sampleStack)
        call greyFaded
        ld sp,(sampleBack)
        ld bc,(tapPair)
        exx
        dup 3
        ld (hl),a
        inc hl
        edup
        exx
        sampleEnd greyNext
sampleDone
        exx
sampleStack equ $+1
        ld sp,0
        ret

; sampleFaded: the two pixels whose opacities are at DE and HL: sampleMixed their mean by them
sampleFaded
        push hl
        call pixelFaded
        ld hl,sampleMixed
        ld de,sampleOther
        ld bc,3
        ldir
        pop de
        call pixelFaded
        ld hl,sampleMixed
        ld de,sampleOther
        ld b,3
fadedMean
        ld a,(de)
        add a,(hl)
        rra
        ld (hl),a
        inc hl
        inc de
        djnz fadedMean
        ret
pixelFaded                      ;DE the opacity: the 3 bytes before it to sampleMixed, the last one first
        ld hl,sampleMixed
        ld a,(de)
        or a
        jr z,fadedAway
        ld c,a
        ld b,3
fadedChannel
        push bc
        push hl
        dec e
        ld a,(de)
        call pngFade
        pop hl
        ld (hl),a
        inc hl
        pop bc
        djnz fadedChannel
        ret
fadedAway
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        ret
greyFaded                       ;A the mean of the greys at DE and HL
        push hl
        call greyOne
        pop de
        push af
        call greyOne
        pop bc
        add a,b
        rra
        ret
greyOne
        ld a,(de)
        ld b,a
        inc de
        ld a,(de)
        ld c,a
        ld a,b
        jp pngFade

PngWide         dw 0            ;the result's size
PngHigh         dw 0
pngWidth        dw 0            ;the picture's
pngHeight       dw 0
pngBits         db 0
pngKind         db 0
pngPixel        db 0            ;a pixel's bytes, 1 for less than 8 bits
pngNeedsPalette db 0            ;not 0: the palette has not come
pngWhole        dw 0            ;where the row's pixels have a byte each at least
inPages         db 0            ;the pages of the file in memory
inPage          db 0            ;the one being read
inAt            dw 0            ;its next byte, 0 at its end
chunkLeft       ds 4
chunkType       ds 4
moreEnd         dw 0            ;where 0 is fed after the picture's chunks, 0: not yet
rowBytes        dw 0            ;without the filter's byte
rowsLeft        dw 0
rowNumber       dw 0
rowAt           dw 0            ;the ring's place of the next row
rowMore         db 0
takenTo         dw 0
tapAt           ds 4            ;the row of the next line, the fraction first
tapStep         ds 4
tapAcross       ds 4            ;and from pixel to pixel
tapPair         dw 0
lineNumber      dw 0
paethOver       db 0
paethFrom       dw 0
paethTo         dw 0
paethLeft       dw 0
paethTogether   ds 4
sampleBack      dw 0
sampleMixed     ds 3
sampleOther     ds 3

        include "inflate.asm"
