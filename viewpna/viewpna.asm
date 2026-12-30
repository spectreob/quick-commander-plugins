; SPDX-License-Identifier: MIT (see LICENSE)
;
; PNG viewer for the ZX Evolution's BaseConf: the EGA screen of 320x200, 16 of the 64 colours. The picture is made
; smaller to the screen and shown from the top down while it is unpacked (common/png.asm, common/png-view.asm).
;
; The colours: each pixel is kept as one of the 64, the colours between them by a pattern of 4x4 pixels. The 16 on the
; screen are the best ones for what has been unpacked so far: they are chosen again as the lines come (refreshLines)
; and at the end, and the lines there are drawn again.
;
; The memory while the picture is unpacked, the interrupts off:
;   #0000   the page PageWork: the row, the tables, the input's buffer (below)
;   #4000   the ring's second page; QC's system page is back for each call of QC (MemoryBack)
;   #8000   the plugin
;   #C000   the ring's first page; the file's, the result's and the screen's when they are wanted (PngPage)
; Pages 3 and 7, the EGA screen, are free above 256K (plugin.HostScreensFree).
;
; Build: just build in the plugins' folder, or sjasmplus viewpna/viewpna.asm (writes the file VIEWPNA).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module pna

StackRoom       equ 192
PngInPages      equ 3           ;the work pages: the file's, then
PageWork        equ PngInPages
PngRing         equ PngInPages+1
PageRing2       equ PngInPages+2
PageResult      equ PngInPages+3        ;4 of them, ResultLines in each
PageTools       equ PageResult+4        ;the products and the distances for the choice of the colours
PagesNeeded     equ PageTools+1
ResultLines     equ 51
LineBytes       equ 320

        define InflateBoth
PngMemory       equ #0000
PngMemorySize   equ #1E00
InflateTables   equ #1E00
InflateInput    equ #2D00
InflateInputEnd equ #3900
PngLineAt       equ #3900
lineColours     equ #3CC0       ;a line of the screen, a byte a pixel: one of the 64 colours
leftBits        equ #3E00       ;by the colour: the EGA byte's bits of a left pixel
countLow        equ #3E40       ;the pixels of the colour
rightBits       equ #3F00
countHigh       equ #3F40
        assert lineColours+LineBytes == leftBits

ShadowPort      equ #BF         ;bit 0: the windows' ports are open
Window0         equ #3FF7
Window0Page     equ #37F7
Window0Lock     equ #3BF7
Window1         equ #7FF7
Window1Page     equ #77F7
Window3         equ #FFF7
Window3Page     equ #F7F7
WindowExact     equ #7F         ;RAM, not by #7FFD
Field           equ 40          ;a line's bytes in each of the EGA screen's 4 fields
ColourCount     equ 64
Machine         equ plugin.MachineAtmVideo|plugin.MachineDirectPaging

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,Machine,0,PagesNeeded
Start
        assert Start == plugin.Entry
        jp PngView
; Prepare: CF not this machine
Prepare
        ld a,plugin.ValMachine
        call plugin.Get
        ld a,l
        cp 2                    ;ZX-Evolution: ATM2 hasn't the windows' ports
        scf
        ret nz
        ld hl,romRam
        ld a,plugin.ValRomRam
        jp plugin.Get
Ready
        call makeLevels
        jp makeTools

; MemoryIn: the interrupts off, the pages of the unpacking in place; MemoryBack: as QC had them, the interrupts on.
; They spoil AF, BC, DE, HL and come in pairs.
MemoryIn
        di
        in a,(ShadowPort)
        ld (oldShadow),a
        or 1
        out (ShadowPort),a
        ld bc,#0BBD             ;the board's registers: at #xxBD, or at #xxBE on the older firmware
        in a,(c)
        inc a
        jr nz,registers
        inc c
registers
        ld b,8                  ;the windows with RAM
        in a,(c)
        ld d,a
        inc b                   ;and those by #7FFD
        in a,(c)
        ld e,a
        ld b,4                  ;the pages, the BASIC 48 ROM's four windows
        in a,(c)
        ld (oldPage0),a
        inc b
        in a,(c)
        ld (oldPage1),a
        ld b,7
        in a,(c)
        ld (oldPage3),a
        ld b,#12                ;the write protection
        in a,(c)
        rlca
        rlca
        rlca
        rlca
        and 1
        ld (oldLock),a
        ld a,d
        ld (oldRAM),a
        ld bc,Window0
        ld a,WindowExact
        out (c),a
        ld b,high Window1
        out (c),a
        ld b,high Window3
        out (c),a
        ld a,(romRam+plugin.RomRamPages+PageWork)
        cpl
        ld b,high Window0Page
        out (c),a
        xor a
        ld b,high Window0Lock
        out (c),a
        ld a,(romRam+plugin.RomRamPages+PageRing2)
        cpl
        ld b,high Window1Page
        out (c),a
        ld a,e
        ld (oldFollow),a
        ld a,PngRing
        jp PngPage
