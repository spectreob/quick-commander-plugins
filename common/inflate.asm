; SPDX-License-Identifier: MIT (see LICENSE)
;
; Deflate (RFC 1951) for data that go through a window of 32K and are used as they come: a PNG's rows. The window is a
; ring of two pages, one of them at #C000, or both at once (InflateBoth). A code of up to 8 bits is found by one look
; in a table, a longer one by two. The code is laid out once for each place 0..7 of the next bit in its byte, so no
; bits are shifted one by one.
;
; The registers: HL the input's byte with the next bit, BC the output's place at #C000..#FFFF, the interrupts off (IX
; and IY are used). The includer gives:
;   InflateBoth     defined: the ring's page 0 is at #C000 and its page 1 at #4000 all the time: faster
;   InflatePage     (without InflateBoth) puts the ring's page A (0 or 1) at #C000. Keeps BC, DE, HL.
;   InflateMore     moves the input's rest from HL to InflateInput and fills the buffer up to InflateInputEnd. Out: HL
;                   InflateInput; CF the input ended before HL. Keeps BC, IX, IY.
;   InflateTaken    called with the output's place in BC once in 256 bytes at least and at the end; it leaves the ring's
;                   page InflateRing at #C000. Keeps nothing.
;   InflateTables   InflateTablesSize bytes from an address #xx00
;   InflateLens     512 bytes anywhere, free for others between the codes: in InflateTaken too
;   InflateInput, InflateInputEnd   the input's buffer from an address #xx00, 2*InflateMargin at least
; Inflate: HL the input. Out: CF damaged data. InflateStop ends it from InflateTaken, with the carry given.

InflateMargin   equ 640         ;more input than a block's header takes
inflateRun      equ 512         ;and than some 256 bytes of the output

inflateSteps    equ InflateTables         ;by 8 bits: jr's step to the code for the symbol
inflateSymbols  equ inflateSteps+256      ;the symbol: a literal; a length as copyLength's step; a length's or a
inflateDSteps   equ inflateSymbols+256    ;distance's place in inflateExtra; the number of a table for longer codes
inflateDSymbols equ inflateDSteps+256
inflateReverse  equ inflateDSymbols+256   ;a byte's bits in the reverse order
inflateExtra    equ inflateReverse+256    ;four pages, 64 bytes of each: a length's or a distance's extra bits
inflateLong     equ inflateExtra          ;three of these pages from the byte inflateLongFrom on, by a table's number:
                                          ;its bits' mask, its address (low, high)
inflateLongFrom equ 64
inflateSubs     equ inflateExtra+4*256    ;the tables for longer codes: pages in pairs, as inflateSteps and on
inflateSubPairs equ 3
InflateTablesSize equ inflateSubs+inflateSubPairs*512-InflateTables
; The room for them: a table of 2..128 entries has a code of 9..15 bits for each at least but where it goes on to longer
; ones: under 285+128 entries for the lengths and 30+128 for the distances, 127 lost between the two. A table has two
; codes at least, so there are under 192.
        assert 285+128+30+128+127 <= inflateSubPairs*256 && (286+30)/2 <= 256-inflateLongFrom
inflateDistances equ 32         ;the distances' place in inflateExtra, the lengths' from 0
inflateEnd      equ 30          ;a block's end among the lengths
inflateBad      equ 31          ;no such code

; the steps of jr after a literal's or a length's code of n bits, the symbol in A
litTake         equ 0           ;+9*(n-1): a literal
litLong         equ 72          ;a longer code
litMatch        equ 75          ;+4*(n-1): a length with no extra bits
litExtra        equ (-32-fetchMost-litGo-7)&255 ;+4*(n-1): with them (these lie before the code)
; and after a distance's
distTiny        equ 0           ;+4*(n-1): 1..4 bytes back, no extra bits
distSmall       equ 32          ;+4*(n-1): up to 7 extra bits
distBig         equ 64          ;+4*(n-1): 8 and more
distLong        equ 96
distBad         equ 99
CopyChain       equ 34          ;the most bytes that one row of LDI copies

litSize         equ 168         ;the code's bytes for a bit's place, each kind's
litPageSize     equ 11
longSize        equ 32
matchSize       equ 126
tinySize        equ 24
extraSize       equ 60
smallSize       equ 99
bigSize         equ 96
fetchMost       equ 10          ;inflateFetch's bytes at most

