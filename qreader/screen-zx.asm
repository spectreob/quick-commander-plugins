; SPDX-License-Identifier: MIT (see LICENSE)
;
; The Spectrum's screen: the text's pixel rows 0..183 (the character rows 0..22) white on black, the status line in
; row 23 in QC's font (FnPrint) and colours; the rows' addresses, a glyph drawn (FZX), spans and bars
; set, rows cleared, filled and moved. The font set is loaded from QREAD256.FNT. A build for another screen takes
; its own file in this one's place, the same labels.

TextRows        equ 184         ;the text's pixel rows: the character rows 0..22
TextLeft        equ 3
TextRight       equ 252         ;the last column a glyph's advance may reach
TextPitch       equ 9           ;20 full body lines before the status
CodePitch       equ 10          ;the complete code face, including descenders
BodyBase        equ FontTextNominal+(TextPitch-FontTextHeight)/2
GlyphsAbove     equ FontTextAscent-BodyBase
GlyphsBelow     equ BodyBase+FontTextHeight-FontTextNominal-TextPitch
        assert GlyphsAbove >= 0 && GlyphsBelow >= 0
        assert FontBoldAscent <= FontTextAscent && FontItalicAscent <= FontTextAscent
FontHeading3Height equ FontBoldHeight
FontHeading3Nominal equ FontBoldNominal
GlyphAscentMost equ FontHeading1Ascent
GlyphDescentMost equ FontHeading1Descent
        assert FontHeading2Ascent <= GlyphAscentMost && FontTextAscent <= GlyphAscentMost
        assert FontHeading2Descent <= GlyphDescentMost && FontTextDescent <= GlyphDescentMost
TextColour      equ #07         ;white on black
StatusRow       equ 23
PositionX       equ 252-PositionField*5 ;the place's field in the status row (5 dots a character)
CodingWidth     equ 3*5             ;the coding before it (UTF, DOS), a space between
CodingX         equ PositionX-CodingWidth-5
NameMost        equ (CodingX-5)/5-1 ;the name's characters before the coding, a space between


; The ROM interrupt preserves AF'. Keep the number of rows there while a row is copied.
; Rows B and C include ClipBias. moveUp moves A rows from B to C, first row first.
moveUp
        ex af,af'
        push bc
        ld a,b
        call moveRow
        pop bc
        inc b
        inc c
        ex af,af'
        dec a
        jr nz,moveUp
        ret

; moveDown moves A rows ending before B to the rows ending before C, last row first.
moveDown
        ex af,af'
        dec b
        dec c
        push bc
        ld a,b
        call moveRow
        pop bc
        ex af,af'
        dec a
        jr nz,moveDown
        ret


print
        ld a,plugin.FnPrint
        jp plugin.Call

        if low $+3*7 > #100
        align 256
        endif
fontTable
        db high FontText,ClipBias-FontTextAscent,high Advances+0
        db high FontBold,ClipBias-FontBoldAscent,high Advances+1
        db high FontItalic,ClipBias-FontItalicAscent,high Advances+2
        db high FontCode,ClipBias-FontCodeAscent,high Advances+3
        db high FontHeading1,ClipBias-FontHeading1Ascent,high Advances+4
        db high FontHeading2,ClipBias-FontHeading2Ascent,high Advances+5
        db high FontBold,ClipBias-FontBoldAscent,high Advances+FontIdBold ;the smaller headings'

; cutMark draws a small triangle between the last glyph and the frame.
cutMark
        ld a,(itemY)
        add a,3
        ld de,cutShape
        ld b,CutShapeRows
cutRow
        push bc
        push af
        ld b,1
        call clipRows
        jr z,cutNext
        ld c,31
        call pixelAddress
        ld a,(de)
        or (hl)
        ld (hl),a
cutNext
        inc de
        pop af
        inc a
        pop bc
        djnz cutRow
        ret
cutShape
        db #40,#60,#70,#60,#40
CutShapeRows    equ $-cutShape

; bitMask: E the bit of the pixel A (0..7) in its byte. Keeps BC, HL.
bitMask
        ld e,#80
        ret z                  ;A is the result of AND 7 at each call
bitMaskNext
        rrc e
        dec a
        jr nz,bitMaskNext
        ret

        if low $ > #E0
        align 256
        endif
glyphRuns
        dw one0,one1,one2,one3,one4,one5,one6,one7
        dw one0,two1,two2,two3,two4,two5,two6,two7

