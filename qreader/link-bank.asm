; SPDX-License-Identifier: MIT (see LICENSE)
;
; Code shared by the readers. The patches are installed only during an input
; scan. The normal renderer and both normal parsers run directly.

        device ZXSPECTRUM128
        include "link-abi.asm"

        ifdef READER_LINKS_128
BankBase equ LinkFallback
        else
BankBase equ LinkPage
        endif
StateBase equ BankBase+LinkStateOffset
BankEnvironment equ BankBase+LinkEnvOffset

        org BankBase
        ifdef READER_LINKS_128
        dw LinkFallbackSignature,0
        else
        dw LinkSignature,0
        endif
        add a,a
        jp dispatch
dispatch
        ; Keep the hook's HL argument while looking up its entry.
        push hl
        ld hl,entries
        add a,l
        ld l,a
        jr nc,dispatchAt
        inc h
dispatchAt
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex (sp),hl
        ret
        assert $ <= BankEnvironment
        ds BankEnvironment-$

oldPatches
        ds LinkPatchSize*LinkPatchCount
keySetupAddress dw 0
keyNormal       dw 0
keyFocused      dw 0
mouseAddress    dw 0
baseAddress     dw 0
itemAddress     dw 0
heightAddress   dw 0
formatAddress   dw 0
lineHighAddress dw 0
mdCloseAddress  dw 0
mdSkipAddress   dw 0
codingAddress   dw 0
bodyRows        db 0
mouseScale      db 0            ;0 Spectrum, 1 TS-Conf, 2 the 640-dot modes
envEnd

entries
        dw tab,click,finish,clearFocus,take,newLine,mdOpen,close,htmlTag,span,restoreTarget
tab
        ld hl,(focused)
        inc hl
        ld (wanted),hl
        xor a
        jr begin
click
        ld hl,(mouseAddress)
        ld e,(hl)
        inc hl
        ld a,(hl)
        ld hl,mouseScale
        bit 0,(hl)
        jr z,mouseY
        ld l,a
        srl a
        srl a
        add a,l
mouseY
        ld (hitY),a
        ld a,(mouseScale)
        ld d,0
        and a
        jr z,mouseX
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        srl h
        rr l
        cp 1
        jr nz,mouseWide
        srl h
        rr l
mouseWide
        ex de,hl
mouseX
        ld (hitX),de
        ifdef READER_LINKS_128
        ; Paint only the clicked strip. Glyph advances outside it still
        ; give the normal geometry, without repainting the rest of the screen.
        ld hl,(LinkFallback+LinkClipOffset+4)
        ld a,(hitY)
        sub 10
        jr nc,clickClipTop
        xor a
clickClipTop
        ld (hl),a
        inc hl
        inc hl
        ld a,(hitY)
        add a,10
        cp 184
        jr c,clickClipEnd
        ld a,184
clickClipEnd
        ld (hl),a
        ld hl,(LinkFallback+LinkClipOffset)
        ld de,(LinkFallback+LinkClipOffset+2)
        ld (hl),#CD
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        endif
        ld a,1
begin
        ld (byMouse),a
        ld hl,(lineHighAddress)
        ld (hl),#FF
        xor a
        ld (found),a
        ld (opened),a
        ld hl,0
        ld (seen),hl
        call newLine
        call patches
        or 1
        ret

finish
        call patches
        ld a,(byMouse)
        or a
        jr nz,clicked
        ifdef READER_LINKS_128
fallbackResult
        ld hl,(LinkFallback+LinkClipOffset)
        ld (hl),#AF             ;XOR A
        inc hl
        ld (hl),#06             ;LD B,n
        inc hl
        ld (hl),184
        ld a,(found)
        or a
        jr z,clearFocus
        xor a
        scf
        ret
        else
        ld a,(found)
        or a
        jr nz,focusedNow
        ld hl,(seen)
        ld a,h
        or l
        jr z,clearFocus
        ld hl,1
        ld (wanted),hl
        xor a
        jr beginWrap
focusedNow
        ld hl,(wanted)
        ld (focused),hl
        ld de,(keyFocused)
        ld a,#CD
        jr setKey
        endif
