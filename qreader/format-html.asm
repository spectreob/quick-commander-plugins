; SPDX-License-Identifier: MIT (see LICENSE)
;
; The format, HTML: a line in Line told by its context lineCtx and its spans marked (reader-layout.asm: what
; a format gives). readLine gives a block tag (tags below InFirst) a line of its own and ends a line past a br, so a
; line is a block tag alone, or text with inline tags, or a part of a long line. A block tag ends a paragraph and sets
; the context: a gap (p, a heading, a table, a quote, a list), a heading's level, a list's level and its numbers, a
; quote's bars, <pre>'s code lines; title, script and style hide the lines up to their closing tag. Text goes on in its
; paragraph across lines (CtxOpen), its spaces collapsed; b and strong bold, i, em, cite, var and dfn italic, code,
; kbd, tt and samp monospaced, a link's text underlined, an image's alt text shown, a table's row a line, its cells
; parted by bars; other tags, comments and declarations dropped, across lines too; entities (named and numeric) the
; characters readLine has for them. A line that shows nothing is KindSkip: no item.
; The context's first byte holds its flags (Ctx*; CtxOpen: a text line joins the paragraph) and in its top bits the
; style the next line starts in. Inside a table its column positions occupy bytes 1..4 and its quote moves into
; the high nibble of CtxDepthAt. The tag and entity names live in tags-html.asm.
; The code lies at FormatAt and takes the core's hooks (qreader.asm: pagesFormat).

CtxTag          equ 1           ;the line starts inside a tag: up to its ">" dropped
CtxComment      equ 4           ;inside a comment: up to "-->" dropped
CtxPre          equ 8           ;inside <pre>: code lines
CtxHideAt       equ 1           ;the hiding tag (its Act* less ActTitle, plus one; 0 none),
CtxLevelAt      equ 2           ;the heading's level (0 in a table's cell: columnX's second byte),
CtxIndentAt     equ 3           ;the open paragraph's text's x,
CtxQuoteAt      equ 4           ;the quotes' bars,
CtxDepthAt      equ 5           ;the lists' level,
CtxOrderedAt    equ 6           ;the levels whose lists are numbered: bit level-1,
CtxCountAt      equ 7           ;the item numbers of the levels 1..3 (deeper ones share the third),
CtxMoreAt       equ 10          ;table and list flags; CtxTag's open quote in bits 4..6
CtxRow          equ 1
CtxHeader       equ 2           ;underline the row when its closing tag is read
CtxItem         equ 4           ;a list item's mark waits for its text
CtxInTable      equ 8
CtxWidths       equ #80
        assert CtxQuoteAt == CtxIndentAt+1 && CtxMoreAt < CtxSize
DepthMost       equ 7
QuoteMost       equ 7
TagNameMost     equ 10          ;the longest name in tags

