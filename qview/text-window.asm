; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text engine sees a window at #C000. Cache up to four pages, keeping the parser's block hints with each slot.
offsetSize      equ 3
        ifdef WIDE_VIEW
textColumns     equ 80
screenRows      equ 24
infoNameColumn  equ 0
infoPercentCol  equ 20
infoLengthCol   equ 23
infoAddressCol  equ 13
infoModesCol    equ textColumns-7
infoClockCol    equ infoModesCol-9
        else
textColumns     equ 64
screenRows      equ 23
infoNameColumn  equ 1
infoPercentCol  equ #47
infoLengthCol   equ #55
infoAddressCol  equ 66
infoModesCol    equ #AE
infoClockCol    equ #D8
        endif
infoRow         equ screenRows
noLimit         equ #FFFF
farBack         equ #FF
lineBufferSize  equ 128
pageSize        equ #4000

nextPage        db 1
slotPages       db 0,#FF,#FF,#FF
slotCount       db 1
packedSlots     db 1
nextSlot        db 0
prefetchTried   db 0
inputType       db 0
pageNumber      db 0
pageSlot        db 0
pageLast        db 0
pageTailBytes   dw 0

textBytes       ds offsetSize
ShownLength     ds offsetSize
TopRow          dw 0
lineBegin       ds offsetSize
lineOffset      ds offsetSize
lineNext        ds offsetSize
rowScreen       dw 0
stopAt          ds offsetSize
textRead        db 0

initWindow
        ld a,(ix+plugin.BlockEsx)
        ld (inputType),a
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        ld (ShownLength),hl
        ld (ShownLength+2),a
        cp #3F
        jr c,lengthInRange
        ld a,#3E
lengthInRange
        ld (textBytes),hl
        ld (textBytes+2),a
        add hl,hl
        rla
        add hl,hl
        rla
        ld (pageLast),a
        ld hl,(textBytes)
        res 7,h
        res 6,h
        ld (pageTailBytes),hl
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp 4
        jr c,slotsSet
        ld a,4
slotsSet
        ld (slotCount),a
        cp 3
        jr c,packedSlotsSet
        dec a                   ;leave the last slot for packed input
packedSlotsSet
        ld (packedSlots),a
        ld a,(slotCount)
        dec a
        jr z,slotsReady
        ld a,1
        ld (nextSlot),a         ;keep the first window available for Home
slotsReady
        jp forgetBlocks

; At the first sequential turn, bring the subsequent pages in if they all fit.
prefetchPlain
        ld a,(prefetchTried)
        or a
        ret nz
        inc a
        ld (prefetchTried),a
        ld a,(textBytes+2)
        or a
        ret nz
        ld hl,(textBytes)
        ld de,-pageSize
        add hl,de
        ret nc
        ld a,h
        or l
        ret z
        dec hl
        ld a,h
        rlca
        rlca
        and 3
        inc a
        ld e,a
        ld a,(slotCount)
        cp e
        ret c
        ret z
        push de
        inc hl
        ld b,h
        ld c,l
        ld hl,pageSize/256
        ld d,1
        ld a,plugin.FnRead
        call TxtRead
        pop de
        jp c,failedRead
        ld hl,slotPages+1
        ld d,1
prefetched
        ld (hl),d
        inc hl
        inc d
        dec e
        jr nz,prefetched
        ret

; Select page A. The caller saves the parser's current registers.
selectTextPage
        push af
        ex af,af'
        push af
        ex af,af'
        exx
        push bc
        push de
        push hl
        exx
        call supplyTextPage
        call pageEncoding
        exx
        pop hl
        pop de
        pop bc
        exx
        pop af
        ex af,af'
        pop af
        ret

supplyTextPage
        ld (pageNumber),a
        ld a,(hrActive)
        or a
        ld a,(pageNumber)
        jp nz,hrWindow
        ld a,(zxActive)
        or a
        ld a,(pageNumber)
        jp nz,zxPage
        ld a,(inputType)
        cp plugin.InPages
        ld a,(pageNumber)
        jp z,selectConverted
        call slotOf
        ld l,e
        jp z,switchCached
        ld a,(pageNumber)
        dec a                   ;only a sequential turn from the first window needs prefetch
        call z,prefetchNext
        ld a,(pageNumber)
        call slotOf
        ld l,e
        jp z,switchCached
        ld a,(nextSlot)
        ld e,a
        inc a
        ld hl,slotCount
        cp (hl)
        jr c,rememberSlot
        xor a
rememberSlot
        ld (nextSlot),a
        ld a,e
        ld (pageSlot),a
        ld hl,slotPages
        ld d,0
        add hl,de
        ld a,(pageNumber)
        ld (hl),a
        ld a,e
        rrca
        rrca
        ld l,a
        ld h,high BlockStarts
        ld b,64
