; SPDX-License-Identifier: MIT (see LICENSE)
;
; Quick Viewer's line parsing, rendering and text navigation by Spectre.
; File offsets are 24-bit. The visible rows use a ring of offsets, with a hint for each cached input block.
switchColorMode
        call inDump
        jp nz,keyLoop
        ld hl,textModes
        ld a,(hl)
        add a,4
        and 12
        cp 12
        jr c,colorModeSet
        xor a
colorModeSet
        xor (hl)
        and 12
        xor (hl)
        ld (hl),a
        call saveTextModes
        ld a,(textModes)
        call patchColorMode
        jp showTop

patchColorMode
        and 12
        ld bc,#4F*256+#D0
        cp 4
        jr z,colorModePatched
        ld c,#C9
        cp 8
        jr z,colorModePatched
        ld bc,0*256+#D0
colorModePatched
        ld a,b
        ld (setColor),a
        ld a,c
        ld (colorCodeSwitch),a
        ret

pageDown
        call bottomRow
        jp z,keyLoop
        call offsetAt
        call fillRows
        ld a,(textRead)
        or a
        jr nz,endFromLength     ;the stream ended while filling this page
        ld hl,RowStarts+offsetSize*(screenRows-1)
        call offsetAt
        call atTextBytes
        jp nz,showTop
        ld hl,textBytes
        jr pageUpFrom

textEnd
        ld a,(textBytes+2)
        inc a
        jr z,endStreamStart
        call bottomRow
        jp z,keyLoop
        ld a,(zxMade)           ;#FF for an uncompressed file
        ld hl,pageLast
        cp (hl)
        jr nc,endFromLength
endStreamStart
        call showUnpacking
endOfStream
        ld a,(zxMade)
        inc a
        call windowPage
        ld a,(textBytes+2)
        inc a
        jr z,endOfStream
endFromLength
        ld hl,textBytes
        call savePageStop
        jr pageBack

pageUp
        call topStart
pageUpFrom
        call savePageStop
pageBack
        push bc
        ld de,stopAt
        ld a,low RowStarts
        call parseBefore
        pop bc
        ld hl,(lineLimit)
        ld de,screenRows-1
        add hl,de
        jr nc,pageFound
        ld hl,RowStarts
        call offsetAt
        or h
        or l
        jr z,showStart
        ld de,(RowStarts+1)
        ld hl,(stopAt+1)
        sbc hl,de
        ld a,h
        or a
        jr nz,fromStart
        ld a,l
        add a,6
        jr c,fromStart
        ld c,a
        ld a,b
        add a,a
        jr c,fromStart
        cp c
        jr nc,blocksSet
        ld a,c
blocksSet
        ld b,a
        jr pageBack
fromStart
        ld b,#FF
        jr pageBack
pageFound
        ld a,(ringLow)
        ld l,a
        ld h,high RowStarts
        ld (TopRow),hl
        jr showTop

savePageStop
        ld de,stopAt
        call copyOffset
        ld b,6
        ret

topStart
        ld hl,(TopRow)
        push hl
        call offsetAt
        or h
        or l
        pop hl
        ret nz
        pop af
        jp keyLoop

textBegin
        call topStart
showStart
        xor a
        ld h,a
        ld l,a
showFrom
        call fillRows
showTop
        call printScreen
        jp keyLoop

switchWrap
        call inDump
        jp nz,keyLoop
        ld hl,textModes
        ld a,(hl)
        inc a
        and 3
        cp 3
        jr c,wrapModeSet
        xor a
wrapModeSet
        xor (hl)
        and 3
        xor (hl)
        ld (hl),a
        call saveTextModes
        call drawModes
        call forgetBlocks
        jr showStart