; The fonts: an FZX font's address, its ascent (the rows above the baseline its glyphs' shifts count from) and the page
; of its advances (Advances).
FontIdText      equ 0
FontIdBold      equ 1
FontIdItalic    equ 2
FontIdCode      equ 3
FontIdHeading1  equ 4
FontIdHeading2  equ 5
FontIdHeading3  equ 6
AdvanceCount    equ 6

; drawGlyph draws a single character A at penX. runGlyph draws it at IXL and advances that pen in place.
drawGlyph
        ld l,a
        ld a,(penX)
        rrca
        rrca
        rrca
        ld ixh,a
        jr glyphMetrics
runGlyph
        ld l,a
runAdvancePlane equ $+1
        ld h,high Advances
        ld a,(hl)
        rrca
        rrca
        rrca
        ld ixh,ixl
        add a,ixl
        adc a,0                 ;a phase carry advances the screen byte
        ld ixl,a
glyphMetrics
glyphPlane      equ $+1
        ld h,0
        ld e,(hl)               ;DE: the bitmap of this byte in the selected face
        inc h
        ld d,(hl)
        inc h
        ld c,(hl)               ;C: width less one in the high nibble, then vertical shift
        inc h
        ld a,(hl)
        and #1F
        ret z
        ld b,a                  ;B: the number of pixel rows
        ld a,(hl)
        and #60                 ;the kern in the rotated x's phase bits
        ld h,a
        ld a,ixh
        sub h
        sbc a,0                 ;a phase borrow moves back a screen byte
        ld h,a
        ld a,c
        and #0F
glyphBaseline   equ $+1
        add a,0
        ld l,a                  ;the top row plus ClipBias
ClipJumpOp      equ #18         ;JR, the displacement below is fixed
ClipFallThrough equ #3E         ;LD A,n, A is overwritten on both paths in glyphFits
glyphClipJump   equ $
        jr glyphClip

        macro glyphaddress
        ld a,h
        and #1F
        ld h,high RowLow
        or (hl)
        inc h
        ld h,(hl)
        ld l,a
        endm

glyphFits
        bit 7,c
        jr nz,glyphWideGo
        ld a,h                  ;packed x: phase in the top three bits
        rrca
        and #70
        add a,c                 ;bit 7 is set when phase plus width-1 crosses a byte
        rla
        ld a,h
        rra                     ;the crossing in bit 7, the phase in bits 4..6
        rrca
        rrca
        rrca
        and #1E
        ld c,a                  ;phase*2, plus 16 for a two-byte raster
        glyphaddress
        push hl
        assert low glyphRuns <= #E0
        ld a,c
        add a,low glyphRuns
        ld l,a
        ld h,high glyphRuns
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex (sp),hl
        ret

glyphClip
        ld a,(clipTop)
        sub l
        jr nc,glyphAbove
glyphBottom
        ld a,(clipBottom)
        sub l
        ret c
        ret z
        cp b
        jr nc,glyphFits
        ld b,a
        jr glyphFits

; Rows above the clip: move the bitmap pointer past them before checking its bottom.
glyphAbove
        jr z,glyphBottom
        push hl
        ld l,a
        ld a,b
        sub l
        jr c,glyphOutside
        jr z,glyphOutside
        ld b,a
        bit 7,c
        ld a,l
        jr z,glyphSkipped
        add a,a
glyphSkipped
        add a,e
        ld e,a
        adc a,d
        sub e
        ld d,a
        pop hl
        ld a,(clipTop)
        ld l,a
        jr glyphBottom
glyphOutside
        pop hl
        ret

glyphWideGo
        ld a,h
        rlca
        rlca
        rlca
        and 7
        ld c,a
        glyphaddress
        jp glyphWide

; Separate narrow loops for each shift. Glyphs covering one byte can rotate without masks.
        macro rotright shift
        if shift <= 4
        dup shift
        rrca
        edup
        else
        dup 8-shift
        rlca
        edup
        endif
        endm

        macro nextglyphrow entry
        dec b
        ret z
        inc h
        ld a,h
        and 7
        jr nz,entry
        call cellDown
        jr entry
        endm

cellDown
        ld a,l
        add a,32
        ld l,a
        ret c
        ld a,h
        sub 8
        ld h,a
        ret

        macro one shift,entry
entry
        ld a,(de)
        inc de
        rotright shift
        or (hl)
        ld (hl),a
        nextglyphrow entry
        endm

        macro two shift,entry
