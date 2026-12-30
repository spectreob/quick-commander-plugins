; SPDX-License-Identifier: MIT (see LICENSE)
;
; Linear raster for the extended video modes. videoPixels maps the drawing page.

        ifdef READER_TS
VideoStride     equ 40
VideoRows       equ 240
TextRows        equ 25*TextPitch
PositionX       equ 25
CodingX         equ 21
NameMost        equ 20
        else
VideoStride     equ 80
VideoRows       equ 200
TextRows        equ 189
PositionX       equ 60          ;byte column in the status row
CodingX         equ 54
NameMost        equ 54
        endif
TextPitch       equ 9
TextLeft        equ 4
TextRight       equ VideoStride*8-4
CodePitch       equ 10
        ifdef READER_TS
BodyBase        equ FontTextNominal+(TextPitch-FontTextHeight)/2
        else
BodyBase        equ FontTextNominal
        endif
GlyphsAbove     equ FontTextAscent-BodyBase
GlyphsBelow     equ BodyBase+FontTextDescent-TextPitch
        ifdef READER_TS
StatusRow       equ VideoRows-FontTextAscent-FontTextDescent
        else
StatusRow       equ TextRows+1
        endif
FontIdText      equ 0
FontIdBold      equ 1
FontIdItalic    equ 2
FontIdCode      equ 3
FontIdHeading1  equ 4
FontIdHeading2  equ 5
FontIdHeading3  equ 6
AdvanceCount    equ 5
FontHeading3Height  equ FontBoldHeight
FontHeading3Nominal equ FontBoldNominal
StripRows       equ 32
ShiftRight      equ #4000       ;alternating pages of shifted bytes and spill bits
PaintBuffer     equ ShiftRight+16*256
PaintRows       equ FontHeading1Height+GlyphsAbove+GlyphsBelow
ScrollBuffer    equ PaintBuffer+PaintRows*VideoStride+1
StatusBuffer    equ ScrollBuffer+ScrollRows*VideoStride+1
        assert ScrollBuffer+ScrollRows*VideoStride < #5800
        assert StatusBuffer+(VideoRows-StatusRow)*VideoStride+1 <= #5B00
        assert VideoRows*VideoStride <= #4000
        ifdef READER_TS
        assert ClipBias >= FontHeading1Height+GlyphsAbove+GlyphsBelow-1
        assert ClipBias+TextRows < 256 && ClipBias+ScrollRows <= StripRows
        else
        assert TextRows+FontHeading1Height+GlyphsBelow < 256-ClipBias
        assert FontBoldNominal == BodyBase && FontItalicNominal == BodyBase
        endif
        assert FontBoldAscent <= FontTextAscent && FontItalicAscent <= FontTextAscent
        assert FontBoldDescent <= FontTextDescent && FontItalicDescent <= FontTextDescent

; beginItemRaster also bounds the ordinary glyphs of a heading. Code spans
; and the status row choose their own, narrower clips.
        assert FontHeading1Ascent-FontHeading1Nominal <= GlyphsAbove
        assert FontHeading2Ascent-FontHeading2Nominal <= GlyphsAbove
        assert FontHeading1Nominal+FontHeading1Descent <= FontHeading1Height+GlyphsBelow
        assert FontHeading2Nominal+FontHeading2Descent <= FontHeading2Height+GlyphsBelow

fontTable
        db high FontText,ClipBias-FontTextAscent,high Advances+0
        db high FontBold,ClipBias-FontBoldAscent,high Advances+1
        db high FontItalic,ClipBias-FontItalicAscent,high Advances+2
        db high FontCode,ClipBias-FontCodeAscent,high Advances+3
        db high FontHeading1,ClipBias-FontHeading1Ascent,high FontHeading1+#02
        db high FontHeading2,ClipBias-FontHeading2Ascent,high Advances+4
        db high FontBold,ClipBias-FontBoldAscent,high Advances+1

        ifdef READER_GMX
        include "../common/gmx-planes.asm"
videoPixels equ GmxPixels
        endif
        include "screen-clip.asm"

setBaseY
        ld (baseY),a
setGlyphBaseline
        ld a,(baseY)
glyphBaseBias equ $+1
        add a,0
        ifdef READER_TS
        jr nc,glyphBaseFits
        push af
        ld a,(baseY)
        cp TextRows+GlyphsAbove+FontHeading1Nominal
        jr c,glyphBasePast
        pop af
        jr glyphBaseFits
