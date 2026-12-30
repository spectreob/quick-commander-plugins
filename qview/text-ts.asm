; SPDX-License-Identifier: MIT (see LICENSE)
;
; TS-Conf native text, with the file window returned after each screen access.

tsTextPage      equ #F6
tsFontPage      equ tsTextPage^1
tsPagePort      equ #13AF
tsVConfig       equ #00AF
tsVPage         equ #01AF
tsYOffset       equ #04AF
tsTextMode      equ #53         ;320x200 text, sprite and tile layers disabled
tsAttributeSize equ #300
tsSavedAttributes equ Window+2048 ;after the character generator in page F7

tsActive        db 0
tsTop           db 0
tsSavedPage     db 0
tsPending       db 0            ;tsTop's move not yet shown: 1, -1 (a row), infoRow+1 (a screen)
tsRowWaiting    db 0            ;the new bottom row waits for the offset
tsFontLoaded    db 0

        include "text-late.asm"

tsLoadFont
        ld hl,tsFontLoaded
        ld a,(hl)
        or a
        ret nz                  ;a file opened again: the font's place has other data
        inc (hl)
        ld a,tsFontPage
        call tsMap
        ld de,Window
        ld c,0
tsFontGlyph
        ld b,high GmxFont
tsFontRaster
        ld a,(bc)
        ld (de),a
        inc de
        inc b
        ld a,b
        cp high GmxFontEnd
        jr nz,tsFontRaster
        inc c
        jr nz,tsFontGlyph
        ld hl,mouseCellShape
        ld de,Window+8*MouseCellGlyph
        ld bc,16
        ldir
        jp tsRestorePage

wideOn
        ld a,(tsActive)
        or a
        ret nz
        inc a
        ld (tsActive),a
        ld a,tsFontPage
        call tsMap
        ld de,tsSavedAttributes
        ld hl,#5800
        ld bc,tsAttributeSize
        ldir
        call tsRestorePage
        call tsBlankZx
        call tsBlankRows
        jp tsShow

; tsBlankRows: the rows shown till the first screen's flip blank in the text's colour, as the other wide modes clear
; their screens: the text page keeps an earlier view's ring. Spoils AF, BC, DE, HL.
tsBlankRows
        ld hl,bodyColour
        ld a,(hl)
        call tsColour
        ld (tsBlankColour),a
        ld de,0
        call tsCell             ;the text page mapped, HL the first shown row
        ld b,infoRow+1          ;the information row's place too: 320x200 shows 25
tsBlankRow
        push bc
        ld l,0
        ld a," "
        call tsFill
        ld l,#80
tsBlankColour equ $+1
        ld a,0
        call tsFill
        ld a,h
        inc a
        and 63
        or high Window
        ld h,a
        pop bc
        djnz tsBlankRow
        jp tsRestorePage

TxtEnd
        xor a
TxtExit
        push af
        ld a,(tsActive)
        or a
        jr z,tsExit
        call tsHide
        ld a,tsFontPage
        call tsMap
        ld hl,tsSavedAttributes
        ld de,#5800
        ld bc,tsAttributeSize
        ldir
        call tsRestorePage
tsExit
        call LatePut
        pop af
        jp plugin.Exit

; Slow calls. The text stays on; QC shows the Spectrum's black screen itself for a question on a disk error.
TxtRead
        push hl
        ld hl,plugin.Call
        jr tsSlow
TxtPut
        call LateKeep
        push hl
        ld hl,plugin.Put
tsSlow
        ld (tsInvoke),hl
        pop hl
