; SPDX-License-Identifier: MIT (see LICENSE)
;
; The format, markdown: a line in Line told by its context lineCtx (a heading, a list's item, a quote, a fence and the
; code in it, a table's row, a rule, a paragraph or its next line) and its spans marked (reader-layout.asm: what a
; format gives). A context's first byte holds its flags (Ctx*): CtxOpen (the line before is a paragraph's or a list
; item's: a plain line goes on with it), the style the line ends in (its top bits, StyleBold<<4 on), CtxTable (the
; table's columns' x in the following bytes).

CtxFence        equ 1           ;inside a fence: delimiter byte and length word follow the flags
FenceCtxSize    equ 4
CtxBoldLow      equ 4           ;its bold opened by "_", CtxItalicLow its italic: the style it ends in, in the top bits
CtxItalicLow    equ 8
CtxIndent       equ 4           ;(CtxOpen off) the line before is an indented code's
CtxSetext       equ 8           ;(CtxOpen off) the line before is a heading over a line of "=" or "-": that line blank
CtxList         equ #80         ;in a list: past its blank lines, a line of 2 spaces' indent on is its item's
CtxTable        equ #10         ;(CtxOpen off) the line before is a table's, its column positions follow (columnX)
SplitCtx        equ 9           ;the next fragment is on this physical line
CommentCtx      equ CtxSize-1   ;a raw HTML comment goes on to the next physical line
OrderedDigitsMost equ 8


classLine
        xor a
        ld hl,lineOut
        ld de,lineOut+1
        ld bc,listOut-lineOut-1
        ld (hl),a
        call Ldi32+2*(32-(listOut-lineOut-1)) ;clear the context and the line flags up to listOut
        ld a,TextLeft
        ld (lineIndent),a
        ld a,(readSplit)
        ld (lineOut+SplitCtx),a
        ld hl,Line
        call countSpaces
        ld a,(plainText)
        or a
        jr z,classMarked
        ; a plain text's line: a paragraph as it is, blank if spaces alone
        ld a,(hl)
        or a
        jr z,classPlainKind
        ld a,(lineCtx+SplitCtx)
        ld (lineCont),a
        ld a,(readSplit)
        add a,a
        assert CtxOpen == 2
        ld (lineOut),a
        assert KindBlank == 0
        ld a,KindText
classPlainKind
        ld (lineKind),a
        ret
classMarked
        ld a,(lineCtx)
        ld c,a
        ld a,b
        cp 2
        sbc a,a
        cpl
        and c
        and CtxList
        ld (listOut),a          ;a list goes on past a line of 2 spaces' indent
        rr c
        jr nc,classOutside
        assert CtxFence == 1
        ld a,b
        cp 4
        jr nc,classCodeLine
        call isFence
        jr c,classCodeLine
        ld a,(lineCtx+1)
        cp c
        jr nz,classCodeLine
        ex de,hl
        ld bc,(lineCtx+2)
        sbc hl,bc
        ex de,hl
        jr c,classCodeLine
        call countSpaces
        ld a,(hl)
        or a
        jr z,classFence
classCodeLine
        ld hl,lineCtx
        ld de,lineOut
        ld bc,FenceCtxSize
        ldir
        ld a,KindCode
        ld (lineKind),a
        ret                     ;Line as it is
classFence
        ld a,KindFence
classEmpty
        ld (lineKind),a
        xor a
        ld hl,Line
        ld (hl),a
        ld (lineEnd),hl
        ret
classOutside
        ld a,(lineCtx+CommentCtx)
        or a
        jp nz,classCommentOpen
        ld a,(hl)
        or a
        jr nz,classFilled
        ld a,(lineCtx)          ;a blank line: a list goes on past it
        and CtxOpen|CtxIndent
        cp CtxIndent
        jr nz,classBlank
        call aheadIndent        ;an indented code's, its next line's too: the code's
        jr c,classBlank
        ld a,CtxIndent
        ld (lineOut),a
        ld a,KindCode
        jr classEmpty
classBlank
        ld a,(lineCtx)
        and CtxList
        ld (lineOut),a
classEmptyBlank
        xor a
        jr classEmpty
        assert KindBlank == 0
classFilled
        ld a,(lineCtx+SplitCtx)
        or a
        jp nz,classPlain
        ld a,(lineCtx)
        and CtxOpen|CtxSetext
        cp CtxSetext
        jr z,classEmptyBlank
        ld a,b
        cp 4
        jr nc,classIndented
        call isFence
        jr c,classQuotes
        ld b,c
        ld c,CtxFence
        ld (lineOut),bc
        ld (lineOut+2),de
        ld a,1
        ld (lineLevel),a        ;opening cap
        jr classFence

; 4 spaces' indent out of a paragraph and a list: a line of code, as it is past them
classIndented
        ld a,(lineCtx)
        and CtxOpen|CtxList
        jr nz,classQuotes
        ld a,CtxIndent
        ld (lineOut),a
        ld a,KindCode
        ld (lineKind),a
        ld hl,Line+4
        ld de,Line
        jp classCopy

classQuotes
        ld c,0
classQuote
        ld a,(hl)
        cp ">"
        jr nz,classQuoted
        inc c
        inc hl
        call countSpaces
        ld a,b
        or a
        jr z,classQuote
        dec b                   ;the space after ">" is the marker's
        jr classQuote