clicked
        ifdef READER_LINKS_128
        jr fallbackResult
        else
        call clearFocus
        jp target
        endif
clearFocus
        ld hl,0
        ld (focused),hl
        ld de,(keyNormal)
        ld a,#21
setKey
        ld hl,(keySetupAddress)
        ld (hl),a
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
scanDone
        or 1
        ret
beginWrap
        call begin
        xor a                   ;redraw from the first link
        ret
take
        ld hl,(focused)
        ld a,h
        or l
        ret z
target
        ld a,(found)
        or a
        jr z,scanDone           ;a missed click is finished, without a target
        ld hl,LinkTransfer
        ld de,transferSave
        ld bc,(foundSize)
        push bc
        ldir
        pop bc
        push bc
        ld hl,foundText
        ld de,LinkTransfer
        ldir
        pop bc
        ld hl,LinkTransfer
        ld a,(foundCoding)
        res 1,a
        ld e,a
        scf
        ret

restoreTarget
        ld hl,transferSave
        ld de,LinkTransfer
        ld bc,(foundSize)
        ldir
        ret

; Swap the old instruction with the one in its patch record.
patches
        ld ix,oldPatches
        ld b,3
        call swapPatches
        ld hl,(formatAddress)
        ld a,(hl)
        cp "?"
        ld b,2
        jr nz,swapPatches
        ld ix,oldPatches+5*LinkPatchSize
        ld b,1
swapPatches
        ld e,(ix+0)
        ld d,(ix+1)
        push bc
        push ix
        pop hl
        inc hl
        inc hl
        ld b,3
swapByte
        ld a,(de)
        ld c,a
        ld a,(hl)
        ld (de),a
        ld (hl),c
        inc hl
        inc de
        djnz swapByte
        ld de,LinkPatchSize
        add ix,de
        pop bc
        djnz swapPatches
        ret

newLine
        ld a,(opened)
        or a
        jr z,freshLine
        ld hl,(lineHighAddress)
        inc hl
        bit 7,(hl)              ;the next HTML fragment starts inside the anchor
        jr z,freshLine
        ld ix,(openRecord)
        ld (ix+0),0
        ld (ix+1),0
        ld (firstRecord),ix
        ld a,1
        ld (recordCount),a
        ret
freshLine
        ld hl,records
        ld (firstRecord),hl
        ld (nextRecord),hl
        xor a
        ld (recordCount),a
        ld (opened),a
        ld h,a
        ld l,a
        ld (lastRecord),hl
        ret

mdOpen
        ld hl,(mdSkipAddress)
        ld c,(hl)
        inc hl
        ld b,(hl)
        dec bc
        ld hl,(mdCloseAddress)
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        inc hl
        inc hl                  ;after the opening parenthesis
        xor a                   ;the Markdown line is decoded to cp866
        jp open
htmlTag
        ld a,b
        cp 8                    ;StyleLink
        ret nz
        ld a,(hl)
        cp "/"
        jp z,close
        inc hl                  ;the attribute list
attr
        ld a,(hl)
        inc hl
        cp " "
        jr z,attr
        or a
        ret z
        cp ">"
        ret z
        push de
        ld de,hrefName
attrName
        or #20
        ld c,a
        ld a,(de)
        or a
        jr z,attrHref
        cp c
        jr nz,attrSkip
        inc de
        ld a,(hl)
        inc hl
        jr attrName
attrHref
        dec hl
        call skipAttrSpace
        cp "="
        jr nz,attrOther
        inc hl
        call skipAttrSpace
        call attrValue
        push hl
        call endValue
        ex de,hl
        pop hl
        pop bc                  ;BC temporarily holds the marked output
        push bc
        ld b,d
        ld c,e
        pop de
        push hl
        ld hl,(codingAddress)
        ld a,(hl)
        inc a
        and 3
        cp 3
        jr nz,attrCoding
        xor a
attrCoding
        pop hl
        jp open
attrOther
        inc hl
        jr attrSkipTest
attrSkip
        ld a,c