glyphBasePast
        pop af
        ld a,#FF
glyphBaseFits
        endif
        ld (glyphBaseline),a
        ret

; Select the unclipped path only if clipRows preserved the item's entire strip.
; Change the clip-table load and skip-byte load to relative jumps in that case.
LoadClipOp      equ #2A         ;LD HL,(nn)
LoadSkipOp      equ #3E         ;LD A,n
JumpClipOp      equ #18         ;JR
itemGlyphClip
        jr nz,clipGlyphs
        ld hl,JumpClipOp+(glyphClipped-glyphClipLoad-2)*256
        ld a,JumpClipOp
        jr writeGlyphClip
clipGlyphs
        ld hl,LoadClipOp+(low clipTop)*256
        ld a,LoadSkipOp
writeGlyphClip
        ld (glyphClipLoad),hl
        ld l,a
        ld h,glyphSource-glyphSkipLoad-2
        ld (glyphSkipLoad),hl
        ret
        assert glyphClipped-glyphClipLoad-2 >= 0 && glyphClipped-glyphClipLoad-2 <= 127
        assert glyphSource-glyphSkipLoad-2 >= 0 && glyphSource-glyphSkipLoad-2 <= 127

; The glyph advances penX even when it has no ink or lies outside the clip.
drawGlyph
        ld l,a
glyphPlane equ $+1
        ld h,0
glyphAt
        ld e,(hl)
        inc h
        ld d,(hl)
        inc h
        ld a,(hl)
        ld (glyphWidth),a
        and #1F
        ld bc,(penX)
        add a,c
        ld c,a
        jr nc,glyphAdvanced
        inc b
glyphAdvanced
        ld (penX),bc
        inc h
        ld a,(hl)
        and #0F
        ret z
        ld c,a
        ld a,(hl)
        and #F0
        rrca
        rrca
        rrca
        rrca
glyphBaseline equ $+1
        add a,0
        ifdef READER_TS
        ret c                   ;the glyph starts below the viewport
        endif
        ld b,a
        ; Intersect the glyph with the clip once, advancing the font pointer
        ; by each source byte in the rows clipped above.
glyphClipLoad
        ld hl,(clipTop)
        cp l
        jr c,glyphClipAbove
        add a,c
        ifdef READER_TS
        jr c,glyphClippedBelow
        endif
        cp h
        jr c,glyphVisible
        ifdef READER_TS
glyphClippedBelow
        endif
        ld a,h
        sub b
        ret c
        ret z
        ld c,a
        jr glyphVisible
glyphClipAbove
        add a,c
        ifdef READER_TS
        jr c,glyphClipEnd
        endif
        cp h
        jr c,glyphPast
        ifdef READER_TS
glyphClipEnd
        endif
        ld a,h
glyphPast
        sub l
        ret c
        ret z
        ld c,a
        ld a,l
        sub b
        ld b,l
        ld (glyphSkip),a
        jr glyphClipped
glyphVisible
        xor a
        ld (glyphSkip),a
glyphClipped
        ld a,c
        ld (glyphCount),a
        push bc                 ;B: first row (biased)
glyphWidth equ $+1
        ld a,0
        ld c,a
        and #E0
        rlca
        rlca
        rlca
        ld b,a
        ld a,c
        and #1F
        add a,b
        ld c,a
        dec a
        rrca
        rrca
        rrca
        and 3
        ld b,a
glyphSkipLoad
glyphSkip equ $+1
        ld a,0
        or a
        jr z,glyphSource
        ld l,a
        ld a,b
        or a
        ld a,l
        jr z,glyphSkipSingle
        add a,l
        dec b                   ;B is the source bytes per row less one
        jr z,glyphSkipDouble
        add a,l
glyphSkipDouble
        inc b
glyphSkipSingle
        add a,e
        ld e,a
        jr nc,glyphSource
        inc d
glyphSource
        ld a,VideoStride-1
        sub b
        ld (glyphStride),a
        ld a,b
        ld hl,glyphEntries
        add a,l
        ld l,a
        ld a,(hl)
        ld (glyphEntry),a
        ld hl,(penX)
        ld a,l
        sub c
        ld l,a
        jr nc,glyphOrigin
        dec h