tsInvoke equ $+1
        call plugin.Call
        push af
        push bc
        push de
        push hl
        ld a,(tsActive)
        or a
        jr z,tsSlowBack
        ld a,(#5AE0)            ;a question colours line 23
        or a
        jr z,tsSlowBack
        call tsBlankZx
        call tsShow
tsSlowBack
        pop hl
        pop de
        pop bc
        pop af
        ret

tsBlankZx
        ld hl,#5800
        ld de,#5801
        ld bc,tsAttributeSize-1
        ld (hl),0
        ldir
        ret

; Earlier QC builds also select the ZX video page here. Reassert the text page for those hosts.
tsSwitchPage
        ld a,plugin.FnPage
        jr tsCallPage
tsShadowPage
        ld a,plugin.FnPage7
tsCallPage
        call plugin.Call
        push af
        push bc
        ld a,(tsActive)
        or a
        call nz,tsSelectText
        pop bc
        pop af
        ret

tsShow
        call tsSelectText
        call tsScrollOut
        ld b,high tsVConfig
        ld a,tsTextMode
        out (c),a
        ret
tsSelectText
        ld bc,tsVPage
        ld a,tsTextPage
        out (c),a
        ret
tsHide
        ld bc,tsVConfig
        xor a
        out (c),a
        ld b,high tsYOffset
        out (c),a
        inc b
        out (c),a
        ld b,high tsVPage
        ld a,5
        out (c),a
        ret

; The ring (64 rows, 25 shown) keeps rows of earlier screens, and TS-Conf takes the offset line by line. A scroll
; or a new screen moves tsTop, the offset waits for the frame's start after waitInput's HALT (tsFlip); till then
; the information row is drawn at its shown place, new rows out of sight, the new bottom row of a scroll up (the
; information row's place) in tsFlip. No row of an earlier screen is shown, no frame is split.
tsPageStart
        call tsFlip
        ld hl,tsTop
        ld a,(hl)
        add a,infoRow+1
        ld (hl),a
        ld a,infoRow+1
        ld (tsPending),a
        ret
wideScrollUp
        call tsFlip             ;a scroll not yet shown
        ld hl,tsTop
        inc (hl)
        ld a,1
        jr tsScroll
wideScrollDown
        call tsFlip
        ld hl,tsTop
        dec (hl)
        ld a,-1
tsScroll
        ld (tsPending),a
        ret
tsFlip
        ld hl,tsPending
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        neg
        add a,infoRow
        ld d,a                  ;the information row's place till now
        call tsScrollOut        ;first: an offset written after the frame's top border shifts the frame in WUS
        ld e,infoRow
        call tsCopyRow
        ld b,h                  ;the information row's former place: the new bottom row's after a scroll up
        ld hl,tsRowWaiting
        ld a,(hl)
        ld (hl),0
        or a
        jp z,tsRestorePage
        ld d,b
        ld hl,wideRowData
        ld e,l
        call tsCopyCells
        jp tsRestorePage
; Visible rows D, E: copy row D's characters and attributes over row E. The text page stays mapped, H row D's.
tsCopyRow
        ld a,(tsTop)
        add a,e
        and 63
        or high Window
        push af
        ld e,0
        call tsCell
        pop af
        ld d,a
; Copy a row's characters and attributes from HL to DE (both at a row's start).
tsCopyCells
        ld bc,textColumns
        ldir
        ld l,#80
        ld e,l
        ld c,textColumns
        ldir
        ret
; The shown offset: tsTop before a pending scroll.
tsScrollOut
        ld a,(tsPending)
        ld b,a
        ld a,(tsTop)
        sub b
        and 63
        add a,a
        add a,a
        add a,a
        ld bc,tsYOffset
        out (c),a
        inc b
        ld a,0
        rla
        out (c),a
        ret

; D,E = visible row and column. Return HL in the mapped text page. The information row is at its shown place.
tsCell
        ld a,d
        cp infoRow
        ld a,(tsTop)
        jr nz,tsCellRow
        ld hl,tsPending
        sub (hl)
tsCellRow
        add a,d
        and 63
        or high Window
        ld h,a
        ld l,e
        ld a,tsTextPage
tsMap
        push af
        ld bc,tsPagePort
        in a,(c)
        ld (tsSavedPage),a
        pop af
        out (c),a
        ret
tsRestorePage
        ld bc,tsPagePort
        ld a,(tsSavedPage)
        out (c),a
        ret

; Map ZX colours to TS-Conf's low ink and high paper palette nibbles.
tsColour
        and #78
        add a,a
        xor (hl)
        and #F8
        xor (hl)
        bit 6,(hl)
        ret z
        or #88
        ret

wideClearInfo
        ld de,infoRow*256
        call tsCell
        push hl
        ld a," "
        call tsFill
        ld hl,infoColour
        ld a,(hl)
        call tsColour
        pop hl
        set 7,l
        call tsFill
        jp tsRestorePage
tsFill
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        ld bc,textColumns-1
        ldir
        ret

widePaintRow
        assert low wideRowData == 0
        ld hl,wideRowData+#80   ;the attributes in TS-Conf's form first: tsFlip only copies
        ld b,textColumns
tsColourRow
        ld a,(hl)
        call tsColour
        ld (hl),a
        inc l
        djnz tsColourRow
        ld a,(tsPending)
        dec a
        jr nz,tsPaintRow
        inc a
        ld (tsRowWaiting),a     ;its place shows the information row till tsFlip
        ret
tsPaintRow
        ld hl,(rowScreen)
        ld a,h
        and #18
        ld d,a
        ld a,l
        rlca
        rlca
        rlca
        and 7
        or d
        ld d,a
        ld e,0
        call tsCell
        ex de,hl
        ld hl,wideRowData
        call tsCopyCells
        jp tsRestorePage

; B characters at D,E, in an information row whose attributes are ready.
WidePrint
        push hl
        push bc
        call tsCell
        ex de,hl
        pop bc
        pop hl
tsPrintNext
        ld a,(hl)
        cp #F3
        jr nz,tsPrintChar
        ld a,#FA
tsPrintChar
        ld (de),a
        inc hl
        inc de
        djnz tsPrintNext
        jp tsRestorePage

MouseCellColumns equ textColumns
MouseCellGlyph  equ 0           ;the text renderer treats this code as a control
MouseCellEnd    equ tsRestorePage
MouseCellMap
        ld a,tsTextPage
        jp tsMap
MouseCellAddress
        ld a,(tsTop)
        ld hl,tsPending
        sub (hl)                ;the ring offset on display until tsFlip
        add a,d
        and 63
        or high Window
        ld h,a
        ld l,e
        jr MouseCellMap

; Two character codes represent the eight ink rows at double width.
        macro MouseGlyphRow ink,keep
        if ink != 0
MouseGlyphBits = 0
        dup 4,ArrowInkDot
        if (ink & (#80>>(ArrowInkDot+MouseGlyphHalf))) != 0
MouseGlyphBits = MouseGlyphBits | (#C0>>(2*ArrowInkDot))
        endif
        edup
        db MouseGlyphBits
        endif
        endm
        macro MouseCellShapeData
mouseCellShape
        dup 2,ArrowGlyphPart
MouseGlyphHalf = 4*ArrowGlyphPart
        MouseArrowRows MouseGlyphRow
        edup
        assert $-mouseCellShape == 16
        endm

        include "../qviewgmx/font.asm"