attrSkipTest
        cp " "
        jr z,attrMaybeValue
        cp "="
        jr z,attrSkipValue
        cp ">"
        jr z,attrEnd
        or a
        jr z,attrEnd
        ld a,(hl)
        inc hl
        jr attrSkipTest
attrMaybeValue
        call skipAttrSpace
        cp "="
        jr nz,attrNext
        inc hl
attrSkipValue
        call skipAttrSpace
        call attrValue
        call endValue
        ld a,(hl)
        cp c
        jr nz,attrNext
        or a
        jr z,attrNext
        inc hl
attrNext
        pop de
        jr attr
attrEnd
        pop de
        ret

skipAttrSpace
        ld a,(hl)
        cp " "
        ret nz
        inc hl
        jr skipAttrSpace
attrValue
        cp '"'
        jr z,quoted
        cp "'"
        ld c,0
        ret nz
quoted
        ld c,a
        inc hl
        ret
endValue
        ld a,(hl)
        or a
        ret z
        cp c
        ret z
        inc hl
        inc c
        dec c
        jr nz,endValue
        cp ">"
        jr z,valueEnd
        cp " "
        jr nz,endValue
valueEnd
        dec hl
        ret
hrefName db "href",0

; HL..BC is the raw target, DE the position in the marked line. Keep only the
; part the host needs and skip paths, schemes, empty targets and local anchors.
open
        ld (openedCoding),a
        push de
        push hl
        call localTarget
        pop hl
        pop de
        ret c
        push de
        push hl
        push bc
        ld hl,(nextRecord)
        ld a,h
        cp high RecordsEnd
        jr nc,recordFull
        push hl
        pop ix
        ld (ix+0),e
        ld (ix+1),d
        ld a,#FF
        ld (ix+2),a
        ld (ix+3),a
        ld (ix+4),c
        ld (ix+5),b
        ld a,(openedCoding)
        ld (ix+6),a
        ld de,7
        add hl,de
        ex de,hl
        pop bc
        pop hl
        ldir
        ld (nextRecord),de
        ld (openRecord),ix
        ld hl,recordCount
        inc (hl)
        ld a,1
        ld (opened),a
        pop de
        ret
recordFull
        pop bc
        pop hl
        pop de
        ret

localTarget
        push hl
localByte
        ld a,h
        cp b
        jr nz,localRead
        ld a,l
        cp c
        jr z,localEnd
localRead
        ld a,(hl)
        cp "#"
        jr z,localEnd
        cp "?"
        jr z,localEnd
        inc hl
        cp "%"
        jr nz,localPath
        call localHex
        jr c,localBad
        rlca
        rlca
        rlca
        rlca
        ld e,a
        call localHex
        jr c,localBad
        or e
localPath
        cp " "
        jr c,localBad
        cp "/"
        jr z,localBad
        cp 92
        jr z,localBad
        cp ":"
        jr nz,localByte

localBad
        pop hl
        scf
        ret
localEnd
        pop de
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        scf
        ret z
        ld hl,LinkTargetMost+1
        sbc hl,bc
        ret

localHex
        ld a,h
        cp b
        jr nz,hexRead
        ld a,l
        cp c
        scf
        ret z
hexRead
        ld a,(hl)
        inc hl
        sub "0"
        cp 10
        jr c,hexKnown
        and #DF
        sub "A"-"0"
        cp 6
        ccf
        ret c
        add a,10
hexKnown
        or a
        ret

close
        ld a,(opened)
        or a
        ret z
        ld ix,(openRecord)
        ld (ix+2),e
        ld (ix+3),d
        xor a
        ld (opened),a
        ret

; The run ends at HL, starts at pixel DE and has width BC.
span
        ld (spanX),de
        ld (spanWidth),bc
        dec hl
        ld a,(recordCount)
        or a
        ret z
        ld b,a
        ld ix,(firstRecord)
spanRecord
        ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de
        add hl,de
        jr c,spanNo
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        add hl,de
        jr c,spanHere
