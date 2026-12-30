; SPDX-License-Identifier: MIT (see LICENSE)
;
; The QC arrow on a wide raster. MouseRasterStart takes the top row D and byte column E and maps the bitmap,
; returning its address in DE. MouseRasterRemap reselects that bank for erasure. MouseRasterDown steps DE down
; one row, keeping BC and HL. MouseRasterEnd restores paging. An interleaved bitmap supplies MouseRasterNext (one column right, preserving BC, HL and IX).

        ifdef MOUSE_PACKED_PIXELS
MouseGroup      equ 2
MouseColumns    equ 160
MouseRows       equ 240
MouseBytes      equ 4
        else
MouseGroup      equ 4
MouseColumns    equ 80
MouseRows       equ 200
MouseBytes      equ 3
        endif

        macro MouseWidePointer
MousePointer
        ld a,(MousePointerLines)
        or a
        jp nz,mouseWideHide
        ld hl,(MouseHeld)       ;a held button scrolls: the pointer stays off the screen till its release
        dec h                   ;MouseVisible
        ld a,h
        or l
        ret nz
        ifdef MOUSE_RASTER_READY
        call MOUSE_RASTER_READY
        ret z
        endif
        ld hl,(MousePlace)
        ld a,h
        or l
        ret z
        ld a,h
        ifdef MOUSE_PACKED_PIXELS
        srl a
        srl a
        add a,h
        else
        ld b,-1
mouseYStep
        inc b
        sub 24
        jr nc,mouseYStep
        ld a,h
        add a,b
        endif
        cp MouseRows-2
        jr nz,mouseWideY
        inc a                   ;the last host coordinate reaches the edge
mouseWideY
        sub 1
        adc a,0
        ld d,a
        ld a,MouseRows
        sub d
        cp MouseArrowLines
        jr c,mouseWideLines
        ld a,MouseArrowLines
mouseWideLines
        ld (MousePointerLines),a
        ld a,l
        ld h,0
        ld b,h
        ld c,l
        srl c
        srl c
        add hl,bc
        inc a
        jr nz,mouseWideX
        inc hl                  ;the last host coordinate reaches the edge
mouseWideX
        ld a,h
        or l
        jr z,mouseWideCorner
        dec hl
mouseWideCorner
        ld a,l
        and MouseGroup-1
        ld c,a
        add a,a
        add a,c
        ld c,a
        srl h
        rr l
        if MouseGroup == 4
        srl h
        rr l
        endif
        ld e,l
        push de
        ld hl,mouseWideShapes
        add hl,bc
        ld b,(hl)
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,MouseColumns
        sub e
        cp b
        jr c,mouseWideClipped
        ld a,b
mouseWideClipped
        ld (mouseWideColumns),a
        ifdef MOUSE_INTERLEAVED
        ld (mouseEraseColumns),a
        endif
        ld c,a
        ifdef MOUSE_INTERLEAVED
        ld a,(MousePointerLines)
        ld b,a
        ld a,MouseArrowLines
        sub b
        add a,a
        ld (mouseWideSkip),a
        else
        ld a,b
        sub c
        add a,a
        ld (mouseWideSkip),a
        ld a,MouseBytes
        sub c
        add a,a
        ld (mouseEraseSkip),a
        endif
        pop de
        push hl
        call MouseRasterStart
        ld (mouseWideAt),de
        pop hl
        exx
        ld hl,mouseWideSave
        exx
        ld a,(MousePointerLines)
        ld b,a
mouseWideColumns equ $+1
        ld c,0
        ifndef MOUSE_INTERLEAVED
        jr mouseWideDrawRow
mouseWideDrawDown
        call MouseRasterDown
        endif
mouseWideDrawRow
        push bc
        push de
        ifndef MOUSE_INTERLEAVED
        ld b,c
        endif
mouseWidePaint
        ld a,(de)
        exx
        ld (hl),a
        inc hl
        exx
        and (hl)
        inc hl
        ifdef MOUSE_PACKED_PIXELS
        ld c,a
        ld a,(hl)