MemoryBack
        ld iy,#5C3A
        ld bc,Window3
        ld a,(oldPage3)
        ld l,%10000000
        call windowMode
        ld b,high Window3Page
        ld a,(oldPage3)
        out (c),a
        ld b,high Window1
        ld a,(oldPage1)
        ld l,%00100000
        call windowMode
        ld b,high Window1Page
        ld a,(oldPage1)
        out (c),a
        ld b,high Window0Lock
        ld a,(oldLock)
        out (c),a
        ld b,high Window0
        ld a,(oldPage0)
        ld l,%00010000
        call windowMode
        ld a,(oldShadow)
        out (ShadowPort),a
        ei
        ret
windowMode                      ;the port BC: the page A, the window's bit L in oldRAM and oldFollow
        and #3F
        ld d,a
        ld a,(oldRAM)
        and l
        jr z,modeRom
        set 6,d
modeRom
        ld a,(oldFollow)
        and l
        jr z,modeExact
        set 7,d
modeExact
        out (c),d
        ret

; PngPage: the work page A at #C000. Keeps BC, DE, HL, IX, IY
PngPage
        push hl
        push bc
        add a,low (romRam+plugin.RomRamPages)
        ld l,a
        ld a,high (romRam+plugin.RomRamPages)
        adc a,0
        ld h,a
        ld a,(hl)
        cpl
        ld bc,Window3Page
        out (c),a
        pop bc
        pop hl
        ret
; screenPage: the EGA screen's page L (3 or 7) at #C000. Spoils A, BC
screenPage
        ld a,l
        cpl
        ld bc,Window3Page
        out (c),a
        ret

; PngLine: the picture's line DE is at PngLineAt: to the 64 colours, kept, drawn
PngLine
        ld a,d
        or e
        call z,firstLine
        ld a,e
        ld (lineNow),a
        call lineTo64
        call resultPlace
        ex de,hl
        ld hl,lineColours
        ld bc,LineBytes
        call PngMove
        ld a,(lineNow)
        inc a
        ld (linesReady),a
        ld hl,(refreshNext)
        cp (hl)
        jr z,refreshTurn
        ld a,(PngOn)
        or a
        ret z
        ld a,(lineNow)
        jp drawLine
refreshTurn
        inc hl
        ld (refreshNext),hl
        jp refresh
refreshLines    db 12,56,0      ;(0: no more)
Finish
        ld a,(linesReady)
        or a
        ret z
        jp refresh

; resultPlace: HL the kept line lineNow's place, its page in. Spoils AF, BC, DE
resultPlace
        ld a,(lineNow)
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
        jp PngPage

; firstLine: the picture's place on the screen, the counts at 0. Keeps DE
firstLine
        push de
        call PngPlace
        ld hl,(PngLeft)
        ld de,lineColours
        add hl,de
        ld (lineLeft),hl
        ld hl,countLow
        call clearColours
        ld hl,countHigh
        call clearColours
        ld hl,lineColours
        ld de,lineColours+1
        ld bc,LineBytes-1
        ld (hl),0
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
        call screenPage
        ld hl,#C000
        ld de,#C001
        ld bc,#3FFF
        ld (hl),l
        ldir
        ret

; lineTo64: the line at PngLineAt to lineColours by the pattern's row for lineNow; every second line is counted
lineTo64
        ld a,(lineNow)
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
        ld hl,(PngWide)         ;the groups of 4: the last one's pixels past the picture are black (firstLine)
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
        ld hl,(lineLeft)
        ld d,high countLow
        exx
        ld hl,PngLineAt
        ld d,high levels
        ld a,(lineNow)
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

; drawLine: lineColours to the screen, the picture's line A
drawLine
        ld hl,PngTop
        add a,(hl)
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
        push hl
        ld l,3
        ld de,lineColours
        call drawPage
        pop hl
        push hl
        ld l,7
        ld de,lineColours+2
        call drawPage
        pop hl
        ret
