; SPDX-License-Identifier: MIT (see LICENSE)
;
; A picture on the EGA screen of ATM2 and BaseConf, 320x200 in 16 of the 64 colours, made line by line from the top.
;
; Each pixel is kept as one of the 64 colours, those between them by a pattern of 4x4 pixels. The 16 on the screen are
; the best ones for the lines there are so far: they are chosen again as the lines come (refreshLines) and at the end,
; and the lines that are there are drawn again.
;
; The includer gives shrink.asm's names (or its own ScreenWide, PictureWide, PictureHigh), picture.asm (PicturePoll: a
; key ends the choice too) and
;   WorkPage        the work page A at #C000. Keeps BC, DE, HL, IX, IY
;   EgaPlane        the EGA screen's page L (3 or 7) at #C000. Keeps DE, HL and the shadow set
;   MemoryIn, MemoryBack    as picture.asm has them
;   FastMove        LDIR
;   PageResult      the first of 4 work pages for the lines, ResultLines in each
;   PageTools       a work page: the products and the distances for the choice of the colours
;   PictureLine     the line's blue, green and red, ScreenWide pixels
;   Levels          3 pages from an address #xx00: each byte's level 0..3 as the bits of blue, green, red
;   Records         192 bytes within a page
;   LineColours     from an address #xxC0, ScreenWide bytes: a line of the screen, a byte a pixel, one of the 64
;                   colours; and #180 more after them, from LeftBits on
; MakeLevels, MakeTools: before the first line. EgaLine: a line (DE its number). EgaFinish: after the last one.
; ScreenOn: the EGA screen with its colours, ScreenOff: the Spectrum's, with QC's memory in place.
; All but these two are called with the interrupts off, IX and IY are spoiled.
ResultLines     equ 51
ColourCount     equ 64
Field           equ 40          ;a line's bytes in each of the EGA screen's 4 fields
LeftBits        equ LineColours+ScreenWide      ;by the colour: the EGA byte's bits of a left pixel
countLow        equ LeftBits+ColourCount        ;the pixels of the colour
RightBits       equ LeftBits+#100
countHigh       equ countLow+#100
        assert low LeftBits == 0

; EgaLine: the picture's line DE is at PictureLine: to the 64 colours, kept, drawn. Spoils all
EgaLine
        ld a,d
        or e
        call z,FirstLine
        ld a,e
        ld (LineNow),a
        call lineTo64
        call resultPlace
        ex de,hl
        ld hl,LineColours
        ld bc,ScreenWide
        call FastMove
        ld a,(LineNow)
        inc a
        ld (linesReady),a
        ld hl,(refreshNext)
        cp (hl)
        jr z,refreshTurn
        ld a,(PictureOn)
        or a
        ret z
        ld a,(LineNow)
        jp drawLine
refreshTurn
        inc hl
        ld (refreshNext),hl
        jp refresh
refreshLines    db 12,56,0      ;(0: no more)
EgaFinish
        ld a,(linesReady)
        or a
        ret z
        jp refresh

; resultPlace: HL the kept line LineNow's place, its page in. Spoils AF, BC, DE
resultPlace
        ld a,(LineNow)
        ld b,PageResult-1
placePage
        inc b
        sub ResultLines
        jr nc,placePage
        add a,ResultLines
        ld h,a                  ;*320
        ld l,0
        ld d,l
        ld e,a
        srl h
        rr l
        srl h
        rr l
        ex de,hl
        dup 8
        add hl,hl
        edup
        add hl,de
        set 7,h
        set 6,h
        ld a,b
        jp WorkPage

; FirstLine: the picture's place on the screen, the counts at 0. Keeps DE
FirstLine
        push de
        call PicturePlace
        ld hl,(PictureLeft)
        ld de,LineColours
        add hl,de
        ld (LineLeft),hl
        ld hl,countLow
        call clearColours
        ld hl,countHigh
        call clearColours
        ld hl,LineColours
        ld de,LineColours+1
        ld bc,ScreenWide-1
        ld a,(MarginColour)
        ld (hl),a
        ldir
        ld l,3
        call clearScreen
        ld l,7
        call clearScreen
        pop de
        ret
