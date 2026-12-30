; SPDX-License-Identifier: MIT (see LICENSE)
;
; Classify the block from lineCtx, mark its spans in Line and keep lineEnd at the marked string's zero.
; lineOut describes the context carried to the next line.
; A table's line: its columns (from its context; on the table's first line measured) on to the next line.
classify
        call formatClassLine
        xor a
        ld (wrappedWidth),a
        ld a,(lineTable)
        or a
        ret z
        ld a,(cur+StatePos+1)
        bit 2,a
        jr z,tableGeometry
        ld (wrappedWidth),a
tableGeometry
        ld a,(lineTable)
        cp 5                    ;a skipped tag between table rows
        ret nc
formatTableColumns
        ld hl,(lineCtx+1)
        ld de,(lineCtx+3)
        ld a,(lineCtx)
        cp CtxTable
        call nz,tableFirst
        ld a,CtxTable
        ld (lineOut),a
        ld (lineOut+1),hl
        ifndef READER_WIDE
        ld a,(wrappedWidth)
        or a
        ret z
        endif
        ld (lineOut+3),de
        ret

tableFirst
        call tableColumns
        ld a,1
        ld (tableTop),a
        ret

; A nearby walk can revisit the table's header from a checkpoint. Reuse its columns.
tableColumns
        ifdef READER_WIDE
        ld a,(tableMemoLive)
        or a
        jr z,tableColumnsNew
        endif
        ld de,TableMemo
        call sameLine
        jr nz,tableColumnsNew
        ld hl,(TableWidths)
        ld de,(TableWidths+2)
        ld a,(TableWidthEnd)
        ld (wrappedWidth),a
        ret
tableColumnsNew
        call measureTable
        ifndef READER_WIDE
        ld de,0
        endif
        ld a,h
        or l
        jr nz,tableColumnsKeep
        call mapFonts
        call measureWrappedTable
tableColumnsKeep
        ld (TableWidths),hl
        ld (TableWidths+2),de
        ld a,(wrappedWidth)
        ld (TableWidthEnd),a
        push de
        push hl
        ld hl,lineOff
        ld de,TableMemo
        call copyState
        ifdef READER_WIDE
        ld a,1
        ld (tableMemoLive),a
        endif
        pop hl
        pop de
        ret

; measureTable: HL the columns' x (columnX's: the second's, the last's) of the table from Line's row on, measured on its
; rows in the file's window: each column but the last as wide as its widest cell, ColumnGap on; 0 (not aligned) past
; three columns or ColumnsMost. Restore the first row after looking ahead.
measureTable
        ifndef READER_WIDE
        ; Keep the marked first row even if it straddles the file window.
        call clearLineMemo
        call mapFonts
        call parsedSize
        ld b,h
        ld c,l
        ld hl,TableLine
        call storeParsed
        call mapText
        endif
        ld hl,0
        ld (columnW),hl
        ifdef READER_WIDE
        ld (columnW+2),hl
        endif
        call measureRow
        ld a,(columnAt)
        push af                 ;the first row's bars
measureRows
        pop bc
        push bc
        call measuredColumns
        ifdef READER_WIDE
        ld a,h
        or l
        jr z,measureRestore     ;later cells can only increase the widths
        else
        jr nc,measureRestore
        endif
        ifdef READER_WIDE
        push de
        endif
        push hl
        call measureNextRow
        jr z,measureDone
        call measureRow
        pop hl
        ifdef READER_WIDE
        pop de
        endif
        jr measureRows
measureDone
        pop hl
        ifdef READER_WIDE
        pop de
        endif
measureRestore
        pop bc
        ifdef READER_WIDE
        push de
        endif
        push hl
        ifdef READER_WIDE
        call fetchRaw
linkTablePatch
        call formatClassLine
        else
linkTablePatch
        call mapFonts
        ld hl,TableLine
        call loadParsed
        endif
        pop hl
        ifdef READER_WIDE
        pop de
        endif
        ret