glyphOrigin
        and 7
        add a,a
        add a,high ShiftRight
        ld (glyphShiftPage),a
        ld a,l
        rrca
        rrca
        rrca
        and #1F
        ld c,a
        ld a,h
        rrca
        rrca
        rrca
        or c
        ld c,a
        pop af                  ;A: first row, flags are not used
glyphStripIndex equ $
        and StripRows-1
        ld l,a
        call biasedAddress
glyphCount equ $+2
        ld ixl,0
glyphShiftPage equ $+1
        ld b,0
        ld a,b
        cp high ShiftRight
        jp z,GlyphDirect
glyphRaster
        ; The unrolled suffix draws one, two or three bytes from the font.
glyphEntry equ $+1
        jr glyphOne
        macro mergePart main,spill
        ld a,(de)
        inc de
        ld c,a
        ld a,(bc)
main equ $
        or (hl)
        ld (hl),a
        inc hl
        inc b
        ld a,(bc)
spill equ $
        or (hl)
        ld (hl),a
        dec b
        endm
glyphThree
        mergePart mergeThree,mergeThreeSpill
glyphTwo
        mergePart mergeTwo,mergeTwoSpill
glyphOne
        mergePart mergeOp,mergeSpill
        ld a,l
glyphStride equ $+1
        add a,0
        ld l,a
        jr nc,glyphNext
        inc h
glyphNext
        dec ixl
        jr nz,glyphRaster
        ret

; Single-byte glyphs enter at the second row for an odd height. Count
; pairs so the common two-row pass needs just one test and branch.
glyphPair
        ld a,ixl
        inc a
        srl a
        ld ixl,a
        jr nc,glyphPairSecond
glyphPairFirst
        mergePart mergePairFirst,mergePairFirstSpill
        ld a,l
        add a,VideoStride-1
        ld l,a
        jr nc,glyphPairSecond
        inc h
glyphPairSecond
        mergePart mergePairSecond,mergePairSecondSpill
        ld a,l
        add a,VideoStride-1
        ld l,a
        jr nc,glyphPairNext
        inc h
glyphPairNext
        dec ixl
        jr nz,glyphPairFirst
        ret

        if low $ > #FD
        align 256
        endif
glyphEntries
        db glyphPair-glyphEntry-1,glyphTwo-glyphEntry-1,glyphThree-glyphEntry-1
        assert low glyphEntries <= #FD

        macro GlyphDirectCode
GlyphDirect
        ld a,(glyphStride)
        sub VideoStride-3
        ld c,a
        add a,a
        add a,a
        add a,c
        ld (glyphDirectEntry),a
glyphDirectRow
glyphDirectEntry equ $+1
        jr glyphDirectBytes
glyphDirectBytes
        dup 3
        ld a,(de)
        inc de
        or (hl)
        ld (hl),a
        inc hl
        edup
        ld a,(glyphStride)
        add a,l
        ld l,a
        jr nc,glyphDirectNext
        inc h
glyphDirectNext
        dec ixl
        jr nz,glyphDirectRow
        ret
        endm

; Shift zero is drawn directly. The other shifts use paired lookup pages in the hidden ZX bitmap.
makeShifts
        ld hl,ShiftRight+2*256
shiftFirst
        ld a,l
        srl a
        ld (hl),a
        inc h
        ld a,0
        rra
        ld (hl),a
        dec h
        inc l
        jr nz,shiftFirst
        inc h
        inc h
        ld de,ShiftRight+2*256
        ld c,6
shiftPage
        ld a,(de)
        srl a
        ld (hl),a
        inc h
        inc d
        ld a,(de)
        rra
        ld (hl),a
        dec d
        dec h
        inc e
        inc l
        jr nz,shiftPage
        inc d
        inc d
        inc h
        inc h
        dec c
        jr nz,shiftPage
        ret

bandActive      db 0            ;1: scroll strip, 2: item in PaintBuffer

; The visible and status rows occupy consecutive entries above the strip.
        macro wideRowsArgs
        ld hl,#C000
        ld de,RowLow+ClipBias
        ld ixl,VideoRows
        endm

        ifndef READER_TS
        ifndef READER_ATM
makeRows
        wideRowsArgs
        jr makeStripRows
        endif
        endif

makeStatusRows
        ld hl,StatusBuffer
        ifdef READER_TS
        ld de,RowLow+StripRows
        else
        ld de,RowLow+ClipBias+VideoRows
        endif
        ld ixl,VideoRows-StatusRow
        jr makeStripRows

