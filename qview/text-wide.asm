; SPDX-License-Identifier: MIT (see LICENSE)
;
; Row parsing and cell coordinates for the wide text renderers.

wideDumpMarginCols equ 8

wideLine
        ld hl,wideRowData
        call inDump
        jr z,atmNext
        push bc                 ;keep the dump's address colour after the left margin
        ld a,(bodyColour)
        ld c,a
        ld b,wideDumpMarginCols
atmDumpMargin
        ld a," "
        call atmPut
        djnz atmDumpMargin
        pop bc
atmNext
        djnz atmTake
        ld a,(wideIndent)
        or a
        jr z,atmPadding
        ld a,l
        dec a
        cp 64
        jr nc,atmPadding
        call atmCenterRow
        ld a,l
        cp textColumns
        jp z,widePaintRow
atmPadding
        ld a,(bodyColour)
        ld c,a                  ;the rest in the normal colour
atmRest
        ld a," "
        call atmPut
        jr nz,atmRest
        jp widePaintRow
atmTake
        ld a,(de)
        inc e
        jr nz,atmTaken
        inc d
        call z,nextTextPage
atmTaken
        cp #14+1
        jr c,atmControl
atmCharacter
        call atmPut
        jr nz,atmNext
        jp widePaintRow              ;the row full
atmControl
        cp #D
        jr z,atmNext
        cp #A
        jr z,atmNext
        cp 9
        jr nz,atmColour
atmTab
        ld a," "
        call atmPut
        jp z,widePaintRow
        ld a,l
        and 7
        jr nz,atmTab
        jr atmNext
atmColour
        call colorCode
        jr atmCharacter

; Make room at the left of the row in both buffers, then fill it in the normal colour.
atmCenterRow
        ld a,(wideIndent)
        add a,l
        cp textColumns+1
        ret nc                  ;a wider line after the sample can overrun the row when shifted
        push af
        ld c,l
        ld b,0
        dec l
        dec a
        ld d,h
        ld e,a
        push hl
        push de
        push bc
        lddr
        pop bc
        pop de
        pop hl
        set 7,l
        set 7,e
        lddr
        ld hl,wideRowData
        ld a,(bodyColour)
        ld c,a
        ld a,(wideIndent)
        ld b,a
atmCenterPad
        ld a," "
        call atmPut
        djnz atmCenterPad
        pop af
        ld l,a
        ret

; The margin from the first ScanSize bytes: WideMargin, a 64-column text's in the middle of the row, if no line is
; longer than 64 characters, else none. In UTF-8 count only initial bytes of characters.
WideMargin      equ (textColumns-64)/2
wideScanWidth
        ld bc,ScanSize
        ld a,(pageLast)
        or a
        jr nz,atmWidthStart
        ld hl,(pageTailBytes)
        ld a,h
        cp high ScanSize
        jr nc,atmWidthStart
        ld b,h
        ld c,l
atmWidthStart
        ld hl,Window
        ld d,0                  ;the line's characters
atmWidthNext
        ld a,b
        or c
        jr z,atmWidthDone
        ld a,(hl)
        inc hl
        dec bc
        cp 13
        jr z,atmWidthLine
        cp 10
        jr z,atmWidthLine
        cp 9
        jr z,atmWidthTab
        and #C0
        cp #80
        jr nz,atmWidthChar
        ld a,(coding)
        or a
        jr nz,atmWidthNext
        jr atmWidthChar
atmWidthTab
        ld a,d
        or 7
        ld d,a
atmWidthChar
        inc d
        ld a,d
        cp 65
        jr c,atmWidthNext
        xor a
        jr atmSetIndent
atmWidthLine
        ld d,0
        jr atmWidthNext
atmWidthDone
        ld a,WideMargin
atmSetIndent
        ld (wideIndent),a
        ret
wideIndent       db 0

; atmPut puts character A in wideRowData's cell L, C its attribute, L on. Out: Z at the end of the row.
atmPut
        ld (hl),a
        set 7,l
        ld (hl),c
        res 7,l
        inc l
        ld a,l
        cp textColumns
        ret