entry
        ld a,(de)
        inc de
        rotright shift
        ld c,a
        and #FF>>shift
        or (hl)
        ld (hl),a
        inc l
        ld a,c
        and ~(#FF>>shift)&#FF
        or (hl)
        ld (hl),a
        dec l
        nextglyphrow entry
        endm

        one 0,one0
        one 1,one1
        one 2,one2
        one 3,one3
        one 4,one4
        one 5,one5
        one 6,one6
        one 7,one7
        two 1,two1
        two 2,two2
        two 3,two3
        two 4,two4
        two 5,two5
        two 6,two6
        two 7,two7

glyphWide
        ld a,c
        ld (wideShift),a
wideRow
        push bc
        push de
        ld a,(de)
        ld b,a
        inc de
        ld a,(de)
        ld c,a
        ld e,0
wideShift       equ $+1
        ld d,0
        inc d
        jr wideShiftCount
wideShiftBit
        srl b
        rr c
        rr e
wideShiftCount
        dec d
        jr nz,wideShiftBit
        ld a,b
        or (hl)
        ld (hl),a
        inc l
        ld a,c
        or (hl)
        ld (hl),a
        inc l
        ld a,e
        or (hl)
        ld (hl),a
        dec l
        dec l
        pop de
        inc de
        inc de
        call rowDown
        pop bc
        djnz wideRow
        ret

        include "screen-clip.asm"

; pixelAddress: HL the screen's byte of the pixel row A (0..191), its column C (0..31). Spoils A.
pixelAddress
        add a,ClipBias
        ld l,a
        ld h,high RowLow
        ld a,(hl)
        or c
        inc h
        ld h,(hl)
        ld l,a
        ret


zxAddress
        ld l,a
        and 7
        or #40
        ld h,a
        ld a,l
        rra
        rra
        rra
        and #18
        or h
        ld h,a
        ld a,l
        add a,a
        add a,a
        and #E0
        ld l,a
        ret

; rowDown: HL the screen's byte a pixel row below. Spoils A.
rowDown
        inc h
        ld a,h
        and 7
        ret nz
        jp cellDown

; linkRows: a rectangle of the line's rows, from its top to the row under the baseline.
linkRows
        ld a,(baseOffset)
        add a,2
        ld d,a
        ld a,(itemY)
        jr rectangle
; Set a span, or a rectangle D rows high, from x C to C+B (exclusive).
hspan
        ld d,1
rectangle
        push bc
        ld b,d
        call clipRows
        ld ixh,b
        pop bc
        ret z
        push af
        ld a,c
        and 7
        call bitMask
        ld a,e
        add a,a
        dec a
        ld d,a                  ;left mask
        ld a,c
        add a,b
        ld b,a
        and 7
        call bitMask
        ld a,e
        add a,a
        neg
        ld e,a                  ;right mask
        ld a,(spanPattern)
        ld ixl,a
        and d
        ld d,a
        ld a,c
        and #F8
        ld l,a
        rrca
        rrca
        rrca
        ld c,a                  ;first column
        ld a,b
        sub l
        rrca
        rrca
        rrca
        and #1F
        ld b,a                  ;columns before the right edge
        pop af
        call pixelAddress
rectangleRow
        push hl
        ld c,b
        ld a,d
        inc c
rectangleByte
        dec c
        jr nz,rectangleInk
        and e
rectangleInk
        or (hl)                 ;(XOR for the selected link)
        ld (hl),a
        inc l
        ld a,c
        or a
        ld a,ixl
        jr nz,rectangleByte
        pop hl
        dec ixh
        ret z
        call rowDown
        jr rectangleRow

spanPattern db #FF

; vbar sets the pixel x C in B rows from row A on, the drawn ones.
vbar
        call clipRows
        ret z
        push af
        ld a,c
        and 7
        call bitMask
        ld a,c
        rrca
        rrca
        rrca
        and #1F
        ld c,a
        pop af
        call pixelAddress
vbarRow
        ld a,(hl)
        or e
        ld (hl),a
        call rowDown
        djnz vbarRow
        ret

; clearRows clears B rows from row A on, clipped to the region.
clearRows
        call clipRows
        ret z
        add a,ClipBias
        ld c,a
clearRow
        push bc
        ld l,c
        ld h,high RowLow
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a
        ld d,h
        ld e,l
        inc e
        ld (hl),0
        call Ldi31
        pop bc
        inc c
        djnz clearRow
        ret

; moveRow copies the text's row A to its row C.
moveRow
        ld h,high RowLow
        ld l,c
        ld e,(hl)
        inc h
        ld d,(hl)
        ld l,a
        ld a,(hl)
        dec h
        ld l,(hl)
        ld h,a
        assert $ == Ldi32
        define ZX_LDI_ONLY
        include "../common/zx-scroll.asm"
        undefine ZX_LDI_ONLY