makeScrollRows
        ld hl,ScrollBuffer
        ifdef READER_TS
        ld de,RowLow+ClipBias
        else
        ld de,RowLow
        endif
        ld ixl,ScrollRows

; The first StripRows entries hold the rolling item strip.
makeStripRows
        ld bc,VideoStride
makeRow
        ld a,l
        ld (de),a
        ifdef READER_TS
        set 6,e
        else
        inc d
        endif
        ld a,h
        ld (de),a
        ifdef READER_TS
        res 6,e
        else
        dec d
        endif
        inc e
        add hl,bc
        ld a,e
        cp StripRows
        jr nz,rowIndexReady
        ld e,0
rowIndexReady
        dec ixl
        jr nz,makeRow
        ret

pixelAddress
        ifdef READER_TS
        call rasterOffset
        ld a,l
        add a,c
        ld l,a
        ld a,h
        adc a,#C0
        ld h,a
        ret
        else
        add a,ClipBias
        ld l,a
        ifdef READER_GMX
        call biasedAddress
        jp gmxAddress
        endif
        endif
biasedAddress
        ld h,high RowLow
        ld a,(hl)
        add a,c
        ifdef READER_TS
        set 6,l
        else
        inc h
        endif
        ld h,(hl)
        jr nc,pixelWithinPage
        inc h
pixelWithinPage
        ld l,a
        ret

; A rows times VideoStride in HL. Keep DE and BC.
rasterOffset
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add a,l
        ld l,a
        jr nc,rasterTimesFive
        inc h
rasterTimesFive
        add hl,hl
        add hl,hl
        add hl,hl
        ifndef READER_TS
        add hl,hl
        endif
        ret

bandAddress
        call rasterOffset
        push de
        ld de,ScrollBuffer
        add hl,de
        pop de
        ret

targetAddress
        ifdef READER_TS
        call pixelAddress
        else
        add a,ClipBias
        ld l,a
        call biasedAddress
        endif
        ld a,(bandActive)
        or a
        ret z
        push de
targetDelta equ $+1
        ld de,0
        add hl,de
        pop de
        ret

selectTarget
        ld a,(bandActive)
        or a
        jp z,videoPixels
        ret

restoreTarget
        ld a,(bandActive)
        or a
        ret nz
restorePage
        ld a,(mapped)
        jp mapPage

; Before drawing, preserve descenders from the preceding item. The rest of
; the strip is new. The pass still clears any rows after its last item.
beginItemRaster
        ld a,(bandActive)
        or a
        jp nz,itemInBand
        ld a,(itemHeight)
        add a,GlyphsAbove+GlyphsBelow
        ld b,a
        ld a,(itemY)
        sub GlyphsAbove
        ld c,b
        call clipRows
        jp z,clipGlyphs
        push af
        ld a,b
        cp c
        call itemGlyphClip
        pop af
        ld c,a
        add a,b
        ld (paintEnd),a
        push bc
        ld a,c
        ifdef READER_TS
        add a,ClipBias
        endif
        and StripRows-1
        ld e,a
        ld d,high RowLow
        ld ixl,b
        ld hl,PaintBuffer
        call makeStripRows
        pop bc
        ld a,c
        push bc
        ld c,0
        call pixelAddress
        ld (paintVideo),hl
        ex de,hl
        ld hl,PaintBuffer
        or a
        sbc hl,de
        ld (targetDelta),hl
        pop bc
        ld a,b
        call rasterOffset
        ld (paintBytes),hl
        ld de,PaintBuffer
        ld hl,(paintVideo)
        ld a,(clearedTo)
        sub c
        jr c,itemRasterClear
        jr z,itemRasterClear
        cp b
        jr c,itemRasterOverlap
        ld a,b
itemRasterOverlap
        call copyFromVideo
itemRasterClear
        ex de,hl
        ld de,PaintBuffer
        or a
        sbc hl,de
        ex de,hl
        ld hl,(paintBytes)
        or a
        sbc hl,de
        jr z,itemRasterStart
        ld b,h
        ld c,l
        ld hl,PaintBuffer
        add hl,de
        call zeroPaint
itemRasterStart
        ld a,2
        ld (bandActive),a
        ld a,(paintEnd)
        ld hl,clearedTo
        cp (hl)
        ret c
        ld (hl),a
        ret
