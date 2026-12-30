; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text: the file read by 16K windows into page 0 (FnRead), a line at a time decoded into Line (UTF-8 to cp866 by
; the viewers' table, or cp866 as it is), 0-terminated, then told and marked by the format (classify).

; mapText and mapFonts put the file's window (page 0) or the fonts (page 1) at #C000. Keep BC, DE, HL.
mapText
        ld a,(mapped)
        or a
        ret z
        xor a
        jr mapPage
mapFonts
        ld a,(mapped)
        or a
        ret nz
        inc a
mapPage
        ld (mapped),a
        push hl                 ;the argument replaces L, FnPage preserves the register pairs
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

; loadWindow reads the file's 16K at block HL into page 0 (left at #C000). A read error exits with QC's message.
loadWindow
        push hl
        ifdef READER_ATM
        ld a,#FF
        ld (shownPercent),a
        call screenRead
        else
        ifdef READER_WIDE
        call showWait
        call screenRead
        else
        call screenRead
        call showWait           ;a read takes seconds on a floppy
        endif
        endif
        pop hl
        ld (window),hl
        ld d,0
        ld bc,#4000
        ld a,plugin.FnRead
        call plugin.Call
windowReadDone
        jr c,windowReadFailed
        xor a
        ld (mapped),a
        ifndef READER_WIDE
        ld a,2
        endif
        jp curtainAgain         ;the rest of a page drawn hidden again
windowReadFailed
        cp plugin.ErrEnd
        jr nz,windowExitError
        ld hl,earlyEof
windowTextError
        ld a,plugin.ValError
        call plugin.Put
windowExitError
        ld a,plugin.ReasonError
        ifdef READER_WIDE
        jp screenExitReason
        else
        jp plugin.Exit
        endif
earlyEof
        db "Early EOF","."+#80

; atEnd: CF if cur's offset is at the text's end or past it.
atEnd
        ld hl,(cur+StateOff)
        ld de,(textLength)
        or a
        sbc hl,de
        ld a,(cur+StateOff+2)
        ld hl,textLength+2
        sbc a,(hl)
        ccf
        ret

; fetchLine puts the line at cur's offset, with cur's context, into Line (told and marked), unless it is there.
; Leaves the fonts at #C000.
fetchLine
        ld de,lineOff
        call sameLine
        ret z
        ifdef READER_WIDE
        call fetchRaw
        call classify
        jp mapFonts

PositionRing    equ #FE00
        assert FontHeadingsEnd <= PositionRing

tableMemoLive   db 0

clearLineMemo
        xor a
        ld (tableMemoLive),a
        ld (wrapCacheMeasure+3),a
        ld (wrapCachePaint+3),a
        ret
        else
        ld a,(parsedEnabled)
        or a
        jr z,fetchUncached
        call findParsed
        ret z
fetchUncached
        call fetchRaw
        call classify
        jr rememberParsed

; Recent lines: offset and context, parsed metadata, the list mark and the marked string.
; For a table, the parsed metadata also carries its column widths.
LineCache       equ #F800
ParsedCount     equ 2
ParsedStride    equ 672
ParsedMeta      equ rawLeft+2-lineOff ;with the bytes past the line, for a table's next row
ParsedMost      equ ParsedStride-ParsedMeta-2
        assert LineCache+ParsedCount*ParsedStride <= #10000
parsedEnabled   db 0
parsedLive      db 0
; A table fit can borrow the recent-line cache for one complete marked row.
TableLine       equ LineCache
        assert TableLine+ParsedMeta+2+LineMost <= LineCache+ParsedCount*ParsedStride

clearLineMemo
        xor a
        ld (parsedLive),a
        cpl
        ld (TableMemo+3),a
        xor a
        ld (wrapCacheMeasure+3),a
        ld (wrapCachePaint+3),a
        ret

findParsed
        ld a,(parsedLive)
        or a
        jr z,parsedMiss
        call mapFonts
        ld de,LineCache
        call sameLine
        ret nz
        ld hl,LineCache
loadParsed
        ld de,lineOff
        ld bc,ParsedMeta
        ldir
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld de,Line
        ldir
        dec de
        ld (lineEnd),de
        xor a
        ret
parsedMiss
        or 1
        ret

rememberParsed
        call mapFonts
        ld a,(parsedEnabled)
        or a
        ret z
        call parsedSize
        ld de,ParsedMost+1
        sbc hl,de
        ret nc                  ;leave longer lines in the current-line buffer only
        add hl,de
        ld b,h
        ld c,l
        ld hl,LineCache
        call storeParsed
        ld a,1
        ld (parsedLive),a
        ret

; Size of the marked line, including its terminator. Carry is clear.
parsedSize
        ld hl,(lineEnd)
        ld de,Line-1
        or a
        sbc hl,de
        ret

; Copy the current marked line and its metadata to HL, with BC its length including the zero.
storeParsed
        push bc
        ex de,hl
        ld hl,lineOff
        ld bc,ParsedMeta
        ldir
        pop bc
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        ld hl,Line
        ldir
        ret
        endif

MarkMost        equ 11          ;reserve the remaining byte of the list mark's cache space for markWidth

; fetchRaw reads cur's line into Line, not told yet. The next lines tell its kind (a heading's underline, a table's
; delimiter row, a style's end): a line at the window's end is read from the next window, unless the file ends in this
; one.
LinesAhead      equ 4           ;256-byte blocks from the line on
fetchRaw
        ld hl,cur+StateOff
        ld de,lineOff
        call copy3
        inc hl
        inc hl
        assert lineCtx == lineOff+3 && StateCtx == StateOff+5
        call copyCtx
        call mapText
        ld hl,lineOff
        call windowOf
        jr nc,readLine
        cp #C0+WindowBlocks-LinesAhead
        jr c,readLine
        ld a,(chunkEnd+1)       ;0: the file goes on past the window
        or a
        jr nz,readLine
        ld bc,-WindowOverlap    ;the lines above stay in it, to scroll back to
        add hl,bc
        add hl,de
        jr readWindowAlign

; copy3 copies 3 bytes from HL to DE, copyCtx a context (CtxSize); HL and DE past them.
copyCtx
        ld bc,CtxSize
        jp Ldi32+2*(32-CtxSize)
copy3
        ld bc,3
        jp Ldi32+2*(32-3)

; Same file offset and format context as cur; DE points at an offset followed by a context.
sameLine
        ld hl,cur+StateOff
        ld b,StatePos-StateOff
        call sameBytes
        ret nz
        inc hl
        inc hl
        assert StateCtx == StatePos+2
        ld b,CtxSize
; sameBytes: Z if B bytes at HL and DE are the same.
sameBytes
        ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz sameBytes
        ret

; A line starting before the window belongs near the end of its replacement.
; A line starting past the window belongs at its start. Round down to a FAT sector.
WindowBlocks    equ #40
WindowOverlap   equ #0E         ;the 3.5K of neighbouring text kept around a seam
WindowAdvance   equ WindowBlocks-WindowOverlap
        assert (WindowAdvance & 1) == 0
readWindowMiss
        add hl,de
        jr nc,readWindowAlign
        ld de,-WindowAdvance
        add hl,de
        jr c,readWindowAlign
        ld hl,0
readWindowAlign
        res 0,l
        call loadWindow
        ; and on into readLine

; readLine decodes the line at lineOff into Line, up to its end: LF, CR LF or a CR alone (TAB to the next fourth column,
; other control codes a space), 0-terminated; lineNext is the offset of the next line or fragment.
readLine
        xor a
        ld (readSplit),a
        ld hl,lineOff
        call windowOf
        jr nc,readWindowMiss
        ld h,a
        ld l,c
        push hl
        ld de,(lineOff)
        ld a,(lineOff+2)
        ld c,a
        ld hl,(textLength)
        or a
        sbc hl,de
        ld a,(textLength+2)
        sbc a,c
        pop de                  ;DE = the line's address, A:HL = bytes left in the file
        push de
        ld b,a
        xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a                  ;DE = room in the window
        ld a,b
        call chunkLimit
        pop hl
        call chunkSet
        ld de,Line
readChar
        ld a,(hl)
        inc l
        jr z,readInputCarry
readByte
        or a
codingJump      equ $+1
        jp m,readUtf8           ;patched for cp866: jp m,readPut
formatLow       equ $+1
        cp " "                  ;the characters below it are formatControl's
        jr c,formatControl
readPut
        ld (de),a
        inc e
        jr nz,readChar
        inc d
        ld a,d
        cp high (Line+LineMost)
        jr nz,readChar
formatFull
        jp mdFull

readInputCarry
        call readCarry
        jr readByte

formatControl
        cp #0D
        jr nz,readLf
readCr
        ld a,(hl)
        cp #0A
        jr z,readChar           ;CR LF: the LF ends the line
        jr readEnd              ;a CR alone ends it
readLf
        cp #0A
        jr z,readEnd
        cp #09
        ld a," "
        jr nz,readPut
readTab
        call putChar
        jr nz,readTabAlign
        inc de                  ;putChar left DE on the last space
        jr formatFull
readTabAlign
        ld a,e
        and 3
        ld a," "
        jr nz,readTab
        jr readChar

mdFullWord
        pop de
        pop hl
mdFullEnd
        ld a,1
        jr readEndSplit
readEnd
        xor a
readEndSplit
        ld (readSplit),a
        xor a
        ld (de),a
        ld (lineEnd),de
        ld (rawAt),hl
        ex de,hl
        ld hl,(chunkEnd)
        or a
        sbc hl,de
        ld (rawLeft),hl         ;the bytes past the line in the window
        ex de,hl
        inc de
        ld a,d
        or e
        jr z,readAtEof          ;the LF past the file's end
        ld a,h
        cp #C0
        jr c,readAtEof          ;refillEnd returned the LF outside the window
        ; Combine the window's block with the byte offset within it.
        ld de,(window)
        ld a,h
        and #3F
        add a,e
        ld h,a
        ld (lineNext),hl
        ld a,d
        adc a,0
        ld (lineNext+2),a
        ret
readAtEof
        ld hl,0
        ld (rawLeft),hl
        ld hl,textLength
        ld de,lineNext
        jp copy3

; windowOf: HL is the offset's block relative to the window in DE, C its byte within the block.
; Carry if loaded, with A the high byte of its address in RAM.
windowOf
        ld c,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,(window)
        or a
        sbc hl,de
        sbc a,a
        or h
        ret nz
        ld a,l
        add a,#C0
        ccf
        ret

; putChar puts A at DE, DE moved on unless Line is full (Z). Keeps BC, HL.
putChar
        ld (de),a
        inc e
        ret nz
        inc d
        ld a,d
        cp high (Line+LineMost)
        ret nz
        dec de                  ;full: the last place written over
        ret

readUtf8
        cp #D0
        jr nz,readUtf8Other
        ld a,(hl)
        sub #90
        cp #30
        jr nc,readD0Sign
        or #80                  ;U+0410..U+043F: #80..#AF
        inc l
        call z,readCarry
        jp readPut
readD0Sign
        add a,#10
        cp #10
        jr nc,readBad
        jr readCyrSign

readUtf8Other
        cp #D1
        jr z,readD1
        cp #C2
        jr c,readBad
        cp #E0
        jr c,read2
        cp #F0
        jr c,read3
        cp #F5
        jr c,read4
readBad
        ld a,"?"
        jp readPut

readD1
        ld a,(hl)
        sub #80
        cp #10
        jr nc,readD1Sign
        or #E0                  ;U+0440..U+044F: #E0..#EF
        inc l
        call z,readCarry
        jp readPut
readD1Sign
        cp #40
        jr nc,readBad
        or #40
readCyrSign
        inc l
        call z,readCarry
        ld c,a
        ld a,#04
        jr readSign

read2
        rrca
        rrca
        ld c,a
        and 7
        ld b,a
        jr readLast

read3
        add a,a
        add a,a
        add a,a
        add a,a
        ld b,a
        call continuation
        jr c,readBad
        rrca
        rrca
        ld c,a
        and #0F
        or b
        ld b,a
readLast
        call continuation
        jr c,readBad
        xor c
        and #3F
        xor c                   ;take the top two bits from C, the other six from the last byte
        ld c,a
        ld a,b
        jr readSign

read4
        call continuation
        jr c,readBad
        call continuation
        jr c,readBad
        call continuation
        jr readBad

; Consume a UTF-8 continuation and leave its byte in A. Carry means the next byte belongs to the text.
continuation
        ld a,(hl)
        cp #80
        ret c
        cp #C0
        ccf
        ret c
        inc l
        ret nz
        jp readCarry

; Read the code point in A:C from the viewers' table. The QReader table gives guillemets and dashes their own glyphs.
readSign
formatSign
        push hl
        ld b,c
        ld c,a
signSearch
        signLookup formatSignFound,readSignUnknown
readSignUnknown
        ld a,"?"
formatSignFound
        pop hl
        or a
        jp z,readChar
        dec a
        jr z,readDots
        inc a
        jp readPut
readDots
        ld a,"."
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld (de),a
        inc de
        ld a,d
        cp high (Line+LineMost)
        jp nz,readChar
        jp formatFull

; BC: bytes in the next chunk, at most DE. The rest of the A:HL length goes to readLeft.
chunkLimit
        or a
        sbc hl,de
        sbc a,0
        jr nc,chunkSized
        add hl,de
        ex de,hl
        ld hl,0
        xor a
chunkSized
        ld (readLeft),hl
        ld (readLeft+2),a
        ld b,d
        ld c,e
        ret

; chunkSet: chunkEnd HL+BC, the window's bytes from HL on; a LF there if the file ends in the window. Keeps HL.
chunkSet
        push hl
        add hl,bc
        ld (chunkEnd),hl
        ld a,h
        or l
        jr z,chunkWhole
        ld (hl),#0A
chunkWhole
        pop hl
        ret

; readCarry: past a 256-byte block, advance H. Past the window, advance the window.
; Past the file, return the LF outside the window. Keeps AF, BC, DE.
readCarry
        inc h
        ret nz
        push af
        push bc
        call refill
        call chunkSet
        pop bc
        pop af
        ret
refill
        push de
        ld de,(readLeft)
        ld a,(readLeft+2)
        or d
        or e
        jr z,refillEnd
        ld hl,(window)
        ; While drawing, keep the rows before a split line for the next layout.
        ; A scan such as End can consume the whole next window.
        ld de,WindowBlocks
        ld a,(drawItem)
        or a
        jr z,refillAdvance
        ld e,WindowAdvance
refillAdvance
        add hl,de
        push de
        call loadWindow
        pop de
        ld a,e
        ld d,a
        ld e,0
        neg
        ld h,a
        ld l,e
        push hl                 ;the address of the first new byte
        ld hl,(readLeft)
        ld a,(readLeft+2)
        call chunkLimit
        pop hl
        pop de
        ret
refillEnd
        ld hl,lineFeed
        ld bc,0                 ;(chunkSet: the LF there)
        pop de
        ret
lineFeed        db #0A

        macro splitLineCode
; Cut the buffer at its last space and the file at the byte after that space.
; Only ASCII control bytes and spaces decode to a space (including expanded tabs).
mdFull
        ld a,(hl)
        cp #0A
        jp z,readChar
        cp #0D
        jp z,readChar
        ld a,h
        cp #F8
        jr c,mdFullScan
        ld a,(readSplit)
        or a
        jr z,mdFullReload       ;leave room for Markdown lookahead
mdFullScan
        push hl
        push de
        ld b,high LineMost
        ld c,e                  ;an ellipsis can put two glyphs in the spare bytes
        ex de,hl
        dec hl
        ld a," "
        cpdr
        inc hl
        ex de,hl
        jp nz,mdFullWord
mdFullRaw
        dec hl
        bit 6,h
        jr z,mdFullRealign      ;the space was in the previous window
        cp (hl)
        jr c,mdFullRaw
        inc hl
        pop af
        pop af
        jp mdFullEnd
mdFullRealign
        ld a,(readSplit)
        or a
        jp nz,mdFullWord
        pop de
        pop hl
mdFullReload
        inc a
        ld (readSplit),a
        ld hl,(lineOff+1)
        jp readWindowAlign
        endm