clearHints
        ld (hl),0
        inc l
        djnz clearHints
        ld a,(pageNumber)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(pageNumber)
        ld e,a
        ld a,(pageLast)
        cp e
        ld bc,pageSize
        jr nz,readWindow
        ld bc,(pageTailBytes)
        ld a,b
        or c
        jr z,emptyPage
readWindow
        ld a,(pageSlot)
        ld d,a
        ld a,plugin.FnRead
        call TxtRead
        jp c,failedRead
        jr windowMark

; A zero-length last window can follow a full page of converted text. Stop at that boundary.
convertedEnd
        ld a,(inputType)
        cp plugin.InPages
        ret nz
        ld a,(nextPage)
        push hl
        ld hl,pageLast
        cp (hl)
        jr nz,convertedEndDone
        ld hl,(pageTailBytes)
        ld a,h
        or l
convertedEndDone
        pop hl
        ret

selectConverted
        ld hl,pageLast
        cp (hl)
        jr nz,convertedPage
        ld hl,(pageTailBytes)
        ld a,h
        or l
        jr nz,convertedLast
        ld a,(pageNumber)       ;a boundary at EOF uses the next page if there is one
        ld hl,slotCount
        cp (hl)
        ret nc
        ld (pageSlot),a
        jr emptyPage
convertedLast
        ld a,(pageLast)
convertedPage
        ld l,a
        call switchPage
windowMark
        ld a,(pageNumber)
        ld hl,pageLast
        cp (hl)
        ret nz
        ld hl,(pageTailBytes)
        set 7,h
        set 6,h
        ld (hl),0
        ret
emptyPage
        ld a,(pageSlot)
        ld l,a
        call switchPage
        ld hl,Window
        ld (hl),0
        ret
switchCached
        call switchPage
        jr windowMark
switchPage
        ifdef ATM_VIEW
        jp atmSwitchPage
        else
        ifdef GMX_VIEW
        jp gmxSwitchPage
        else
        ifdef TS_VIEW
        jp tsSwitchPage
        else
        ld a,plugin.FnPage
        jp plugin.Call
        endif
        endif
        endif

; ZX0 slots rotate, leaving the last slot available for packed input.
packedNext
        inc a
        ld hl,packedSlots
        cp (hl)
        ret c
        xor a
        ret
packedBack
        sub b
        ret nc
        ld b,a
        ld a,(packedSlots)
        add a,b
        ret

; HL = source block, A = output page, BC = buffer size, D = high buffer address.
readPackedInput
        push af
        ld a,(slotCount)
        cp 3
        jr nc,readInputPage
        pop af
        ld a,plugin.FnRead
        jp TxtRead
readInputPage
        ld (packedChunk),bc
        ld a,d
        ld (packedDest),a
        push hl
        ld a,l
        and #C0
        ld l,a
        ld de,(packedBase)
        or a
        sbc hl,de
        jr z,copyInputPage
        add hl,de
        ld (packedBase),hl
        ld bc,pageSize
        ld a,(packedSlots)
        ld d,a
        ld a,plugin.FnRead
        call TxtRead
        jr c,inputPageFailed
        ld (packedSize),bc
copyInputPage
        ld a,(packedSlots)
        ld l,a
        call switchPage
        pop hl
        push hl
        ld a,l
        and #3F
        ld d,a
        ld e,0
        ld hl,(packedSize)
        or a
        sbc hl,de
        jr c,inputPageFailed
        jr z,inputPageFailed
        ld bc,(packedChunk)
        call shortenCount
        ex de,hl
        set 7,h
        set 6,h
        ld a,(packedDest)
        ld d,a
        ld e,0
        push bc
        ldir
        pop bc
        pop hl
        ld a,c
        or a
        ld a,b
        jr z,inputWholeBlocks
        inc a
inputWholeBlocks
        add a,l
        ld l,a
        jr nc,inputPageDone
        inc h
inputPageDone
        pop af
        push hl
        ld l,a
        call switchPage
        pop hl
        ret
inputPageFailed
        pop hl
        pop af
        ld l,a
        call switchPage
        scf
        ret
packedBase      dw #FFFF
packedSize      dw 0
packedChunk     dw 0
packedDest      db 0

; Limit the byte count in BC to HL.
shortenCount
        push hl
        or a
        sbc hl,bc
        pop hl
        ret nc
        ld b,h
        ld c,l
        ret

failedRead
        ld a,plugin.ReasonError
        jp TxtExit

packedFallback
        ld a,(zxUnmarked)
        or a
        jr z,showPackedError
        ld sp,(entryStack)
        xor a
        ld (zxActive),a
        ld (zxUnmarked),a
        ld d,a
        ld hl,0
        ld bc,pageSize
        ld a,plugin.FnRead
        call TxtRead
        jp c,failedRead
        jp selectView
showPackedError
        ld hl,packedError
showDecodeError
        ld a,plugin.ValError
        call TxtPut
        ld a,plugin.ReasonError
        jp TxtExit
packedError
        db "Cannot decode ZX0","."+#80
entryStack      dw 0
zxUnmarked      db 0
