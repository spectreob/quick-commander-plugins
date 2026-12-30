; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pixel scrolling. A band ahead of the visible edge is painted into paged RAM. Only the rows exposed
; by a step are copied to the screen. The band is discarded on a change of direction or a screen redraw.

        ifndef READER_WIDE
ScrollBuffer    equ #F000
        endif
ScrollRows      equ 8
ScrollDown      equ 1
ScrollUp        equ 2
        ifndef READER_WIDE
BufferScreenXor equ high ScrollBuffer ^ #40
        assert FontHeadingsEnd <= ScrollBuffer && ScrollBuffer+#800 <= LineCache
        endif
        assert FontHeading1Height+GlyphsAbove+GlyphsBelow <= 32 && ScrollRows <= 32
        assert HoldMost <= ScrollRows

scrollDown
        ld hl,screenEnd
        bit 0,(hl)
        ret nz
        ld d,ScrollDown
scrollStep
        ld (scrollWidth),a
        ld a,(bufferDirection)
        cp d
        call nz,bandStart
scrollSame
        call scrollAvailable
        call c,fillScrollBuffer
        call scrollAvailable
        jr c,scrollLimited
        ld a,(hl)
scrollLimited
        or a
        jr z,scrollStatus
        ld (hl),a
        ifdef READER_WIDE
        ifdef READER_ATM
        call moveAtm
        endif
        call scrollingUp
        ld a,(scrollWidth)
        jr z,scrollWideUp
        call forwardTop
        jr scrollCopy
scrollWideUp
        call backFromTop
scrollCopy
        else
        add a,ClipBias
        ld b,a
        ld c,ClipBias
        call scrollingUp
        jr z,scrollScreenDown
        ld a,TextRows+ClipBias
        sub b
        call moveUp
        ld a,(scrollWidth)
        call forwardTop
        jr scrollCopy
scrollScreenDown
        ld a,TextRows+2*ClipBias
        sub b
        ld c,TextRows+ClipBias
        ld b,a
        sub ClipBias
        call moveDown
        ld a,(scrollWidth)
        call backFromTop
scrollCopy
        endif
        ld (topIndex),hl
        ld (topSkip),a
        ifdef READER_ATM
        call scrollingUp
        ld a,(scrollWidth)
        ld b,a
        jr nz,scrollRasterOrigin
        ld a,TextRows
        sub b
scrollRasterOrigin
        call rasterRingRow
        ld (rasterOrigin),a
        endif
        ifdef READER_HW_SCROLL
        ld a,1
        ld (scrollPending),a
        else
        call mapFonts
        ifdef READER_ATM
        call videoPixels
        endif
        ld a,(scrollWidth)
        ld b,a
        ld c,TextRows
        sub c
        neg
        ld c,a
        ld a,(bufferDirection)
        cp ScrollDown
        ld a,(bufferUsed)
        jr z,scrollCopyStart
        ld c,0
        ld hl,bufferCount
        add a,b
        sub (hl)
        neg
scrollCopyStart
        ld d,a
scrollCopyRow
        push bc
        push de
        ld a,c
        ifdef READER_ATM
        call rasterRingRow
        endif
        ld c,0
        call pixelAddress
        ex de,hl
        pop bc
        ifdef READER_WIDE
        ld a,b
        push bc
        call bandAddress
        ld bc,VideoStride
        call copyBytes
        else
        ld a,b
        push bc
        ld c,0
        call pixelAddress
        ld a,h
        xor BufferScreenXor
        ld h,a
        call Ldi32
        endif
        pop de
        pop bc
        inc d
        inc c
        djnz scrollCopyRow
        ifdef READER_ATM
        call restorePage
        endif
        endif
        ld a,(scrollWidth)
        ld hl,bufferUsed
        add a,(hl)
        ld (hl),a
scrollStatus
        call scrollEndFlag
        ifdef READER_ATM
        ld a,(shownPercent)
        push af
        endif
        call showScrollPosition
        ifdef READER_ATM
        pop af
        ld hl,shownPercent
        cp (hl)
        endif
        ifdef READER_WIDE
        call scrollPresent
        endif
        ifdef READER_TS
        ; Leave the next held step's strip ready before its frame deadline.
        ld a,(bufferDirection)
        cp ScrollDown
        jr nz,tsPrepareBand
        ld hl,(topIndex)
        call slotNumber
        call nc,slotsTrim
tsPrepareBand
        endif
        ld a,(MouseHeld)
        ld hl,heldKey
        or (hl)
        ret z
        ld a,(screenEnd)
        or a
        ret nz
        ifdef READER_WIDE
        ld a,(bufferCount)
        ld hl,bufferUsed
        sub (hl)
        else
        assert bufferCount == bufferUsed+1
        ld hl,(bufferUsed)
        ld a,h
        sub l
        endif
        ifdef READER_TS
        ld hl,holdStep
        cp (hl)
        ret nc
        jp fillScrollBuffer
        else
        cp HoldMost
        ret nc
        ; Prepare the next band while there is still time before the next held step.
        ifndef READER_WIDE
        ; Keep the visible item states and leave room for the incoming ones on long holds.
        ld a,(bufferDirection)
        cp ScrollDown
        jr nz,fillScrollBuffer
        ld hl,(topIndex)
        call slotNumber
        call nc,slotsTrim
        jr fillScrollBuffer
        else
        ; As above: past SlotMost items a held scroll down would lay out each step from a checkpoint.
        ld a,(bufferDirection)
        dec a
        assert ScrollDown == 1
        jr nz,fillScrollBuffer
        ld hl,(topIndex)
        call slotNumber
        call nc,slotsTrim
        jr fillScrollBuffer
        endif
        endif