keyLoop
        call waitInput
        call dispatchKey
        db 11
        dw lineUp
        db "q"
        dw lineUp
        db "7"
        dw lineUp
        db "8"
        dw pageDown
        db "5"
        dw pageUp
        db "0"
        dw endKey
        db 9
        dw pageDown
        db 5
        dw pageDown
        db " "
        dw pageDown
        db 4
        dw pageUp
        db 8
        dw pageUp
        db "c"
        dw switchCoding
        db "/"
        dw viewAsSprites
        db "w"
        dw switchWrap
        db "m"
        dw switchColorMode
        db 7
        dw endKey
        db "x"
        dw TxtEnd
        db 13
        dw endKey
        db #C8
        dw textEnd
        db #C7
        dw textBegin
        db "V"
        dw asText
        db "h"
        dw asDump
        db "s"
        dw toggleClick
        db 0
lineDown
        call bottomRow
        jp z,keyLoop
        ld a,l
        ld bc,1
        ld de,noStop
        call parse
        ld hl,(TopRow)
        call nextRow
        ld (TopRow),hl
        ifdef WIDE_VIEW
        call wideScrollUp
        else
        ld b,22
        call ZxScrollUp
        endif

lastRow
        ld hl,(TopRow)
        call prevRow
        call prevRow
        ifdef WIDE_VIEW
        ld bc,#50E0
        else
        ld d,high (#5800+22*32)
        ld bc,#50C0
        endif
        call printRow
        call printPercent
        jp keyLoop

lineUp
        call topStart
        ex de,hl
        xor a                   ;leave the preceding line's start in lineBegin without filling ring slots
        ld b,a
        call parseBefore
        ld hl,(TopRow)
        call prevRow
        ld (TopRow),hl
        ex de,hl
        ld hl,lineBegin
        call copyOffset
        ifdef WIDE_VIEW
        call wideScrollDown
        else
        zxScrollDown 22
        endif

firstRow
        ld hl,(TopRow)
        ld d,high #5800
        ld bc,#4000
        call printRow
        call printPercent
        jp keyLoop

printScreen
        ifdef TS_VIEW
        call tsPageStart        ;the screen drawn out of sight, shown at once
        endif
        ifdef GMX_VIEW
        call gmxPageStart
        endif
        ifdef ATM_VIEW
        xor a
        ld (atmTop),a
        endif
        ld hl,(TopRow)
        ld de,high #5800*256+screenRows
        ld bc,#4000
printScreenRow
        push de
        push bc
        push hl
        call printRow
        pop hl
        call nextRow
        pop bc
        pop de
        ld a,c
        add a,#20
        ld c,a
        jr nc,countScreenRow
        ld a,b
        add a,8
        ld b,a
        inc d
countScreenRow
        dec e
        jr nz,printScreenRow
        ifdef GMX_VIEW
        call printPercent
        halt
        jp gmxFlip
        endif

printPercent
        ld a,(ShownLength+2)
        inc a
        jr nz,lengthKnown
        ld a,(textBytes+2)
        inc a
        call nz,lengthFound
lengthKnown
        call inDump
        jp nz,printAddress
        ld a,(textBytes+2)
        inc a
        ld a,percentUnknown
        jr z,percentSet
        ld hl,(TopRow)
        call offsetAt
        or h
        or l
        jr z,percentSet
        ld de,ShownLength
        call bottomRowOf
        ld a,100
        jr z,percentSet
        call percentOf
        ex de,hl
        ld hl,ShownLength
        call percentOf
        sbc hl,de
        push hl
        ld hl,(TopRow)
        call percentOf
        ld b,h
        ld c,l
        ld a,h
        or l
        pop hl
        jr z,percentSet
        add hl,bc
        ex de,hl
        push bc
        ld bc,100
        ld a,1
        ld hl,-6553
        add hl,de
        jr c,percentScaled
        ld c,a
        ld a,100
        ld hl,-655
        add hl,de
        jr nc,percentScaled
        ld c,10
        ld a,c
percentScaled
        push af
        call divide
        pop af
        pop hl
        push de
        ld e,a
        ld d,0
        call #30A9
        ex de,hl
        pop bc
        call divide
        ld a,99
        cp e
        jr c,percentSet
        ld a,e
percentSet
shownPercent equ $+1
        cp 0
        ret z
        ld (shownPercent),a
        ld l,a
        ld h,0
        ld de,infoRow*256+infoPercentCol
        call printAt
        ld a,l
        cp percentUnknown
        jp nz,printNumber3
        ld b,2
        call printSpaces
        ld a,"?"
        call printOne
        ret
percentUnknown equ 101

lengthFound
        ld a,(zxActive)
        or a
        ret z                   ;#FF is a valid high byte for an uncompressed file
        ld hl,textBytes
        ld de,ShownLength
        call copyOffset
        jp paintInfoName
printTextLength
        ld de,infoRow*256+infoLengthCol
        call printAt
        ld a,(zxTruncated)
        or a
        jr nz,textTruncated
        ld hl,percentOfText
        ld b,5
        call printString
        call lengthShown
        ld hl,bytesText
        ld b,bytesTextEnd-bytesText
        call printString
        jp drawModes
textTruncated
        call printZxLimit
        jp drawModes

addressPlace equ infoRow*256+infoAddressCol
addressPlaces equ 16
printAddress
        ld hl,(TopRow)
        call offsetAt
        ld c,a
        ld de,addressPlace
        call printAt
        ld a,"#"
        call printOne
        ld a,c
        call hexShown
        ld a,h
        call hexShown
        ld a,l
        call hexShown
        ld a," "
        call printOne
        ld a,"("
        call printOne
        call decimalShown
        ld a,")"
        call printOne
        ld a,(zxTruncated)
        or a
        jr nz,printZxLimit
        push bc
        ld hl,ofText
        ld b,ofTextEnd-ofText
        call printString
        call lengthShown
        pop bc
        ld a,(ShownLength+2)
        or a
        ld a,addressPlaces-6
        jr nz,addressSpaces
        push bc
        ld hl,bytesText
        ld b,bytesTextEnd-bytesText
        call printString
        pop bc
        ld a,addressPlaces-5-(bytesTextEnd-bytesText)
addressSpaces
        sub b
        ret z
        ld b,a
        jp printSpaces
printZxLimit
        ld hl,zxLimitText
        ld b,zxLimitTextEnd-zxLimitText
        jp printString
zxLimitText
        db " Too long.      "
zxLimitTextEnd
ofText
        db " of "
ofTextEnd
bytesText
        db " bytes"
bytesTextEnd
hexShown
        push af
        rrca
        rrca
        rrca
        rrca
        call hexDigitShown
        pop af
hexDigitShown
        and #F
        add a,#90
        daa
        adc a,#40
        daa
        call printOne
        ret
decimalShown
        ld e,0
decimalDigit
        call div10
        push af
        inc e
        ld a,c
        or h
        or l
        jr nz,decimalDigit
        ld b,e
decimalPrint
        pop af
        add a,"0"
        call printOne
        dec e
        jr nz,decimalPrint
        ret

percentOf
        ld a,(ShownLength+2)
        or a
        jr z,percentBytes
        inc hl
percentBytes
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret

bottomRow
        ld de,textBytes
bottomRowOf
        ld hl,(TopRow)
        call prevRow
        push hl
        call offsetAt
        call sameAt
        pop hl
        ret

nextRow
        inc l
        inc l
slotEnd
        inc l
        ld a,l
        cp low RowStartsEnd
        ret nz
        ld l,low RowStarts
        ret
prevRow
        ld a,l
        cp low RowStarts
        jr nz,rowBefore
        ld l,low RowStartsEnd
rowBefore
        dec l
        dec l
        dec l
        ret
        assert offsetSize == 3

printRow
        ld (rowScreen),bc
        ifndef WIDE_VIEW
        ld a,d
        ld (rowAttributes),a
        endif
        push hl
        ld de,lineOffset
        call copyOffset
        pop hl
        call nextRow
        ld de,lineNext
        call copyOffset
        ld hl,(lineNext)
        ld a,(lineNext+2)
        ld de,(lineOffset)
        or a
        sbc hl,de
        ld de,lineOffset+2
        ex de,hl
        sbc a,(hl)
        ifdef WIDE_VIEW
        or a                    ;a wide UTF-8 row may need more than 255 input bytes
        jr z,copyRowLength
        ld de,#FFFF
copyRowLength
        ld (wideRowLength),de
        endif
        or d
        ld a,e
        jr z,lengthSet
        ld a,#FF
lengthSet
        or a
        ld b,1
        jr z,rowSet
        push af
        ifndef WIDE_VIEW
        ld a,(aceShown)
        or a
        call nz,aceRow
        endif
lineColourAt equ $+1
        call lineColour
        pop af
printLine
        ld b,a
        inc b
        ld hl,lineOffset
lineTextAt equ $+1
        call textAt
rowSet
        ifdef WIDE_VIEW
        jp wideLine
        else
        ld a,(rowScreen)
        ld l,a
rowAttributes equ $+1
        ld h,0
        exx
        ld hl,(rowScreen)
        ld d,high Font64
        exx

        jp printCharPair

leftBlock
        inc d
        jr nz,leftTaken
        call nextTextPage
        jr leftTaken
leftControl
        call controlCharacter
        jr nz,leftCharacter
leftSkip
        djnz takeLeft
lineEndPair
        jp rowColour
printCharPair
        djnz takeLeft
        jr lineEndPair
takeLeft
        ld a,(de)
        inc e
        jr z,leftBlock
leftTaken
        cp #14+1
        jr c,leftControl
leftCharacter
        exx
        ld e,a
        inc h

        dup 3
        ld a,(de)
        ld (hl),a
        inc h
        inc h
        inc d
        edup
        ld a,(de)
        ld (hl),a

        exx
        ld (hl),c
        inc l
        djnz takeRight
lineEndLeft
        exx
        call leftAlone
        ld a,l
        or #E0
        inc a
        ret z
        inc l
        exx
        jp rowColour
rightBlock
        inc d
        jr nz,rightTaken
        call nextTextPage
        jr rightTaken
rightControl
        call controlCharacter
        jr nz,rightCharacter
rightSkip
        djnz takeRight
        jr lineEndLeft
takeRight
        ld a,(de)
        inc e
        jr z,rightBlock
rightTaken
        cp #14+1
        jr c,rightControl
rightCharacter
        exx
        ld e,a

        dup 3
        ld a,(de)
        rld
        dec h
        rrca
        rrca
        rrca
        rrca
        ld (hl),a
        dec h
        dec d
        edup
        ld a,(de)
        rld
        dec h
        rrca
        rrca
        rrca
        rrca
        ld (hl),a

        inc l
        ld a,l
        and #1F
        exx
        jp nz,printCharPair
        ret

controlCharacter
        cp #D
        ret z
        cp #A
        ret z
        cp 9
        jr z,tabTaken
        call colorCode
        or a
        ret
tabTaken
        pop af

tab
        exx
        ld a,l
        and %11111100
        add a,4
        ld e,a
        exx
tabColour
        cp l
        jr z,tabColoured
        ld (hl),c
        inc l
        jr tabColour
tabColoured
        exx
        ld a,h
        and %11111000
        cp h
        jr z,tabFromHere
        call leftAlone
        inc l
tabFromHere
        ld a,e
        sub l
        call nz,clearBytes
        ld l,e
        ld a,l
        and #1F
        exx
        jp nz,printCharPair
        ret

rowColour
        ld a,(bodyColour)
        ld c,a
rowColourNext
        ld (hl),c
        inc l
        ld a,l
        and #1F
        jr nz,rowColourNext
        exx
        jr clearRow

leftAlone
        ld b,4
leftAloneRows
        xor a
        rld
        dec h
        rrca
        rrca
        rrca
        rrca
        ld (hl),a
        dec h
        djnz leftAloneRows
        inc h
        ld d,high Font64
        ret

clearRow
        ld a,l
        or #E0
        neg
clearBytes
        ld c,a
        ld b,8
        push hl
clearPixelBytes
        push bc
        push hl
        ld b,c
        xor a
clearByte
        ld (hl),a
        inc l
        djnz clearByte
        pop hl
        pop bc
        inc h
        djnz clearPixelBytes
        pop hl
        ret

        endif

colorCode
        cp 20+1
colorCodeSwitch
        ret nc
        cp 8
        jr z,normalColor
        jr c,setColor
        cp 14
        ret c
        sub 14-1
        or #40
setColor
        ld c,a
        ld a," "
        ret

normalColor
        ld a,(bodyColour)
        jr setColor

lineColour
        ld a,(bodyColour)
        ld c,a
        ld hl,lineNext
        call offsetAt
        ld e,a
        call byteBefore
        ret c
        cp #A
        jr z,colourLf
        call crOrZero
        jr z,colourCr
        ld b,a
        ld hl,lineNext
        call offsetAt
        call atTextBytes
        ret nz
        ld a,b
        jp colorCode
colourLf
        call byteBefore
        ret c
        call crOrZero
        jr nz,colourOf
colourCr
        call byteBefore
        ret c
colourOf
        jp colorCode

crOrZero
        cp #D
        ret z
        or a
        ret

byteBefore
        ld a,e
        or h
        or l
        scf
        ret z
        ld a,h
        or l
        jr nz,byteSameTop
        dec e
byteSameTop
        dec hl
        push de
        ld a,e
        ld d,h
        ld e,l
        call textIn
        ld a,(de)
        pop de
        or a
        ret

atTextBytes
        push de
        ld de,textBytes
        call sameAt
        pop de
        ret
sameAt
        push bc
        ld c,a
        ld a,(de)
        cp l
        jr nz,sameNot
        inc de
        ld a,(de)
        cp h
        jr nz,sameNot
        inc de
        ld a,(de)
        cp c
sameNot
        ld a,c
        pop bc
        ret

textAt
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
textIn
        push hl
        ld h,d
        add hl,hl
        rla
        add hl,hl
        rla
        ld hl,nextPage
        inc a
        cp (hl)
        call nz,windowBefore
        pop hl
        ld a,d
        or high #C000
        ld d,a
        ret

; Select the logical text page, filling a reusable plugin page on a cache miss.
windowNext
        ld a,(nextPage)
        inc a
windowBefore
        dec a
windowPage
        push bc
        push de
        push af
        call selectTextPage
        pop af
        inc a
        ld (nextPage),a
        pop de
        pop bc
        ld hl,#C000
        ret

slotOf
        push hl
        push bc
        ld hl,slotPages
        ld b,4
        ld e,0
slotNext
        cp (hl)
        jr z,slotFound
        inc hl
        inc e
        djnz slotNext
slotFound
        pop bc
        pop hl
        ret

windowBlock
        push de
        ld a,l
        rlca
        rlca
        and 3
        ld e,a
        ld a,h
        add a,a
        add a,a
        or e
        call slotOf
        jr nz,windowNone
        ld a,l
        and #3F
        ld l,a
        ld a,e
        rrca
        rrca
        or l
        ld l,a
        ld h,high BlockStarts
        pop de
        or a
        ret
windowNone
        ld hl,blockNone
        pop de
        scf
        ret
blockNone
        db 0
parse
        ld (ringLow),a
        ld (lineLimit),bc
        ld (parseSP),sp
        push de
        ld de,lineBegin
        call copyOffset
        pop hl
        ld de,stopAt
        call copyOffset
        ld hl,lineBegin
        call offsetAt
        call storeRow
        ex de,hl
        call textIn
        xor a
        ld (textRead),a
        ld c,textColumns
        ld a,(textModes)
        and 3
parseWrapAt equ $+1
        jp nz,parseWrap

parseCut
        ld a,(de)
        cp #D+1
        jr c,cutControl
cutNext
        inc e
        jp nz,parseCut
        call parseBlock
        jp parseCut
cutControl
        call parseControl
        jr cutNext

parseWrap
        ld a,(de)
        cp #D+1
        jr c,wrapControl
countColumn
        dec c
        jr z,lineFull
wrapNext
        inc e
        jp nz,parseWrap
        call parseBlock
        ld hl,(parseWrapAt)
        jp (hl)
wrapControl
        call parseControl
        jr c,wrapNext
        jr countColumn

lineFull
        call peekNext
        cp #14+1
        jr nc,wrapLine
        inc c
        jr wrapNext
wrapLine
        ld a,(textModes)
        and 3
        dec a
        call nz,findWordBreak
        call offsetAfter
        call closeLine
        jr wrapNext

parseControl
        cp #A
        jr z,lineEndsHere
        cp #D
        jr z,crHere
        or a
        jr z,zeroHere
        cp 9
        jr z,tabHere
        or a
        ret
tabHere
        ld a,c
        dec a
        and %11111000
        inc a
        ld c,a
        or a
        ret
zeroHere
        call offsetOf
        call atTextBytes
        jr z,textEnds
crHere
        call peekNext
        cp #A
        scf
        ret z
        or a
        jr nz,lineEndsHere
        call offsetAfter
        call atTextBytes
        jr z,textEnds
lineEndsHere
        call offsetAfter
        call closeLine
        scf
        ret

textEnds
        ld a,#FF
        ld (textRead),a
        ld hl,textBytes
        call offsetAt
        ld de,lineBegin
        call sameAt
        call nz,closeLine
        jr parseStop

parseBlock
        inc d
        jr nz,blockIn
        call convertedEnd
        jp z,textEnds
        call nextTextPage
blockIn
        push bc
        push de
        call offsetOf
        push hl
        ld c,a
        ld de,(lineBegin)
        sbc hl,de
        ld a,(lineBegin+2)
        ld b,a
        ld a,c
        sbc a,b
        or h
        ld a,l
        pop hl
        jr nz,blockFar
        inc a
        jr nz,blockEntry
blockFar
        ld a,farBack
blockEntry
        ld b,a
        ld l,h
        ld h,c
        ld a,(nextPage)
        push af
        call blockAt
        jr c,skipBlockEntry
        ld (hl),b
skipBlockEntry
        pop af
        call windowBefore
        pop de
        pop bc
        ret

blockAt
        jp windowBlock

closeLine
        push de
        call storeRow
        ld de,stopAt
        call sameAt
        jr z,parseStop
        ld (lineBegin),hl
        ld (lineBegin+2),a
lineLimit equ $+1
        ld hl,0
        dec hl
        ld (lineLimit),hl
        ld a,h
        or l
        pop de
        ld c,textColumns
        ret nz
parseStop
parseSP equ $+1
        ld sp,0
        ret

storeRow
        ex de,hl
ringLow equ $+1
        ld hl,high RowStarts*256
        inc l
        dec l
        jr z,rowStored
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld (hl),a
        push af
        call slotEnd
        ld a,l
        ld (ringLow),a
        pop af
rowStored
        ex de,hl
        ret

fillRows
        ld (lineBegin),hl
        ld (lineBegin+2),a
        ld hl,textBytes
        ld de,RowStarts
        ld (TopRow),de
        call copyOffset
        ld hl,RowStarts
        ld bc,offsetSize*screenRows
        ldir
        ld hl,lineBegin
        ld a,low RowStarts
        ld bc,screenRows
        ld de,noStop
        jp parse

parseBefore
        push af
        push de
        ex de,hl
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        sub 1
        ex de,hl
        ld c,b
        ld b,0
        inc c
        jr z,blockFirst
        dec c
        sbc hl,bc
        jr nc,blockBack
blockFirst
        ld hl,0
blockBack
        call lineStartAt
        ld (lineBegin),hl
        ld (lineBegin+2),a
        pop de
        pop af
        ld hl,lineBegin
        ld bc,noLimit
        jp parse

lineStartAt
        push hl
        call blockAt
        ld a,(hl)
        pop hl
        or a
        jr z,lineNotParsed
        inc a
        jr nz,lineFound
        dec hl
        jr lineStartAt
lineFound
        sub 2
        ld c,a
        call blockStart
        ld b,l
        sbc hl,bc
        sbc a,b
        ret
blockStart
        ld a,h
        ld h,l
        ld l,0
        or a
        ret
lineNotParsed
        call blockStart

hardStart
        ex de,hl
        call textIn
        ld a,(de)
hardBack
        ld b,a
        dec de
        ld a,d
        cp high #C000
        jr nc,hardByte
        ld a,(nextPage)
        dec a
        ld h,a
        ld l,a
        ret z
        call windowBefore
        ld de,#FFFF
hardByte
        ld a,(de)
        cp #A
        jr z,hardFound
        cp #D
        jr z,hardEnd
        or a
        jr nz,hardBack
hardEnd
        ld a,b
        cp #A
        ld a,(de)
        jr z,hardBack
hardFound
offsetAfter
        call offsetOf
        inc l
        ret nz
        inc h
        ret nz
        inc a
        ret

forgetBlocks
        ld hl,BlockStarts
forgetCount equ $+1            ;0 clears all 256 hints
        ld b,0
forgetBlock
        ld (hl),0
        inc l
        djnz forgetBlock
        ld c,b
        xor a
        ret

noStop
        db #FF,#FF,#FF

offsetOf
        ld a,(nextPage)
        ld l,a
        and 3
        rrca
        rrca
        add a,d
        ld h,a
        ld a,l
        dec a
        rrca
        rrca
        and #3F
        ld l,e
        ret

peekNext
        inc e
        jr z,peekBlock
        ld a,(de)
        dec e
        ret
peekBlock
        inc d
        jr z,peekPage
        ld a,(de)
        dec d
        dec e
        ret
peekPage
        call convertedEnd
        jr z,peekPageEnd
        push hl
        call windowNext
        ld a,(hl)
        push af
        ld a,(nextPage)
        dec a
        call windowBefore
        pop af
        pop hl
peekPageEnd
        ld de,#FFFF
        ret

findWordBreak
        call offsetOf
        push de
        ld de,(lineBegin)
        ifdef WIDE_VIEW
        or a
        sbc hl,de
        inc hl
        pop de
        else
        ld a,l
        sub e
        inc a
        pop de
        ld l,a
        endif
        push de
        ld a,(nextPage)
        exa
checkSeparator
        ld a,(de)
        cp '\'
        jr z,wordBreak
        cp "@"
        jr nc,notSeparator
        push bc
        push hl
        ld hl,wordSeparators
        ld bc,wordSeparatorsEnd-wordSeparators
        cpir
        pop hl
        pop bc
        jr z,wordBreak
notSeparator
        ifdef WIDE_VIEW
        dec hl
        ld a,h
        or l
        else
        dec l
        endif
        jr z,noBreak
        dec de
        ld a,d
        cp high #C000-1
        jr nz,checkSeparator
        ld a,(nextPage)
        dec a
        push hl
        call windowBefore
        pop hl
        ld de,#FFFF
        jr checkSeparator
noBreak
        pop de
        exa
        jp windowBefore
wordBreak
        pop hl
        ret

wordSeparators
        db " .,!?-/:;"
wordSeparatorsEnd

nextTextPage
        push hl
        push af
        call windowNext
        ld d,h
        pop af
        pop hl
        ret