classQuoted
        ld a,c
        ld (lineQuote),a
        or a
        jr z,classBase
        ld e,a
        add a,a
        add a,a
        add a,e                 ;QuoteStep a bar
        assert QuoteStep == 5
        add a,TextLeft+2
        ld (lineIndent),a
classBase
        ld a,(hl)
        cp "<"
        jp z,classCommentStart
classBaseText
        or a
        jr nz,classHeading
        ld a,KindText           ;a quote's empty line
        jp classEmpty

classHeading
        cp "#"
        jr nz,classRule
        call runLength
        jr z,classRule
        ld a,c
        cp 7
        jr nc,classRule
        push hl
        call skipC
        ld a,(hl)
        pop de
        call isBlank
        jr z,classIsHeading
        ex de,hl
        ld a,(hl)
        jr classRule
classIsHeading
        ld a,c
        ld (lineLevel),a
        call countSpaces
        push hl
        call trimHeading
        pop hl
        jp classText

classRule
        cp "-"
        jr z,classRuleChar
        cp "*"
        jr z,classRuleChar
        cp "_"
        jr nz,classTable
classRuleChar
        push hl
        ld c,0
classRuleNext
        ld e,(hl)
        inc e
        dec e
        jr z,classRuleEnd
        inc hl
        cp e
        jr z,classRuleCount
        ld d,a
        ld a,e
        cp " "
        ld a,d
        jr z,classRuleNext
        pop hl                  ;another character: not a rule
        jr classTable
classRuleCount
        inc c
        jr classRuleNext
classRuleEnd
        pop hl
        ld e,a
        ld a,c
        cp 3
        ld a,e
        jr c,classTable
        ld a,KindRule
        jp classEmpty