itemInBand
        ; passRows sets the band clip before any item is drawn.
        ld a,(itemY)
        ld hl,itemHeight
        add a,(hl)
        add a,GlyphsBelow
        jp clearTo

copyFromVideo
        push hl
        call rasterOffset
        ld b,h
        ld c,l
        pop hl
        call videoPixels
        ldir
        jp restorePage

endItemRaster
        ld a,(bandActive)
        cp 2
        ret nz
        xor a
        ld (bandActive),a
flushItemRaster
        call videoPixels
        ld hl,PaintBuffer
        ld de,(paintVideo)
paintCopy
        ld bc,(paintBytes)
        call copyBytes
        jp restorePage

; HL: a new part of the unpaged strip, BC: its nonzero byte count.
zeroPaint
        ifdef READER_TS
        xor a
        jp fillBytes
        else
; fillStrip also fills a mapped band with DE, in 16-byte units, returning HL past it.
        ld de,0
fillStrip
        di
        ld (paintStack),sp
        add hl,bc
        ld sp,hl
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld c,a
        ld a,b
        rlca
        rlca
        rlca
        rlca
        or c
        ld b,a
zeroPaintBlock
        dup 8
        push de
        edup
        djnz zeroPaintBlock
zeroPaintDone
paintStack equ $+1
        ld sp,0
        ei
        ret

        endif

paintEnd   db 0
paintVideo dw 0
paintBytes dw 0

clearRows
        ld c,0
        call targetAddress
        push hl
        ld a,b
        call rasterOffset
        ld b,h
        ld c,l
        pop hl
        call selectTarget
        xor a
fillTarget
        call fillBytes
        jp restoreTarget
fillBytes
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        dec bc
        ld a,b
        or c
        ret z
copyBytes
        ld a,c
        and 31
        jr z,fillBlocks
        push bc
        ld c,a
        ld b,0
        ldir
        pop bc
        ld a,c
        and #E0
        ld c,a
        or b
        ret z
fillBlocks
        call Ldi32
        jp pe,fillBlocks
        ret

        define ZX_LDI_ONLY
        include "../common/zx-scroll.asm"
        undefine ZX_LDI_ONLY

; linkRows: a rectangle of the line's rows, from its top to the row under the baseline.
linkRows
        ld a,(baseOffset)
        add a,2
        ld ixl,a
        ld a,(itemY)
        jr rectangle
; A the row, DE the x, BC the width, IXL the height.
hspan
        ld ixl,1
