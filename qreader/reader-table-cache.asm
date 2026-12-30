; Sequential painting and dry navigation keep separate six-column cursors.
        macro WrapUseCacheCode
wrapUseCache
        xor a
        ld (wrapCacheHit),a
        ld hl,wrapCacheMeasure
        ld a,(drawItem)
        or a
        jr z,wrapCacheKey
        ld hl,wrapCachePaint
wrapCacheKey
        push hl
        call wrapCacheMatch
        pop hl
        ld de,(lineOff)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld a,(lineOff+2)
        ld (hl),a
        inc hl
        ld a,(cur+StatePos)
        inc a
        ld (hl),a
        inc hl
        ld (wrapCacheCell),hl
        ret
        endm

        macro WrapCacheMatchCode
wrapCacheMatch
        ld de,lineOff
        ld b,3
        call sameBytes
        ret nz
        ld a,(cur+StatePos)
        or a
        ret z
        cp (hl)
        ret nz
        ld (wrapCacheHit),a
        ret
        endm


        macro WrapCellStartCode
wrapCellStart
        ld a,(wrapCacheHit)
        or a
        jr z,wrapCellBeginning
        ld hl,(wrapCacheCell)
        ld a,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        call setStyle
        xor a
        jr wrapCellSkip
wrapCellBeginning
        call wrapCellStyle
        ld a,(cur+StatePos)
wrapCellSkip
        ld (wrappedSkip),a
        ret
        endm

        macro WrapCellStyleCode
wrapCellStyle
        ld a,(lineTable)
        cp 2
        ld a,(lineStyle)
        jr nz,wrapBodyStyle
        or StyleBold
wrapBodyStyle
        jp setStyle
        endm

        macro WrapRememberCode
wrapRemember
        ld de,(wrapCacheCell)
        ld a,(curStyle)
        ld (de),a
        inc de
        ld a,l
        ld (de),a
        inc de
        ld a,h
        ld (de),a
        ret
        endm

        macro WrapCellGeometryCode
wrapCellGeometry
        push hl
        call wrapWidthOfCell
        or a
        jr z,wrapFinal
        ifdef READER_WIDE
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ex de,hl
        else
        ld e,a
        ld d,0
        endif
        ld hl,(wrappedLeft)
        add hl,de
        jr wrapBoundary
wrapFinal
        inc a
        ld (wrappedLast),a
        ld hl,TextRight+1-CodeInset
wrapBoundary
        ld (wrappedRight),hl
        pop hl
        ret
        endm

        macro WrapWidthOfCellCode
wrapWidthOfCell
        ld a,(wrappedColumn)
        cp 4
        jr z,wrapFifth
        jr nc,wrapSixth
        ld e,a
        ld d,0
        ld hl,columnX
        add hl,de
        ld a,(hl)
        ret
wrapFifth
        ld a,(wrappedWidth)
        ld b,a
        and #F8
        rrca
        ld c,a
        ld a,b
        and 3
        or c
        ret
wrapSixth
        xor a
        ret
        endm

        macro WrapAdvanceCode
wrapAdvance
        push hl
        ld hl,(wrapCacheCell)
        inc hl
        inc hl
        inc hl
        ld (wrapCacheCell),hl
        ld hl,wrappedColumn
        inc (hl)
        ld hl,(wrappedRight)
        ld de,ColumnGap
        add hl,de
        ld (wrappedLeft),hl
        ld a,(drawItem)
        or a
        jr z,wrapAdvanceDone
        ifdef READER_WIDE
        ld de,-CodeInset
        add hl,de
        ex de,hl
        else
        ld a,l
        sub CodeInset
        ld c,a
        endif
        call fullHeightBar
wrapAdvanceDone
        pop hl
        ret
        endm

        macro WrapContinuesCode
wrapContinues
        ld a,(lineTable)
        cp 3
        ret nz
        ld a,(wrappedLast)
        or a
        ret

; The first non-table item can inherit the preceding table's width tag.
clearWrappedPosition
        ld a,(wrappedWidth)
        or a
        ret nz
        ld hl,cur+StatePos+1
        bit 2,(hl)
        ret z
        ld (hl),0
        ret
        endm