; inflateFetch: A = the next 8 bits, the first of them bit 0. HL goes to the next byte but for bit 0.
        macro inflateFetch bit
        ld a,(hl)
        if bit > 0
        inc hl
        xor (hl)
        and (#FF<<bit)&#FF
        xor (hl)
        if bit <= 4
        dup bit
        rrca
        edup
        else
        dup 8-bit
        rlca
        edup
        endif
        endif
        endm
; fetchBytes: fetched = inflateFetch's bytes
        macro fetchBytes which
        if (which) == 0
fetched=1
        else
        if (which) <= 4
fetched=6+(which)
        else
fetched=6+8-(which)
        endif
        endif
        endm
; inflateStep: HL after inflateFetch and count bits taken
        macro inflateStep bit,taken
        if bit+taken < 8
        if bit > 0
        dec hl
        endif
        else
        if bit == 0
        inc hl
        endif
        endif
        endm
; nextState: target = the code for the bit after count ones, of the kind at base
        macro nextState bit,taken,base,size
        fetchBytes (bit+taken)&7
target=base+((bit+taken)&7)*size+fetchMost-fetched
        endm
; inflateSlot: count bits taken, then to that code: 4 bytes
        macro inflateSlot bit,taken,base,size
        nextState bit,taken,base,size
slotAt=$
        inflateStep bit,taken
        jp target
        ds slotAt+4-$
        endm

; litState: a literal or a length
        macro litState bit
stateAt=$
count=1
        dup 8
        inflateSlot bit,count,extraStates,extraSize
count=count+1
        edup
        fetchBytes bit
        ds fetchMost-fetched
        assert $ == stateAt+litEntry+fetchMost-fetched
        inflateFetch bit
        ld e,a
        ld d,high inflateSteps
        ld a,(de)
        assert $ == stateAt+litEntry+fetchMost+litGo
        ld (.jump+1),a
        inc d
        ld a,(de)
.jump
        jr $
.slots
        assert ((stateAt-.slots)&255) == litExtra
count=1
        dup 8
        nextState bit,count,litStates+litEntry,litSize
slotAt=$
        inflateStep bit,count
        ld (bc),a
        inc c
        jp nz,target
        jp litPages+((bit+count)&7)*litPageSize
        ds slotAt+9-$
count=count+1
        edup
        assert $ == .slots+litLong
        jp longStates+bit*longSize
        assert $ == .slots+litMatch
count=1
        dup 8
        inflateSlot bit,count,matchStates,matchSize
count=count+1
        edup
        ds stateAt+litSize-$
        endm
litEntry        equ 4*8
litGo           equ 4

; litPage: 256 bytes of the output are ready
        macro litPage bit
stateAt=$
        inc b
        ifndef InflateBoth
        call z,inflateTurn
        endif
        call inflateCross
        nextState bit,0,litStates+litEntry,litSize
        jp target
        ds stateAt+litPageSize-$
        endm

; longState: a code of more than 8 bits, A the number of the table for its rest
        macro longState bit,go
stateAt=$
        ld e,a
        if bit == 0
        inc hl
        endif
        inflateFetch bit
        ld d,high inflateLong
        ex de,hl
        and (hl)
        inc h
        add a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ex de,hl
        ld a,(de)
        jp go
        ds stateAt+longSize-$
        endm

; matchState: A the step of copyLength for a length, its distance's code follows; from matchDistance on it is there
        macro matchState bit
stateAt=$
        fetchBytes bit
        ds fetchMost-fetched
        ld (copyLength+1),a
        assert $+fetched == stateAt+fetchMost+matchDistance
        inflateFetch bit
        ld e,a
        ld d,high inflateDSteps
        ld a,(de)
        assert $ == stateAt+matchGo
        ld (.jump+1),a
        inc d
        ld a,(de)
.jump
        jr $
.slots
count=1
        dup 8
        inflateSlot bit,count,tinyStates,tinySize
count=count+1
        edup
count=1
        dup 8
        inflateSlot bit,count,smallStates,smallSize
count=count+1
        edup
count=1
        dup 8
        inflateSlot bit,count,bigStates,bigSize
count=count+1
        edup
        assert $ == .slots+distLong
        jp longDistances+bit*longSize
        jp inflateFail
        ds stateAt+matchSize-$
        endm
matchDistance   equ 3
matchGo         equ fetchMost+matchDistance+litGo

; extraState: a length with extra bits, or the block's end
        macro extraState bit
stateAt=$
        fetchBytes bit
        ds fetchMost-fetched
        cp inflateEnd
        jr nc,.end
        ld e,a
        inflateFetch bit
        ld d,high inflateExtra
        ex de,hl
        call inflateLength
        ld (.jump+1),a
.jump
        jr $
count=0
        dup 6
        inflateSlot bit,count,matchStates+matchDistance,matchSize
count=count+1
        edup
.end
        ld e,bit
        jp inflateEnds
        ds stateAt+extraSize-$
        endm

; copySlot: count bits taken, then the copying from DE, IX the code for the next bit: 8 bytes
        macro copySlot bit,taken
        nextState bit,taken,litStates+litEntry,litSize
slotAt=$
        inflateStep bit,taken
        ld ix,target
        jp inflateCopy
        ds slotAt+8-$
        endm
; tinyState: A a distance less 1, up to 3. smallState, bigState: a distance's extra bits. DE = its place in the page
        macro tinyState bit
stateAt=$
        fetchBytes bit
        ds fetchMost-fetched
        cpl
        add a,c
        ld e,a
        ld a,#FF
        adc a,b
        ld d,a
        nextState bit,0,litStates+litEntry,litSize
        ld ix,target
        jp inflateCopy
        ds stateAt+tinySize-$
        endm
        macro smallState bit
stateAt=$
        fetchBytes bit
        ds fetchMost-fetched
        ld e,a
        inflateFetch bit
        ld d,high inflateExtra
        ex de,hl
        and (hl)
        inc h
        add a,(hl)
        cpl
        add a,c
        ex af,af'
        inc h
        ld a,(hl)
        ld (.jump+1),a
        inc h
        ld h,(hl)
        ex af,af'
        ld l,a
        ld a,h
        adc a,b
        ld h,a
        ex de,hl
.jump
        jr $
count=0
        dup 8
        copySlot bit,count
count=count+1
        edup
        ds stateAt+smallSize-$
        endm
        macro bigState bit
stateAt=$
        fetchBytes bit
        ds fetchMost-fetched
        ld e,a
        inflateFetch bit
        if bit == 0
        inc hl
        endif
        ld iyl,a
        inflateFetch bit
        ld d,high inflateExtra
        ex de,hl
        and (hl)
        inc h
        add a,(hl)
        inc h
        ld l,(hl)
        ld h,a
        ld a,l
        ld (.jump+1),a
        ld a,iyl
        cpl
        add a,c
        ld l,a
        ld a,h
        cpl
        adc a,b
        ld h,a
        ex de,hl
.jump
        jr $
count=0
        dup 6
        copySlot bit,count
count=count+1
        edup
        ds stateAt+bigSize-$
        endm

litStates      = $
litPages       = litStates+8*litSize
longStates     = litPages+8*litPageSize
longDistances  = longStates+8*longSize
matchStates    = longDistances+8*longSize
tinyStates     = matchStates+8*matchSize
extraStates    = tinyStates+8*tinySize
smallStates    = extraStates+8*extraSize
bigStates      = smallStates+8*smallSize
        assert $ == litStates
nth=0
        dup 8
        litState nth
nth=nth+1
        edup
        assert $ == litPages
nth=0
        dup 8
        litPage nth
nth=nth+1
        edup
        assert $ == longStates
nth=0
        dup 8
        longState nth,litStates+nth*litSize+litEntry+fetchMost+litGo
nth=nth+1
        edup
        assert $ == longDistances
nth=0
        dup 8
        longState nth,matchStates+nth*matchSize+matchGo
nth=nth+1
        edup
        assert $ == matchStates
nth=0
        dup 8
        matchState nth
nth=nth+1
        edup
        assert $ == tinyStates
nth=0
        dup 8
        tinyState nth
nth=nth+1
        edup
        assert $ == extraStates
nth=0
        dup 8
        extraState nth
nth=nth+1
        edup
        assert $ == smallStates
nth=0
        dup 8
        smallState nth
nth=nth+1
        edup
        assert $ == bigStates
nth=0
        dup 8
        bigState nth
nth=nth+1
        edup

; inflateLength: HL the place in inflateExtra, A the next bits: a length for copyLength. Out: A the step for the bits
; taken; HL and DE exchanged
inflateLength
        and (hl)
        inc h
        add a,(hl)              ;the length less 3
        cp CopyChain-2
        jr nc,lengthLong
        cpl
        add a,a
        add a,2*(CopyChain-3)+2
        jr lengthKnown
lengthLong
        ld (longLength),a
        ld a,copyLong-copyChain
        assert copyChain-copyLong <= 128
lengthKnown
        ld (copyLength+1),a
        inc h
        ld a,(hl)
        ex de,hl
        ret

; copyFill: BC bytes at DE as the one at HL before them: pushed from the end down, two at a time
copyFill
        ld a,(hl)
        ld (de),a               ;(an odd one)
        ex de,hl
        add hl,bc               ;the end
        ld d,a
        ld e,a
        srl b
        ld a,c
        rra
        ld c,a                  ;the pairs
        cpl
        inc a
        and 15
        ld (.jump+1),a
        ld a,c
        add a,15
        dup 4
        rrca
        edup
        and 15
        ld b,a
        ld (.stack+1),sp
        ld sp,hl
.jump
        jr $
.sixteen
        dup 16
        push de
        edup
        djnz .sixteen
.stack
        ld sp,0
        ex de,hl
        ex af,af'
        jp copied

copyLong                        ;more bytes than the chain's, longLength and 3
        ifdef InflateBoth
        or #C0
        endif
        cp #FE
        jp nc,inflateFar        ;the page's end may be near
        ifdef InflateBoth
        ld a,b
        endif
        ex af,af'
longLength equ $+1
        ld a,0
        ld c,a
        ld b,0
        inc bc
        inc bc
        inc bc
        ld a,l
        inc a
        jr z,.other
        cp e
        jr nz,.other
        ld a,h
        cp d
        jr z,copyFill
.other
        ld a,(longLength)
        cpl
        sub 2
        and 15
        add a,a
        ld (.jump+1),a
.jump
        jr $
.piece
        dup 16
        ldi
        edup
        jp pe,.piece
        ex af,af'
        jr copied

; inflateCopy: a match from DE, in BC's page or below it: in the ring's other page. HL the input, IX the code to go
; on. With both pages in: A = DE's high byte XOR BC's is under #40 in the same page, #40 for the other one, #80 for a
; place 2 pages down, the same page again.
inflateCopy
        push hl
        ex de,hl
        ld a,h
        ifdef InflateBoth
        xor b
copyGuard equ $+1
        cp #40
        jr nc,copyOther
        else
copyGuard equ $+1               ;0 in the page's last 256 bytes: all by copyOther
        add a,#40
        jr nc,copyOther
        endif
copyHere
        ld d,b
        ld e,c
        ld a,b
copyLength
        jr $                    ;to the last bytes' LDI
copyChain
        dup CopyChain
        ldi
        edup
copied
        cp d
        ld b,d
        ld c,e
        pop hl
        jr nz,copyCrossed
        jp (ix)
copyCrossed
        call inflateCross
        jp (ix)

copyOther
        ifdef InflateBoth
        cp #40
        jr c,otherKnown         ;the same page, its end near
        add a,a
        ld a,h
        jr c,otherSame
        sub #40
        jr otherPlace
otherSame
        add a,#80
otherPlace
        ld h,a
otherKnown                      ;HL the place itself
        ld a,h
        or #C0
        cp #FE
        jr nc,inflateFar
        ld a,b
        or #C0
        inc a
        jr nz,copyHere
        ld a,c
        cp 256-CopyChain
        jr c,copyHere
        jr inflateFar
        else
        ld a,b
        inc a
        jr nz,otherPage
        ld a,c
        cp 256-CopyChain
        jr nc,inflateFar
        ld a,h
        cp #C0
        jr nc,copyHere
otherPage
        ld a,(copyLength+1)
        rla
        jr c,inflateFar
        ld a,h
        add a,#40
        cp #C0
        jr nc,otherWhole
        add a,#40               ;more than a page back: this page's end
        cp #FF
        jr z,inflateFar
        ld h,a
        jr copyHere
otherWhole
        cp #FF
        jr z,inflateFar
        ld h,a
        push bc
        ld a,(InflateRing)
        xor 1
        call InflatePage
        call copyCount
        ld de,InflateLens       ;(the codes' lengths are not wanted by now)
        ldir
        ld a,(InflateRing)
        call InflatePage
        pop bc
        ld hl,InflateLens
        jp copyHere
        endif
; copyCount: BC the bytes copyLength's step is for
copyCount
        ld a,(copyLength+1)
        ld bc,(longLength)
        ld b,0
        cp 128
        jr nc,countLong
        rrca
        cpl
        add a,CopyChain+1-3
        ld c,a
countLong
        inc bc
        inc bc
        inc bc
        ret

; inflateFar: the same with either end over a page's end. HL the place as inflateCopy's (with both pages in the place
; itself), the input's on the stack.
inflateFar
        ifdef InflateBoth
        push bc
        call copyCount
        pop de
        ld a,e
        add a,c
        ld a,b
        adc a,0
        ld (farCrosses),a
farPiece                        ;BC bytes left, HL and DE before their page's end
        ld (farLeft),bc
        push hl
        call farRoom
        ld h,d
        ld l,e
        call farRoom
        pop hl
        push bc
        ldir
        pop bc
        set 6,h                 ;past a page's end: the other page
        set 6,d
        push hl
        ld hl,(farLeft)
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        pop hl
        jr nz,farPiece
        else
        ld a,h
        ld d,0
        cp #C0
        jr nc,farFrom
        inc d
        add a,#40
        cp #C0
        jr nc,farFrom
        dec d                   ;more than a page back: this page's end
        add a,#40
farFrom
        ld h,a
        ld a,d
        ld (farOther),a
        push bc
        call copyCount
        pop de
        ld a,e
        add a,c
        ld a,b
        adc a,0
        ld (farCrosses),a
farPiece                        ;BC bytes left, HL and DE before their page's end
        ld (farLeft),bc
        push hl
        call farRoom
        ld h,d
        ld l,e
        call farRoom
        pop hl
        push bc
        ld a,(farOther)
        or a
        jr nz,farPaged
        ldir
        jr farCopied
farPaged
        ld a,(InflateRing)
        xor 1
        call InflatePage
        push de
        push bc
        ld de,InflateLens       ;(the codes' lengths are not wanted by now)
        ldir
        pop bc
        pop de
        ld a,(InflateRing)
        call InflatePage
        push hl
        ld hl,InflateLens
        ldir
        pop hl
farCopied
        ld a,h
        or l
        jr nz,farSame
        ld h,#C0
        call farFlip
farSame
        ld a,d
        or e
        jr nz,farStays
        call inflateTurn
        ld d,b
        call farFlip
farStays
        pop bc
        push hl
        ld hl,(farLeft)
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        pop hl
        jr nz,farPiece
        endif
        ld b,d
        ld c,e
        pop hl
farCrosses equ $+1
        ld a,0
        or a
        call nz,inflateCross
        jp (ix)

; inflateCross: some 256 bytes of the output are ready: more input, the output's use
inflateCross
        ifdef InflateBoth
        set 6,b                 ;past a page's end: the other page
        endif
        ld a,h
        cp high (InflateInputEnd-inflateRun)
        call nc,fillMore
        push hl
        push bc
        push ix
        call InflateTaken
        pop ix
        pop bc
        pop hl
guardSet
        ld a,b
        ifdef InflateBoth
        or #C0
        endif
        inc a
        jr z,guardLast
        ld a,#40
guardLast
        ld (copyGuard),a
        ret
inflateFill
        ld a,h
        cp high (InflateInputEnd-InflateMargin)
        ccf
        ret nc
fillMore
        call InflateMore
        ret nc
inflateFail
        scf
InflateStop
inflateStack equ $+1
        ld sp,0
        ret

; farRoom: BC no more than from HL to its page's end. Spoils HL
farRoom
        ifdef InflateBoth
        set 7,h
        endif
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        or a
        sbc hl,bc
        ret nc
        add hl,bc
        ld b,h
        ld c,l
        ret
farLeft         dw 0
        ifndef InflateBoth
farFlip
        ld a,(farOther)
        xor 1
        ld (farOther),a
        ret
farOther        db 0            ;1: from the ring's other page

; inflateTurn: the ring's next page. Out: B its address' high byte
inflateTurn
        ld b,#C0
        ld a,(InflateRing)
        xor 1
        ld (InflateRing),a
        jp InflatePage

InflateRing     db 0            ;the ring's page the output goes to
        endif
inflateLast     db 0            ;1: the block is the last
inflateBit      db 0            ;the next bit in the byte HL, between the codes

Inflate
        ld (inflateStack),sp
        push hl
        ld hl,inflateExtraFrom
        ld de,inflateExtra
        ld a,4
extraPage
        ld bc,64
        ldir
        ld e,0
        inc d
        dec a
        jr nz,extraPage
        ld hl,inflateReverse
reverseByte
        ld a,l
        ld b,8
reverseBit
        rrca
        rl (hl)
        djnz reverseBit
        inc l
        jr nz,reverseByte
        xor a
        ld (inflateLast),a
        ifndef InflateBoth
        ld (InflateRing),a
        call InflatePage
        endif
        pop hl
        ld bc,#C000
        call guardSet
        ld e,c
        jr inflateBlock
inflateEnds                     ;the symbol A: a block's end or no such code
        cp inflateBad
        jp z,inflateFail
inflateBlock                    ;the next block at the bit E of the byte HL
        ld a,e
        ld (inflateBit),a
        ld a,(inflateLast)
        or a
        jr z,inflateHeader
        call InflateTaken
        or a
        jr InflateStop
inflateHeader
        call inflateFill
        push bc
        ld a,1
        call inflateBits
        ld (inflateLast),a
        ld a,2
        call inflateBits
        dec a
        jr z,inflateFixed
        dec a
        jr z,inflateOwn
        dec a
        jp z,inflateFail
        pop bc
        jp inflateStored
inflateOwn
        call inflateLengths
        jr inflateCoded
inflateFixed
        push hl
        ld hl,288
        ld (lengthsLits),hl
        ld hl,32
        ld (lengthsAll),hl
        ld hl,InflateLens
        ld bc,144*256+8
        call lengthsFill
        ld bc,112*256+9
        call lengthsFill
        ld bc,24*256+7
        call lengthsFill
        ld bc,8*256+8
        call lengthsFill
        ld bc,32*256+5
        call lengthsFill
        pop hl
inflateCoded
        push hl
        ld hl,inflateSubs
        ld (subFree),hl
        ld a,inflateLongFrom
        ld (subNumber),a
        ld hl,InflateLens
lengthsLits equ $+1
        ld bc,0
        ld a,buildLits
        call inflateBuild
lengthsAll equ $+1
        ld bc,0                 ;the distances' number
        ld a,buildDistances
        call inflateBuild
        ld a,(inflateBit)
        add a,a
        ld e,a
        ld d,0
        ld hl,litEntries
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        pop bc
        push de
        ret
litEntries
nth=0
        dup 8
        nextState nth,0,litStates+litEntry,litSize
        dw target
nth=nth+1
        edup
lengthsFill
        ld (hl),c
        inc hl
        djnz lengthsFill
        ret

inflateStored
        ld a,(inflateBit)
        or a
        jr z,storedStart
        inc hl
storedStart
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        cpl
        cp e
        jp nz,inflateFail
        ld a,(hl)
        inc hl
        cpl
        cp d
        jp nz,inflateFail
storedPiece                     ;DE bytes left
        ld a,d
        or e
        jr z,storedEnd
        xor a
        sub c                   ;A the bytes to the end of 256 of the output, 0 for all of them
        inc d
        dec d
        jr nz,storedCount
        dec a
        cp e
        inc a
        jr c,storedCount
        ld a,e
storedCount
        push de
        push af
        ld d,b
        ld e,c
        ld c,a
        ld b,0
        dec bc
        ld b,0
        inc bc
        ldir
        ld b,d
        ld c,e
        pop af
        pop de
        dec a
        cpl
        push hl
        ld l,a
        ld h,#FF
        add hl,de
        ex de,hl                ;less A, 1..256
        pop hl
        ld a,c
        or a
        jr nz,storedPiece
        push de
        ifndef InflateBoth
        ld a,b
        or a
        call z,inflateTurn
        endif
        call inflateCross
        pop de
        jr storedPiece
storedEnd
        ld e,0
        jp inflateBlock

; inflateBits: A = the next A bits, 1..8 of them. Spoils BC, DE
inflateBits
        ld c,a
        call inflatePeek
        ld b,c
        xor a
bitsMask
        scf
        rla
        djnz bitsMask
        and e
        ld e,a
        ld a,c
        call inflateSkip
        ld a,e
        ret
; inflatePeek: E = the next 8 bits. Spoils A, B, D
inflatePeek
        ld e,(hl)
        ld a,(inflateBit)
        or a
        ret z
        ld b,a
        inc hl
        ld d,(hl)
        dec hl
peekBit
        srl d
        rr e
        djnz peekBit
        ret
; inflateSkip: past A bits
inflateSkip
        push hl
        ld hl,inflateBit
        add a,(hl)
        cp 8
        jr c,skipSame
        sub 8
        ld (hl),a
        pop hl
        inc hl
        ret
skipSame
        ld (hl),a
        pop hl
        ret

; inflateLengths: the codes' lengths of a block with its own codes
lengthsOwn      equ inflateSubs
inflateLengths
        ld a,5
        call inflateBits
        inc a
        ld (lengthsLits),a
        ld a,1
        ld (lengthsLits+1),a
        ld a,5
        call inflateBits
        inc a
        ld (lengthsAll),a
        xor a
        ld (lengthsAll+1),a
        ld a,4
        call inflateBits
        add a,4
        ld b,19
        ld de,lengthsOwn
        push af
        xor a
lengthsClear
        ld (de),a
        inc e
        djnz lengthsClear
        pop bc
        ld ix,lengthsOrder
lengthsOwnOne
        push bc
        ld a,3
        call inflateBits
        ld e,(ix+0)
        inc ix
        ld d,high lengthsOwn
        ld (de),a
        pop bc
        djnz lengthsOwnOne
        push hl
        ld hl,lengthsOwn
        ld bc,19
        xor a                   ;buildPlain
        call inflateBuild
        ld hl,(lengthsLits)
        ld de,(lengthsAll)
        add hl,de
        ex de,hl                ;DE the lengths to come
        pop hl
        ld ix,InflateLens
        ld iyl,0                ;the one before
lengthsNext
        push de
        call inflatePeek
        ld d,high inflateSteps
        ld a,(de)
        or a
        jp z,inflateFail
        ld c,a
        inc d
        ld a,(de)
        ld b,a
        ld a,c
        call inflateSkip
        ld a,b
        ld bc,1*256             ;B times
        cp 16
        jr c,lengthsTimes
        ld e,iyl
        ld bc,2*256+3
        jr z,lengthsMore
        ld e,0
        ld b,3
        cp 17
        jr z,lengthsMore
        ld bc,7*256+11
lengthsMore                     ;C and B bits' times E
        push de
        push bc
        ld a,b
        call inflateBits
        pop bc
        pop de
        add a,c
        ld b,a
        ld a,e
lengthsTimes
        pop de
        ld iyl,a
lengthsPut
        ld (ix+0),a
        inc ix
        dec de
        bit 7,d
        jp nz,inflateFail
        djnz lengthsPut
        ld a,d
        or e
        jr nz,lengthsNext
        ret
lengthsOrder    db 16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15

; inflateBuild: the tables for the codes of the lengths at HL, BC of them, of the kind A. Out: HL past the lengths
buildPlain      equ 0           ;the lengths' lengths, up to 7 bits: the number and the bits
buildLits       equ 1
buildDistances  equ 2
inflateBuild
        ld (buildKind),a
        ld (buildFrom),hl
        ld (buildNumber),bc
        push hl
        ld hl,buildCounts
        ld b,32
        xor a
buildClear
        ld (hl),a
        inc hl
        djnz buildClear
        pop hl
        ld bc,(buildNumber)
buildCount
        ld a,(hl)
        inc hl
        push hl
        add a,a
        ld e,a
        ld d,0
        ld hl,buildCounts
        add hl,de
        inc (hl)
        jr nz,buildCounted
        inc hl
        inc (hl)
buildCounted
        pop hl
        dec bc
        ld a,b
        or c
        jr nz,buildCount
        push hl                 ;past the lengths
        ld hl,0
        ld (buildCounts),hl
        ld ix,buildCounts
        ld de,2                 ;the codes there may be of the length
        ld b,15
buildStart
        push de
        ld e,(ix+0)
        ld d,(ix+1)
        add hl,de
        add hl,hl               ;the length's first code
        ld (ix+buildNext-buildCounts+2),l
        ld (ix+buildNext-buildCounts+3),h
        push hl
        ld e,(ix+2)
        ld d,(ix+3)
        add hl,de
        pop de
        ex de,hl
        ex (sp),hl              ;HL the codes there may be, DE past the last
        or a
        sbc hl,de
        jp c,inflateFail
        add hl,de
        add hl,hl
        ex de,hl
        pop hl
        inc ix
        inc ix
        djnz buildStart
        ld bc,inflateBad*256+litExtra
        ld h,high inflateSteps
        ld a,(buildKind)
        dec a
        jr z,buildEmpty
        ld c,0
        jp m,buildEmpty
        ld h,high inflateDSteps
        ld c,distBad
buildEmpty
        ld a,h
        ld (buildPage),a
        ld (buildHole),bc
        ld l,0
buildEmptyOne
        ld (hl),c
        inc h
        ld (hl),b
        dec h
        inc l
        jr nz,buildEmptyOne
        call buildSubs
        ld hl,(buildFrom)
        ld de,0
buildSymbol                     ;the symbol DE
        ld a,(hl)
        inc hl
        or a
        jr z,buildAbsent
        push hl
        push de
        call buildCode
        pop de
        pop hl
buildAbsent
        inc de
        ld bc,(buildNumber)
        dec bc
        ld (buildNumber),bc
        ld a,b
        or c
        jr nz,buildSymbol
        pop hl
        ret

; buildCode: the symbol DE of A bits into the tables
buildCode
        ld c,a
        ld b,e
        ld a,(buildKind)
        dec a
        jr z,codeLit
        dec a
        jr z,codeDistance
        ld a,c
        jr codeKind
codeDistance
        ld a,e
        add a,inflateDistances
        ld b,a
        sub inflateDistances
        cp 4
        jr nc,codeFar
        ld b,a
        ld a,distTiny
        jr codeStep
codeFar
        cp 18
        ld a,distSmall
        jr c,codeStep
        ld a,b
        cp inflateDistances+30
        ld a,distBig
        jr c,codeStep
        ld a,distBad
        jr codeKind
codeLit
        dec d
        jr z,codeLength
        ld a,c
        dec a
        and 7
        ld e,a
        add a,a
        add a,a
        add a,a
        add a,e
        jr codeKind
codeLength
        ld a,e
        ld b,inflateEnd
        sub 1
        ld e,litExtra
        jr c,codeEntry          ;256
        cp 8
        jr nc,codeExtra
        add a,a
        cpl
        add a,2*(CopyChain-3)+1
        ld b,a
        ld e,litMatch
        jr codeEntry            ;257..264
codeExtra
        sub 8
        ld b,a
        cp 21
        ld e,litExtra
        jr c,codeEntry          ;265..285
        ld b,inflateBad
        ld e,litExtra
codeEntry
        ld a,e
codeStep                        ;A + 4*(the bits - 1)
        ld e,a
        ld a,c
        dec a
        and 7
        add a,a
        add a,a
        add a,e
codeKind                        ;B the symbol, A the step, C the bits
        ld h,b
        ld l,a
        push hl
        ld h,0
        ld l,c
        add hl,hl
        ld de,buildNext
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc de
        ld (hl),d
        dec hl
        ld (hl),e
        dec de                  ;DE the code
        ld a,8
        sub c
        jr c,codeLong
        jr z,codeWhole
        ld b,a
codeShift
        sla e
        djnz codeShift
codeWhole
        ld d,high inflateReverse
        ld a,(de)
        ld l,a                  ;the first entry
        ld b,c
        ld a,1
codeEvery
        add a,a
        djnz codeEvery
        ld c,a                  ;from an entry to the next, 0: there is one
        ld a,(buildPage)
        ld h,a
        pop de                  ;D the symbol, E the step
codeFill
        ld (hl),e
        inc h
        ld (hl),d
        dec h
        ld a,c
        or a
        ret z
        add a,l
        ld l,a
        jr nc,codeFill
        ret
codeLong                        ;C bits: the first 8 are the table's
        neg
        ld c,a
        ld b,a
        ex de,hl
        ld d,0
longShift                       ;HL the code: its last bits to D
        srl h
        rr l
        rr d
        djnz longShift
        ld h,high inflateReverse
        ld a,(hl)
        ld l,d
        ld e,(hl)               ;E the entry
        ld l,a
        ld a,(buildPage)
        ld h,a
        inc h
        ld l,(hl)               ;the table's number
        ld h,high inflateLong
        ld a,(hl)               ;its mask
        ld (longMask),a
        inc h
        ld a,(hl)
        inc h
        ld h,(hl)
        ld (longBase),a
        ld b,c
        ld a,1
longEvery
        add a,a
        djnz longEvery
        ld c,a
        ld a,e
        pop de                  ;D the symbol, E the step
longFill
        ld b,a
longBase equ $+1
        add a,0
        ld l,a
        ld (hl),e
        inc h
        ld (hl),d
        dec h
        ld a,b
        add a,c
        ret c
longMask equ $+1
        cp 0
        jr c,longFill
        jr z,longFill
        ret

; buildSubs: the tables for the codes of more than 8 bits, the longest first (so their places need no holes)
buildSubs
        ld c,15
subsLength
        ld a,c
        cp 9
        ret c
        push bc
        ld h,0
        ld l,c
        add hl,hl
        ld de,buildCounts
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        or e
        jr z,subsNone
        ld bc,buildNext-buildCounts-1
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ;HL the first code
        ex de,hl
        add hl,de
        dec hl                  ;the last
        pop bc
        push bc
        ld a,c
        sub 8
        ld b,a
subsShift
        srl h
        rr l
        srl d
        rr e
        djnz subsShift
        ld d,l                  ;E..D: the first 8 bits
subsOne
        push de
        ld l,d
        ld h,high inflateReverse
        ld l,(hl)
        ld a,(buildPage)
        ld h,a
        call subTable
        pop de
        ld a,d
        dec d
        cp e
        jr nz,subsOne
subsNone
        pop bc
        dec c
        jr subsLength

; subTable: a table for C-8 more bits, if there is none yet, for the entry HL. Keeps C
subTable
        ld a,(buildKind)
        dec a
        ld a,litLong
        jr z,subStep
        ld a,distLong
subStep
        cp (hl)
        ret z
        ld (hl),a
        inc h
        ld a,(subNumber)
        ld (hl),a
        ld e,a
        inc a
        jp z,inflateFail
        ld (subNumber),a
        ld a,c
        sub 8
        ld b,a
        ld a,1
subSize
        add a,a
        djnz subSize
        ld b,a                  ;the entries, 2..128
        ld hl,(subFree)
        dec a
        add a,l
        jr nc,subHere
        inc h
        inc h
        xor a
subHere
        ld d,a
        ld a,b
        neg
        and d                   ;a place that is a multiple of the size
        ld l,a
        ld a,h
        cp high (inflateSubs+inflateSubPairs*512)
        jp nc,inflateFail
        ld d,high inflateLong
        ld a,b
        dec a
        ld (de),a
        inc d
        ld a,l
        ld (de),a
        inc d
        ld a,h
        ld (de),a
        ld de,(buildHole)
subEmpty
        ld (hl),e
        inc h
        ld (hl),d
        dec h
        inc l
        djnz subEmpty
        ld a,l
        or a
        jr nz,subFull
        inc h
        inc h
subFull
        ld (subFree),hl
        ret

buildKind       db 0
buildPage       db 0            ;the tables' high byte
buildFrom       dw 0
buildNumber     dw 0
buildHole       dw 0            ;an entry with no code
subFree         dw 0
subNumber       db 0
buildCounts     ds 32           ;the codes of each length
buildNext       ds 34           ;the next code of each

; inflateExtra's pages. The lengths of 265..285: the mask, the least length less 3, jr's step
inflateExtraFrom
bits=1
        dup 5
        ds 4,(1<<bits)-1
bits=bits+1
        edup
        ds inflateDistances-20
; the distances: the mask, the least one's low byte, jr's step, its high byte's complement for up to 7 bits; for more:
; the high byte's mask, its least, the step
        ds 4
bits=1
        dup 7
        ds 2,(1<<bits)-1
bits=bits+1
        edup
bits=0
        dup 6
        ds 2,(1<<bits)-1
bits=bits+1
        edup
        ds 2

least=8
bits=1
        dup 5
        dup 4
        db least
least=least+(1<<bits)
        edup
bits=bits+1
        edup
        db 255
        ds inflateDistances-21
        ds 4
least=4
bits=1
        dup 7
        db least&255
least=least+(1<<bits)
        db least&255
least=least+(1<<bits)
bits=bits+1
        edup
bits=8
        dup 6
        db least>>8
least=least+(1<<bits)
        db least>>8
least=least+(1<<bits)
bits=bits+1
        edup
        assert least == 32768
        ds 2

bits=1
        dup 5
        ds 4,bits*4
bits=bits+1
        edup
        ds inflateDistances-20
        ds 4
bits=1
        dup 7
        ds 2,bits*8
bits=bits+1
        edup
bits=0
        dup 6
        ds 2,bits*8
bits=bits+1
        edup
        ds 2

        ds inflateDistances+4
least=4
bits=1
        dup 7
        db ~(least>>8)&255
least=least+(1<<bits)
        db ~(least>>8)&255
least=least+(1<<bits)
bits=bits+1
        edup
        ds 64-inflateDistances-18
        assert $ == inflateExtraFrom+4*64