clearColours                    ;64 bytes at HL
        ld b,ColourCount
        xor a
clearCount
        ld (hl),a
        inc hl
        djnz clearCount
        ret
clearScreen
        call EgaPlane
        ld hl,#C000
        ld de,#C001
        ld bc,#3FFF
        ld (hl),l
        ldir
        ret

; lineTo64: the line at PictureLine to LineColours by the pattern's row for LineNow; every second line is counted
lineTo64
        ld a,(LineNow)
        and 3
        add a,a
        add a,a
        add a,low pattern
        ld l,a
        ld h,high pattern
        ld a,(hl)
        ld ixh,a
        inc l
        ld a,(hl)
        ld ixl,a
        inc l
        ld a,(hl)
        ld iyh,a
        inc l
        ld a,(hl)
        ld iyl,a
        ld hl,(PictureWide)         ;the groups of 4: the last one's pixels past the picture are black (FirstLine)
        inc hl
        inc hl
        inc hl
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (groupsLeft),a
        exx
        ld hl,(LineLeft)
        ld d,high countLow
        exx
        ld hl,PictureLine
        ld d,high Levels
        ld a,(LineNow)
        rra
        jp c,groupPlain

        macro channelLevel threshold    ;A = the level's bits by the table D
        ld a,(hl)
        inc hl
        add a,threshold
        jr nc,.in
        ld a,#FF
.in
        ld e,a
        ld a,(de)
        endm
        macro pixelTo64 threshold
        channelLevel threshold
        ld c,a
        inc d
        channelLevel threshold
        or c
        ld c,a
        inc d
        channelLevel threshold
        or c
        dec d
        dec d
        exx
        ld (hl),a
        inc hl
        endm
        macro pixelCounted threshold
        pixelTo64 threshold
        add a,low countLow
        ld e,a
        ex de,hl
        inc (hl)
        jr nz,.counted
        inc h
        inc (hl)
        dec h
.counted
        ex de,hl
        exx
        endm
        macro pixelPlain threshold
        pixelTo64 threshold
        exx
        endm
groupCounted
        pixelCounted ixh
        pixelCounted ixl
        pixelCounted iyh
        pixelCounted iyl
        ld a,(groupsLeft)
        dec a
        ld (groupsLeft),a
        jp nz,groupCounted
        ret
groupPlain
        pixelPlain ixh
        pixelPlain ixl
        pixelPlain iyh
        pixelPlain iyl
        ld a,(groupsLeft)
        dec a
        ld (groupsLeft),a
        jp nz,groupPlain
        ret
        assert high countHigh == high countLow+1 && low countHigh == low countLow

; drawLine: LineColours to the screen, the picture's line A
drawLine
        ld hl,PictureTop
        add a,(hl)
DrawAt                          ;the screen's line A
        call LinePlace
        push hl
        ld l,3
        ld de,LineColours
        call drawPage
        pop hl
        push hl
        ld l,7
        ld de,LineColours+2
        call drawPage
        pop hl
        ret
LinePlace                       ;HL the screen's line A in the first field of a page. Spoils DE
        ld l,a
        ld h,0
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,#C000
        add hl,de
        ret
drawPage                        ;the page L: every fourth pair of pixels from DE on, and the ones after them by 4
        call EgaPlane
        ld b,d
        ld c,e
        ld h,high LeftBits
        ld d,high RightBits
        exx
        pop de                  ;the line's place in the field, under the return address
        pop hl
        push hl
        push de
        ld b,Field
        exx
        macro drawPair
        ld a,(bc)
        ld l,a
        inc c
        ld a,(bc)
        ld e,a
        ld a,(de)
        or (hl)
        exx
        ld (hl),a
        exx
        ld a,c
        add a,3
        ld c,a
        jr nc,.same
        inc b
.same
        exx
        endm
drawFour
        drawPair
        set 5,h
        exx
        drawPair
        res 5,h
        inc hl
        djnz drawNext
        exx
        ret
