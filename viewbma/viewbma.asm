; SPDX-License-Identifier: MIT (see LICENSE)
;
; BMP viewer for ATM2 and the ZX Evolution's BaseConf: the EGA screen of 320x200, 16 of the 64 colours. A picture of 4, 8
; or 24 bits a pixel, uncompressed, is made smaller to the screen and shown from the top down while the file is read by
; parts (common/bmp-file.asm, common/shrink.asm, common/picture.asm), its colours by common/ega64.asm.
;
; A picture of 16 colours that fits the screen keeps its pixels: each colour is the nearest of the 64, no pattern, the
; margins in colour 0; the "approximately equal" sign stands in the corner when a colour it has is more than Off from its
; nearest in a channel.
;
; The EGA screen is in pages 3 and 7, free above 256K (plugin.HostScreensFree).
;
; Build: just build in the plugins' folder, or sjasmplus viewbma/viewbma.asm (writes the file VIEWBMA).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bma

StackRoom       equ 192
FilePages       equ 4           ;the work pages: the file's part, then
PageResult      equ FilePages           ;4 of them, ResultLines in each
PageTools       equ PageResult+4        ;the products and the distances for the choice of the colours
PagesNeeded     equ PageTools+1
Off             equ 28          ;a channel's distance from its level shown with the sign
SignLines       equ 8           ;its lines, the screen's last ones
Machine         equ plugin.MachineAtmVideo|plugin.MachineDirectPaging

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,Machine,0,PagesNeeded
Start
        assert Start == plugin.Entry
        jp PictureView
Prepare         equ BmpHead

MemoryIn
        di
        ret
MemoryBack
        ld iy,#5C3A
        ei
        ret
; WorkPage: the work page A at #C000. EgaPlane: the EGA screen's page L, 3 or 7. They keep all but AF
WorkPage
        push hl
        push bc
        call plugin.PageIn
        pop bc
        pop hl
        ret
EgaPlane
        push hl
        push de
        push bc
        ld a,l
        call plugin.BankIn
        pop bc
        pop de
        pop hl
        ret

PictureDecode
        call PicturePoll        ;the keys are up: one pressed from now on is taken
        ld hl,BmpRow
        ld (RowPixels),hl
        ld hl,(BmpRowBytes)
        call rowRoom
        ld a,(BmpBits)
        cp 4
        jr nz,decodeSizes
        ld hl,(BmpRowBytes)     ;a byte for each pixel after the row too
        ld de,BmpRow
        ex de,hl
        add hl,de
        ld (RowPixels),hl
        ld hl,(FileWide)
        add hl,de
        inc hl
        call rowRoom
decodeSizes
        call ShrinkSizes
        call pictureKind
        ld a,(BmpLength+2)
        or a
        jr nz,decodeParts
        call BmpWhole
        jr c,decodeDamaged
decodeParts
        ld a,(flat)
        or a
        jr nz,decodeFlat
        call MakeLevels
        call MakeTools
        jr decodeStart
decodeFlat
        call flatColours
        jr c,decodeDamaged
decodeStart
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
        ld a,(flat)
        or a
        jr nz,lineFlat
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
        call EgaLine
        jr lineDone
lineFlat
        call flatLine
lineDone
        call PicturePoll
        ld hl,0
        ret c
        ld de,(lineNumber)
        inc de
        ld hl,(PictureHigh)
        or a
        sbc hl,de
        jr nz,decodeLine
        ld a,(flat)
        or a
        jp nz,flatEnd
        call EgaFinish
        call PicturePoll        ;a key in it
        ld hl,0
        ret
decodeDamaged
        ld hl,textDamaged
        scf
        ret
; rowRoom: HL the row's bytes; if there is no room for them, PictureDecode's end
rowRoom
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

; pictureKind: flat, 1: the pixels keep their colours
pictureKind
        ld a,(BmpBits)
        cp 4
        ret nz
        ld hl,(FileWide)
        ld de,(PictureWide)
        or a
        sbc hl,de
        jr nz,kindSpread
        ld hl,(FileHigh)
        ld de,(PictureHigh)
        sbc hl,de
        jr nz,kindSpread
        ld a,1
        ld (flat),a
        ret
kindSpread
        ld de,numbers
; spreadTable: spreadLeft and spreadRight: what the 16 bytes at DE, within a page, tell of the left and of the right pixel
; of the file's byte. Keeps DE
spreadTable
        ld hl,spreadLeft
        ld b,e
spreadByte
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,b
        ld e,a
        ld a,(de)
        ld (hl),a
        inc h
        ld a,l
        and 15
        add a,b
        ld e,a
        ld a,(de)
        ld (hl),a
        dec h
        inc l
        jr nz,spreadByte
        ld e,b
        ret

; rowSpread: a byte for each pixel after the row
rowSpread
        ld de,(RowPixels)
; spreadTo: a byte for each pixel to DE by spreadLeft and spreadRight; an odd row gives one more
spreadTo
        ld hl,BmpRow
        ld bc,(BmpRowBytes)
        exx
        ld b,high spreadLeft
        exx