; A: pixels left in the band. Compare with the requested scrollWidth in (HL).
scrollAvailable
        ld a,(bufferCount)
        ld hl,bufferUsed
        sub (hl)
        ld hl,scrollWidth
        cp (hl)
        ret

scrollUp
        ld hl,(topIndex)
        ld d,a
        ld a,(topSkip)
        or h
        or l
        ret z
        ld a,d
        ld d,ScrollUp
        jp scrollStep

scrollEndFlag
        xor a
        ld (screenEnd),a
        ld a,(bufferDirection)
        cp ScrollDown
        ret nz
        ld a,(bufferEof)
        or a
        ret z
        ld a,(bufferCount)
        ld hl,bufferUsed
        cp (hl)
        ret nz
        ld a,1
        ld (screenEnd),a
        ret

; scrollingUp: Z if the band goes up. Spoils A.
scrollingUp
        ld a,(bufferDirection)
        cp ScrollUp
        ret

; bandStart: the band of the direction D begun anew; down at the screen's bottom.
bandStart
        ld a,d
        ld (bufferDirection),a
        xor a
        ld (bufferUsed),a
        ld (bufferCount),a
        ld (bufferEof),a
        ld a,d
        cp ScrollUp
        ret z
        ld a,TextRows
        call forwardBandFromTop
bufferOrigin
        ld (bufferIndex),hl
        ld (bufferSkip),a
        ret

fillScrollBuffer
        call scrollingUp
        jr z,fillAbove
        ifndef READER_WIDE
        call mapFonts
        endif
        ld a,(bufferUsed)
        ld hl,bufferSkip
        ifdef READER_WIDE
        add a,(hl)
        ld hl,(bufferIndex)
        call forwardPosition
        else
        or a
        ld c,a
        ld a,(hl)
        ld hl,(bufferIndex)
        jr z,bandReady
        add a,c
        call advancePaintedBand
bandReady
        endif
        call bufferOrigin
        ld c,ScrollRows
        jr bufferDraw
        ifndef READER_WIDE
; Only called past a consumed part of a painted strip, including its glyph lookahead.
advancePaintedBand
        push hl
        push af
        call positionRing
        ld c,(hl)
        pop af
        pop hl
        inc c
        jr z,bandAtEnd
        dec c
        sub c
        jr c,bandWithinItem
        cp GlyphsBelow
        jr c,bandWithinItem
        inc hl
        jr advancePaintedBand
bandWithinItem
        add a,c
        ret
bandAtEnd
        xor a
        ret
        endif

fillAbove
        ld a,ScrollRows
        call backFromTop
        ld c,a
        ld a,(upRows)
        sub GlyphsBelow
        jr nc,fillAboveRange
        xor a
fillAboveRange
        neg
        add a,ScrollRows
        ld b,a
        ld a,c
        ld c,b
bufferDraw
        ; A: rows above the band already passed in its first item. C: band height.
        push af
        push bc
        ld de,(BandCursor+CursorItem)
        or a
        sbc hl,de
        add hl,de
        jr nz,bufferSeek
        ld (curIndex),hl
        ld hl,BandCursor+CursorState
        ld de,cur
        call copyState
        jr bandLocated
bufferSeek
        call stateOf
bandLocated
        pop bc
        pop af
        neg
        ld (bandY),a
        ld a,c
        ld (bufferCount),a
        ld b,a
        xor a
        ld (bufferUsed),a
        or b
        ret z
        xor a
        call passRows
        call bufferRows
        ld a,1
        ld (drawItem),a
bufferItem
        ld a,(bandY)
        ld (itemY),a
        call drawOne
        jr c,bufferAtEnd
        ld hl,bandY
        add a,(hl)
        ld (hl),a
        ; An item's ascenders can still reach the band from below.
        add a,ClipBias-GlyphsAbove
        ld hl,regionBottom
        cp (hl)
        jr c,bufferItem
        jr bufferDone
bufferAtEnd
        ifdef READER_WIDE
        ; Glyph lookahead can find EOF beyond the strip's last row.
        ld a,(bandY)
        ld hl,bufferCount
        cp (hl)
        jr z,bufferMarkEnd
        jr nc,bufferDone
        ld (hl),a
bufferMarkEnd
        ld a,1
        ld (bufferEof),a
        else
        ld a,1
        ld (bufferEof),a
        ld a,(bandY)
        ld hl,bufferCount
        cp (hl)
        jr nc,bufferDone
        ld (hl),a
        endif
bufferDone
        call passClear
        ; The same XOR restores the regular screen addresses.
bufferRows
        ifdef READER_WIDE
        ld hl,ScrollBuffer-#C000
        ld (targetDelta),hl
        ld hl,bandActive
        ld a,1
        xor (hl)
        ld (hl),a
        ret z
        jp makeScrollRows
        else
        ld hl,RowHigh+ClipBias
        ld b,ScrollRows
bufferRow
        ld a,(hl)
        xor BufferScreenXor
        ld (hl),a
        inc l
        djnz bufferRow
        ret
        endif

        ifdef READER_WIDE
bandY           db 0
bufferDirection db 0
bufferUsed      db 0
bufferCount     db 0
bufferEof       db 0
bufferIndex     dw 0
bufferSkip      db 0
scrollWidth     db 0
        else
; The redraw resets the direction. Each new strip sets its remaining fields before use.
bandY           equ Line+LineMost+8
bufferDirection equ bandY+1
bufferUsed      equ bufferDirection+1
bufferCount     equ bufferUsed+1
bufferEof       equ bufferCount+1
bufferIndex     equ bufferEof+1
bufferSkip      equ bufferIndex+2
scrollWidth     equ bufferSkip+1
        assert scrollWidth < HeightBuf
        endif