classTable
        cp "|"
        jp nz,classBullet
        ; a delimiter row: the rule under the header
        ld a,4
        ld (lineTable),a
        push hl
        ld d,h                  ;(DE: no end but the line's 0)
        call delimRow
        pop hl
        ld a,KindRule
        jp nc,classEmpty
        ; a row: its "|"s (not after "\\") bars, the first and the last dropped, its cells marked as text; over a
        ; delimiter row the header (lineTable 2)
        push hl
        ld hl,(rawAt)
        ld de,(rawLeft)
        call delimRow
        pop hl
        ld a,2
        sbc a,0
        ld (lineTable),a
        push hl
        ld (hl),CellBar         ;the leading bar was already recognized by classTable
        inc hl
        ex de,hl
        ld hl,(lineEnd)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
classTableBar
        ld a,b
        or c
        jr z,classTableBars
        ld a,"|"
        cpir
        jr nz,classTableBars
        dec hl
        dec hl
        ld a,(hl)
        inc hl
        cp #5C
        jr z,classTableBarEscaped
        ld (hl),CellBar
classTableBarEscaped
        inc hl
        jr classTableBar

classTableBars
        pop de
        call trimSpaces
        dec hl
        ld a,(hl)
        cp CellBar
        inc hl
        jr nz,classTableEnd
        dec hl
        call trimSpaces
classTableEnd
        ld (hl),0
        ex de,hl
        ld a,(hl)
        cp CellBar
        jr nz,classTableText
        inc hl
        call countSpaces
        cp CellBar
        jr nz,classTableText
        ld a,(lineTable)
        dec a
        jr nz,classTableText
        ; its first cells empty (not the header's): the row goes on the last cell of the row before, its text in the
        ; last column
        ld a,3
        ld (lineTable),a
classTableEmpty
        inc hl
        call countSpaces
        cp CellBar
        jr z,classTableEmpty
classTableText
        jp classText

classCopy
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        or a
        jr nz,classCopy
        dec de
        ld (lineEnd),de
        ret

classBullet
        cp "-"
        jr z,classBulletChar
        cp "*"
        jr z,classBulletChar
        cp "+"
        jr nz,classOrdered
classBulletChar
        inc hl
        ld a,(hl)
        dec hl
        call isBlank
        jr nz,classPlain
        inc hl
        ld a,1
classItem
        ld (lineMark),a
        ld a,CtxList
        ld (listOut),a
        call countSpaces1
        ; the indent: a level each two spaces, four at most, the text a step past the marker
        ld a,(itemSpaces)
        ld c,1
        jp classIndentClamp

classOrdered
        call isDigit
        jr nz,classPlain
        push hl
        ld de,Mark
        ld c,0
classOrderedDigit
        ld a,(hl)
        call isDigit
        jr nz,classOrderedEnd
        ld (de),a
        inc de
        inc hl
        inc c
        ld a,c
        cp OrderedDigitsMost+1
        assert OrderedDigitsMost+1 <= MarkMost ;digits and the trailing dot
        jr c,classOrderedDigit
classOrderedNo
        pop hl
        jr classPlain
classOrderedEnd
        ld a,(hl)               ;(isDigit's no spoils A)
        cp "."
        jr z,classOrderedMark
        cp ")"
        jr nz,classOrderedNo
classOrderedMark
        inc hl
        ld a,(hl)
        call isBlank
        jr nz,classOrderedNo
        ld a,"."
        ld (de),a
        inc c
        ld a,c
        ld (markLength),a
        ; The number uses the regular face. Save its width with the parsed line for drawing.
        push hl
        ld hl,Mark
        ld d,high Advances+FontIdText
        ld b,a
        ld c,0
classOrderedWidth
        ld e,(hl)
        inc hl
        ld a,(de)
        add a,c
        ld c,a
        djnz classOrderedWidth
        ld (markWidth),a
        pop hl
        sub ListStep-3          ;space beyond the usual indent needed for the number and its gap
        jr c,classOrderedReady
        ld c,a
        ld a,(lineIndent)
        add a,c
        ld (lineIndent),a
classOrderedReady
        pop af                  ;the item's start dropped
        ld a,2
        jr classItem

classPlain
        ; a paragraph's next line (lazily, its quote or none), or a paragraph's first
        ld a,(lineCtx)
        and CtxOpen
        jr z,classParagraph
        ld a,(lineQuote)
        or a
        jr z,classGoesOn
        ld e,a
        ld a,(lineCtx+2)
        cp e
        jr nz,classParagraph
classGoesOn
        ld a,(lineCtx)
        and CtxList
        ld (listOut),a
        ld a,1
        ld (lineCont),a
        ld de,(lineCtx+1)
        ld (lineIndent),de
        jr classOpen
classParagraph
        push bc
        push hl
        call aheadSetext
        pop hl
        pop bc
        jr c,classParagraphPlain
        ld (lineLevel),a        ;over a line of "=" or "-" alone: a heading
        ld a,CtxSetext
        ld (lineOut),a
        jr classText
classParagraphPlain
        ld a,b
        ld (itemSpaces),a
        ld c,0
classIndentClamp
        srl a
        cp 4
        jr c,classIndent
        ld a,4
classIndent
        add a,c
        ; lineIndent += A steps
        ld e,a
        add a,a
        add a,e
        add a,a
        add a,a                 ;ListStep a level
        assert ListStep == 12
        ld e,a
        ld a,(lineIndent)
        add a,e
        ld (lineIndent),a
classOpen
        ld a,(listOut)
        or CtxOpen
        ld (lineOut),a
        ld de,(lineIndent)
        ld (lineOut+1),de
classText
        ld a,KindText
        ld (lineKind),a
        ; a paragraph's line ending in two spaces or "\\": a hard break (the "\\" cut)
        ld a,(lineOut+SplitCtx)
        or a
        jp nz,inline
        ld a,(lineOut)
        and CtxOpen
        jp z,inline
        push hl
        ld hl,(lineEnd)         ;(a paragraph's line is where it was read)
        dec hl
        ld a,(hl)
        cp "\\"
        jr nz,classBreakSpaces
        ld (hl),0
        jr classBreakSet
classBreakSpaces
        cp " "
        jr nz,classBreakNone
        dec hl
        cp (hl)
        jr nz,classBreakNone
classBreakSet
        ld (lineBreak),a
classBreakNone
        pop hl
        jp inline

; countSpaces: B the spaces at HL, HL past them. countSpaces1 keeps B, the spaces past it in C... a list's text after
; its marker: past them, B kept as the item's own (itemSpaces).
countSpaces
        ld b,0
countSpacesNext
        ld a,(hl)
        cp " "
        ret nz
        inc hl
        inc b
        jr countSpacesNext
countSpaces1
        ld a,b
        ld (itemSpaces),a
        jr countSpaces

; trimHeading cuts the heading's closing #s (after a space) and the spaces at its end (HL its text).
trimHeading
        ld d,h
        ld e,l
trimEnd
        ld a,(hl)
        or a
        jr z,trimBack
        inc hl
        jr trimEnd
trimBack
        call trimSpaces
        push hl
trimHashes
        ld a,l
        cp e
        jr nz,trimHash
        ld a,h
        cp d
        jr z,trimAll            ;all #s: none left
trimHash
        dec hl
        ld a,(hl)
        cp "#"
        jr z,trimHashes
        cp " "
        inc hl
        jr z,trimHashesCut
        pop hl                  ;a # of the text's own
        ld (hl),0
        ret
trimAll
trimHashesCut
        pop af
        call trimSpaces
        ld (hl),0
        ret
; trimSpaces moves HL back over the spaces before it, not past DE.
trimSpaces
        ld a,l
        cp e
        jr nz,trimSpace
        ld a,h
        cp d
        ret z
trimSpace
        dec hl
        ld a,(hl)
        cp " "
        jr z,trimSpaces
        inc hl
        ret

; isFence: NC for three or more matching delimiters. C the delimiter, DE the length, HL past the run.
; Keeps HL when there is no fence.
isFence
        ld a,(hl)
        cp "`"
        jr z,isFenceChar
        cp "~"
        scf
        ret nz
isFenceChar
        ld c,a
        push hl
        ld de,0
isFenceRun
        inc de
        inc hl
        cp (hl)
        jr z,isFenceRun
        ld a,d
        or a
        jr nz,isFenceFound
        ld a,e
        cp 3
        jr nc,isFenceFound
        pop hl
        ret
isFenceFound
        pop af
        or a
        ret

; runLength: C the characters A from HL on, Z for a run longer than 255 (HL, B, DE kept).
runLength
        push hl
        ld c,0
runLengthNext
        cp (hl)
        jr nz,runLengthEnd
        inc hl
        inc c
        jr nz,runLengthNext
runLengthEnd
        pop hl
        ret

; Skip the entire run at HL when its length does not fit in C.
skipLongRun
        ld a,(hl)
skipLongNext
        inc hl
        cp (hl)
        jr z,skipLongNext
        ret

; skipC: HL += C.
skipC
        ld a,l
        add a,c
        ld l,a
        ret nc
        inc h
        ret

; isBlank: Z if A is a space or the end. isDigit, isAlnum (a letter, a digit, any of #80 on), isPunct (ASCII's
; punctuation): Z if so. Keep all but AF.
isBlank
        cp " "
        ret z
        or a
        ret
isDigit
        cp "0"
        jr c,isNo
        cp "9"+1
        jr c,isYes
isNo
        or 1
        ret
isYes
        cp a
        ret
isAlnum
        cp #80
        jr nc,isYes
        call isDigit
        ret z
        or #20
        cp "a"
        jr c,isNo
        cp "z"+1
        jr c,isYes
        jr isNo
isPunct
        cp "!"
        jr c,isNo
        cp "/"+1
        jr c,isYes
        cp ":"
        jr c,isNo
        cp "@"+1
        jr c,isYes
        cp "["
        jr c,isNo
        cp "`"+1
        jr c,isYes
        cp "{"
        jr c,isNo
        cp "~"+1
        jr c,isYes
        jr isNo

        assert StyleBold == 1 && StyleItalic == 2 && StyleMono == 4 && StyleLink == 8 ;(inStyle's bits)
; inline marks the spans of the text at HL (to its 0), written from Line on (never past the place read): ** and __
; bold, * and _ italic (CommonMark's flanking: _ not within a word; opened where a closing run follows in the line),
; `...` code (its spaces HardSpace), [text](url) and ![text](url) the text as a link, \ before punctuation.
; Raw HTML comments are skipped outside code.
inline
        push hl
        ld hl,0
        assert boldChar == inStyle+1 && italicChar == inStyle+2 && codeOn == italicChar+1
        ld (inStyle),hl
        ld (italicChar),hl
        ld (linkEnd),hl
        pop hl
        ld de,Line
        ld a," "
        ld (prevChar),a
        ld a,(lineTable)
        cp 2
        jr nz,inlineHeadless
        ld a,StyleBold          ;a table's header: bold (the dropped "|"'s place for its code)
        ld (inStyle),a
        call emitStyle
inlineHeadless
        ; a paragraph's next line: the style the line before ends in
        ld a,(lineCont)
        or a
        jr z,inlineNext
        ld a,(lineCtx)
        ld c,a
        rrca
        rrca
        rrca
        rrca
        and StyleBold|StyleItalic|StyleMono
        jr z,inlineNext
        ld (inStyle),a
        ld (lineStyle),a
        ld a,"*"
        bit 2,c
        jr z,inlineBoldChar
        ld a,"_"
inlineBoldChar
        ld (boldChar),a
        ld a,"*"
        bit 3,c
        jr z,inlineItalicChar
        ld a,"_"
inlineItalicChar
        ld (italicChar),a
        ld a,(inStyle)
        and StyleMono
        jr z,inlineNext
        ld b,1                  ;a code span going on: its closing run sought from here
        ld (codeOn),a
        push hl
        ld (codeFrom),hl
        jp inlineCodeSeek
inlineNext
        ld a,(hl)
        cp "h"
        jp z,inlineBare
        cp "a"
        jr nc,inlineRun
        cp " "
        jr nz,inlineMarks
inlineRun
        ldi                     ;spaces, small letters, and the codes past them
        ld a,(hl)
        cp "h"
        jr z,inlineRunEnd
        cp "a"
        jr nc,inlineRun
        cp " "
        jr z,inlineRun
inlineRunEnd
        ld b,a
        dec hl
        ld a,(hl)
        inc hl
        ld (prevChar),a
        ld a,b

inlineMarks
        cp "h"
        jp z,inlineBare
        cp "<"
        jp z,inlineComment
        cp "["
        jr nc,inlineMarksHigh
        cp "*"+1
        jr nc,inlinePlain       ;uppercase letters, digits and ordinary punctuation above "*"
        cp "*"
        jp z,inlineEmphasis
        cp "!"
        jr z,inlineBang
        or a
        jr z,inlineDone
        jr inlinePlain
inlineMarksHigh
        jp z,inlineLink
        cp "]"
        jr z,inlineBracket
        cp "\\"
        jr z,inlineEscape
        cp "`"
        jp z,inlineCode
        cp "_"
        jp z,inlineEmphasis
        jr inlinePlain
inlineBang
        inc hl
        ld a,(hl)
        dec hl
        cp "["
        jp z,inlineImage
        ld a,"!"
inlinePlain
        ldi
        ld (prevChar),a
        jr inlineNext
inlineBracket
        push de
        ld de,(linkEnd)
        or a
        sbc hl,de
        add hl,de
        pop de
        jp z,inlineLinkEnd
        ld a,"]"
        jr inlinePlain
inlineEscape
        inc hl
        ld a,(hl)
        call isPunct
        jr z,inlinePlain
        dec hl
        ld a,"\\"
        jr inlinePlain
inlineDone
        ld a,(inStyle)
        or a
        jr z,inlineEnded
        ld c,a
        ld a,(lineOut)
        and CtxOpen
        jr z,inlineClose
        ; a paragraph's line: its style goes on to the next line (lineOut's top bits)
        ld a,c
        and StyleBold|StyleItalic|StyleMono
        add a,a
        add a,a
        add a,a
        add a,a
        ld c,a
        ld a,(boldChar)
        cp "_"
        jr nz,inlineCarryBold
        set 2,c
inlineCarryBold
        ld a,(italicChar)
        cp "_"
        jr nz,inlineCarryItalic
        set 3,c
inlineCarryItalic
        ld a,(lineOut)
        or c
        ld (lineOut),a
        jr inlineEnded
inlineClose
        xor a
        ld (inStyle),a
        call emitStyle
inlineEnded
        xor a
        ld (de),a
        ld (lineEnd),de
        ret

; emitStyle puts inStyle's code at DE (over a code just put before it). Keeps HL.
emitStyle
        ld a,e
        cp low Line
        jr nz,emitBack
        ld a,d
        cp high Line
        jr z,emitPut
emitBack
        dec de
        ld a,(de)
        and #F0
        cp StyleCode
        jr z,emitPut
        inc de
emitPut
        ld a,(inStyle)
        or StyleCode
        ld (de),a
        inc de
        ret

inlineLongRun
        ld a,(hl)
        ld (prevChar),a
inlineLongNext
        ldi
        cp (hl)
        jr z,inlineLongNext
        jp inlineNext

inlineCode
        call runLength
        jr z,inlineLongRun
        ld b,c                  ;the opening run
        push hl
        call skipC
        ld (codeFrom),hl
inlineCodeSeek
        ld a,(hl)
        or a
        jr z,inlineCodeNone
        cp "`"
        jr z,inlineCodeRun
        inc hl
        jr inlineCodeSeek
inlineCodeRun
        call runLength
        jr z,inlineCodeLong
        ld a,c
        cp b
        jr z,inlineCodeFound
        call skipC
        jr inlineCodeSeek
inlineCodeLong
        call skipLongRun
        jr inlineCodeSeek
inlineCodeNone
        pop hl
        ld a,(codeOn)
        or a
        jr nz,inlineCodeCarried
        ld a,b
        dec a
        jr nz,inlineCodeLit
        push bc
        push de
        push hl
        ld a,"`"
        ld (emChar),a
        ld c,1
        call rawCloser
        pop hl
        pop de
        pop bc
        jr nz,inlineCodeLit
        inc hl                  ;its closing run in the paragraph's next lines: on to the line's end
        ld a,1
        ld (codeOn),a
        call inlineCodeRest
        jr inlineCodeStyle
inlineCodeCarried
        call inlineCodeRest
        jr inlineCodePad
; inlineCodeRest: the span from HL to the line's end.
inlineCodeRest
        ld (codeFrom),hl
        xor a
        ld b,a
        ld c,a
        cpir
        dec hl
        ld (codeTo),hl
        ld (codeAfter),hl
        ret
inlineCodeLit
        ld a,"`"
inlineCodeLiteral
        ld (de),a
        inc de
        inc hl
        djnz inlineCodeLiteral
        ld (prevChar),a
        jp inlineNext
inlineCodeFound
        pop af                  ;the opening run's place dropped
        ld (codeTo),hl
        call skipC
        ld (codeAfter),hl       ;(the span's end code may take the closing run's place)
        ld hl,codeOn
        ld a,(hl)
        ld (hl),0
        or a
        jr nz,inlineCodePad     ;a span from the line's start: its style on, no code put
inlineCodeStyle
        ld hl,inStyle
        set 2,(hl)
        call emitStyle
inlineCodePad
        ; a space each side, both spaces, is the span's padding
        ld hl,(codeTo)
        dec hl
        ld a,(hl)
        cp " "
        jr nz,inlineCodeFrom
        ld hl,(codeFrom)
        ld a,(hl)
        cp " "
        jr nz,inlineCodeFrom
        push de
        ld de,(codeTo)
        dec de
        dec de
        or a
        sbc hl,de
        pop de
        jr nc,inlineCodeFrom    ;spaces alone
        ld hl,(codeFrom)
        inc hl
        ld (codeFrom),hl
        ld hl,(codeTo)
        dec hl
        ld (codeTo),hl
inlineCodeFrom
        ld hl,(codeFrom)
        ld bc,(codeTo)
inlineCodeCopy
        ld a,l
        cp c
        jr nz,inlineCodeByte
        ld a,h
        cp b
        jr z,inlineCodeEnd
inlineCodeByte
        ld a,(hl)
        cp " "
        jr nz,inlineCodeChar
        ld a,HardSpace
inlineCodeChar
        ld (de),a
        inc de
        inc hl
        jr inlineCodeCopy
inlineCodeEnd
        ld a,(codeOn)
        or a
        jr nz,inlineCodeOn
        ld hl,inStyle
        res 2,(hl)
        call emitStyle
inlineCodeOn
        ld a,"`"
        ld (prevChar),a
        ld hl,(codeAfter)
        jp inlineNext

inlineEmphasis
        ld (emChar),a
        call runLength
        jp z,inlineLongRun
        ld a,c
        ld (emLeft),a
        call skipC
        ld (emAfter),hl
        ld a,(hl)
        ld (emNext),a
        ld hl,0
        ld (canOpen),hl
        assert canClose == canOpen+1
        ld a,(emNext)
        call isBlank
        jr z,emNoOpen
        ld a,(emChar)
        cp "*"
        jr z,emOpenOk
        ld a,(prevChar)
        call isAlnum
        jr z,emNoOpen
emOpenOk
        ld hl,canOpen
        inc (hl)
emNoOpen
        ld a,(prevChar)
        call isBlank
        jr z,emNoClose
        ld a,(emChar)
        cp "*"
        jr z,emCloseOk
        ld a,(emNext)
        call isAlnum
        jr z,emNoClose
emCloseOk
        ld hl,canClose
        inc (hl)
emNoClose
        ld a,(inStyle)
        ld (emWas),a
        ld a,(emChar)
        ld c,a
        ld a,(canClose)
        or a
        jr z,emOpenBold
        ld a,(emLeft)
        cp 2
        jr c,emCloseItalic
        ld a,(inStyle)
        and StyleBold
        jr z,emCloseItalic
        ld a,(boldChar)
        cp c
        jr nz,emCloseItalic
        ld hl,inStyle
        res 0,(hl)
        ld hl,emLeft
        dec (hl)
        dec (hl)
emCloseItalic
        ld a,(emLeft)
        or a
        jr z,emOpenBold
        ld a,(inStyle)
        and StyleItalic
        jr z,emOpenBold
        ld a,(italicChar)
        cp c
        jr nz,emOpenBold
        ld hl,inStyle
        res 1,(hl)
        ld hl,emLeft
        dec (hl)
emOpenBold
        ld a,(canOpen)
        or a
        jr z,emRest
        ld a,(emLeft)
        cp 2
        jr c,emOpenItalic
        ld a,(inStyle)
        and StyleBold
        jr nz,emOpenItalic
        ld c,2
        call closerAhead
        jr nz,emOpenItalic
        ld hl,inStyle
        set 0,(hl)
        ld a,(emChar)
        ld (boldChar),a
        ld hl,emLeft
        dec (hl)
        dec (hl)
emOpenItalic
        ld a,(emLeft)
        or a
        jr z,emRest
        ld a,(inStyle)
        and StyleItalic
        jr nz,emRest
        ld c,1
        call closerAhead
        jr nz,emRest
        ld hl,inStyle
        set 1,(hl)
        ld a,(emChar)
        ld (italicChar),a
        ld hl,emLeft
        dec (hl)
emRest
        ld a,(emLeft)
        or a
        jr z,emStyle
        ld b,a
        ld a,(emChar)
emLiteral
        ld (de),a
        inc de
        djnz emLiteral
emStyle
        ld a,(inStyle)
        ld hl,emWas
        cp (hl)
        call nz,emitStyle
        ld a,(emChar)
        ld (prevChar),a
        ld hl,(emAfter)
        jp inlineNext

; closerAhead: Z if a run of emChar, C long at least, can close past emAfter in the line. Keeps DE.
closerAhead
        push de
        ld hl,(emAfter)
        ld b,c
closerSeek
        ld a,(hl)
        or a
        jr z,closerNone
        cp "\\"
        jr z,closerEscape
        ld a,(emChar)
        cp (hl)
        jr z,closerRun
closerNext
        inc hl
        jr closerSeek
closerEscape
        inc hl
        ld a,(hl)
        call isPunct
        jr z,closerNext
        jr closerSeek
closerRun
        call runLength
        jr z,closerLong
        ld a,c
        cp b
        jr c,closerSkip
        dec hl
        ld a,(hl)
        inc hl
        call isBlank
        jr z,closerSkip
        ld a,(emChar)
        cp "*"
        jr z,closerFound
        push hl
        call skipC
        ld a,(hl)
        pop hl
        call isAlnum
        jr nz,closerFound
closerSkip
        call skipC
        jr closerSeek
closerLong
        call skipLongRun
        jr closerSeek
closerNone
        ld c,b
        call rawCloser
        pop de
        ret
closerFound
        xor a
        pop de
        ret

inlineImage
        inc hl                  ;past "!"
inlineLink
        ld a,(linkEnd+1)
        or a
        jr nz,inlineLinkPlain   ;no link in a link
        push hl
        inc hl
inlineLinkSeek
        ld a,(hl)
        or a
        jr z,inlineLinkNone
        cp "]"
        jr z,inlineLinkClose
        inc hl
        jr inlineLinkSeek
inlineLinkClose
        ld (linkClose),hl
        inc hl
        ld a,(hl)
        cp "("
        jr nz,inlineLinkNone
inlineLinkUrl
        inc hl
        ld a,(hl)
        or a
        jr z,inlineLinkNone
        cp ")"
        jr nz,inlineLinkUrl
        inc hl
        ld (linkSkip),hl
        ld hl,(linkClose)
        ld (linkEnd),hl
        ld hl,inStyle
        set 3,(hl)
        pop hl
        inc hl
linkMdOpenPatch
        call emitStyle
        ld a,"["
        ld (prevChar),a
        jp inlineNext
inlineLinkNone
        pop hl
inlineLinkPlain
        ld a,(hl)
        jp inlinePlain
inlineLinkEnd
        ld hl,inStyle
        res 3,(hl)
linkMdClosePatch
        call emitStyle
        ld hl,0
        ld (linkEnd),hl
        ld hl,(linkSkip)
        ld a,")"
        ld (prevChar),a
        jp inlineNext

; rawCloser: Z if a run of emChar that can close (C long at least; a code span's exactly C) follows in the
; paragraph's next lines: the file's bytes past the line in the window, up to a blank line or a heading's, a quote's
; or a list item's.
rawCloser
        ld a,(lineOut)
        and CtxOpen
        jr z,aheadNone
        ld hl,(rawAt)
        ld de,(rawLeft)
aheadLine
        ld a," "
        ld (aheadPrev),a
aheadSpace
        call aheadByte
        jr c,aheadNone
        cp " "
        jr z,aheadSpace
        cp #0D
        jr z,aheadNone
        cp #0A
        jr z,aheadNone
        cp "#"
        jr z,aheadNone
        cp ">"
        jr z,aheadNone
        cp "-"
        jr z,aheadMark
        cp "+"
        jr z,aheadMark
        cp "*"
        jr nz,aheadChar
aheadMark
        ld b,a
        ld a,(hl)
        cp " "
        jr z,aheadNone
        ld a,b
aheadChar
        cp #0D
        jr nz,aheadLf
        ld a,(hl)
        cp #0A
        ld a,#0D
        jr nz,aheadLine         ;a CR alone ends the line (CR LF: the LF does)
aheadLf
        cp #0A
        jr z,aheadLine
        ld b,a
        ld a,(emChar)
        cp b
        jr z,aheadRun
        cp "`"
        ld a,b
        jr z,aheadRemember
        cp "\\"
        jr nz,aheadRemember
        call aheadByte
        jr c,aheadNone
        ld b,a
        call isPunct
        ld a,b
        jr nz,aheadChar
aheadRemember
        ld (aheadPrev),a
        call aheadByte
        jr nc,aheadChar
aheadNone
        or 1
        ret
aheadRun
        ld b,0
aheadRunNext
        inc b
        jr z,aheadLongRun
        call aheadByte
        jr c,aheadRunEnd
        push hl
        ld hl,emChar
        cp (hl)
        pop hl
        jr z,aheadRunNext
aheadRunEnd
        push af                 ;the byte past the run
        ld a,(emChar)
        cp "`"
        ld a,b
        jr z,aheadCode
        cp c
        jr c,aheadSkip
        ld a,(aheadPrev)
        call isBlank
        jr z,aheadSkip
        ld a,(emChar)
        cp "*"
        jr z,aheadFound
        pop af
        push af
        call isAlnum
        jr nz,aheadFound
        jr aheadSkip
aheadCode
        cp c
        jr z,aheadFound
aheadSkip
        ld a,(emChar)
        ld (aheadPrev),a
        pop af
        jr aheadChar
aheadFound
        pop af
        xor a
        ret
aheadLongRun
        ld a,(emChar)
        ld (aheadPrev),a
        ld b,a
aheadLongNext
        call aheadByte
        jr c,aheadNone
        cp b
        jr z,aheadLongNext
        jp aheadChar

; delimRow: NC if the line at HL (to a control character; DE bytes at most) is a table's delimiter row: "|", "-", ":"
; and spaces, a "|" and a "-" at least. Spoils AF, BC.
delimRow
        ld bc,0
delimRowNext
        call aheadByte
        jr c,delimRowEnd
        cp " "
        jr c,delimRowEnd
        jr z,delimRowNext
        cp ":"
        jr z,delimRowNext
        cp "-"
        jr z,delimRowDash
        cp "|"
        scf
        ret nz
        ld c,a
        jr delimRowNext
delimRowDash
        ld b,a
        jr delimRowNext
delimRowEnd
        ld a,b
        and c
        sub 1
        ret

; aheadByte: A the byte at HL, HL on, DE (the bytes left) less one; CF past them (A 0).
aheadByte
        ld a,d
        or e
        scf
        ret z
        dec de
        ld a,(hl)
        inc hl
        or a
        ret

; aheadIndent: NC if the next line not blank in the paragraph's window has 4 spaces' indent (or a tab).
aheadIndent
        ld hl,(rawAt)
        ld de,(rawLeft)
aheadIndentLine
        ld b,0
aheadIndentNext
        call aheadByte
        ret c
        cp #0A
        jr z,aheadIndentLine
        cp #09
        jr z,aheadIndentTab
        cp #0D
        jr z,aheadIndentLine
        cp " "
        jr nz,aheadIndentEnd
        inc b
        jr aheadIndentNext
aheadIndentTab
        ld b,4
aheadIndentEnd
        ld a,b
        cp 4
        ret

; aheadSetext: NC if the next line in the window is a run of "=" or "-" alone (spaces about it): A its heading's
; level, 1 or 2.
aheadSetext
        ld hl,(rawAt)
        ld de,(rawLeft)
aheadSetextSpace
        call aheadByte
        ret c
        cp " "
        jr z,aheadSetextSpace
        cp "="
        jr z,aheadSetextRun
        cp "-"
        scf
        ret nz
aheadSetextRun
        ld c,a
aheadSetextNext
        call aheadByte
        jr c,aheadSetextEnd
        cp c
        jr z,aheadSetextNext
aheadSetextTail
        cp #0A
        jr z,aheadSetextEnd
        cp #0D
        jr z,aheadSetextEnd
        cp " "
        scf
        ret nz
        call aheadByte
        jr nc,aheadSetextTail
aheadSetextEnd
        ld a,c
        sub "-"
        ld a,2
        ret z
        dec a
        ret


; At the start of text, skip full comment lines without ending the surrounding block.
classCommentStart
        ld a,(lineCtx)
        and CtxOpen|(StyleMono<<4)
        cp CtxOpen|(StyleMono<<4)
        jr z,classCommentLiteral
        call isComment
        jr nz,classCommentLiteral
classCommentOpen
        call seekMdComment
        jr c,classCommentEmpty
        call countSpaces
        or a
        jp nz,classBase
classCommentEmpty
        ld a,(lineOut+CommentCtx)
        push af
        ld hl,lineCtx
        ld de,lineOut
        ld bc,CommentCtx
        ldir
        pop af
        ld (de),a
        ld a,KindSkip
        jp classEmpty
classCommentLiteral
        ld a,"<"
        jp classBaseText

inlineComment
        call isComment
        jr nz,inlineCommentLiteral
        call seekMdComment
        jp nc,inlineNext
        xor a
        ld (lineBreak),a
        jp inlineDone
inlineCommentLiteral
        ld a,(inStyle)
        and StyleLink
        jr nz,inlineAngleLiteral
        push hl
        inc hl
        call webPrefix
        jr nz,inlineAngleMiss
        ld a,(hl)
        cp ">"
        jr z,inlineAngleMiss
        call webWord
        cp ">"
        jr nz,inlineAngleMiss
        ; Both angle brackets supply space for the link's style markers.
        ld b,h
        ld c,l
        pop hl
        inc hl
        push hl
        ld hl,inStyle
        set 3,(hl)
        call emitStyle
        pop hl
        call copyWebTo
        inc hl
        push hl
        ld hl,inStyle
        res 3,(hl)
        call emitStyle
        pop hl
        ld a,">"
        ld (prevChar),a
        jp inlineNext
inlineAngleMiss
        pop hl
inlineAngleLiteral
        ld a,"<"
        jp inlinePlain

; isComment: Z and HL at the first dash of "<!--" on a match, otherwise HL unchanged.
isComment
        push hl
        inc hl
        ld a,(hl)
        cp "!"
        jr nz,notMdComment
        inc hl
        ld a,(hl)
        cp "-"
        jr nz,notMdComment
        inc hl
        cp (hl)
        jr nz,notMdComment
        dec hl                  ;seek the closing run from the first dash
        pop af                  ;discard the saved start
        xor a
        ret
notMdComment
        pop hl
        ret

; seekMdComment: seekComment, a comment that goes on kept in the line's context.
seekMdComment
        call seekComment
        ret nc
        ld a,1
        ld (lineOut+CommentCtx),a
        ret


inlineBare
        ld a,(inStyle)
        and StyleLink
        jr nz,inlineBareMiss
        ld a,(prevChar)
        cp " "+1
        jr c,inlineBareStart
        call isPunct
        jr nz,inlineBareMiss
inlineBareStart
        push hl
        call webPrefix
        jr nz,inlineBarePop
        push hl                 ;at least one byte after the scheme
        call webWord
        and #FD
        cp "<"
        jr z,inlineBareFailed   ;another inline construct begins in this word
bareWebBack
        dec hl
        ld a,(hl)
        cp "*"
        jr z,bareWebBack
        cp "_"
        jr z,bareWebBack
        call linkTailCode
        jr nz,bareWebBack
        inc hl
        pop bc
        or a
        sbc hl,bc
        add hl,bc
        jr z,inlineBarePop
        jr c,inlineBarePop
        ld b,h
        ld c,l
        pop hl
        ld a,LinkStart
        ld (de),a
        inc de
        inc hl                  ;the link marker also draws the initial h
        call copyWebTo
        dec hl
        ld a,(hl)
        inc hl
        ld (prevChar),a
        ld a,(hl)
        or a
        jp z,inlineDone
        ld b,a
        call linkTailCode
        jp z,inlineNext         ;an emphasis delimiter belongs to the surrounding text
        ld (de),a
        inc de
        ld a,b
        ld (prevChar),a
        inc hl
        jp inlineNext
inlineBareFailed
        pop hl
inlineBarePop
        pop hl
inlineBareMiss
        ld a,"h"
        jp inlinePlain

; Copy from HL to the end BC, keeping the input at its first byte past the address.
copyWebTo
        push de
        ex de,hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        pop de
        ldir
        ret

; Check the web scheme at HL. Z and HL after it, otherwise NZ and discard HL.
webPrefix
        ld a,(hl)
        cp "h"
        ret nz
        inc hl
        ld a,(hl)
        cp "t"
        ret nz
        inc hl
        cp (hl)
        ret nz
        inc hl
        ld a,(hl)
        cp "p"
        ret nz
        inc hl
        ld a,(hl)
        cp "s"
        jr nz,webColon
        inc hl
        ld a,(hl)
webColon
        cp ":"
        ret nz
        inc hl
        ld a,(hl)
        cp "/"
        ret nz
        inc hl
        cp (hl)
        inc hl
        ret

webWord
        ld a,(hl)
        cp " "+1
        ret c
        cp ">"
        ret z
        cp "<"
        ret z
        inc hl
        jr webWord

; A punctuation or space byte maps to a control glyph that also turns the underline off.
; NZ for a recognised tail byte, A its code. Z otherwise.
linkTailCode
        push hl
        push bc
        ld hl,linkGlyphs+1
        ld bc,linkGlyphsEnd-linkGlyphs-1
        cpir
        ld a,StyleCode-1
        jr z,linkTailFound
        ld c,a
linkTailFound
        sub c
        pop bc
        pop hl
        ret
