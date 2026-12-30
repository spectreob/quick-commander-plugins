; A wrapped table is laid out one raster row of cells at a time.
wrapTable
        call wrapUseCache
        xor a
        ld (wrappedMore),a
        ld (wrappedColumn),a
        ld (wrappedLast),a
        ld (headingSpace),a
        ld a,1
        ld (framedItem),a
        ld a,(tableTop)
        ld b,TextPitch
        ld c,BodyBase
        or a
        jr z,wrappedStart
        ld a,(cur+StatePos)
        or a
        jr nz,wrappedStart
        inc b
        inc c
        ld a,2
        ld (framedItem),a
wrappedStart
        ld a,c
        ld (baseOffset),a
        ld a,b
        ifndef READER_NARROW
        add a,TableEdgeGap
        endif
        call itemStart
        ld a,(drawItem)
        or a
        jr z,wrappedCells
        ld a,(baseOffset)
        ld hl,itemY
        add a,(hl)
        call setBaseY
        ifndef READER_WIDE
        call glyphClipMode
        endif
        ld a,(framedItem)
        dec a
        ld a,(itemY)
        call nz,tableEdge
        ifdef READER_WIDE
        ld de,TextLeft
        call fullHeightBar
        ld de,TextRight+1
        else
        ld c,TextLeft
        call fullHeightBar
        ld c,TextRight+1
        endif
        call fullHeightBar
wrappedCells
        ld hl,TextLeft+CodeInset
        ld (wrappedLeft),hl
        ld hl,Line
wrappedCell
        call wrapCellGeometry
        call wrapContinues
        jp z,wrappedLeadingCell
        call wrapCellStart
wrappedRow
        ifdef READER_WIDE
        ld de,(wrappedLeft)
        ld (penX),de
        else
        ld a,(wrappedLeft)
        ld (penX),a
        endif
        ld a,1
        ld (firstWord),a
wrappedSpaces
        ld a,(hl)
        cp " "
        jr z,wrappedSpace
        cp LinkEndSpace
        jr nz,wrappedWord
        call linkTextGlyph
wrappedSpace
        inc hl
        jr wrappedSpaces
wrappedWord
        or a
        jp z,wrappedCellEnd
        cp CellBar
        jr nz,wrappedText
        ld a,(wrappedLast)
        or a
        jp z,wrappedCellEnd
        jr wrappedSpace         ;extra cells in a ragged row stay in the last column
wrappedText
        ld (wordAt),hl
        ld a,(curStyle)
        ld (wordStyle),a
        ifdef READER_WIDE
        ld de,(penX)
        ld a,(firstWord)
        or a
        call z,addSpace
wrappedFit
        call measureWord
        push hl
        ld h,d
        ld l,e
        add hl,bc
        ld bc,(wrappedRight)
        inc bc                  ;a word can end at the right boundary
        or a
        sbc hl,bc
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        else
        ld a,(penX)
        ld d,a
        ld a,(firstWord)
        or a
        jr nz,wrappedFit
        ld a,(spaceAdvance)
        add a,d
        jr c,wrappedOverflow
        ld d,a
wrappedFit
        call measureWord
        ld a,e
        add a,d
        jr c,wrappedOverflow
        ld c,a
        ld a,(wrappedRight)
        cp c
        ccf
        endif
        jr nc,wrappedOverflow
        ld a,(wrappedSkip)
        or a
        jr nz,wrappedMeasure
        ld a,(drawItem)
        or a
        jr z,wrappedMeasure
        call drawFittedWord
        jr wrappedPlaced
wrappedMeasure
        ifdef READER_WIDE
        ld (penX),bc
        else
        ld a,c
        ld (penX),a
        endif
wrappedPlaced
        xor a
        ld (firstWord),a
        jr wrappedSpaces
wrappedOverflow
        ld a,(wordStyle)
        call setStyle
        ld hl,(wordAt)
        ld a,(firstWord)
        or a
        jr z,wrappedBreak
        ifdef READER_WIDE
        ld hl,(wrappedRight)
        ld (textLongLimit),hl
        else
        ld a,(wrappedRight)
        ld (textLongLimit),a
        endif
        call fitLongWord
        ld a,(wrappedSkip)
        or a
        call z,drawLong
wrappedBreak
        ld a,(wrappedSkip)
        or a
        jr z,wrappedRemainder
        dec a
        ld (wrappedSkip),a
        jp wrappedRow
wrappedRemainder
        ld a,1
        ld (wrappedMore),a
        call wrapRemember
wrappedSeekBar
        ld a,(hl)
        or a
        jr z,wrappedNextCell
        cp CellBar
        jr z,wrappedNextCell
        inc hl
        jr wrappedSeekBar
wrappedCellEnd
        call wrapRemember
wrappedNextCell
        ld a,(wrappedLast)
        or a
        jr nz,wrappedDone
        ld a,(hl)
        or a
        jr z,wrappedAtNext
        inc hl
        jr wrappedAtNext
wrappedLeadingCell
        call wrapRemember
wrappedAtNext
        call wrapAdvance
        jp wrappedCell
wrappedDone
        ifdef READER_WIDE
        ; A cell can set the high byte of the long-word limit too.
        ld hl,textLongLimit+1
        ld (hl),high (TextRight+1)
        endif
        ifndef READER_NARROW
        ld hl,itemHeight
        ld a,(hl)
        sub TableEdgeGap
        ld (hl),a
        endif
        call resetTableLimit
        ld a,(wrappedMore)
        or a
        jp z,finishTableRow
        ld hl,cur+StatePos
        inc (hl)
        inc hl
        ld a,(wrappedWidth)
        ld (hl),a
        jp itemFinish

wrappedColumn db 0
wrappedLast db 0
wrappedMore db 0
wrappedSkip db 0
wrappedLeft dw 0
wrappedRight dw 0