; measureNextRow reads the row past the one in Line, if the window has it. Out: Z: none (a page's text can end inside
; its table, so the file's end is told by rawLeft, not by an empty line).
measureNextRow
        ld hl,(rawLeft)
        ld a,h
        or l
        ret z
        ifdef READER_WIDE
        ld a,(cur+StateOff+1)
        ld e,a
        ld a,(lineNext+1)
        sub e
        cp WindowOverlap
        jr nc,measureNoRow
        endif
        ld hl,lineNext
        ld de,lineOff
        call copy3
        assert lineNext+3 == lineOut && lineOff+3 == lineCtx
        call copyCtx
        call readLine
        call formatClassLine
        ld a,(lineTable)
        or a
        ret
        ifdef READER_WIDE
measureNoRow
        xor a
        ret
        endif

; The loop in the font page calls these two resident entries for the file.
wrapReadNext
        call mapText
        call measureNextRow
        push af
        call mapFonts
        pop af
        ret
wrapRestoreHeader
        call fetchRaw
        call formatClassLine
        jp mapFonts

        ifdef READER_WIDE
; HL the second column, DE the last column (the same in a two-column table).
measuredColumns
        ld hl,(columnW)
        ld de,TextLeft+CodeInset+ColumnGap
        add hl,de
        push hl
        dec b
        jr z,measureLast
        djnz measureNone
        ld de,(columnW+2)
        add hl,de
        ld de,ColumnGap
        add hl,de
measureLast
        ld de,TextLeft+ColumnsMost+1
        or a
        sbc hl,de
        add hl,de
        jr nc,measureNone
        ex de,hl
        pop hl
        ret
measureNone
        pop hl
        ld hl,0
        ld d,h
        ld e,l
        ret

measureRow
        xor a
        ld (columnAt),a
        call itemRegular
        ld a,(lineTable)
        cp 3
        ret nc
        ld hl,Line
measureCell
        ld de,0
measureSpaces
        ld a,(hl)
        cp " "
        jr z,measureSpace
        cp LinkEndSpace
        jr nz,measureCellWord
measureSpace
        inc hl
        jr measureSpaces
measureCellWord
        or a
        ret z
        cp CellBar
        jr z,measureBar
        ld a,d
        or e
        call nz,addSpace
measureGap
        call measureWord
        ex de,hl
        add hl,bc
        ld a,h
        cp 4
        jr c,measureWidth
        ld hl,1023
measureWidth
        ex de,hl
        jr measureSpaces
measureBar
        inc hl
        push hl
        ld hl,columnAt
        ld a,(hl)
        inc (hl)
        cp 2
        jr nc,measureBarDone
        add a,a
        add a,low columnW
        ld l,a
        assert low columnW <= #FC
        ld h,high columnW
        ld a,e
        sub (hl)
        inc hl
        ld a,d
        sbc a,(hl)
        jr c,measureBarDone
        ld (hl),d
        dec hl
        ld (hl),e
measureBarDone
        pop hl
        jr measureCell

        else
; measuredColumns: Carry and HL the alignment for the widths so far, or no carry and HL zero.
; B is the first row's bar count.
measuredColumns
        ld hl,(columnW)
        ld a,TextLeft+CodeInset+ColumnGap
        add a,l
        ld l,a
        jr c,measureNone
        dec b
        jr z,measureLast        ;one bar: two columns, the second the last
        djnz measureNone
        add a,h
        jr c,measureNone
        add a,ColumnGap
        jr c,measureNone
measureLast
        ld h,a
        cp TextLeft+ColumnsMost+1
        ret c
measureNone
        xor a
        ld h,a
        ld l,a
        ret

; measureRow measures Line's row: the widest of its first two cells kept (columnW), columnAt its bars. A row going
; on in the last column and the delimiter row none.
measureRow
        xor a
        ld (columnAt),a
        call itemRegular
        ld a,(lineTable)
        cp 3
        ret nc
        ld hl,Line
measureCell
        ld d,0
measureSpaces
        ld a,(hl)
        cp " "
        jr z,measureSpace
        cp LinkEndSpace
        jr z,measureSpace
        or a
        ret z
        cp CellBar
        jr z,measureBar
        ld a,d
        or a
        jr z,measureGap
        ld a,(spaceAdvance)
measureGap
        push af
        call measureWord
        pop af
        add a,e
        jr c,measureWide
        add a,d
        jr nc,measureWidth
measureWide
        sbc a,a                 ;255 at most
measureWidth
        ld d,a
        jr measureSpaces
measureBar
        inc hl
        push hl
        ld hl,columnAt
        ld a,(hl)
        inc (hl)
        cp 2
        jr nc,measureBarDone
        assert high columnAt == high (columnW+1)
        add a,low columnW
        ld l,a
        ld a,d
        cp (hl)
        jr c,measureBarDone
        ld (hl),a
measureBarDone
        pop hl
        jr measureCell
measureSpace
        inc hl
        jr measureSpaces

        endif

formatClassLine
        jp classLine

        macro TableSides
; A wrapped line keeps the same sides. Only the first item in a table gets the top edge.
prepareTableFrame
        ld a,(columnX)
        ifdef READER_WIDE
        ld hl,columnX+1
        or (hl)
        else
        or a
        endif
        ret z
        ld a,low (TextRight+1-CodeInset)
        call setTableLimit
        ld a,1
        ld (framedItem),a
        ld a,(tableTop)
        or a
        ret z
        ld hl,(cur+StatePos)
        ld a,h
        and #0F
        or l
        ret nz
        inc b
        inc c
        ld a,2
        ld (framedItem),a
        ret

paintTableSides
        dec a
        ld a,(itemY)
        call nz,tableEdge
        ifdef READER_WIDE
        ld de,TextLeft
        call fullHeightBar
        ld hl,(columnX)
        push hl
        call tableInnerBar
        pop de
        ld hl,(columnX+2)
        or a
        sbc hl,de
        add hl,de
        call nz,tableInnerBar
        ld de,TextRight+1
        else
        ld c,TextLeft
        call fullHeightBar
        ld a,(columnX)
        call tableInnerBar
        ld a,(columnX+1)
        ld hl,columnX
        cp (hl)
        call nz,tableInnerBar
        ld c,TextRight+1
        endif
        jp fullHeightBar

tableInnerBar
        ifdef READER_WIDE
        ld de,-CodeInset
        add hl,de
        ex de,hl
        else
        sub CodeInset
        ld c,a
        endif
        jp fullHeightBar

        endm

        macro tableFrameFinish
; A delimiter belongs to the preceding header. Structural HTML tags between rows carry no height.
finishTableRow
        call resetTableLimit
finishTableNext
        call nextLine
        call atEnd
        jr c,finishTableEdge
        call fetchLine
        ld a,(lineTable)
        or a
        jr z,finishTableEdge
        cp 5
        jr z,finishTableNext
        cp 4
        jp nz,itemFinish
        call appendTableEdge
        jp textNextLine
finishTableEdge
        call appendTableEdge
        jp itemFinish

appendTableEdge
        ld hl,itemHeight
        ld a,(hl)
        ifndef READER_NARROW
        add a,TableEdgeGap
        ld (hl),a
        endif
        inc (hl)
        ld hl,itemY
        add a,(hl)
        ld hl,drawItem
        inc (hl)
        dec (hl)
        ret z
tableEdge
        ifdef READER_WIDE
        ld de,TextLeft
        ld bc,TextRight-TextLeft+2
        else
        ld c,TextLeft
        ld b,TextRight-TextLeft+2
        endif
        jp hspan
        endm

        ifndef READER_NARROW
        tableFrameFinish
        endif

resetTableLimit
        ld a,low (TextRight+1)
setTableLimit
        ld (textFitLimit),a
        ld (textLongLimit),a
        ret