rectangle
        push bc
        ld b,ixl
        call clipRows
        ld ixl,b
        pop bc
        ret z
        ld h,a
        ld a,b
        or c
        ret z
        push hl                 ;(H the row, POP AF's A)
        ld a,e
        and 7
        ld l,a
        ld h,0
        add hl,bc
        ld a,l
        push hl
        call spanMask
        cpl
        ld (spanRight),a
        ld a,e
        call spanMask
        ld hl,spanPattern
        and (hl)
        pop hl
        call eighth
        ld b,l
        inc b
        dec b
        jr nz,spanMasksReady
        ld hl,spanRight
        and (hl)
        ld (hl),0
spanMasksReady
        ld (spanLeft),a
        ld a,b
        inc a
        ld (spanBytes),a
        ex de,hl
        call eighth
        ld a,l
        ld (spanColumn),a
        call selectTarget
        pop af
spanRow
        push af
spanColumn equ $+1
        ld c,0
        call targetAddress
spanBytes equ $+1
        ld b,0
spanLeft equ $+1
        ld a,0
rectangleInk
        or (hl)                 ;(XOR for the selected link)
        ld (hl),a
        dec b
        jr z,spanNext
        inc hl
        ld a,b
        dec a
        ld a,(spanPattern)
        jr nz,rectangleInk
spanRight equ $+1
        and 0
        jr nz,rectangleInk
spanNext
        pop af
        inc a
        dec ixl
        jr nz,spanRow
        jp restoreTarget

; HL divided by 8: pixels to bytes. Keeps A.
eighth
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
        ret
spanMask
        and 7
        ld hl,spanMasks
        add a,l
        ld l,a
        ld a,(hl)
        ret
spanMasks db #FF,#7F,#3F,#1F,#0F,#07,#03,#01
        assert low spanMasks <= #F8
spanPattern db #FF

vbar
        ld e,c
        ld d,0
        ld ixl,b
        ld bc,1
        jp rectangle

; Mark the last byte of a clipped code line with a small triangle.
cutMark
        ld a,(itemY)
        add a,3
        ld b,5
        ld de,cutShape
cutRow
        push af
        push bc
        push de
        ld b,1
        call clipRows
        jr z,cutNext
        ld c,VideoStride-1
        call targetAddress
        call selectTarget
        ld a,(de)
        or (hl)
        ld (hl),a
        call restoreTarget
cutNext
        pop de
        pop bc
        pop af
        inc de
        inc a
        djnz cutRow
        ret
cutShape db #40,#60,#70,#60,#40

; Status fields use the body face and have a private baseline and clip.
print
        ld (printSource),hl
        ld a,(mapped)
        push af
        push bc
        push de
        call clipGlyphs
        ld a,e
        ld c,e
        ld b,VideoStride-PositionX
        cp PositionX
        jr z,printWidth
        ld b,PositionX-CodingX
        cp CodingX
        jr z,printWidth
        ld b,CodingX-1
printWidth
        ld a,b
        add a,c
        ld (printEnd),a
        ifndef READER_HW_SCROLL
        ld a,c
        ld (printColumn),a
        endif
        ld a,b
        ld (printColumns),a
        push bc
        ifdef READER_HW_SCROLL
        call clearStatusField
        else
        ld hl,StatusBuffer
        ld bc,(VideoRows-StatusRow)*VideoStride
        xor a
        call fillBytes
        endif
        call mapFonts
        pop bc
        pop de
        pop bc
        ld hl,(penX)
        push hl
        ld a,(glyphBaseline)
        push af
        ld a,(bandActive)
        push af
        ld hl,(targetDelta)
        push hl
        ld a,2
        ld (bandActive),a
        ld hl,StatusBuffer-(#C000+StatusRow*VideoStride)
        ld (targetDelta),hl
        ld hl,(clipTop)
        push hl
        ifdef READER_TS
        ld hl,#C6+(StripRows-ClipBias)*256 ;ADD A,n: status rows follow the item strip
        ld (glyphStripIndex),hl
        ld hl,(ClipBias+VideoRows-StatusRow)*256+ClipBias
        ld (clipTop),hl
        ld a,ClipBias
        else
        ld hl,#C6+(VideoRows-StatusRow)*256 ;ADD A,n: status rows follow the last screen row
        ld (glyphStripIndex),hl
        ld hl,(ClipBias+VideoRows)*256+ClipBias+StatusRow
        ld (clipTop),hl
        ld a,ClipBias+StatusRow+1+BodyBase-FontTextAscent ;a background row above the tallest glyphs
        endif
        ld (glyphBaseline),a
        ld h,0
        ld l,e
        add hl,hl
        add hl,hl
        add hl,hl
        ld (penX),hl
        ld hl,(printSource)
printGlyph
        ld a,(hl)
        or a
        jr z,printDone
        push bc
        push hl
        ld l,a
        ld h,high Advances+FontIdText
        ld a,(hl)
        ld hl,(penX)
        call addToX
        call eighth
        ld a,(printEnd)
        cp l
        jr c,printTooWide
        pop hl
        push hl
        ld l,(hl)
        ld h,high FontText
        call glyphAt
        pop hl
        pop bc
        inc hl
        djnz printGlyph
printDone
        ifdef READER_HW_SCROLL
        ld a,(scrollPending)
        or a
        call z,writeVisibleStatus
        else
        call videoPixels
        ld a,(printColumn)
        ld c,a
        ld a,StatusRow
        call pixelAddress
        ex de,hl
        ld hl,StatusBuffer
        ld b,0
        add hl,bc
        ld a,VideoRows-StatusRow
printCopy
        push hl
        push de
        push af
printColumns equ $+1
        ld bc,0
        call copyBytes
        pop af
        pop de
        pop hl
        ld bc,VideoStride
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        dec a
        jr nz,printCopy
        endif
        ld hl,#1FE6             ;AND 31
        ld (glyphStripIndex),hl
        pop hl
        ld (clipTop),hl
        pop hl
        ld (targetDelta),hl
        pop af
        ld (bandActive),a
        pop af
        ld (glyphBaseline),a
        pop hl
        ld (penX),hl
        pop af
        jp mapPage
printTooWide
        pop hl
        pop bc
        jr printDone
        ifdef READER_HW_SCROLL
printColumns dw 0
        else
printColumn db 0
        endif
printEnd db 0
printSource dw 0

