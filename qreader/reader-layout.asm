; SPDX-License-Identifier: MIT (see LICENSE)
;
; Items and glyphs. An item is a row of the text's screen: a paragraph's (a heading's, a list item's, a quote's) line
; of words wrapped at the right edge, a fence's code line, a table's row, a rule, a fence's cap, the gap of empty
; lines. Its height is its kind's and its font's: the screen clips each item against the rows being drawn. A glyph of an
; FZX font is drawn at the pen's x by its baseline (the screen's drawGlyph).
;
; What a format gives, the same for all of them. Its classify tells the line in Line (0-terminated, its context in
; lineCtx) and gives:
; - lineKind (Kind*): a blank line, text, code as it is, a rule, a fence's cap, KindSkip for a line that shows nothing;
; - Line marked and lineEnd at its 0: a code StyleCode plus the Style* bits where the style changes (within a word or
;   right before one), HardSpace a space with no break, CellBar a bar between a row's cells;
LinkStart       equ 3           ;the "h" of an unadorned Markdown web address
LinkEndSpace    equ 4           ;space after an unadorned address, up to 11 punctuation codes follow

; - lineStyle: the style (Style* bits) the line starts in;
; - lineCont: the line goes on with the paragraph before it, in its item; lineBreak: a hard break after the line;
; - lineLevel (heading level 1..6, or 1 for an opening fence), lineIndent and lineQuote (the text's x and quote bars);
;   lineMark (1 a bullet, 2 the number in Mark, markLength characters, markWidth dots wide);
; - lineTable, for a table with aligned columns: 1 a row, 2 the header, 3 a row going on in the last column, 4 the
;   delimiter; the columns' x in columnX. With lineTable 0 columnX is 0 and a bar stands where the text brings it;
; - lineOut: the next line's context, CtxSize bytes, the first with CtxOpen if a paragraph goes on past the line. The
;   rest is the format's own.
; A line may be a part of a longer one of the file: lineNext, the offset of the next line, is the reader's to set
; (readLine and its hooks), so a format can end a line where it likes and go on from there.
; A format reads through hooks in the core, the first bytes of the places named format*: one that needs its own way
; there puts a jump over them at the start (format-html.asm: pageHooks).

StyleCode       equ #10         ;#10..#1F: the style from here on, its Style* bits
StyleBold       equ 1
StyleItalic     equ 2
StyleMono       equ 4           ;a code span
StyleLink       equ 8
HardSpace       equ 1           ;a code span's space: no break there
CellBar         equ 2           ;a table's "|" between cells: a bar
HeadingRuleRows equ 3
FenceBaseline   equ 8           ;eight rows above the baseline and two below
        assert FontCodeAscent <= FenceBaseline && FenceBaseline+FontCodeDescent <= CodePitch
        ifdef READER_NARROW
CodeInset       equ 7
        else
CodeInset       equ 3
        endif

KindBlank       equ 0
KindText        equ 1
KindCode        equ 2           ;a line of monospaced text within a frame
KindTable       equ 3           ;(none: a table's row is text, its delimiter row a rule)
KindRule        equ 4
KindFence       equ 5           ;a fence's line: the frame's cap
KindSkip        equ 8           ;a line with no item: the next line's item in its place
        assert (KindSkip&7) == KindBlank
CtxOpen         equ 2           ;lineOut: a paragraph goes on

setStyleKept
        pop hl
        ret

; Reset to the body face at the start of an item or a measured table row.
; A previous heading invalidates the style even if its style bits are zero.
itemRegular
        ld hl,baseFont
        xor a
        cp (hl)
        jr z,setStyle
        ld (hl),a
        inc hl
        ld (hl),#FF

; setStyle: the style A (Style* bits) and its font: a code span monospaced; in the body bold, else italic, else the
; text's; a heading its own. Keeps BC, DE, HL.
setStyle
        push hl
        ld hl,curStyle
        cp (hl)
        jr z,setStyleKept
        ld (hl),a
        bit 2,a
        assert StyleMono == 4
        ld l,FontIdCode
        jr nz,setFont
        ld l,a
        ld a,(baseFont)
        or a
        jr nz,setFontA
        ld a,l
        rrca
        ld l,FontIdBold
        jr c,setFont
        rrca
        ld l,FontIdItalic
        jr c,setFont
        ld l,FontIdText
setFont
        ld a,l
setFontA
        ld l,a
        add a,a
        add a,l
        ifdef READER_WIDE
        add a,low fontTable
        ld l,a
        ld a,high fontTable
        adc a,0
        ld h,a
        else
        assert low fontTable+FontIdHeading3*3+2 <= #FF
        add a,low fontTable
        ld l,a
        ld h,high fontTable
        endif
        ld a,(hl)
        ld (glyphPlane),a
        inc hl
        ld a,(hl)
        ld (glyphBaseBias),a
        inc hl
        ld a,(hl)
        ld (advanceHigh),a
        ld (measureAdvancePlane),a
        ifndef READER_WIDE
        ld (runAdvancePlane),a
        endif
        ld h,a
        ld l," "
        ld a,(hl)
        ld (spaceAdvance),a
        pop hl
        jp setGlyphBaseline

        ifdef READER_WIDE
; addSpace: DE moved by the space of the current font. Spoils A.
addSpace
        ld a,(spaceAdvance)
        add a,e
        ld e,a
        ret nc
        inc d
        ret
        endif

; charAdvance: A the pen's move for the character A in the current font (its advances' table). Keeps BC, DE, HL.
charAdvance
        push hl
        ld l,a
advanceHigh     equ $+1
        ld h,high Advances
        ld a,(hl)
        pop hl
        ret

        ifdef READER_WIDE
; BC is the word width (saturated at 1023), HL past it. Keeps DE, including the word's x.
measureWord
        push de
        ld de,0
measureFont
measureAdvancePlane equ $+1
        ld b,high Advances
measureNext
        ld a,(hl)
        cp " "+1
        jr c,measureCode
        inc hl
measureChar
        ld c,a
        ld a,(bc)
        add a,e
        ld e,a
        jr nc,measureNext
        inc d
        ld a,d
        cp 4
        jr c,measureNext
        ld de,1023
        jr measureNext
measureCode
        cp " "
        jr z,measureEnd
        cp LinkEndSpace
        jr z,measureEnd
        or a
        jr z,measureEnd
        cp CellBar
        jr nz,measureCodeOn
        ld a,d
        or e
        jr nz,measureEnd
        inc hl
        ld c,CellBar
        ld a,(bc)
        ld e,a
measureEnd
        ld b,d
        ld c,e
        pop de
        ret
measureCodeOn
        inc hl
        cp LinkStart
        jr c,measureChar
        cp StyleCode
        jr nc,measureStyle
        call linkTextGlyph
        jr measureChar
measureStyle
        and #0F
        call setStyle
        jr measureFont

        else
; measureWord: E the width of the word at HL (to a space, a table's bar or the end; a bar a word of its own; 255 at
; most), HL past it, the style at its end set. Spoils BC.
measureWord
        ld e,0
measureFont
measureAdvancePlane equ $+1
        ld b,high Advances
measureNext
        ld a,(hl)
        cp " "+1
        jr c,measureCode
        inc hl
measureChar
        ld c,a
        ld a,(bc)
        add a,e
        ld e,a
        jp nc,measureNext
        ld e,255
        jr measureNext
measureCode
        cp " "
        ret z
        cp LinkEndSpace
        ret z
        or a
        ret z
        cp CellBar
        jr nz,measureCodeOn
        inc e
        dec e
        ret nz
        inc hl
        ld c,a
        ld a,(bc)
        ld e,a
        ret
measureCodeOn
        inc hl
        cp LinkStart
        jr c,measureChar
        cp StyleCode
        jr nc,measureStyle
        call linkTextGlyph
        jr measureChar
measureStyle        ;HardSpace
        and #0F
        call setStyle
        jr measureFont

        endif
; Draw the word at HL, applying its style codes. Return HL at the measured end.
drawWord
        ld a,(curStyle)
        and StyleMono|StyleLink
        jr nz,drawUnderlined
        ifdef READER_WIDE
        jr drawRun
plainGlyph
        inc hl
        exx
        call drawGlyph
        exx
drawRun
        ld a,(hl)
        cp " "+1
        jr nc,plainGlyph
        cp HardSpace
        jr z,plainGlyph
runExit equ $+1
        jp drawWordNext

        else
drawRun
        ld a,(penX)
        rrca
        rrca
        rrca
        ld ixl,a                ;high three bits: phase, low five: screen byte
        jr plainNext

; Keep the text pointer in HL and the rotating pen in IXL throughout a plain or emphasis run.
plainGlyph
        inc hl
        exx
        call runGlyph
        exx
plainNext
        ld a,(hl)
        cp " "+1
        jr nc,plainGlyph
        cp HardSpace
        jr z,plainGlyph
        ld a,ixl
        rlca
        rlca
        rlca
        ld (penX),a
runExit         equ $+1
        jp drawWordNext

        endif

; Draw the run first, then underline its measured screen extent with one span.
drawUnderlined
        ifdef READER_WIDE
        ld de,(penX)
        else
        ld a,(penX)
        endif
drawUnderlinedFrom
        ifdef READER_WIDE
        push de
        else
        push af
        endif
        ld de,underlinedEnd
        ld (runExit),de
        jr drawRun
underlinedEnd
        ld de,drawWordNext
        ld (runExit),de
        ifdef READER_WIDE
        pop de
        push hl
        ld hl,(penX)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        else
        pop bc
        ld a,(penX)
        sub b
        ld c,b
        ld b,a
        push hl
        endif
linkSpanPatch
        call nz,underlineRun
        pop hl
        jr drawWordNext

underlineRun
        ld a,(baseY)
        inc a
        ld hl,curStyle
        bit 3,(hl)
        jp nz,hspan             ;the link's line also covers code inside it
        ifdef READER_WIDE
        dec bc
        else
        dec b
        endif
        ld hl,spanPattern
        ld (hl),#AA             ;even x from the screen's left edge
        call hspan
        ld a,#FF
        ld (spanPattern),a
        ret

drawWordNext
wordEnd equ $+1
        ld de,0
        ld a,l
        cp e
        jr nz,drawWordMore
        ld a,h
        cp d
        ret z
drawWordMore
        ld a,(hl)
        inc hl
        cp StyleCode
        jr c,drawWordChar
        cp StyleCode+16
        jr nc,drawWordChar
        and #0F
        call setStyle
        jp drawWord
drawWordChar
        cp LinkStart
        jr c,drawStyledChar
        cp StyleCode
        jr nc,drawStyledChar
        dec hl
        push hl
        push af
        call linkTextGlyph
        ld (hl),a
        call drawWord
        pop af
        ex (sp),hl
        ld (hl),a
        pop hl
        ret
drawStyledChar
        push hl
        call drawStyled
        pop hl
        jr drawWordNext

; Draw a list number's glyph or a table's cell separator and advance the pen.
        ifdef READER_WIDE
drawStyled
        cp CellBar
        jp nz,drawGlyph

drawStyledBar
        call charAdvance
        ld b,a
        ld a,(framedItem)
        or a
        ld a,b
        jr nz,advancePen
        push af
        srl a
        ld hl,(penX)
        call addToX
        ex de,hl
        call fullHeightBar
        pop af
advancePen
        ld hl,(penX)
        call addToX
        ld (penX),hl
        ret
addToX
        add a,l
        ld l,a
        ret nc
        inc h
        ret

        else
drawStyled
        cp CellBar
        jr z,drawStyledBar
        push af
        call drawGlyph
        pop af
        call charAdvance
        jr drawStyledAdvance
drawStyledBar
        call charAdvance
        ld (glyphAdvance),a
        ld a,(framedItem)
        or a
        jr nz,drawStyledMove
        ld a,(glyphAdvance)
        srl a
        ld hl,penX
        add a,(hl)
        ld c,a
        call fullHeightBar

drawStyledMove
        ld a,(glyphAdvance)
drawStyledAdvance
        ld hl,penX
        add a,(hl)
        ld (hl),a
        ret

        endif
; itemLay lays the item at cur out, drawn at row itemY if drawItem is set. Cur moves past the item, A its height.
; CF: the text's end.
itemLay
        call atEnd
        ret c
        call fetchLine
        call clearWrappedPosition
        call itemRegular
        ld a,(lineKind)
        or a
        jr z,itemBlank
        assert KindBlank == 0 && KindText == 1 && KindCode == 2 && KindTable == 3 && KindRule == 4
        dec a
        jp z,itemText
        dec a
        jr z,itemCode
        dec a                   ;(KindTable: none)
        dec a
        jr z,itemRule
        dec a
        jr nz,itemSkip
        assert KindFence == KindRule+1 && KindSkip > KindFence
        ld a,FenceHeight
        call itemStart
        ld a,(drawItem)
        or a
        jr z,itemNext
        ld a,(lineLevel)
        or a
        ld a,(itemY)
        jr z,fenceEdge
        add a,FenceHeight-1
fenceEdge
        call contentSpan
        jr itemNext

contentSpan
        ifdef READER_WIDE
        ld de,TextLeft
        ld bc,TextRight-TextLeft+1
        else
        ld c,TextLeft
        ld b,TextRight-TextLeft+1
        endif
        jp hspan
itemNext
        call nextLine
itemFinish
        ifdef READER_WIDE
        call endItemRaster
        endif
        ld a,(itemHeight)
        or a
        ret

itemSkip
        call nextLine
        jr itemLay

itemRule
        ld a,RuleHeight
        call itemStart
        ld a,(drawItem)
        or a
        jr z,itemNext
        ld a,(itemY)
        add a,RuleHeight/2
        ifdef READER_WIDE
        ld de,TextLeft
        ld bc,TextRight-TextLeft
        else
        ld c,TextLeft
        ld b,TextRight-TextLeft
        endif
        call hspan
        jr itemNext

itemBlank
        ld a,GapHeight
        call itemStart
itemBlankNext
        call nextLine
        call atEnd
        jr c,itemFinish
        call fetchLine
        ld a,(lineKind)
        and 7                   ;KindBlank or KindSkip
        jr z,itemBlankNext
        jr itemFinish

itemCode
        ld a,CodePitch
        call itemStart
        ld a,(drawItem)
        or a
        ifdef READER_WIDE
        jp z,codeScan
        else
        jr z,codeScan
        endif
        ld a,(lineOut)
        cp CtxIndent             ;indented Markdown code has no frame
        jr z,codeGlyphs
        ifdef READER_WIDE
        ld de,TextLeft
        call fullHeightBar
        ld de,TextRight
        else
        ld c,TextLeft
        call fullHeightBar
        ld c,TextRight
        endif
        call fullHeightBar
codeGlyphs
        xor a
        ld b,CodePitch
        call clipItem
        ld a,(itemY)
        add a,FenceBaseline
        call setBaseY
        ifdef READER_WIDE
        ld hl,TextLeft+CodeInset
        ld (penX),hl
        else
        ld a,TextLeft+CodeInset
        ld (penX),a
        endif
        ifdef READER_WIDE
        jp codeScan
        endif

        macro CodeLayout

codeScan
        ld a,StyleMono
        call setStyle
        ld hl,(cur+StatePos)
        ld a,h
        and #0F
        ld h,a
        ld de,Line
        add hl,de
        push hl
        ld bc,RawColumns
        xor a
        cpir
        jr nz,codeRowEnd
        dec hl                  ;the terminating zero is not a glyph
codeRowEnd
        ex (sp),hl
        ld a,(drawItem)
        or a
        jr z,codeFitted
        pop de
        ld a,(de)
        push af
        xor a
        ld (de),a
        push de
        call rawLine
        pop hl
        pop af
        ld (hl),a
        push hl
codeFitted
        pop hl
        push hl
codeRemainder
        ld a,(hl)
        inc hl
        cp " "
        jr z,codeRemainder
        pop hl
        or a
        jr z,codeLastRow
        ld a,(drawItem)
        or a
        jr z,codeKeep
        push hl
        call cutMark
        pop hl
codeKeep
        call statePos
        call clipRegion
        jp itemFinish
codeLastRow
        call clipRegion
        jp itemNext

rawLine
        ld a,(hl)
        or a
        ret z
        push hl
        call drawStyled
        pop hl
        inc hl
        jr rawLine
        endm

        ifndef READER_WIDE
        CodeLayout
        endif

; Draw one vertical line for the current item, clipped to the rows on screen.
fullHeightBar
        ld a,(itemHeight)
        ifdef READER_WIDE
        ld ixl,a
        ld bc,1
        ld a,(itemY)
        jp rectangle
        else
        ld b,a
        ld a,(itemY)
        jp vbar
        endif

; Remember the height and clear the rows this item may touch before drawing it.
itemStart
        ld (itemHeight),a
        ld a,(drawItem)
        or a
        ret z
        ifdef READER_WIDE
        jp beginItemRaster
        else
        ld a,(itemY)
        ld hl,itemHeight
        add a,(hl)
        add a,GlyphsBelow
        jp clearTo
        endif

; nextLine: cur at the next line's start, with its context.
nextLine
        ld hl,lineNext
        ld de,cur+StateOff
        call copy3
        xor a
        ld (de),a
        inc de
        ld a,(wrappedWidth)
        ld (de),a
        inc de
        assert StatePos == StateOff+3 && StateCtx == StatePos+2 && lineOut == lineNext+3
        jp copyCtx

; statePos: cur at HL in Line (the line's offset and context), the style there (curStyle) in its place's top bits.
statePos
        ld de,Line
        or a
        sbc hl,de
        ld a,(curStyle)
        add a,a
        add a,a
        add a,a
        add a,a
        or h
        ld h,a
        ld (cur+StatePos),hl
        ld hl,lineOff
        ld de,cur+StateOff
        call copy3
        inc de
        inc de
        assert lineCtx == lineOff+3 && StateCtx == StateOff+5
        jp copyCtx

; The embedded Mono face has a constant advance.
        ifdef READER_NARROW
RawColumns equ (TextRight-TextLeft-2*CodeInset-1)/8
        else
        ifdef READER_WIDE
RawColumns equ (TextRight-TextLeft-2*CodeInset-1)/6
        else
RawColumns equ (TextRight-TextLeft-2*CodeInset)/6
        endif
        endif
        ifndef READER_NARROW
TableEdgeGap    equ 4           ;three rows of descenders and a clean row
        assert TableEdgeGap == GlyphsBelow+1
        endif

itemText
        ld a,(wrappedWidth)
        or a
        jp nz,wrapTable
itemTextNormal
        ld a,(lineLevel)
        or a
        ld b,TextPitch
        ld c,BodyBase
        jr z,itemTextFont
        ld l,FontIdHeading1
        ld b,FontHeading1Height
        ld c,FontHeading1Nominal
        dec a
        jr z,itemHeading
        ld l,FontIdHeading2
        ld b,FontHeading2Height
        ld c,FontHeading2Nominal
        dec a
        jr z,itemHeading
        ld l,FontIdHeading3
        ld b,FontHeading3Height
        ld c,FontHeading3Nominal
itemHeading
        ld h,#FF
        ld (baseFont),hl        ;the heading's face must be selected afresh
        assert curStyle == baseFont+1
        assert !(FontIdHeading1&2) && !(FontIdHeading2&2) && (FontIdHeading3&2)
        ld a,l
        cpl
        and 2
        jr itemTextSpace
itemTextFont
        xor a
itemTextSpace
        ld (headingSpace),a
        xor a
        ld (framedItem),a
        assert high (TextRight+1) == high (TextRight+1-CodeInset)
        ld a,(lineTable)
        or a
        call nz,prepareTableFrame
        ld a,c
        ld (baseOffset),a
        ld a,b
        ifndef READER_NARROW
        ld hl,framedItem
        inc (hl)
        dec (hl)
        jr z,tableRasterReady
        add a,TableEdgeGap      ;reserve room for the bottom extension of the sides
tableRasterReady
        endif
        call itemStart
        ld a,(itemY)
        ld hl,baseOffset
        add a,(hl)
        ld (baseY),a
        ld a,(drawItem)
        or a
        jr z,textNoMarks
        call setGlyphBaseline
        ifndef READER_WIDE
        call glyphClipMode
        endif
        call itemMarks
        ld a,(framedItem)
        or a
        call nz,paintTableSides
textNoMarks
        ld a,(framedItem)
        ifndef READER_NARROW
        or a
        jr z,tablePitchReady
        ld hl,itemHeight
        dup TableEdgeGap
        dec (hl)                ;keep the ordinary pitch between table rows
        edup
tablePitchReady
        endif
        neg
        sbc a,a
        and CodeInset
        ld hl,lineIndent
        add a,(hl)
        ifdef READER_WIDE
        call smallPen
        else
        ld (penX),a
        endif
        ld hl,columnX
        ld (columnNext),hl
        ld hl,(cur+StatePos)
        ld a,(lineTable)
        or a
        jr z,textIndented
        cp 3
        jr z,textHang           ;a row going on in the last column: all of it there
        ld a,h
        and #0F
        or l
        jr z,textIndented
textHang
        ; a table's row's next screen rows: in its last aligned column, else a hanging indent
        ifdef READER_WIDE
        ld de,(columnX+2)
        ld a,d
        or e
        jr nz,textHangX
        push hl
        ld hl,(penX)
        ld de,TableHang
        add hl,de
        ex de,hl
        pop hl
textHangX
        ld (penX),de
        else
        ld a,(columnX+1)
        or a
        jr nz,textHangX
        ld a,(penX)
        add a,TableHang
textHangX
        ld (penX),a
        endif
textIndented
        ld a,h
        and #0F
        or l
        ld a,(lineStyle)        ;from the line's start
        jr z,textStyled
        ld a,h
        rrca
        rrca
        rrca
        rrca
        and #0F
textStyled
        call setStyle
        ld a,h
        and #0F
        ld h,a
        ld de,Line
        add hl,de
textFirstWord
        ld a,1
        ld (firstWord),a
        jr textSpaces
textSpace
        inc hl
textSpaces
        ld a,(hl)
        cp " "
        jr z,textSpace
        cp LinkEndSpace
        jr nz,textWord
        call linkTextGlyph
        jr textSpace
textWord
        or a
        jp z,textLineEnd
        ld (wordAt),hl
        ld a,(curStyle)
        ld (wordStyle),a
        ifdef READER_WIDE
        ld a,(firstWord)
        or a
        ld de,(penX)
        call z,addSpace
textFit
        ld a,(hl)
        cp CellBar
        jr nz,textFitGo
        call textCellStyle
        ld hl,(columnNext)
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld a,b
        or c
        jr z,textBarAt
        inc hl
        ld (columnNext),hl
        ld (penX),bc
        ld hl,(wordAt)
        inc hl                  ;the frame already paints the separator
        jr textFirstWord
textBarAt
        ld hl,(wordAt)
textFitGo
        call measureWord
        ex de,hl
        push hl
        add hl,bc
        ld a,l
textFitLimit equ $+1
        cp low (TextRight+1)
        ld a,h
        sbc a,high (TextRight+1)
        jr nc,textWideOverflow
        ld b,h
        ld c,l
        pop hl
        ex de,hl
        else
        ld a,(firstWord)
        or a
        ld a,(penX)
        jr nz,textFit
        ld c,a
        ld a,(spaceAdvance)
        add a,c
        jp c,textFull
textFit
        ld d,a                  ;the word's place
        ld a,(hl)
        cp CellBar
        jr nz,textFitGo
        call textCellStyle
        ld hl,(columnNext)
        ld a,(hl)
        or a
        jr z,textBarAt
        inc hl
        ld (columnNext),hl
        ld (penX),a
        ld hl,(wordAt)
        inc hl                  ;start the cell without adding a word space
        jr textFirstWord
textBarAt
        ld hl,(wordAt)
textFitGo
        call measureWord
        ld a,d
        add a,e
        jr c,textOverflow
textFitLimit equ $+1
        cp TextRight+1
        jr nc,textOverflow
        ld e,a
        endif
        ld a,(drawItem)
        or a
        jr nz,textDraw
        ifdef READER_WIDE
        ld (penX),bc
        else
        ld a,e
        ld (penX),a
        endif              ;measureWord has already left the ending style set
textPlaced
        xor a
        ld (firstWord),a
        jr textSpaces
textDraw
        call drawFittedWord
        jr textPlaced
drawFittedWord
        ld (wordEnd),hl
        ld a,(wordStyle)
        ld hl,curStyle
        cp (hl)
        call nz,setStyle
        ld a,(firstWord)
        or a
        jr nz,textGapDone
        ld a,(wordStyle)
        and StyleMono|StyleLink
        jr z,textGapDone
        ld b,a
        ld hl,(wordAt)
        ld a,(hl)
        cp StyleCode
        jr c,textGapUnderline
        cp StyleCode+16
        jr nc,textGapUnderline
        and b
        jr z,textGapDone
textGapUnderline
        ; A collapsed space between words of the same code span or link.
        ifdef READER_WIDE
        ld hl,(penX)
        ld (penX),de
        ex de,hl
        else
        ld a,(penX)
        ld c,a
        ld a,d
        ld (penX),a
        ld a,c
        endif
        ld hl,(wordAt)
        jp drawUnderlinedFrom
textGapDone
        ifdef READER_WIDE
        ld (penX),de
        else
        ld a,d
        ld (penX),a
        endif
        ld hl,(wordAt)
        jp drawWord
        ifdef READER_WIDE
textWideOverflow
        pop hl
        endif
textOverflow
        ld a,(wordStyle)
        call setStyle
textFull
        ld a,(firstWord)
        or a
        jr nz,textLong
        ld hl,(wordAt)
textBreak
        call statePos
        ld a,(framedItem)
        or a
        call nz,resetTableLimit
        jp itemFinish
; a word wider than the line: as many of its characters as fit, one at least
textLong
        call fitLongWord
        jr c,textLongBreak
        jr textLongDone
fitLongWord
        ifdef READER_WIDE
        ld hl,(penX)
        ld (longPen),hl
        else
        ld a,(penX)
        ld (longPen),a
        endif
        ld hl,(wordAt)
        xor a
        ld (placed),a
textLongNext
        ld a,(hl)
        cp " "
        jr z,fitLongDone
        cp LinkEndSpace
        jr z,fitLongDone
        cp CellBar
        jr nz,textLongNotBar
        ld a,(wrappedWidth)
        or a
        jr nz,fitLongDone
        ld a,CellBar
textLongNotBar
        or a
        ret z
        cp LinkStart
        jr c,textLongChar
        cp StyleCode
        jr nc,textLongStyle
        call linkTextGlyph
        jr textLongChar
textLongStyle
        cp StyleCode+16
        jr nc,textLongChar
        and #0F
        call setStyle
        inc hl
        jr textLongNext
textLongChar
        call charAdvance
        ld c,a
        ld a,(placed)
        or a
        jr z,textLongPut
        ifdef READER_WIDE
        push hl
        ld hl,(penX)
        ld a,c
        call addToX
textLongLimit equ $+1
        ld de,TextRight+1
        or a
        sbc hl,de
        pop hl
        jr nc,fitLongBreak
        else
        ld a,(penX)
        add a,c
        jr c,fitLongBreak
textLongLimit equ $+1
        cp TextRight+1
        jr nc,fitLongBreak
        endif
textLongPut
        ld a,1
        ld (placed),a
        inc hl
        ifdef READER_WIDE
        ld a,c
        push hl
        call advancePen
        pop hl
        else
        ld a,(penX)
        add a,c
        ld (penX),a
        endif
        jr textLongNext
fitLongDone
        or a
        ret
fitLongBreak
        scf
        ret

textLongDone
        call drawLong
        xor a
        ld (firstWord),a
        jp textSpaces
textLongBreak
        call drawLong
        jp textBreak

; Draw a fitted prefix using the same runs as a word that fits in full.
drawLong
        ld a,(drawItem)
        or a
        ret z
        ifdef READER_WIDE
longPen equ $+1
        ld de,0
        ld (penX),de
        else
longPen equ $+1
        ld a,0
        ld (penX),a
        endif
        ld a,(wordStyle)
        call setStyle
        ld (wordEnd),hl
        ld a,(hl)
        push af
        ld (hl),0
        push hl
        ld hl,(wordAt)
        call drawWord
        pop hl
        pop af
        ld (hl),a
        ret

; the line's end: its paragraph's next line (a plain one) goes on in this item
textLineEnd
        ld a,(framedItem)
        or a
        jp nz,finishTableRow
        ld a,(lineOut)
        and CtxOpen
        jr z,textNextLine
        ld a,(lineBreak)
        or a
        jr nz,textHardLine      ;a hard break starts a new screen row
        call nextTextLine
        jr c,textHeadingEnd
        ld a,(lineStyle)
        call setStyle
        ld hl,Line
        jp textSpaces

; Find the next physical line of this text element, past markup with no rows. Carry ends the element.
nextTextLine
        call nextLine
        call atEnd
        ret c
        call fetchLine
        ld a,(lineKind)
        cp KindSkip
        jr z,nextTextLine
        cp KindText
        jr nz,textNoContinuation
        ld a,(lineCont)
        or a
        ret nz
textNoContinuation
        scf
        ret
textHeadingEnd
        ld a,(headingSpace)
        or a
        jp z,itemFinish
        ld hl,itemHeight
        ld a,(hl)
        add a,HeadingRuleRows
        ld (hl),a
        ld a,(drawItem)
        or a
        jp z,itemFinish
        ifdef READER_WIDE
        call endItemRaster
        endif
        ld a,(itemHeight)
        ld hl,itemY
        add a,(hl)
        push af
        call clearTo
        pop af
        sub 2
        ld hl,spanPattern
        ld (hl),#AA
        call contentSpan
        ld a,#FF
        ld (spanPattern),a
        jp itemFinish

textHardLine
        ld a,(headingSpace)
        or a
        jr z,textNextLine
        call nextTextLine
        jp nc,itemFinish        ;leave the rule to the continuation's last line
        jr textHeadingEnd
textNextLine
        call nextLine
        jr textHeadingEnd

; itemMarks draws the item's quote bars and, on its item's first row, a list's bullet or number.
itemMarks
        ld a,(lineQuote)
        or a
        jr z,itemMarksBullet
        ld b,a
        ld c,TextLeft
itemMarksBar
        push bc
        ld a,(itemHeight)
        ld b,a
        ld a,(itemY)
        call vbar
        pop bc
        ld a,c
        add a,QuoteStep
        ld c,a
        djnz itemMarksBar
itemMarksBullet
        ld hl,(cur+StatePos)
        ld a,h
        and #0F
        or l
        ret nz
        ld a,(lineCont)
        or a
        ret nz
        ld a,(lineMark)
        or a
        ret z
        dec a
        jr nz,itemMarksNumber
        ld a,(lineIndent)
        sub 7
        ifdef READER_WIDE
        ld e,a
        ld d,0
        push de
        ld bc,2
        ld a,(baseY)
        sub 4
        call hspan
        pop de
        ld bc,2
        ld a,(baseY)
        sub 3
        jp hspan
        else
        ld c,a
        push bc
        ld b,2
        ld a,(baseY)
        sub 4
        call hspan
        pop bc
        ld b,2
        ld a,(baseY)
        sub 3
        jp hspan
        endif
itemMarksNumber
        ld a,(markWidth)
        ld e,a
        ld a,(lineIndent)
        sub 3
        sub e
        ifdef READER_WIDE
        call smallPen
        else
        ld (penX),a
        endif
        ld hl,Mark
        ld a,(markLength)
        ld b,a
itemMarksDigit
        push bc
        ld a,(hl)
        inc hl
        push hl
        call drawStyled
        pop hl
        pop bc
        djnz itemMarksDigit
        ret

        ifdef READER_WIDE
smallPen
        ld (penX),a
        xor a
        ld (penX+1),a
        ret
        endif

; An address ends at the cell boundary, including a bar adjacent to its last character.
textCellStyle
        push hl
        ld hl,curStyle
        res 3,(hl)
        ld a,(hl)
        ld (wordStyle),a
        pop hl
        ret

; Only the Markdown parser writes these control glyphs. The link bit does not change font metrics.
linkTextGlyph
        cp LinkStart
        push af
        ld a,(curStyle)
        res 3,a
        jr nz,linkGlyphStyle
        set 3,a
linkGlyphStyle
        ld (curStyle),a
        pop af
        push hl
        ld hl,linkGlyphs-LinkStart
        add a,l
        ld l,a
        jr nc,linkGlyphByte
        inc h
linkGlyphByte
        ld a,(hl)
        pop hl
        ret

linkGlyphs
        db "h .,!?:;)]}",#22,"'"
linkGlyphsEnd
        assert LinkStart+linkGlyphsEnd-linkGlyphs == StyleCode