MouseRasterInk equ $+1
        and #77
        or c
        else
        or (hl)
        endif
        inc hl
        ld (de),a
        ifdef MOUSE_INTERLEAVED
        MouseRasterDown
        else
        inc e
        endif
        djnz mouseWidePaint
        ld a,l
mouseWideSkip equ $+1
        add a,0
        ld l,a
        jr nc,mouseWidePainted
        inc h
mouseWidePainted
        pop de
        pop bc
        ifdef MOUSE_INTERLEAVED
        dec c
        jp z,MouseRasterEnd
        MouseRasterNext
        jr mouseWideDrawRow
        else
        djnz mouseWideDrawDown
        jp MouseRasterEnd
        endif

mouseWideHide
        call MouseRasterRemap
mouseWideAt equ $+1
        ld de,0
        ld hl,mouseWideSave
        ld a,(MousePointerLines)
        ld b,a
        xor a
        ld (MousePointerLines),a
        ifdef MOUSE_INTERLEAVED
mouseEraseColumns equ $+1
        ld c,0
        else
        jr mouseWideEraseRow
mouseWideEraseDown
        ifdef MOUSE_PACKED_PIXELS
        call MouseRasterEraseDown
        else
        call MouseRasterDown
        endif
        endif
mouseWideEraseRow
        push bc
        push de
        ifdef MOUSE_INTERLEAVED
mouseWideErase
        ld a,(hl)
        inc hl
        ld (de),a
        MouseRasterDown
        djnz mouseWideErase
        else
mouseEraseSkip equ $+1
        jr mouseWideErase
mouseWideErase
        dup MouseBytes
        ldi
        edup
        endif
        pop de
        pop bc
        ifdef MOUSE_INTERLEAVED
        dec c
        jp z,MouseRasterEnd
        MouseRasterNext
        jr mouseWideEraseRow
        else
        djnz mouseWideEraseDown
        jp MouseRasterEnd
        endif

MousePointerLines db 0
        ifdef MOUSE_WIDE_SAVE
mouseWideSave   equ MOUSE_WIDE_SAVE
        else
mouseWideSave   ds MouseArrowLines*MouseBytes
        endif
        endm

        macro MouseWideByte ink,keep,ArrowByte
MouseInkBits = 0
MouseKeepBits = #FF
        dup MouseGroup,ArrowDot
MouseDot = ArrowByte*MouseGroup+ArrowDot-MousePhase
        if MouseDot >= 0 && MouseDot < 8
MouseBits = ((1<<(8/MouseGroup))-1)<<((MouseGroup-1-ArrowDot)*(8/MouseGroup))
        if (ink & (#80>>MouseDot)) != 0
MouseInkBits = MouseInkBits | MouseBits
        endif
        if (keep & (#80>>MouseDot)) == 0
MouseKeepBits = MouseKeepBits & ~MouseBits
        endif
        endif
        edup
        db MouseKeepBits,MouseInkBits
        endm

        macro MouseWideRow ink,keep
        ifdef MOUSE_INTERLEAVED
        MouseWideByte ink,keep,MouseColumn
        else
        dup MouseSpan,WideColumnIndex
        MouseWideByte ink,keep,WideColumnIndex
        edup
        endif
        endm

        macro MouseWidePattern phase,span
MousePhase = phase
MouseSpan = span
        ifdef MOUSE_INTERLEAVED
        dup span,ArrowColumn
MouseColumn = ArrowColumn
        MouseArrowRows MouseWideRow
        edup
        else
        MouseArrowRows MouseWideRow
        endif
        endm

        macro MouseWideData
mouseWideShapes
        if MouseGroup == 4
        db 2
        dw mouseWidePhase0
        db 2
        dw mouseWidePhase1
        db 3
        dw mouseWidePhase2
        db 3
        dw mouseWidePhase3
mouseWidePhase0
        MouseWidePattern 0,2
mouseWidePhase1
        MouseWidePattern 1,2
mouseWidePhase2
        MouseWidePattern 2,3
mouseWidePhase3
        MouseWidePattern 3,3
        else
        db 4
        dw mouseWidePhase0
        db 4
        dw mouseWidePhase1
mouseWidePhase0
        MouseWidePattern 0,4
mouseWidePhase1
        MouseWidePattern 1,4
        endif
        endm
