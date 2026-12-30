; Measure a table which needs wrapping, reusing the normal row parser.
WrapMost equ 6
        ifdef READER_WIDE
WrapShift equ 2
        else
WrapShift equ 0
        endif
WrapRoom equ TextRight+1-TextLeft-2*CodeInset
WrapRowsMost equ 20
WrapRowsStable equ 12           ;stop at the first unchanged sample from this row on
; The first heading pointers cover control characters with no glyph bitmap.
wrapNatural equ FontHeading2
wrapWord equ wrapNatural+WrapMost
wrapGrew equ wrapNatural+3*WrapMost

        macro MeasureWrappedTableCode
measureWrappedTable
        call wrapCountCells
        jr c,wrapMeasureNone
        call wrapMeasureInit
        ld hl,wrapAllocate      ;continue here after restoring the header
        push hl
        jp wrapMeasureNext
wrapMeasureNone
        ld hl,0
        ld d,h
        ld e,l
        ret
        endm

        macro WrapCountCellsCode
wrapCountCells
        ld hl,Line
        ld b,1
wrapCountCell
        ld a,(hl)
        inc hl
        or a
        jr z,wrapCountReady
        cp CellBar
        jr nz,wrapCountCell
        inc b
        ld a,b
        cp WrapMost+1
        jr c,wrapCountCell
        scf
        ret
wrapCountReady
        ld a,b
        ld (wrapCount),a
        cp 2
        ret
        endm

        macro WrapMeasureInitCode
wrapMeasureInit
        ld hl,wrapNatural
        ld b,3*WrapMost
        xor a
wrapMeasureReset
        ld (hl),a
        inc hl
        djnz wrapMeasureReset
        ld a,WrapRowsMost
        ld (wrapRowCount),a
        ret
        endm

        macro WrapMeasureNextCode
wrapMeasureNext
        xor a
        ld (wrapGrew),a
        call wrapMeasureRow
        ld hl,wrapRowCount
        dec (hl)
        jr z,wrapMeasureDone
        ld a,(hl)
        cp WrapRowsMost-WrapRowsStable+1
        jr nc,wrapMeasureContinue
        ld a,(wrapGrew)
        or a
        jr z,wrapMeasureDone
wrapMeasureContinue
        call wrapReadNext
        jr nz,wrapMeasureNext
wrapMeasureDone
        jp wrapRestoreHeader
        endm

        macro WrapMeasureRowCode
wrapMeasureRow
        ld a,(lineTable)
        cp 3
        ret nc
        call itemRegular
        ld hl,Line
        ld ix,wrapNatural
        ld a,(wrapCount)
        ld b,a
wrapMeasureCell
        push bc
        call wrapCellStyle
        call wrapMeasureWord
        call wrapMeasureWidth
        pop bc
        ld a,(hl)
        or a
        ret z
        inc hl
        djnz wrapMeasureCell
        ret
        endm

        macro WrapMeasureWordCode
wrapMeasureWord
        ld de,0
wrapMeasureAgain
        ld a,(hl)
        or a
        ret z
        cp CellBar
        ret z
        cp LinkEndSpace
        jr z,wrapMeasureSpace
        cp " "
        jr z,wrapMeasureSpace
        ifdef READER_WIDE
        ld a,d
        or e
        call nz,addSpace
wrapMeasureAdd
        call measureWord
        call wrapWordMax
        else
        ld a,d
        or a
        jr z,wrapMeasureAdd
        ld a,(spaceAdvance)
wrapMeasureAdd
        push af
        call measureWord
        call wrapWordMax
        pop af
        add a,e
        jr c,wrapMeasureSat
        add a,d
        jr nc,wrapMeasureKeep
wrapMeasureSat
        ld a,#FF
wrapMeasureKeep
        ld d,a
        endif
        jr wrapMeasureAgain
wrapMeasureSpace
        inc hl
        jr wrapMeasureAgain
        endm

        macro WrapMeasureWidthCode
wrapMeasureWidth
        ifdef READER_WIDE
        call wrapRounded
        else
        ld a,d
        endif
        cp (ix)
        jr z,wrapMeasureKept
        jr c,wrapMeasureKept
        ld (ix),a
        ld (wrapGrew),a
wrapMeasureKept
        inc ix
        ret
        endm

        macro WrapRoundedCode
wrapRounded
        inc de
        inc de
        inc de
        ld a,d
        cp 4
        ld a,#FF
        ret nc
        ld a,e
        srl d
        rra
        srl d
        rra
        ret
        endm

        macro WrapWordMaxCode
