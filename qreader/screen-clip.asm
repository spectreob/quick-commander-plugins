; SPDX-License-Identifier: MIT (see LICENSE)

; The rows drawn: a pass's (setRegion: from regionTop to regionBottom, not its own) and a glyph's (clipTop to
; clipBottom: the pass's or an item's band within it), ClipBias on (a glyph's top row may be above the screen's).
        ifdef READER_TS
ClipBias        equ 22          ;a scrolled heading can start above row zero
        else
ClipBias        equ 32
        endif
regionTop       db ClipBias
regionBottom    db ClipBias+TextRows
clipTop         db ClipBias
clipBottom      db ClipBias+TextRows

; setRegion: the rows from A to B (not B) are drawn, the glyphs' clip theirs.
setRegion
        add a,ClipBias
        ld (regionTop),a
        ld a,b
        add a,ClipBias
        ld (regionBottom),a
; clipRegion: the glyphs clipped to the rows drawn.
clipRegion
        ld hl,(regionTop)
        ld (clipTop),hl
        assert regionBottom == regionTop+1 && clipBottom == clipTop+1
        ifdef READER_WIDE
        jp clipGlyphs
        else
        jr glyphClipMode
        endif

; clipItem: the glyphs clipped to B rows from the item's row A (itemY+A), within the rows drawn.
clipItem
        ld hl,itemY
        add a,(hl)
        call clipRows           ;(none: B 0, an empty clip)
        add a,ClipBias
        ld (clipTop),a
        add a,b
        ld (clipBottom),a
        ifdef READER_WIDE
        jp clipGlyphs
        else
        jr glyphClipMode
        endif

        ifndef READER_WIDE
; A is the baseline. A whole font fits if the clip includes the tallest face above
; it and the deepest descender below it.
setBaseY
        ld (baseY),a
        call setGlyphBaseline
glyphClipMode
        ld hl,clipTop
        ld a,(baseY)
        add a,ClipBias-GlyphAscentMost
        cp (hl)
        jr c,glyphClipEdge
        add a,GlyphAscentMost+GlyphDescentMost-1
        inc hl
        cp (hl)
        ld a,ClipFallThrough
        jr c,glyphClipSet
glyphClipEdge
        ld a,ClipJumpOp
glyphClipSet
        ld (glyphClipJump),a
        ret

; Rebase the face's vertical shifts when either its ascent or the baseline changes.
setGlyphBaseline
        ld a,(baseY)
glyphBaseBias   equ $+1
        add a,0
        ld (glyphBaseline),a
        ret

        endif

; clipRows: A the first of B rows (1 at least): A and B the ones of them drawn; Z if none. Keeps C, DE, HL.
clipRows
        push hl
        add a,ClipBias
        ld l,a
        ifdef READER_TS
        ; A start beyond row 255-ClipBias can only come from the bottom item.
        jr nc,clipRowsStartFits
        ld a,(itemY)
        add a,ClipBias
        cp ClipBias+TextRows-FontHeading1Height
        jr nc,clipRowsOutside
        ld a,l
clipRowsStartFits
        endif
        add a,b
        ifdef READER_TS
        jr nc,clipRowsEndFits
        ld a,#FF
clipRowsEndFits
        endif
        ld h,a                  ;past them
        ld a,(regionBottom)
        cp h
        jr nc,clipRowsEnd
        ld h,a
clipRowsEnd
        ld a,(regionTop)
        cp l
        jr c,clipRowsStart
        ld l,a
clipRowsStart
        ld a,h
        sub l
        jr nc,clipRowsCount
        ifdef READER_TS
clipRowsOutside
        endif
        xor a
clipRowsCount
        ld b,a
        ld a,l
        sub ClipBias
        inc b
        dec b
        pop hl
        ret