drawPage                        ;the page L: every fourth pair of pixels from DE on, and the ones after them by 4
        call screenPage
        ld b,d
        ld c,e
        ld h,high leftBits
        ld d,high rightBits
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
        call PngPage
        call chooseColours
        call setSlots
        ld a,(PngOn)
        or a
        jr z,refreshFirst
        ld a,(slotsChanged)
        or a
        ld a,(lineNow)
        jp z,drawLine           ;the new line alone
        call mapColours
        call showColours
        jr drawLines
refreshFirst
        call mapColours
        call drawLines
        call MemoryBack
        ld a,1
        ld (PngOn),a
        call ScreenOn
        jp MemoryIn
showColours
        call MemoryBack
        ld hl,slots
        call EgaColours
        jp MemoryIn
drawLines
        ld a,(lineNow)
        push af
        xor a
drawAgain
        ld (lineNow),a
        call resultPlace
        ld de,lineColours
        ld bc,LineBytes
        call PngMove
        ld a,(lineNow)
        call drawLine
        ld a,(lineNow)
        inc a
        ld hl,linesReady
        cp (hl)
        jr nz,drawAgain
        pop af
        ld (lineNow),a
        ret

; The choice: colour by colour, the one that brings all the pixels counted the most nearer. The tools' page:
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
        ld ix,records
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
        pop hl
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
recordsNearer                   ;the records' distances with the colour A chosen too
        ld hl,chosenCount
        inc (hl)
        call distanceRow
        ld hl,records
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
        ld ix,records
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
        ld hl,records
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
        ld hl,slots
        ld c,16
slotFind
        cp (hl)
        jr nz,slotOther
        ld a,l
        add a,slotTaken-slots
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
        sub slotTaken-slots
        ld l,a
        ld (hl),c
        pop hl
slotPutNext
        djnz slotPut
        xor a
        ld (chosenCount),a
        ret

; mapColours: leftBits and rightBits for each of the 64 colours: the nearest of the screen's
mapColours
        xor a
mapNext
        ld (mapColour),a
        call distanceRow
        ld a,e
        ld (mapRow),a
        ld hl,slots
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
        sub low slots
        ld c,a
        and 7
        ld b,a
        bit 3,c
        jr z,mapLeft
        set 6,b
mapLeft
        ld a,(mapColour)
        ld l,a
        ld h,high leftBits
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
        ld h,high rightBits
        ld (hl),a
        ld a,l
        inc a
        cp ColourCount
        jr nz,mapNext
        ret

; ScreenOn: the EGA screen with its colours; ScreenOff: the Spectrum's
ScreenOn
        ld hl,slots
        jp EgaOn
ScreenOff       equ EgaOff

; makeLevels: each byte's level 0..3 as the bits of blue, green and red. makeTools: the tools' page
makeLevels
        ld hl,levels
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
makeTools
        ld a,PageTools
        call PngPage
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
        ld a,h
        cp high distances+16
        jr nz,distanceNext
        ret
weights         dw 1,2,3,4,6,8,12,16,24,32,48,64,96,128,256,512
squares         db 0,4,16,36, 0,8,32,72, 0,6,24,54      ;twice 2, 4 and 3 times the levels' difference squared

        align 128
pattern         db 12,44,20,52, 60,28,68,36, 24,56,16,48, 72,40,64,32
slots           ds 16,#FF       ;the screen's 16 colours, #FF none: no colour is it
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
groupsLeft      db 0
lineLeft        dw 0            ;where the picture's lines start in lineColours
lineNow         db 0
linesReady      db 0
refreshNext     dw refreshLines
oldShadow       db 0
oldRAM          db 0
oldFollow       db 0
oldLock         db 0
oldPage0        db 0
oldPage1        db 0
oldPage3        db 0
romRam          ds plugin.RomRamSize
        assert $ <= #A300       ;ValRomRam's record

        include "../common/slideshow.asm"
        include "../common/png.asm"
        include "../common/png-view.asm"
        include "../common/ega-screen.asm"
Image
levels          equ (Image+255)&#FF00   ;3 pages: the levels' bits of blue, green, red
records         equ levels+3*256        ;192 bytes
Size            equ records+192+StackRoom-plugin.At
 display "size ",/d,Size,", file ",/d,Image-plugin.At
        savebin "VIEWPNA",plugin.At,Image-plugin.At
        endmodule