drawNext
        exx
        jp drawFour

; refresh: the 16 colours again for the lines that are there; if others, the lines again too
refresh
        ld a,PageTools
        call WorkPage
        call chooseColours
        ret c                   ;a key: the picture is left
        call setSlots
        ld a,(PictureOn)
        or a
        jr z,refreshFirst
        ld a,(slotsChanged)
        or a
        ld a,(LineNow)
        jp z,drawLine           ;the new line alone
        call mapColours
        call showColours
        jr drawLines
refreshFirst
        call mapColours
        call drawLines
FirstShown
        call MemoryBack
        ld a,1
        ld (PictureOn),a
        call ScreenOn
        jp MemoryIn
showColours
        call MemoryBack
        ld hl,Slots
        call EgaColours
        jp MemoryIn
drawLines
        ld a,(LineNow)
        push af
        xor a
drawAgain
        ld (LineNow),a
        call resultPlace
        ld de,LineColours
        ld bc,ScreenWide
        call FastMove
        ld a,(LineNow)
        call drawLine
        call PicturePoll
        jr c,drawStopped
        ld a,(LineNow)
        inc a
        ld hl,linesReady
        cp (hl)
        jr nz,drawAgain
drawStopped
        pop af
        ld (LineNow),a
        ret

; The choice: colour by colour, the one that brings all the pixels counted the most nearer. It takes up to a second: a
; key is looked at. Out: CF to stop. The tools' page:
products        equ #C000       ;by a weight's number (the page) and twice a gain: their product, a word
distances       equ #D000       ;by two colours, 64*64: twice the distance
; A record for each colour there is: the colour, its weight's page in products, twice the distance to the nearest
; chosen.
chooseColours
        ld hl,countLow          ;the counts' sum
        ld bc,0
        ld d,high countHigh
sumCount
        ld e,l
        ld a,(de)
        ld e,a
        ld a,c
        add a,(hl)
        ld c,a
        ld a,b
        adc a,e
        ld b,a
        inc l
        ld a,l
        cp low (countLow+ColourCount)
        jr nz,sumCount
        ld e,0                  ;how many times to halve them: the weights' sum under 700
sumShift
        ld a,b
        cp high 700
        jr c,sumShifted
        srl b
        rr c
        inc e
        jr sumShift
sumShifted
        ld a,e
        ld (countShift),a
        ld ix,Records
        ld iyl,0                ;their number
        ld l,low countLow
recordNext
        ld h,high countLow
        ld c,(hl)
        inc h
        ld b,(hl)
        ld a,b
        or c
        jr z,recordNone
        ld a,(countShift)
        or a
        jr z,recordScaled
        ld e,a
recordShift
        srl b
        rr c
        dec e
        jr nz,recordShift
recordScaled
        ld a,l
        sub low countLow
        ld (ix+0),a
        ld a,b
        or c
        jr nz,recordWeight
        inc c
recordWeight                    ;the last weight not over BC
        push hl
        ld hl,weights+2*15
        ld d,high products+16
weightNext
        dec d
        ld a,c
        sub (hl)
        inc hl
        ld a,b
        sbc a,(hl)
        dec hl
        dec hl
        dec hl
        jr c,weightNext
        pop hl
        ld (ix+1),d
        ld (ix+2),#FF
        inc ix
        inc ix
        inc ix
        inc iyl
recordNone
        inc l
        ld a,l
        cp low (countLow+ColourCount)
        jr nz,recordNext
        ld a,iyl
        ld (recordCount),a
        ld hl,chosen
        xor a                   ;black first: the margins
chooseNext
        ld (hl),a
        inc hl
        push hl
        call recordsNearer
        call PicturePoll
        pop hl
        ret c
        ld a,l
        cp low (chosen+16)
        ret z
        push hl
        call chooseBest
        pop hl
        jr nz,chooseNext
        ret                     ;no more are needed: the rest as last time (setSlots takes chosenCount)

; distanceRow: DE the row of distances for the colour A
distanceRow
        ld e,a
        srl a
        srl a
        add a,high distances
        ld d,a
        ld a,e
        rrca
        rrca
        and #C0
        ld e,a
        ret