spreadNext
        ld a,(hl)
        inc hl
        exx
        ld c,a
        ld a,(bc)
        inc b
        exx
        ld (de),a
        inc de
        exx
        ld a,(bc)
        dec b
        exx
        ld (de),a
        inc de
        dec bc
        ld a,b
        or c
        jr nz,spreadNext
        ret

; The flat picture. flatColours: the screen's 16 colours are the file's, each the nearest one of the 64; the sign, if a
; colour that is there is off. Out: CF a read error
flatColours
        ld hl,PicturePalette+2*256
        ld de,Slots
flatColour
        push de
        ld de,0                 ;D 1: off, E the colour, from red to blue
flatChannel
        ld a,(hl)
        call nearestLevel
        dec h
        ld a,h
        cp high PicturePalette-1
        jr nz,flatChannel
        ld h,high PicturePalette+2
        ld a,d
        ld b,e
        pop de
        ld c,a
        ld a,b
        ld (de),a
        push hl
        ld hl,colourOff-Slots
        add hl,de
        ld (hl),c
        pop hl
        inc de
        inc l
        ld a,l
        cp 16
        jr nz,flatColour
        ld a,(Slots)
        ld (MarginColour),a
        ld bc,15                ;of two equal ones the first
flatMap
        ld hl,Slots
        add hl,bc
        ld l,(hl)
        push bc
        call MapPut
        pop bc
        dec c
        jp p,flatMap
        call signWanted
        ret c
        ld de,Slots
        call spreadTable
        ld hl,pairBytes
        ld d,high spreadLeft
flatPair
        ld e,l
        ld a,(de)
        ld c,a
        ld b,high LeftBits
        ld a,(bc)
        ld (hl),a
        inc d
        ld a,(de)
        dec d
        ld c,a
        ld b,high RightBits
        ld a,(bc)
        or (hl)
        ld (hl),a
        inc l
        jr nz,flatPair
        ret                     ;(CF 0)

; nearestLevel: the channel A: its nearest level into E's low bits, D 1 if it is more than Off from it. Spoils AF, BC
nearestLevel
        ld b,0
        ld c,a
        sub 43
        jr c,levelIs
        inc b
        sub 128-43
        jr c,levelIs
        inc b
        sub 213-128
        jr c,levelIs
        inc b
levelIs
        sla e
        sla e
        ld a,e
        or b
        ld e,a
        inc b                   ;the distance: C - 85*B
        ld a,c
        jr levelDown
levelLess
        sub 85