; A tag in Line: "<", its action, "/" if it closes, else " ", then its attributes (readTag). Block tags' actions:
ActFirst        equ 2           ;(1 is HardSpace's)
ActBreak        equ 2           ;the paragraph ends
ActGap          equ 3           ;and a gap
ActHeading      equ 4           ;h1..h6: 4..9
ActList         equ 10
ActOrdered      equ 11
ActItem         equ 12
ActPre          equ 13
ActQuote        equ 14
ActRule         equ 15
ActTitle        equ 16          ;title, script, style: hidden up to the closing tag
ActScript       equ 17
ActStyle        equ 18
ActBr           equ 19
ActRow          equ 23          ;unused inline action codes
ActTable        equ 25
; Inline tags' actions.
InNone          equ 20          ;dropped, an unknown tag too
InStyle         equ InNone      ;and the Style* bit
InImage         equ 29
InCell          equ 30
InHeadCell      equ 31
InFirst         equ InNone
        assert InStyle+StyleLink < InImage && InHeadCell < " "

PageLow         equ "?"         ;the characters below it are pageControl's, the letters stay the core's

pageControl
        cp " "
        jr z,pageSpace
        jr c,pageControlCode
        cp "<"
        jr z,readTag
        jp readPut
pageControlCode
        ld b,a
        ld a,(lineCtx+CtxMoreAt)
        rrca
        ld a,b
        jr nc,pageLineEnd
        cp #0A
        jr z,pageRowSpace
        cp #0D
        jr z,pageSpace
        jp readLf
pageRowSpace
        ld a,h
        cp #C0
        jp c,readEnd
        push hl
        dec hl
        ld bc,(chunkEnd)
        or a
        sbc hl,bc
        pop hl
        jp z,readEnd
        jr pageSpace
pageLineEnd
        cp #0D
        jp z,readCr
        jp readLf
; A long line (in Line's last page) ends at a space, the rest is the next line's.
pageSpace
        ld a,d
        cp high (Line+LineMost)-1
        ld a," "
        jp c,readPut
        jp readEnd

; The codings: 0 UTF-8, 1 Windows-1251, 2 cp866.
pageKeyCoding
        ld a,(coding)
        inc a
        cp 3
        jp c,keyCodingSet
        xor a
        jp keyCodingSet
pageCoding
        ld (coding),a
        ld hl,readUtf8
        or a
        jp z,codingSet
        ld hl,readWin
        dec a
        jp z,codingSet
        ld hl,readPut
        jp codingSet
pageCodingText
        ld a,(coding)
        ld hl,codingText
        or a
        jp z,codingShown
        ld hl,winText
        dec a
        jp z,codingShown
        ld hl,codingText+3
        jp codingShown
winText         db "WIN"

; readTag tells a tag (its "<" read) as it is read, so it may lie across the file's windows: in Line its name is its
; action. A block tag has a line of its own: a line with text before it ends at its "<", its own ends past its ">" and
; the line's end there (or at a LF: the tag goes on in the next line). A br ends the line past it. In a hidden part (a
; script) only its closing tag counts. "<" with no name past it is text.
readTag
        ld (tagAt),de
        ld a,d
        cp high (Line+LineMost)-1
        jr c,readTagFits
        ld a,e
        cp #F0
        jr c,readTagFits
        ld de,1                 ;no room for the name: the line ends before the "<"
        push de
        jp readTagEnd
readTagFits
        ld a,"<"
        ld (de),a
        inc de
        ld b,TagNameMost+1      ;the name and a character past it
        ld a,(hl)               ;a byte is read when it belongs to the name
        cp "/"
        jr z,readTagNext
readTagName
        ld a,(hl)
        cp "?"
        jr nc,readTagNext       ;(a letter)
        cp "0"
        jr c,readTagNamed
        cp "9"+1
        jr nc,readTagNamed
readTagNext
        ld (de),a
        inc de
        inc l
        call z,readCarry
        djnz readTagName
readTagNamed
        xor a
        ld (de),a
        push hl
        push de
tagAt           equ $+1
        ld hl,Line
        inc hl
        ld a,(hl)
        cp "/"
        push af
        jr nz,readTagLookup
        inc hl
readTagLookup
        call tagLookup
        ld b,a
        pop af
        ld c,"/"
        jr z,readTagCloses
        ld c," "
readTagCloses
        pop hl                  ;the name's end
        ld a,b
        or a
        jr nz,readTagTold
        ex de,hl
        pop hl
        jp readChar             ;text
readTagTold
        ld de,(tagAt)
        sbc hl,de
        ex (sp),hl              ;the bytes read
        inc de
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        ld a,(lineCtx+CtxHideAt)
        or a
        ld a,b
        jr z,readTagShown
        ld a,(lineCtx+CtxMoreAt)
        bit 3,a
        ld a,b
        jr nz,readTagShown
        ld a,(lineCtx+CtxHideAt)
        add a,ActTitle-1
        cp b
        jr nz,readTagInline
        ld a,c
        cp "/"
        jr z,readTagLine
readTagInline
        pop af
        jp readChar
readTagShown
        cp ActRow
        jr z,readTagLine
        cp ActTable
        jr z,readTagLine
        ld a,(lineCtx+CtxMoreAt)
        rrca
        ld a,b
        jr c,readTagInline      ;newlines and block tags inside a cell are part of its row
        cp InFirst
        jr nc,readTagInline
        cp ActBr
        jr z,readTagRest
readTagLine
        push hl
        ld hl,(tagAt)
readTagBlank
        ld a,l
        or a
        jr nz,readTagBefore
        ld a,h
        cp high Line
        jr z,readTagFirst       ;spaces alone before it
readTagBefore
        dec hl
        ld a,(hl)
        cp " "
        jr z,readTagBlank
        pop hl
readTagEnd
        ld de,(tagAt)
        call readEnd            ;the line ends before the tag: its bytes read again as the next line's
        pop de
        ld hl,(lineNext)
        or a
        sbc hl,de
        ld (lineNext),hl
        ret nc
        ld hl,lineNext+2
        dec (hl)
        ret
readTagFirst
        pop hl
readTagRest
        pop af
readTagChar
        ld a,(hl)
        inc l
        call z,readCarry
        cp " "+1
        jr c,readTagControl
readTagPut
        ld (de),a
        inc de
        cp ">"
        jr z,readTagLast
        ld a,d
        cp high (Line+LineMost)
        jr nz,readTagChar
        jp readEnd
readTagControl
        cp #0A
        jp z,readEnd
        ld a,d
        cp high (Line+LineMost)-1
        ld a," "
        jr c,readTagPut
        jp readEnd              ;a long line: the rest is the next line's
readTagLast
        ld a,(hl)
        cp #0D
        call z,readTagSkip      ;CR LF, a LF: the tag's
        cp #0A
        call z,readTagSkip
        jp readEnd
readTagSkip
        inc l
        call z,readCarry
        ld a,(hl)
        ret

; tagLookup: A the action of the name at HL (0-terminated, any case): InNone if it is not in tags, 0 if no name (its
; first character no letter). Spoils BC, DE, HL.
tagLookup
        ld a,(hl)
        or #20
        sub "a"
        cp 26
        jr nc,tagNoName
        push hl
        ld e,a
        ld d,0
        ld hl,tagGroups
        add hl,de
        ld e,(hl)
        add hl,de
        pop de
tagEntry
        ld b,d
        ld c,e
tagCompare
        inc de
        ld a,(hl)
        or a
        jr z,tagUnknown
        jp m,tagName
        ld a,(de)
        or #20
        cp (hl)
        inc hl
        jr z,tagCompare
tagMiss
        bit 7,(hl)
        inc hl
        jr z,tagMiss
tagNext
        ld d,b
        ld e,c
        jr tagEntry
tagName
        ld a,(de)
        or a
        ld a,(hl)
        inc hl
        jr nz,tagNext           ;a longer name
        and #7F
        ret
tagUnknown
        ld a,InNone
        ret
tagNoName
        xor a
        ret

; pageSign puts the code point A:C (readSign's).
pageSign
        push hl
        call signOf
readSignPut
        call putSign
        pop hl
        jp readChar

; putSign puts the character A at DE (putChar), below " " a text of signTexts': 0 none, 1 "...", 2 on. Spoils HL.
putSign
        cp " "
        jp nc,putChar
        or a
        ret z
        ld hl,signTexts
        ld b,a
putSignSeek
        bit 7,(hl)
        inc hl
        jr z,putSignSeek
        djnz putSignSeek
putSignNext
        ld a,(hl)
        and #7F
        call putChar
        bit 7,(hl)
        inc hl
        jr z,putSignNext
pageSignFound
        ret
; The texts of the signs cp866 has none for (their last letter's bit 7 set), the first unused.
signTexts
        db #80,"..","."+#80,"(c",")"+#80,"(r",")"+#80,"(tm",")"+#80,"-",">"+#80,"<","-"+#80,HardSpace+#80

; signOf: A the character of the code point A:C (0 none, 1.. a text of signTexts'): a page's own of pageSigns, else the
; viewers' (signSearch, its end pageSignFound's RET). Keeps DE. Spoils BC, HL.
signOf
        ld b,c
        ld c,a
        ld a,b
        cp #22
        ld a,c
        jr z,signPages
        cp #20
        jp z,signSearch         ;the quotes and dashes
signPages
        ld hl,pageSigns
signNext
        ld a,(hl)
        or a
        jp z,signSearch
        inc hl
        cp b
        ld a,(hl)
        inc hl
        jr nz,signMiss
        cp c
        ld a,(hl)
        ret z
signMiss
        inc hl
        jr signNext
; The code point's low and high byte, its character: the signs common in pages the fonts have no glyph for.
pageSigns
        db #A0,#00,7            ;a space with no break
        db #22,#20,"*"
        db #B7,#00,"-"
        db #D7,#00,"x"
        db #A9,#00,2            ;(c)
        db #AE,#00,3            ;(r)
        db #22,#21,4            ;(tm)
        db #92,#21,5            ;->
        db #90,#21,6            ;<-
        db #B0,#00,"o"
        db #B2,#00,"2"
        db #F7,#00,":"
        db 0

; Windows-1251: the letters, the signs of winSigns, the others as the code points of their number.
readWin
        cp #C0
        jr c,readWinSign
        sub #C0-#80
        cp #B0
        jp c,readPut
        add a,#E0-#B0
        jp readPut
readWinSign
        push hl
        ld hl,winSigns
        ld b,WinSigns
readWinSeek
        cp (hl)
        inc hl
        jr z,readWinFound
        inc hl
        djnz readWinSeek
        ld c,a
        xor a
        call signOf
        jp readSignPut
readWinFound
        ld a,(hl)
        jp readSignPut
winSigns
        db #A8,#F0,#B8,#F1,#96,#DE,#97,#DF,#93,#22,#94,#22,#84,#22,#91,"'",#92,"'",#85,1,#95,"*",#B9,#FC,#99,4
        db #A1,#93,#A2,#E3,#A5,#83,#B4,#A3,#AA,#85,#BA,#A5,#B2,"I",#B3,"i",#AF,"I",#BF,"i"
WinSigns        equ ($-winSigns)/2

; pageClassify tells the line from lineCtx, marks its spans in Line (lineEnd its marked string's zero); lineOut the
; context of the next line.
pageClassify
        ld hl,lineCtx
        ld de,lineOut
        ld bc,CtxSize
        ldir                    ;the context goes on but for what the line changes
        xor a
        ld (lineBreak),a
        ld (rowCellSeen),a
        ld hl,lineBreak
        ld de,lineBreak+1
        ld bc,listOut-lineBreak
        ldir                    ;the line's flags
        ld hl,Line
        ld a,(lineCtx+CtxHideAt)
        or a
        jr z,classShown
        ld a,(lineCtx+CtxMoreAt)
        bit 3,a
        jr nz,classShown
        ; hidden: its closing tag, which readTag puts at a line's start, shows the lines past it
        ld a,(lineCtx+CtxHideAt)
        ld c,a
        call skipBlanks
        cp "<"
        jr nz,classHidden
        inc hl
        ld a,(hl)
        sub ActTitle-1
        cp c
        jr nz,classHidden
        inc hl
        ld a,(hl)
        cp "/"
        jr nz,classHidden
        xor a
        ld (lineOut+CtxHideAt),a
        call seekTag
classHidden
        jp classSkip

classShown
        ld a,(lineCtx)
        rrca
        jr nc,classNoTag
        assert CtxTag == 1
        ld hl,lineOut
        dec (hl)                ;(set again if the tag doesn't end here)
        ld hl,lineOut+CtxMoreAt
        ld a,(hl)
        ld c,a
        and #8F
        ld (hl),a
        ld hl,Line
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 7
        jr z,classTagQuote
        or #20                  ;#22 or #27: the quote open where the line before ends
classTagQuote
        ld c,a
        call seekTagIn
        jp c,classSkip
classNoTag
        ld a,(lineCtx)
        and CtxComment
        jr z,classNoComment
        push hl
        ld hl,lineOut
        res 2,(hl)
        assert CtxComment == 4
        pop hl
        call seekTagComment
        jp c,classSkip
classNoComment
        push hl
        call skipBlanks
        cp "<"
        jr nz,classTextLine
        inc hl
        ld a,(hl)
        cp ActRow
        jr z,classBlock
        cp ActTable
        jr z,classBlock
        cp InFirst
        jr nc,classTextLine
        cp ActFirst
        jr c,classTextLine
        ld a,(lineCtx+CtxMoreAt)
        rrca
        ld a,(hl)
        jr nc,classBlock
classTextLine
        pop hl
        jp classSpans

; A block tag, its action A: the line is the tag alone.
classBlock
        pop de                  ;(the line's start)
        ld b,a
        inc hl
        ld c,(hl)               ;" ", "/" if it closes
        push bc
        call seekTag
        pop bc
        ld a,b
        cp ActRow
        jp z,blockRow
        cp ActTable
        jp z,blockTable
        cp ActBr
        jp z,classBr
        ld hl,lineOut
        res 1,(hl)              ;the paragraph ends
        assert CtxOpen == 2
        cp ActGap
        jp c,classSkip
        jp z,classGap
        cp ActTitle
        jp nc,blockHide
        sub ActHeading
        cp 6
        jr c,blockHeading
        add a,a
        ld e,a
        ld d,0
        ld hl,blockJumps-2*(ActList-ActHeading)
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,c
        cp " "                  ;Z: an opening tag
        jp (hl)

blockJumps
        dw blockList,blockList,blockItem,blockPre,blockQuote,blockRule
        assert ($-blockJumps)/2 == ActTitle-ActList

blockHeading
        inc a
        bit 0,c
        assert "/" == #2F && " " == #20
        jr z,blockHeadingLevel
        xor a                   ;closed
blockHeadingLevel
        ld (lineOut+CtxLevelAt),a
        jp classGap

blockList
        ld hl,lineOut+CtxDepthAt
        jr nz,blockListClosed
        ld a,(hl)
        cp DepthMost
        jr nc,blockListDeep
        inc (hl)
blockListDeep
        ld c,(hl)               ;the level
        ld a,b
        sub ActList
        ld d,a                  ;1: numbered
        ld b,c
        ld e,#80
blockListBit
        rlc e
        djnz blockListBit
        inc hl
        ld a,(hl)
        or e
        dec d
        jr z,blockListKind
        xor e
blockListKind
        ld (hl),a
        ld a,c
        cp 4
        jr nc,classSkip
        ld e,a
        ld d,0
        add hl,de
        assert CtxCountAt == CtxOrderedAt+1
        ld (hl),d               ;no items yet
        dec a
        jr nz,classSkip
        jr classGap             ;a list out of lists: a gap
blockListClosed
        xor a
        cp (hl)
        jr z,classSkip
        dec (hl)
        cp (hl)
        ld hl,lineOut+CtxMoreAt
        res 2,(hl)
        assert CtxItem == 4
        jr z,classGap
        jr classSkip

blockItem
        jr nz,classSkip
        ld a,(lineOut+CtxDepthAt)
        or a
        jr z,classSkip          ;out of lists: a line
        ld hl,lineOut+CtxMoreAt
        set 2,(hl)              ;its mark waits for its text
        assert CtxItem == 4
        call itemLevel
        jr z,classSkip          ;bullets
        inc (hl)
        jr classSkip

blockPre
        ld hl,lineOut
        res 3,(hl)
        assert CtxPre == 8
        jr nz,blockPreClosed
        set 3,(hl)
        ld a,1
        ld (lineLevel),a        ;opening cap
blockPreClosed
        ld a,KindFence
        jr classNothing

blockQuote
        ld hl,lineOut+CtxQuoteAt
        jr nz,blockQuoteClosed
        ld a,(hl)
        cp QuoteMost
        jr nc,classGap
        inc (hl)
        jr classGap
blockQuoteClosed
        ld a,(hl)
        or a
        jr z,classGap
        dec (hl)
        jr classGap

blockRule
        ld a,KindRule
        jr z,classNothing
        jr classSkip

blockHide
        ld a,c
        cp " "
        jr nz,classSkip
        ld a,b
        sub ActTitle-1
        ld (lineOut+CtxHideAt),a
classSkip
        ld a,(lineOut+CtxMoreAt)
        bit 3,a
        jr z,classSkipOutside
        ld a,5
        ld (lineTable),a        ;a structural line inside a table
classSkipOutside
        ld a,KindSkip
        jr classNothing
classGap
        xor a
        assert KindBlank == 0
classNothing
        ld hl,Line
        ld (hl),0
        ld (lineEnd),hl
classKind
        ld (lineKind),a
        ret

blockTable
        ld hl,lineOut
        res 1,(hl)              ;end the current paragraph
        ld hl,lineOut+CtxMoreAt
        ld a,c
        cp "/"
        jr z,blockTableClose
        bit 3,(hl)
        jr nz,classSkip
        set 3,(hl)
        ld a,(lineOut+CtxQuoteAt)
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,lineOut+CtxDepthAt
        or (hl)
        ld (hl),a
        xor a
        ld hl,lineOut+CtxHideAt
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        inc hl
        ld (hl),a
        jr classSkip
blockTableClose
        bit 3,(hl)
        jr z,classSkip
        ld a,(hl)
        and #74
        ld (hl),a
        ld a,(lineOut+CtxDepthAt)
        ld c,a
        and 7
        ld (lineOut+CtxDepthAt),a
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 7
        ld (lineOut+CtxQuoteAt),a
        xor a
        ld (lineOut+CtxHideAt),a
        ld (lineOut+CtxLevelAt),a
        jr classSkip

blockRow
        ld hl,lineOut+CtxMoreAt
        bit 3,(hl)
        jr z,classSkip
        res 0,(hl)
        ld a,c
        cp "/"
        jr z,blockRowEdge
        set 0,(hl)
        assert CtxRow == 1
blockRowEdge
        bit 1,(hl)
        jp z,classSkip
        res 1,(hl)
        assert CtxHeader == 2
        ld a,4
        ld (lineTable),a
        ld a,KindRule
        jr classNothing

; Column positions share the ordinary table layout and measurement with Markdown.
pageTableColumns
        ld a,(lineCtx+CtxMoreAt)
        ld hl,(lineCtx+1)
        ifdef READER_WIDE
        ld de,(lineCtx+3)
        endif
        rlca
        ret c
        call tableFirst
        ld (lineOut+1),hl
        ld (lineOut+3),de
        ld hl,lineOut+CtxMoreAt
        set 7,(hl)
        assert CtxWidths == #80
        ret

; itemLevel: HL the item number of the current list's level in lineOut; Z if its items have bullets.
itemLevel
        ld hl,lineOut+CtxDepthAt
        ld a,(hl)
        ld b,a
        inc hl
        ld e,(hl)               ;the numbered levels' bits
itemLevelBit
        rrc e
        djnz itemLevelBit       ;the level's: bit 7
        cp 4
        jr c,itemLevelCount
        ld a,3
itemLevelCount
        ld c,a
        add hl,bc
        assert CtxCountAt == CtxOrderedAt+1
        bit 7,e
        ret

; paragraphPlace: lineIndent and lineQuote for the line's text: the open paragraph's, else from the quotes and lists
; (TextLeft, a QuoteStep a bar and 2 past them, a ListStep a level).
paragraphPlace
        ld a,(lineCont)
        or a
        jr z,paragraphNew
        ld hl,(lineCtx+CtxIndentAt)
        ld (lineIndent),hl
        ret
paragraphNew
        ld a,(lineOut+CtxQuoteAt)
        ld (lineQuote),a
        ld c,TextLeft
        or a
        jr z,paragraphLists
        ld e,a
        add a,a
        add a,a
        add a,e
        assert QuoteStep == 5
        add a,TextLeft+2
        ld c,a
paragraphLists
        ld a,(lineOut+CtxDepthAt)
        ld e,a
        add a,a
        add a,e
        add a,a
        add a,a
        assert ListStep == 12
        add a,c
        ld (lineIndent),a
        ret

; A br: a hard break after nothing: the open paragraph's end of line or an empty row.
classBr
        ld hl,Line
        ld (hl),0
        ld (lineEnd),hl
        ld a,1
        ld (lineBreak),a
        ld a,(lineCtx)
        and CtxOpen
        ld (lineCont),a
spanBreaks
        ld a,(lineOut+CtxMoreAt)
        and CtxItem
        jr nz,spanPlaced        ;an item's mark waits for its text: no paragraph yet
        ld hl,lineOut
        set 1,(hl)
        assert CtxOpen == 2
spanPlaced
        call paragraphPlace
        ld a,1
        ld (lineCont),a         ;(no mark)
        jr spanKept

; Text at HL: its inline tags, entities, spaces collapsed, written from Line on (never past the place read), the line
; starting in the style the line before ends in. A style's code is put within a word or right before the next one.
; B: something shown put; C 0: at the start or past a space.
putStyle        equ boldChar    ;the style of the text put so far
rowCellSeen     equ italicChar
classSpans
        ld a,(lineCtx)
        ld c,a
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld (inStyle),a
        ld (putStyle),a
        ld (lineStyle),a
        ld a,c
        and CtxPre
        jp nz,classPreLine
        ld a,c
        and CtxOpen
        ld (lineCont),a
        ld de,Line
        ld bc,0
        call spanGo           ;to the line's end
        ld a,(lineCtx+CtxMoreAt)
        rrca
        jr c,spanTableRow
        ld a,(inStyle)
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(lineOut)
        and #0F
        or c
        ld (lineOut),a
        ld a,b
        or a
        jr nz,spanShown
        ; no text: a br's break, else no item
        ld a,(lineBreak)
        or a
        jr nz,spanBreaks
        jp classSkip
spanShown
        ld hl,lineOut+CtxMoreAt
        bit 2,(hl)
        assert CtxItem == 4
        jr z,spanPlace
        res 2,(hl)
        xor a
        ld (lineCont),a
        call paragraphPlace
        call itemMark
        jr spanOpen
spanPlace
        call paragraphPlace
spanOpen
        ld hl,lineOut
        set 1,(hl)
        assert CtxOpen == 2
spanKept
        ld hl,(lineIndent)
        ld (lineOut+CtxIndentAt),hl
        ld a,(lineOut+CtxLevelAt)
        ld (lineLevel),a
        ld a,KindText
        jp classKind

spanTableRow
        ld a,(lineTable)
        or a
        jr nz,spanTableHeader
        inc a
        ld (lineTable),a
        jr spanTablePlaced
spanTableHeader
        ld hl,lineOut+CtxMoreAt
        set 1,(hl)
spanTablePlaced
        ld a,TextLeft
        ld (lineIndent),a
        ld a,KindText
        jp classKind

spanSpace
        or a
        jr z,spanDone
        inc hl
        ld a,c
        or a
        jr z,spanGo           ;past a space or at the start: dropped
        ld a," "
        ld (de),a
        inc de
        ld c,0
spanGo
        ld a,(hl)
spanTest
        cp " "+1
        jr c,spanSpace
        cp "<"
        jr z,spanTag
        cp "&"
        jr z,spanEntity
spanPut
        dec c
        call nz,spanWordStart
        ld c,1
spanWord
        ld (de),a
        inc de
        inc hl
        ld a,(hl)
        cp "?"
        jr nc,spanWord
        jr spanTest
spanDone
        xor a
        ld (de),a
        ld (lineEnd),de
        ret

; A word's first character (kept).
spanWordStart
        push af
        push hl
        call spanStyle
        pop hl
        ld b,1
        pop af
        ret

; spanStyle puts the code of the style now, unless the text put is in it. Spoils AF, HL.
spanStyle
        ld a,(inStyle)
        ld hl,putStyle
        cp (hl)
        ret z
        ld (hl),a
        or StyleCode
        ld (de),a
        inc de
        ret

; An entity: its character, else the "&" as it is.
spanEntity
        push bc
        call entityChar
        pop bc
        jr c,spanPut
        or a
        jr z,spanGo
        cp " "
        jr z,spanEntitySpace
        dec c
        call nz,spanWordStart
        ld c,1
        push bc
        push hl
        call putSign
        pop hl
        pop bc
        jr spanGo
spanEntitySpace
        dec hl                  ;(the ";" for the space)
        jr spanSpace

spanTag
        inc hl
        ld a,(hl)
        cp " "
        jr nc,spanNoTag
        cp ActFirst
        jr c,spanNoTag
        inc hl                  ;" ", "/" if it closes
        cp InImage
        jp z,spanImage
        jr nc,spanCell
        cp ActBr
        jr z,spanBr
        sub InStyle
        jr z,spanDropped
        jr c,spanDropped
        ; a style, on or off
        push bc
        ld b,a
        ld a,(hl)
        cp "/"
        ld a,(inStyle)
        jr z,spanStyleOff
        or b
        jr spanStyleSet
spanStyleOff
        cpl
        or b
        cpl
spanStyleSet
linkHtmlPatch
        ld (inStyle),a
        pop bc
        ld a,c
        or a
        jr z,spanLinkGap
        push hl
        call spanStyle
        pop hl
        jr spanDropped
spanLinkGap
        ld a,b
        or a
        jr z,spanDropped
        ld a,(inStyle)
        and StyleLink
        jr nz,spanDropped
        push hl
        ld hl,putStyle
        bit 3,(hl)
        jr z,spanGapReady
        dec de
        ld a,(de)
        cp " "
        jr nz,spanGapKeep
        res 3,(hl)
        ld a,LinkEndSpace       ;this space follows the end of the link
        ld (de),a
spanGapKeep
        inc de
spanGapReady
        pop hl
spanDropped
        push bc
        call seekTag
        pop bc
        jp spanGo             ;(a tag that goes on: at the line's end)
spanNoTag
        cp "!"
        jr z,spanBang
        cp "?"
        jr z,spanDropped
        dec hl
        ld a,"<"
        jp spanPut
spanBang
        inc hl
        ld a,(hl)
        cp "-"
        jr nz,spanDropped
        call seekTagComment        ;(a comment that goes on: at the line's end)
        jp spanGo

spanBr
        ld a,1
        ld (lineBreak),a
        jr spanDropped

; Each opening cell tag contributes a separator after the first cell, even if a cell is empty.
spanCell
        ld a,(lineCtx+CtxMoreAt)
        rrca
        jr nc,spanDropped
        ld a,(hl)
        cp "/"
        jr z,spanDropped
        dec hl
        ld a,(hl)
        inc hl
        cp InHeadCell
        ld a,(inStyle)
        res 0,a
        jr nz,spanCellStyle
        set 0,a
        push af
        ld a,2
        ld (lineTable),a
        pop af
spanCellStyle
        ld (inStyle),a
        push hl
        ld hl,rowCellSeen
        bit 0,(hl)
        set 0,(hl)
        pop hl
        jr z,spanDropped
        ld a,c
        or a
        jr z,spanCellBar
        ld a," "
        ld (de),a
        inc de
spanCellBar
        ld a,CellBar
        ld (de),a
        inc de
        ld a," "
        ld (de),a
        inc de
        ld c,0
        jr spanDropped

; An image: its alt text in place of the tag.
spanImage
        ld a,(hl)
        or a
        jr z,spanDropped
        cp ">"
        jr z,spanDropped
        inc hl
        cp " "
        jr nz,spanImage
        push de
        ld de,altText
spanAltName
        ld a,(de)
        or a
        jr z,spanAlt
        inc de
        xor (hl)
        and ~#20
        inc hl
        jr z,spanAltName
        dec hl
        pop de
        jr spanImage
spanAlt
        pop de
        ld a,(hl)
        cp #22
        jr z,spanAltQuoted
        cp "'"
        jr nz,spanImage         ;(unquoted: rare, dropped)
spanAltQuoted
        ld (altQuote),a
        inc hl
spanAltChar
        ld a,(hl)
        or a
        jr z,spanAltOpen
altQuote        equ $+1
        cp #22
        inc hl
        jp z,spanDropped
        cp " "
        jr z,spanAltPut
        dec c
        call nz,spanWordStart
        ld c,1
        cp "&"
        jr nz,spanAltPut
        dec hl
        push bc
        call entityChar
        pop bc
        inc hl
        jr c,spanAltPut
        dec hl
        push hl
        call putSign
        pop hl
        jr spanAltChar
spanAltPut
        ld (de),a
        inc de
        jr spanAltChar
spanAltOpen
        push bc                 ;the text goes on in the next line: not shown there
        ld a,(altQuote)
        ld c,a
        call seekTagIn
        pop bc
        jp spanGo
altText         db "alt=",0

; A line in <pre>: as it is but its tags and comments dropped and its entities told.
classPreLine
        ld de,Line
preNext
        ld a,(hl)
        inc hl
        cp "<"
        jr z,preTag
        cp "&"
        jr z,preEntity
prePut
        ld (de),a
        or a
        jr z,preDone
        inc de
        jr preNext
preDone
        ld (lineEnd),de
        ld a,e
        or a
        assert low Line == 0
        jr nz,preShown
        ld a,d
        cp high Line
        jr nz,preShown
        dec hl
        sbc hl,de
        jp nz,classSkip         ;tags alone (</code> before </pre>): no row
preShown
        ld a,KindCode
        jp classKind
preTag
        ld a,(hl)
        cp "!"
        jr nz,preTagName
        call seekTagComment
        jr preNext
preTagName
        cp " "
        jr nc,preNoTag
        cp ActFirst
        jr c,preNoTag
        call seekTag
        jr preNext
preNoTag
        ld a,"<"
        jr prePut
preEntity
        dec hl
        call entityChar
        jr c,preAmp
        push hl
        call putSign
        pop hl
        jr preNext
preAmp
        inc hl
        jr prePut

; skipBlanks: HL past spaces, A the character there.
skipBlanks
        ld a,(hl)
        cp " "
        ret nz
        inc hl
        jr skipBlanks

; seekTag: HL past the tag's ">" (quoted values passed over), NC; none in the line: HL at its end, C, the tag (and its
; open quote) goes on in the next line. seekTagIn: C the quote open at HL, 0 none.
seekTagIn
        ld a,c
        or a
        jr nz,seekTagQuoted
seekTag
        ld a,(hl)
        inc hl
        cp ">"+1
        jr nc,seekTag
        cp ">"
        ret z                   ;(NC)
        ld c,a
        cp #22
        jr z,seekTagQuoted
        cp "'"
        jr z,seekTagQuoted
        or a
        jr nz,seekTag
        jr seekTagOpen          ;(C 0)
seekTagQuoted
        ld a,(hl)
        inc hl
        cp c
        jr z,seekTag
        or a
        jr nz,seekTagQuoted
seekTagOpen
        dec hl
        push hl
        ld hl,lineOut
        set 0,(hl)
        assert CtxTag == 1
        ld a,c
        and 7
        add a,a
        add a,a
        add a,a
        add a,a
        ld hl,lineOut+CtxMoreAt
        or (hl)
        ld (hl),a
        pop hl
        scf
        ret

; seekTagComment: seekComment, a comment that goes on kept in the line's context.
seekTagComment
        call seekComment
        ret nc
        push hl
        ld hl,lineOut
        set 2,(hl)
        pop hl
        ret

; isNameChar: NC if A is a letter (made lower case) or a digit, else C.
isNameChar
        cp "0"
        ret c
        cp "9"+1
        ccf
        ret nc
        or #20
        cp "a"
        ret c
        cp "z"+1
        ccf
        ret

; entityChar: the entity at HL (its "&"): NC, A its character (putSign's), HL past its ";"; else C, A "&", HL kept.
; Spoils BC. Keeps DE.
entityChar
        push de
        push hl
        inc hl
        ld a,(hl)
        cp "#"
        jr z,entityNumber
        ex de,hl
        ld hl,entities
entityEntry
        push de
entityCompare
        ld a,(de)
        xor (hl)
        and #7F
        jr nz,entityMiss
        inc de
        bit 7,(hl)
        inc hl
        jr z,entityCompare
        ld a,(de)
        cp ";"
        jr z,entityWhole
        call isNameChar
        jr nc,entityNext        ;a longer name
        dec de                  ;(old pages: no ";")
entityWhole
        inc de
        pop af
        ld a,(hl)
        ex de,hl
entityTold
        pop de                  ;(the "&")
        pop de
        or a
        ret
entityMiss
        bit 7,(hl)
        inc hl
        jr z,entityMiss
entityNext
        inc hl
        pop de
        ld a,(hl)
        or a
        jr nz,entityEntry
entityNone
        pop hl
        pop de
        ld a,"&"
        scf
        ret
; &#N; and &#xN;: DE the code point.
entityNumber
        inc hl
        ld de,0
        ld bc,10
        ld a,(hl)
        or #20
        cp "x"
        jr nz,entityDigit
        inc hl
        ld c,16
entityDigit
        ld a,(hl)
        inc hl
        cp ";"
        jr z,entityCode
        call isNameChar
        jr c,entityNone
        cp "a"                  ;(isNameChar's "a".."z", or a digit with bit 5 set)
        jr c,entityDecimal
        sub "a"-"0"-10
entityDecimal
        sub "0"
        cp c
        jr nc,entityNone
        push hl
        push bc
        ld hl,0
        ld b,c
entityTimes
        add hl,de
        djnz entityTimes
        ld c,a
        add hl,bc
        ex de,hl
        pop bc
        pop hl
        jr entityDigit
entityCode
        push hl
        call codeSign
        pop hl
        jr entityTold

; codeSign: A the character of the code point DE (ASCII, the Cyrillic letters, signOf's). Spoils BC, HL.
codeSign
        ld c,e
        ld a,d
        or a
        jr nz,codeCyrillic
        bit 7,e
        jr nz,codeOther
        ld a,e
        cp " "
        ret nc
        ld a," "
        ret
codeCyrillic
        cp #04
        jr nz,codeOther
        ld a,e
        sub #10
        cp #40
        jr nc,codeOther
        cp #30
        jr nc,codeCyrillicLow
        or #80                  ;U+0410..U+043F: #80..#AF
        ret
codeCyrillicLow
        add a,#E0-#30           ;U+0440..U+044F: #E0..#EF
        ret
codeOther
        ld a,d
        jp signOf

; itemMark: the item's bullet, or its number in Mark (its width in markWidth, the text past it).
itemMark
        call itemLevel
        ld a,1
        jr z,itemMarkSet        ;bullets
        ld a,(hl)
        ld de,Mark
        ld bc,100               ;B: a digit put
        call itemDigit
        ld c,10
        call itemDigit
        ld b,1
        ld c,1
        call itemDigit
        ld a,"."
        ld (de),a
        inc de
        ld a,e
        sub low Mark
        ld (markLength),a
        ld hl,Mark
        ld b,a
        ld d,high Advances+FontIdText
        ld c,0
itemMarkWidth
        ld e,(hl)
        inc hl
        ld a,(de)
        add a,c
        ld c,a
        djnz itemMarkWidth
        ld (markWidth),a
        sub ListStep-3          ;space beyond the usual indent needed for the number and its gap
        jr c,itemMarkNumbered
        ld c,a
        ld a,(lineIndent)
        add a,c
        ld (lineIndent),a
itemMarkNumbered
        ld a,2
itemMarkSet
        ld (lineMark),a
        ret
; itemDigit: A's digit of C (B: put even a zero), A the rest. Keeps HL.
itemDigit
        push hl
        ld l,"0"-1
itemDigitNext
        inc l
        sub c
        jr nc,itemDigitNext
        add a,c
        ld h,a
        ld a,l
        cp "0"
        jr nz,itemDigitPut
        inc b
        dec b
        jr z,itemDigitSkip
itemDigitPut
        ld (de),a
        inc de
        ld b,1
itemDigitSkip
        ld a,h
        pop hl
        ret

        include "tags-html.asm"