recordsNearer                   ;the Records' distances with the colour A chosen too
        ld hl,chosenCount
        inc (hl)
        call distanceRow
        ld hl,Records
        ld a,(recordCount)
        ld b,a
        ld c,e
nearerNext
        ld a,(hl)
        or c
        ld e,a
        ld a,(de)
        inc l
        inc l
        cp (hl)
        jr nc,nearerNot
        ld (hl),a
nearerNot
        inc l
        djnz nearerNext
        ret
chooseBest                      ;A the best next colour, Z none
        ld hl,0
        ld (bestSum),hl
        ld ix,Records
        ld a,(recordCount)
bestNext
        ld (bestLeft),a
        ld a,(ix+2)
        or a
        jr z,bestNot
        ld a,(ix+0)
        call distanceRow
        ld a,e
        ld (bestRow),a
        ld hl,Records
        exx
        ld hl,0
        ld a,(recordCount)
        ld b,a
bestPair
        exx
        ld a,(hl)
bestRow equ $+1
        or 0
        ld e,a
        inc l
        ld b,(hl)
        inc l
        ld a,(de)
        ld c,a
        ld a,(hl)
        inc l
        sub c
        jr c,bestNoGain
        ld c,a
        ld a,(bc)
        inc c
        exx
        ld e,a
        exx
        ld a,(bc)
        exx
        ld d,a
        add hl,de
        djnz bestPair
        jr bestSummed
bestNoGain
        exx
        djnz bestPair
bestSummed
        ex de,hl
        ld hl,(bestSum)
        or a
        sbc hl,de
        jr nc,bestNot
        ld (bestSum),de
        ld a,(ix+0)
        ld (bestColour),a
bestNot
        ld de,3
        add ix,de
        ld a,(bestLeft)
        and 15
        call z,PicturePoll      ;(chooseNext takes it)
        ld a,(bestLeft)
        dec a
        jr nz,bestNext
        ld hl,(bestSum)
        ld a,h
        or l
        ld a,(bestColour)
        ret

; setSlots: the chosen colours to the screen's 16, each that is there stays at its number
setSlots
        xor a
        ld (slotsChanged),a
        ld hl,slotTaken
        ld b,16
slotFree
        ld (hl),a
        inc hl
        djnz slotFree
        ld a,(chosenCount)
        ld b,a
        ld de,chosen
slotKeep                        ;those that stay: marked #FF in chosen
        ld a,(de)
        ld hl,Slots
        ld c,16
slotFind
        cp (hl)
        jr nz,slotOther
        ld a,l
        add a,slotTaken-Slots
        ld l,a
        ld (hl),1
        ld a,#FF
        ld (de),a
        jr slotKept
slotOther
        inc hl
        dec c
        jr nz,slotFind
slotKept
        inc de
        djnz slotKeep
        ld a,(chosenCount)
        ld b,a
        ld de,chosen
        ld hl,slotTaken
slotPut
        ld a,(de)
        inc de
        inc a
        jr z,slotPutNext
        dec a
        ld c,a
        ld a,1
        ld (slotsChanged),a
        dec hl
slotRoom
        inc hl
        ld a,(hl)
        or a
        jr nz,slotRoom
        ld (hl),1
        push hl
        ld a,l
        sub slotTaken-Slots
        ld l,a
        ld (hl),c
        pop hl
slotPutNext
        djnz slotPut
        xor a
        ld (chosenCount),a
        ret

; mapColours: LeftBits and RightBits for each of the 64 colours: the nearest of the screen's
mapColours
        xor a
mapNext
        ld (mapColour),a
        call distanceRow
        ld a,e
        ld (mapRow),a
        ld hl,Slots
        ld bc,16*256+#FF        ;C the least distance
mapSlot
        ld a,(hl)
mapRow equ $+1
        or 0
        ld e,a
        ld a,(de)
        cp c
        jr nc,mapFar
        ld c,a
        ld a,l
        ld (mapBest),a