spanNo
        ld e,(ix+4)
        ld d,(ix+5)
        push hl
        ld hl,7
        add hl,de
        ex de,hl
        add ix,de
        pop hl
        djnz spanRecord
        or a
        ret
spanHere
        ld hl,(baseAddress)
        ld a,(hl)
        inc a
        ld hl,bodyRows
        cp (hl)
        jr nc,spanOutside
        ld a,(byMouse)
        or a
        jr nz,spanClick
        ld hl,(lastRecord)
        push ix
        pop de
        or a
        sbc hl,de
        jr z,spanCounted
        ld (lastRecord),de
        ld hl,(seen)
        inc hl
        ld (seen),hl
spanCounted
        ld hl,(seen)
        ld de,(wanted)
        or a
        sbc hl,de
        jr nz,spanOutside
        call keepTarget
        ifdef READER_LINKS_128
        or a                    ;the fallback reports the link without selecting it
        else
        scf                     ;draw a second line under the focused link
        endif
        ret
spanOutside
        or a
        ret
spanClick
        ld hl,(itemAddress)
        ld a,(hitY)
        sub (hl)
        ld hl,(heightAddress)
        cp (hl)
        jr nc,spanOutside
        ld hl,(hitX)
        ld de,(spanX)
        or a
        sbc hl,de
        jr c,spanOutside
        ld de,(spanWidth)
        sbc hl,de
        jr nc,spanOutside
        call keepTarget
        or a
        ret

keepTarget
        ld c,(ix+4)
        ld b,(ix+5)
        ld (foundSize),bc
        ld a,(ix+6)
        ld (foundCoding),a
        push ix
        pop hl
        ld de,7
        add hl,de
        ld de,foundText
        cp 2
        jr z,copyWindows
        ldir
targetKept
        ld a,1
        ld (found),a
        ret
copyWindows
        ld a,(hl)
        cp #A8
        jr z,targetYo
        cp #B8
        jr z,targetYo
        cp #C0
        jr c,targetByte
        sub #40
        cp #B0
        jr c,targetByte
        add a,#30
        jr targetByte
targetYo
        ld a,#F0
targetByte
        ld (de),a
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,copyWindows
        jr targetKept
payloadEnd
        display "QReader link code ",/D,payloadEnd-BankBase
        ifdef READER_LINKS_128
        assert payloadEnd-BankBase <= LinkClipOffset
        ds LinkFallbackSize-(payloadEnd-BankBase),0
        savebin "reader-links-128.bin",BankBase,LinkFallbackSize
        else
        assert payloadEnd-BankBase <= LinkPayloadSize
        if payloadEnd-BankBase < LinkPayloadSize
        ds LinkPayloadSize-(payloadEnd-BankBase),0
        endif
        savebin "reader-links.bin",BankBase,LinkPayloadSize
        endif

byMouse         equ StateBase
wanted          equ byMouse+1
focused         equ wanted+2
seen            equ focused+2
hitX            equ seen+2
hitY            equ hitX+2
found           equ hitY+1
foundSize       equ found+1
foundCoding     equ foundSize+2
firstRecord     equ foundCoding+1
nextRecord      equ firstRecord+2
openRecord      equ nextRecord+2
opened          equ openRecord+2
openedCoding    equ opened+1
recordCount     equ openedCoding+1
lastRecord      equ recordCount+1
spanX           equ lastRecord+2
spanWidth       equ spanX+2
foundText       equ spanWidth+2
        ifdef READER_LINKS_128
records         equ #EE00
RecordsEnd      equ #FC00
        else
records         equ #CC00
RecordsEnd      equ #DC00
        endif
transferSave    equ RecordsEnd
        assert foundText+LinkTargetMost <= records
        ifdef READER_LINKS_128
        assert transferSave+LinkTargetMost <= #10000
        assert payloadEnd <= LinkFallback+LinkClipOffset && LinkFallback+LinkClipOffset+6 <= StateBase
        else
        assert transferSave+LinkTargetMost <= #E500
        assert focused == LinkPage+LinkFocusOffset
        endif
        assert envEnd-BankEnvironment == LinkPatchSize*LinkPatchCount+12*2+2
