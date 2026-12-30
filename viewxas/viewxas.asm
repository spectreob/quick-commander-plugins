; SPDX-License-Identifier: MIT (see LICENSE)
;
; XAS source with its 36-byte editor header and byte-sized dictionary words.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module xas

        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0,0
Start
        call IdentifyXas
        jp nc,ListingNotMine
        ld (ListingStack),sp
        call ListingOpen
        ld hl,namePrefix
        call PrintToken
        ld b,29
nameByte
        call ListingByte
        jp c,ListingInvalid
        or a
        jr nz,nameChar
        ld a,' '
nameChar
        call ListingPut
        djnz nameByte
        ld b,7
headerByte
        call ListingByte
        jp c,ListingInvalid
        djnz headerByte
        ld a,13
        call ListingPut
        call ListingPut
nextChar
        call ListingByte
        jp c,ListingDone
        or a
        jp z,ListingDone
        cp 13
        jr z,newLine
        ld c,a
        call operandSeparator
        ld a,(column)
        cp 1
        jr nz,columnReady
        inc a
        ld (column),a
        ld a,9
        call ListingPut
columnReady
        ld a,(comment)
        or a
        ld a,c
        jr nz,literal
        cp '"'
        jr z,quote
        cp 39
        jr z,quote
        ld a,(quoted)
        or a
        ld a,c
        jr nz,literal
        cp ';'
        jr z,commentStart
        bit 7,a
        jr nz,word
literal
        call ListingPut
        jp nextChar
newLine
        xor a
        ld (column),a
        ld (quoted),a
        ld (comment),a
        ld (pendingComma),a
        ld a,13
        jr literal
quote
        ld a,(quoted)
        or a
        jr z,setQuote
        cp c
        ld a,c
        jr nz,literal
        xor a
        jr saveQuote
setQuote
        ld a,c
saveQuote
        ld (quoted),a
        ld a,c
        jr literal
commentStart
        ld (comment),a
        jr literal
word
        ld a,(column)
        or a
        jr nz,lookup
        inc a
        ld (column),a
        ld a,9
        call ListingPut
        ld a,1
lookup
        cp 2
        jr nz,tokenIndex
        inc a
        ld (column),a
        ld a,c
        cp #D0
        jr c,tokenIndex
        cp #F3
        jr nc,tokenIndex
        ld a,d
        cp high ListingWindow
        jr nz,previousOperand
        ld a,e
        or a
        jr z,markOperand
previousOperand
        dec de
        ld a,(de)
        inc de
        cp ')'
        jr z,commaBefore
        sub '0'
        cp 10
        jr nc,markOperand
commaBefore
        ld a,','
        call ListingPut
        jr tokenIndex
markOperand
        ld a,c
        ld (pendingComma),a     ;XAS omits the comma after its first encoded operand
tokenIndex
        ld a,c
        sub #80
        call LookupToken
        call PrintToken
        jp nextChar

operandSeparator
        ld a,(pendingComma)
        or a
        ret z
        ld a,c
        cp ' '
        ret z
        xor a
        ld (pendingComma),a
        ld a,c
        cp ','
        ret z
        cp ';'
        ret z
        cp '+'
        ret z
        cp '-'
        ret z
        cp ')'
        ret z
        ld a,','
        jp ListingPut

column          db 0            ;label, then instruction, then operands
quoted          db 0
comment         db 0
pendingComma    db 0
namePrefix      db ";XAS name:",' '|#80

        include "../common/listing-identify.asm"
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
        savebin "VIEWXAS",plugin.At,ImageEnd-plugin.At
        endmodule