mapFar
        inc hl
        djnz mapSlot
mapBest equ $+1
        ld a,0
        sub low Slots
        ld c,a
        ld a,(mapColour)
        ld l,a
        call MapPut
        ld a,l
        inc a
        cp ColourCount
        jr nz,mapNext
        ret
; MapPut: the colour L is shown by the screen's colour C. Keeps C, DE, L
MapPut
        ld a,c
        and 7
        ld b,a
        bit 3,c
        jr z,mapLeft
        set 6,b
mapLeft
        ld h,high LeftBits
        ld (hl),b
        ld a,c
        and 7
        rlca
        rlca
        rlca
        bit 3,c
        jr z,mapRight
        or #80
mapRight
        ld h,high RightBits
        ld (hl),a
        ret

; ScreenOn: the EGA screen with its colours; ScreenOff: the Spectrum's
ScreenOn
        ld hl,Slots
        jp EgaOn
ScreenOff       equ EgaOff

; MakeLevels: each byte's level 0..3 as the bits of blue, green and red. MakeTools: the tools' page
MakeLevels
        ld hl,Levels
        ld bc,#0000
levelNext
        ld a,l
        ld b,0
levelCount
        sub 85
        jr c,levelKnown
        inc b
        jr levelCount
levelKnown
        ld (hl),b
        inc h
        ld a,b
        rlca
        rlca
        ld (hl),a
        inc h
        rlca
        rlca
        ld (hl),a
        dec h
        dec h
        inc l
        jr nz,levelNext
        ret
MakeTools
        ld a,PageTools
        call WorkPage
        ld hl,products
        ld ix,weights
productRow
        ld e,(ix+0)
        ld d,(ix+1)
        inc ix
        inc ix
        ld bc,0
productNext
        ld (hl),c
        inc l
        ld (hl),b
        ld a,c
        add a,e
        ld c,a
        ld a,b
        adc a,d
        ld b,a
        inc l
        jr nz,productNext
        inc h
        ld a,h
        cp high products+16
        jr nz,productRow
        ld hl,distances
distanceNext
        ld a,l                  ;the one colour is L's low 6 bits, the other the bits over them
        and #3F
        ld c,a
        ld a,h
        and 15
        ld b,a
        ld a,l
        rlca
        rl b
        rlca
        rl b
        ld ix,squares
        ld de,3*256             ;E the sum
distanceChannel
        ld a,b
        and 3
        ld iyl,a
        ld a,c
        and 3
        sub iyl
        jr nc,distanceUp
        neg
distanceUp
        ld (.at+2),a
.at
        ld a,(ix+0)
        add a,e
        ld e,a
        srl b
        srl b
        srl c
        srl c
        inc ix
        inc ix
        inc ix
        inc ix
        dec d
        jr nz,distanceChannel
        ld (hl),e
        inc hl
        ld a,l
        or a
        jr nz,distanceNext
        push hl
        call PicturePoll        ;(the build takes it)
        pop hl
        ld a,h
        cp high distances+16
        jr nz,distanceNext
        ret
weights         dw 1,2,3,4,6,8,12,16,24,32,48,64,96,128,256,512
squares         db 0,4,16,36, 0,8,32,72, 0,6,24,54      ;twice 2, 4 and 3 times the Levels' difference squared

        align 128
pattern         db 12,44,20,52, 60,28,68,36, 24,56,16,48, 72,40,64,32
Slots           ds 16,#FF       ;the screen's 16 colours, #FF none: no colour is it
slotTaken       ds 16
chosen          ds 16
        assert high pattern == high (chosen+15)
chosenCount     db 0
slotsChanged    db 0
recordCount     db 0
countShift      db 0
bestSum         dw 0
bestLeft        db 0
bestColour      db 0
mapColour       db 0
MarginColour    db 0            ;the colour past the picture, the screen's colour 0: black unless the build puts another
groupsLeft      db 0
LineLeft        dw 0            ;where the picture's lines start in LineColours
LineNow         db 0
linesReady      db 0
refreshNext     dw refreshLines
