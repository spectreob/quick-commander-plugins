; SPDX-License-Identifier: MIT (see LICENSE)
;
; The 640x200 raster wraps at 16000 bytes. Page moves draw at zero on the
; hidden pair, while line moves rotate the visible pair and replace its edges.

VideoFrame equ VideoStride*VideoRows
VideoEnd   equ #C000+VideoFrame
StatusRows equ VideoRows-StatusRow
StatusBytes equ StatusRows*VideoStride

gmxAddress
        ld a,(curtain)
        or a
        ret nz
        push de
        ld de,(gmxOrigin)
        call gmxAddOrigin
        pop de
        ret
gmxAddOrigin
        add hl,de
        jr c,gmxWrapped
gmxWrap
        ld a,h
        cp high VideoEnd
        ret c
        jr nz,gmxWrapped
        ld a,l
        cp low VideoEnd
        ret c
gmxWrapped
        push bc
        ld bc,-VideoFrame
        add hl,bc
        pop bc
        ret

resetGmxOrigin
        ld hl,(gmxOrigin)
        ld (gmxHiddenOrigin),hl
        ld hl,0
        ld (gmxOrigin),hl
        jr gmxSyncOrigin
showGmxScroll
        ld hl,(gmxOrigin)
gmxSyncOrigin
        ; Inline the writes so the last OUT is immediately followed by HALT.
        ld bc,#7AFD
        out (c),l
        ld b,#7C
        out (c),h
        halt
        ret
gmxSyncAfter
        halt
        jr gmxScrollOut
zeroGmxScroll
        ld hl,0
gmxScrollOut
        ld bc,#7AFD
        out (c),l
        ld b,#7C
        out (c),h
        ret

; StatusBuffer holds all three fields. Clear only the field that print is replacing.
clearStatusField
        ld hl,StatusBuffer
        ld b,0
        add hl,bc
        ld a,StatusRows
clearStatusRow
        push af
        push hl
        ld bc,(printColumns)
        xor a
        call fillBytes
        pop hl
        ld bc,VideoStride
        add hl,bc
        pop af
        dec a
        jr nz,clearStatusRow
        ret

; The slow host call can use the ZX bitmap containing StatusBuffer.
gmxReadStatus
        call GmxPixels
        call statusAddress
        ld de,StatusBuffer
        jr gmxStatusCopy
gmxWriteStatus
        call GmxPixels
        call statusAddress
        ex de,hl
        ld hl,StatusBuffer
gmxStatusCopy
        ld b,StatusRows
        call gmxCopyRaster
        jp restorePage
gmxCopyRaster
        push bc
        assert VideoStride == 2*32+16
        call Ldi32
        call Ldi32
        call Ldi16
        call gmxWrap
        ex de,hl
        call gmxWrap
        ex de,hl
        pop bc
        djnz gmxCopyRaster
        ret

statusAddress
        ld a,StatusRow
        jr gmxRowAddress
gmxRowAddress
        ld c,0
        jp pixelAddress

; The hidden pair has no offset. Restore the attributes left by its old ring.
initGmxStatusColour
        ld de,(gmxHiddenOrigin)
        ld a,d
        or e
        ret z
        call GmxAttributes
        call statusAddress
        call gmxAddOrigin
        call clearStatusColours
        call statusAddress
        ld b,StatusRows
        jp paintStatusColours

scrollPresent
        ld a,(scrollPending)
        or a
        ret z
        xor a
        ld (scrollPending),a
        ; The address is loaded during sync, which may end at the frame interrupt.
        ld a,(scrollWidth)
        call rasterOffset
        ld a,(bufferDirection)
        cp ScrollUp
        jr nz,shiftGmxOrigin
        ex de,hl
        ld hl,VideoFrame
        or a
        sbc hl,de
shiftGmxOrigin
        ld de,#C000
        add hl,de
        ld de,(gmxOrigin)
        call gmxAddOrigin
        res 7,h
        res 6,h
        push hl
        call gmxSyncOrigin
gmxPublish
        call GmxAttributes
        ld a,(bufferDirection)
        cp ScrollUp
        call changedColours
        ld de,#0707
        call fillGmxRows
        pop hl
        ld (gmxOrigin),hl
        call GmxPixels
        ld a,(scrollWidth)
        ld b,a
        ld hl,(bufferUsed)
        ld a,(bufferDirection)
        cp ScrollUp
        ld a,l
        jr z,gmxIncomingTop
        sub b
        ld c,a
        ld a,TextRows
        sub b
        jr gmxIncoming
gmxIncomingTop
        ld a,(bufferCount)
        sub l
        ld c,a
        xor a
gmxIncoming
        ld e,c
        call gmxRowAddress
        ld a,e
        ex de,hl
        call bandAddress
        call gmxCopyRaster
        ; Clear the bottom gap once the incoming rows are visible.
        call clearGmxGap
        call restorePage
        call gmxWriteStatus
        call GmxAttributes
        ld a,(bufferDirection)
        cp ScrollDown
        call changedColours
paintStatusColours
        ld a,(infoColour)
        ld d,a
        ld e,a
        call fillGmxRows
        jp restorePage

; Only the part of the old and new status strips that does not overlap changes
; colour. Z selects the trailing end, NZ the leading end.
changedColours
        ld a,(scrollWidth)
        ld b,a
        ld a,StatusRow
        jp nz,gmxRowAddress
        ld a,VideoRows
        sub b
        jp gmxRowAddress

clearStatusColours
        ld de,#0707
        ld b,StatusRows
        jr fillGmxRows

clearGmxGap
        ld a,TextRows
        call gmxRowAddress
        ld de,0
        ld bc,VideoStride
        jp fillStrip

fillGmxRows
        push bc
        ld bc,VideoStride
        call fillStrip
        call gmxWrap
        pop bc
        djnz fillGmxRows
        ret

gmxOrigin dw 0
gmxHiddenOrigin dw 0
scrollPending db 0