levelDown
        djnz levelLess
        jr nc,levelFar          ;(CF: SUB's last, the level is over the channel; clear with none)
        neg
levelFar
        cp Off+1
        ret c
        ld d,1
        ret

; signWanted: sign 1 if a pixel of the picture has a colour that is off. Out: CF a read error. Spoils all
signWanted
        ld hl,colourOff
        ld a,(BmpColours)
        ld b,a
        xor a
signAny
        or (hl)
        inc hl
        djnz signAny
        ret z
        ld de,colourOff
        call spreadTable
        ld bc,0
signRow
        push bc
        call BmpTake
        pop bc
        ret c
        push bc
        ld hl,BmpRow
        ld bc,(FileWide)
        ld d,high spreadLeft
signPixels
        ld e,(hl)
        inc hl
        ld a,(de)
        dec bc
        or a
        jr nz,signFound
        or b
        or c
        jr z,signRowDone
        inc d
        ld a,(de)
        dec d
        dec bc
        or a
        jr nz,signFound
        or b
        or c
        jr nz,signPixels
signRowDone
        pop bc
        inc bc
        ld hl,(FileHigh)
        or a
        sbc hl,bc
        jr nz,signRow
        ret
signFound
        pop bc
        ld a,1
        ld (sign),a
; the palette's brightest colour and its darkest one, a green and a blue a quarter, a red a half
        ld de,PicturePalette
        ld bc,#00FF             ;B the brightest's sum, C the darkest's
signTone
        ld h,d
        ld l,e
        ld a,(hl)
        inc h
        add a,(hl)
        rra
        srl a
        inc h
        ld h,(hl)
        srl h
        add a,h
        ld hl,Slots
        push af
        ld a,l
        add a,e
        ld l,a
        pop af
        cp b
        jr c,signNotBright
        ld b,a
        ld h,high Slots
        ld h,(hl)
        push af
        ld a,h
        ld (signBright),a
        pop af
        ld h,high Slots
signNotBright
        cp c
        jr nc,signNotDark
        ld c,a
        ld a,(hl)
        ld (signDark),a
signNotDark
        inc e
        ld a,(BmpColours)
        cp e
        jr nz,signTone
        or a
        ret
        assert high Slots == high (Slots+15)

; flatLine: the row at BmpRow is the picture's line lineNumber
flatLine
        ld a,(lineNumber)
        ld (LineNow),a
        or a
        call z,flatFirst
        ld hl,PictureTop
        ld a,(LineNow)
        add a,(hl)
        ld c,a
flatFast equ $+1                ;0: a pair of the file's pixels isn't a pair of the screen's
        ld a,0
        or a
        jr z,flatSlow
        ld a,(sign)
        or a
        ld a,c
        jr z,flatPairs
        cp ScreenHigh-SignLines
        jr nc,flatSlow
; flatPairs: the row's bytes to the screen's line A
flatPairs
        call LinePlace
        ex de,hl
flatFrom equ $+1                ;the left margin is before the row, at its page's end
        ld hl,BmpRow
        ld b,high pairBytes
        ld c,3
        call pairPage
        inc l
        ld c,7
        call pairPage
        jr flatShow
flatSlow
        ld de,(LineLeft)
        call spreadTo
        ld a,(FileWide)         ;an odd row's one more
        rra
        jr nc,flatDraw
        dec de
        ld a,(MarginColour)
        ld (de),a
flatDraw
        ld hl,PictureTop
        ld a,(LineNow)
        add a,(hl)
        call signDraw
flatShow
        ld a,(PictureOn)
        or a
        ret nz
        jp FirstShown

; flatFirst: before the first line, that is at BmpRow
flatFirst
        call FirstLine
        ld a,(FileWide)
        rra
        ret c
        ld a,1
        ld (flatFast),a
        ld a,(PictureLeft)      ;(even, 160 at most)
        rrca
        neg
        ld (flatFrom),a
        ld hl,(BmpRowBytes)     ;the margins are the row's page after it, of colour 0
        ld h,high BmpRow
flatMargin
        ld (hl),0
        inc l
        jr nz,flatMargin
        ret
; pairPage: the page C: the pairs of pixels from HL on, every second one. Keeps B, DE, HL
pairPage
        push hl
        ld l,c
        call EgaPlane
        pop hl
        push hl
        push de
        call pairField
        pop de
        pop hl
        push hl
        push de
        set 5,d
        inc l
        inc l
        call pairField
        pop de
        pop hl
        ret
pairField
        ld a,Field/8
pairNext
        ex af,af'
        dup 8
        ld c,(hl)
        ld a,(bc)
        ld (de),a
        inc de
        inc l
        inc l
        inc l
        inc l
        edup
        ex af,af'
        dec a
        jp nz,pairNext
        ret
        assert low BmpRow == 0 && low pairBytes == 0 && low LeftBits == 0 && BmpRowMost >= 256

; flatEnd: the sign's lines under the picture
flatEnd
        call flatShow
        ld a,(sign)
        or a
        ret z
        ld hl,LineColours
        ld de,LineColours+1
        ld bc,ScreenWide-1
        ld a,(MarginColour)
        ld (hl),a
        ldir
        ld a,(PictureHigh)
        ld hl,PictureTop
        add a,(hl)
        cp ScreenHigh-SignLines
        jr nc,flatUnder
        ld a,ScreenHigh-SignLines
flatUnder
        cp ScreenHigh
        jr nc,flatOver
        push af
        call signDraw
        pop af
        inc a
        jr flatUnder
flatOver
        or a
        ret

; signDraw: LineColours to the screen's line A, with the sign if it is wanted there
signDraw
        ld c,a
        ld a,(sign)
        or a
        jr z,signNone
        ld a,c
        sub ScreenHigh-SignLines
        jr c,signNone
        add a,low ApproxPixels
        ld l,a
        ld h,high ApproxPixels
        ld d,(hl)
        ld hl,LineColours+ScreenWide-8
        ld b,8
signPixel
        ld a,(signDark)
        sla d
        jr nc,signPut
        ld a,(signBright)
signPut
        ld (hl),a
        inc hl
        djnz signPixel
signNone
        ld a,c
        jp DrawAt

flat            db 0            ;1: the pixels keep their colours
sign            db 0            ;1: the sign is wanted
signBright      db 0            ;its colours
signDark        db 0
lineNumber      dw 0
RowPixels       dw 0
        align 16
numbers         db 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15
colourOff       ds 16           ;1: the colour is off

        include "../common/approx.asm"
        include "../common/slideshow.asm"
        include "../common/fast-move.asm"
        include "../common/bmp-file.asm"
        include "../common/shrink.asm"
        include "../common/ega64.asm"
        include "../common/picture.asm"
        include "../common/ega-screen.asm"
bmpWait         equ PictureWait ;as the other BMP viewers call it
Image
Levels          equ (Image+255)&#FF00   ;3 pages
Records         equ Levels+3*256        ;192 bytes
LineColours     equ Records+192         ;and the tables by the colour after it
PictureLine     equ Records+#380
PicturePalette  equ Records+#800
PictureTaps     equ PicturePalette+3*256
spreadLeft      equ PictureTaps+#300    ;by the file's byte
spreadRight     equ spreadLeft+256
BmpRow          equ spreadRight+256
pairBytes       equ Levels              ;by the file's byte: the screen's; the flat picture has no Levels
Size            equ plugin.SizeMost
BmpRowMost      equ plugin.At+Size-StackRoom-BmpRow
        assert PictureLine+ScreenWide*3 <= PicturePalette && PictureTaps+ScreenWide*2 <= spreadLeft
 display "size ",/d,Size,", file ",/d,Image-plugin.At,", a row to ",/d,BmpRowMost
        savebin "VIEWBMA",plugin.At,Image-plugin.At
        endmodule