wrapWordMax
        ifdef READER_WIDE
        push de
        ld d,b
        ld e,c
        call wrapRounded
        pop de
        ex de,hl
        add hl,bc
        ex de,hl
        else
        ld a,e
        endif
        cp (ix+WrapMost)
        ret c
        ret z
        ld (ix+WrapMost),a
        ld (wrapGrew),a
        ret
        endm

        macro WrapAllocateCode
wrapAllocate
        call wrapBudget
        call wrapSum
        xor a
        sbc hl,de
        jp c,wrapSaveWidths
        jp z,wrapSaveWidths
        jp wrapMinimum
        endm

        macro WrapBudgetCode
wrapBudget
        ld a,(wrapCount)
        ld b,a
        ld hl,WrapRoom+ColumnGap
        ld de,ColumnGap
        or a
wrapGap
        sbc hl,de
        djnz wrapGap
        ifdef READER_WIDE
        srl h
        rr l
        srl h
        rr l
        endif
        ex de,hl
        ret
        endm

        macro WrapSumCode
wrapSum
        ld hl,0
        ld ix,wrapNatural
        ld a,(wrapCount)
        ld b,a
wrapTotal
        ld c,(ix)
        inc c
        dec c
        jr nz,wrapTotalWidth
        inc c
        ld (ix),c
        ld (ix+WrapMost),c
wrapTotalWidth
        push bc
        ld b,0
        add hl,bc
        pop bc
        inc ix
        djnz wrapTotal
        ret
        endm

        macro WrapShareCapCode
; DE is the space left after separators. C returns its floor per column.
wrapShareCap
        ex de,hl
        push hl
        ld a,(wrapCount)
        ld b,a
        ld e,a
        ld d,0
        xor a
wrapShareStep
        sbc hl,de
        jr c,wrapShareDone
        inc a
        jr wrapShareStep
wrapShareDone
        ld c,a
        pop hl
        ret
        endm

        macro WrapMinimumCode
; Start with the widest word, capped at an equal share. Keep each column's remaining demand.
wrapMinimum
        call wrapShareCap
        ld ix,wrapNatural
wrapMinimumNext
        ld a,(ix+WrapMost)
        cp c
        jr c,wrapMinimumKeep
        ld a,c
wrapMinimumKeep
        ld (ix+WrapMost),a
        ld e,a
        ld a,(ix)
        sub e
        ld (ix),a
        sbc hl,de
        inc ix
        djnz wrapMinimumNext
        ld a,h
        or l
        jp nz,wrapDistribute
        jp wrapWidthsDone
        endm

        macro WrapDistributeCode
; A full cycle through 256 passes would satisfy all demand. Stop when every spare unit has been assigned.
wrapDistribute
        ld de,wrapNatural
        ld ix,wrapWord
        ld a,(wrapCount)
        ld b,a
wrapDistributeNext
        ld a,(de)
        add a,(ix+WrapMost)
        ld (ix+WrapMost),a
        jr nc,wrapDistributeSkip
        inc (ix)
        dec hl
        ld a,h
        or l
        jp z,wrapWidthsDone
wrapDistributeSkip
        inc de
        inc ix
        djnz wrapDistributeNext
        jr wrapDistribute
        endm

        macro WrapWidthsDoneCode
wrapWidthsDone
        ld hl,wrapWord
        ld de,wrapNatural
        ld bc,WrapMost
        ldir
        jp wrapSaveWidths
        endm

        macro WrapSaveWidthsCode
wrapSaveWidths
        ld a,(wrapCount)
        ld e,a
        ld d,0
        ld hl,wrapNatural-1
        add hl,de
        ld (hl),0               ;the last cell takes the remaining width
        ld hl,wrapNatural+4
        ld b,(hl)
        bit 7,b
        jr z,wrapExtra
        ld b,#7F
wrapExtra
        call wrapPackWidth
        ld (wrappedWidth),a
        ld hl,(wrapNatural)
        ld de,(wrapNatural+2)
        ret
        endm


        macro WrapPackWidthCode
; Bit 2 is outside both the physical line offset and the style in StatePos.
; A wrapped item uses the other seven bits for the fifth column.
wrapPackWidth
        ld a,b
        and #7C
        add a,a
        ld c,a
        ld a,b
        and 3
        or c
        or 4
        ret
        endm
