; SPDX-License-Identifier: MIT (see LICENSE)
;
; Listing of a tokenized Spectrum BASIC program. Keep the written number and show a different
; compiled integer beside it. Special characters are made visible as {#xx}. ACEdit's colour codes, each in place of a
; space (the viewers show a code as a space in its colour): the line's number, a keyword a space follows, the rest,
; a REM's text.
numberColour    equ 6           ;yellow
keywordColour   equ 7           ;white
textColour      equ 8           ;the text's own
remarkColour    equ 4           ;green
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bas

        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0
Start
        ld a,(ListingWindow)
        cp #28
        jp nc,ListingNotMine
        ld hl,(ListingWindow+2)
        ld a,h
        or l
        jp z,ListingNotMine
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,openProgram
        ld de,4
        add hl,de
        jp c,ListingNotMine
        or a
        sbc hl,bc
        jp c,openProgram
        jp nz,ListingNotMine
openProgram
        ld (ListingStack),sp
        call ListingOpen
nextLine
        call ListingByte
        jp c,ListingDone
        cp #40                  ;the BASIC variables follow the lines
        jp nc,ListingDone
        cp #28
        jp nc,ListingInvalid
        ld h,a
        call ListingByte
        jp c,ListingInvalid
        ld l,a
        push hl
        call ListingByte
        jp c,ListingInvalid
        ld c,a
        call ListingByte
        jp c,ListingInvalid
        ld b,a
        ld (lineRemain),bc
        ld a,b
        or c
        jp z,ListingInvalid
        pop hl
        ld bc,10000
        or a
        sbc hl,bc
        jp nc,ListingInvalid
        add hl,bc
        xor a
        ld (quoted),a
        ld (remark),a
        ld (remarkDump),a
        ld (operandSeen),a
        ld (lineDigits),a
        ld a,numberColour
        call ListingPut
        call lineNumber
        ld a,textColour
        call ListingPut
        ld a,' '
        call ListingPut
nextChar
        call lineByte
        ld hl,(lineRemain)
        ld b,a
        ld a,h
        or l
        ld a,b
        jr z,lastChar
        ld c,a
        ld a,(remark)
        or a
        ld a,c
        jp nz,remarkByte
        cp '"'
        jr z,toggleQuote
        ld a,(quoted)
        or a
        ld a,c
        jr nz,literal
        cp #0E
        jp z,numberMarker
        cp ':'
        jr z,newStatement
        cp ' '
        jr z,literal
        cp #A3
        jr c,immediate
        cp #A5
        jr nc,keyword
        ld a,(operandSeen)
        or a
        ld a,c
        jr nz,literal           ;#A3/#A4 in an operand can be UDG T/U on a 48K program
        jr keyword
lastChar
        cp 13
        jp nz,ListingInvalid
        call endRemarkDump
        ld a,13
        call ListingPut
        jp nextLine
newStatement
        xor a
        ld (operandSeen),a
        ld a,':'
        jr literal
immediate
        push af
        inc a
        ld (operandSeen),a
        pop af
        jr literal
toggleQuote
        ld a,(quoted)
        xor 1
        ld (quoted),a
        inc a
        ld (operandSeen),a
        ld a,'"'
literal
        cp #20
        jp c,escapeControl
        cp #7F
        jp nc,escapeSingle
        call ListingPut
        jr nextChar

keyword
        push af
        cp #EA                  ;REM; the remaining bytes may contain a machine-code payload
        jr nz,keywordMode
        push af
        ld a,1
        ld (remark),a
        pop af
keywordMode
        ld (operandSeen),a
        call keywordSeparator
        call keywordColoured
        sub #A3
        call LookupToken
        call PrintToken
        pop af
        cp #CB                  ;THEN can lead into a new 128K statement
        jr nz,keywordSpacing
        xor a
        ld (operandSeen),a
        jr wordSpace
keywordSpacing
        cp #CA
        jr nc,wordSpace
        cp #C7                  ;the punctuation comparisons take no spaces
        jp nc,nextChar
        cp #C3                  ;NOT, BIN and word operators
        jr nc,wordSpace
        cp #AC                  ;AT and the other argument-taking functions
        jr nc,wordSpace
        cp #A5
        jp nc,nextChar
wordSpace                       ;the space past a keyword: the colour of what follows (a REM's text, the rest)
        ld a,(remark)
        or a
        ld a,textColour
        jr z,wordColour
        ld a,remarkColour
wordColour
        call ListingPut
        jp nextChar
; keywordColoured: A a keyword (kept) that a space follows (wordSpace's: not #A5-#AB, #C7-#C9): keywordColour's code
; in place of the space or code before it in this page (none there: no colour). Keeps BC, HL.
keywordColoured
        cp #A5
        jr c,colourBefore
        cp #AC
        ret c
        cp #C7
        jr c,colourBefore
        cp #CA
        ret c
colourBefore
        push af
        ld a,d
        cp high ListingWindow
        jr nz,colourAt
        ld a,e
        or a
        jr z,colourNone         ;the page's first byte: the one before it is in another page
colourAt
        dec de
        ld a,(de)
        cp ' '+1
        jr nc,colourKept        ;a character
        ld a,keywordColour
        ld (de),a
colourKept
        inc de
colourNone
        pop af
        ret
keywordSeparator
        push af
        ld a,d
        cp high ListingWindow
        jr nz,checkColon
        ld a,e
        or a
        jr z,checkWordSpace
checkColon
        dec de
        ld a,(de)
        inc de
        cp ':'
        jr z,putSeparator
checkWordSpace
        pop af
        cp #C5
        ret c
        cp #C7
        jr c,separatorBefore
        cp #CA
        ret c
        cp #CE
        ret nc
separatorBefore
        push af
        ld a,d
        cp high ListingWindow
        jr nz,previousOutput
        ld a,e
        or a
        jr z,putSeparator
previousOutput
        dec de
        ld a,(de)
        inc de
        cp ' '+1
        jr c,separatorDone      ;a space or a colour code
putSeparator
        ld a,' '
        call ListingPut
separatorDone
        pop af
        ret
numberMarker
        call lineByte
        or a
        jr nz,ordinaryNumber
        call lineByte           ;sign; the following little-endian word is two's complement
        call lineByte
        ld c,a
        call lineByte
        ld b,a
        call lineByte
        or a
        jp nz,nextChar          ;the last byte of a small integer is zero
        push bc
        call decimalAtCursor
        pop bc
        jr c,compiledInteger
        or a
        sbc hl,bc
        jp z,nextChar
compiledInteger
        ld a,'{'
        call ListingPut
        ld a,'#'
        call ListingPut
        ld a,b
        call hexByte
        ld a,c
        call hexByte
        ld a,'}'
        call ListingPut
        jp nextChar
ordinaryNumber
        ld b,4
skipNumber
        call lineByte
        djnz skipNumber
        jp nextChar

; Try the decimal digits immediately before DE in the current output page. CF if missing or wide.
decimalAtCursor
        ld h,d
        ld l,e
        ld b,0
decimalScan
        ld a,h
        cp high ListingWindow
        jr nz,previousDigit
        ld a,l
        or a
        jr z,decimalUnavailable
previousDigit
        dec hl
        ld a,(hl)
        sub '0'
        cp 10
        jr nc,decimalFound
        inc b
        ld a,b
        cp 6
        jr c,decimalScan
decimalUnavailable
        scf
        ret
decimalFound
        ld a,b
        or a
        jr z,decimalUnavailable
        inc hl
        push de
        ex de,hl                 ;DE scans the written decimal literal, HL is its value
        ld hl,0
decimalCollect
        push bc
        push hl
        add hl,hl
        add hl,hl
        pop bc
        add hl,bc
        add hl,hl
        jr c,decimalTooWide
        ld a,(de)
        inc de
        sub '0'
        add a,l
        ld l,a
        jr nc,decimalNoCarry
        inc h
        jr z,decimalTooWide
decimalNoCarry
        pop bc
        djnz decimalCollect
        pop de
        or a
        ret
decimalTooWide
        pop bc
        pop de
        scf
        ret

remarkByte
        cp ' '
        jr z,remarkPayload
        ld a,(remark)
        dec a
        jr nz,remarkPayload
        ld a,2
        ld (remark),a
        ld a,c
        cp ':'                  ;TR-DOS uses REM : before its tokenized command
        jr nz,remarkPayload
        xor a
        ld (remark),a
        jp newStatement
remarkPayload
        ld a,c
        cp #20
        jr c,remarkHex
        cp #7F
        jr nc,remarkHex
        call endRemarkDump
        ld a,c
        jp literal
remarkHex
        ld a,(remarkDump)
        or a
        ld a,','
        jr nz,remarkHexOut
        ld a,1
        ld (remarkDump),a
        ld a,'{'
remarkHexOut
        call ListingPut
        ld a,'#'
        call ListingPut
        ld a,c
        call hexByte
        jp nextChar
endRemarkDump
        ld a,(remarkDump)
        or a
        ret z
        xor a
        ld (remarkDump),a
        ld a,'}'
        jp ListingPut

escapeControl
        push af
        sub #10
        cp 8
        ld b,0
        jr nc,startEscape
        inc b
        cp 6
        jr c,startEscape
        inc b
startEscape
        pop af
        jr escapeBytes
escapeSingle
        ld b,0
escapeBytes
        push af
        ld a,'{'
        call ListingPut
        pop af
escapeByte
        push af
        ld a,'#'
        call ListingPut
        pop af
        call hexByte
        ld a,b
        or a
        jr z,escapeEnd
        dec b
        ld a,','
        call ListingPut
        call lineByte
        jr escapeByte
escapeEnd
        ld a,'}'
        call ListingPut
        jp nextChar
hexByte
        push af
        rrca
        rrca
        rrca
        rrca
        call hexDigit
        pop af
hexDigit
        and 15
        add a,'0'
        cp '9'+1
        jr c,hexOut
        add a,'A'-'9'-1
hexOut
        jp ListingPut

lineByte
        ld hl,(lineRemain)
        ld a,h
        or l
        jp z,ListingInvalid
        dec hl
        ld (lineRemain),hl
        call ListingByte
        jp c,ListingInvalid
        ret

lineNumber
        ld bc,1000
        call decimalDigit
        ld bc,100
        call decimalDigit
        ld bc,10
        call decimalDigit
        ld a,l
        add a,'0'
        jp ListingPut
decimalDigit
        ld a,'0'-1
decimalStep
        inc a
        or a
        sbc hl,bc
        jr nc,decimalStep
        add hl,bc
        cp '0'
        jr nz,decimalNonzero
        ld a,(lineDigits)
        or a
        ld a,' '
        jp z,ListingPut
        ld a,'0'
decimalNonzero
        ld (lineDigits),a
        jp ListingPut

lineRemain      dw 0
quoted          db 0
remark          db 0
remarkDump      db 0
operandSeen     db 0
lineDigits      db 0

        include "../common/listing-tokens.asm"
        include "tokens.asm"
        include "../common/listing.asm"
ImageEnd
        align 256
ListingPrefix   ds ListingPrefixSize
ListingPrefixEnd
Bounce          ds ListingReadSize
Size            equ $+96-plugin.At
        assert Size <= plugin.SizeMost
        savebin "VIEWBAS",plugin.At,ImageEnd-plugin.At
        endmodule
