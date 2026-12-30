; SPDX-License-Identifier: MIT (see LICENSE)
;
; A multicolour picture exact in a window of 16 columns on a Pentagon: each line's attributes there are written for
; the next line while the beam draws this one. The window takes the columns whose attributes change most within the
; cells (the rest stay as common/multicolour.asm shows them). A line's code: LD SP to the next line's 16 attributes, 8
; POPs (the alternate set too), LD SP past their place on the screen, 8 PUSHes, NOPs up to the line's 224 T-states.
; Started 16 T-states before the beam reaches the window's first cell, the PUSHes write its last cell 39 T-states after
; the beam left it and its first 37 before the beam comes back: the margins for an exact start. Other frames (the
; Spectrums' contended memory, a turbo) keep the near picture.
; The plugin's module gives Pixels (the screen's order, 6K) and Attrs (a line's 32 attributes, 192 lines) in page 0 at
; #C000, page 0 free from #F000 to #F1F3 (IM 2's table and handler: pentagon-frame.asm, included too), ExactCounts (32
; bytes, low byte #20 of a 256-byte page) and ExactCode (ExactCodeSize bytes). The files of common/ have no module of
; their own: a plugin includes them in its module.

exactColumns    equ 16
exactLeadT      equ 16          ;a line's code starts so long before the beam reaches the window's first cell
exactEntryT     equ 58          ;the frame code's start: IM 2 19, RET 10, CALL ExactFrame 17, its JP 10, HALT ~2
exactPrologueT  equ 25          ;LD (nn),SP 20, LD BC,nn 10, the delay's last JR NZ 7 instead of 12
exactWaitT      equ ExactPaperT-exactLeadT-exactEntryT-exactPrologueT
exactRounds     equ exactWaitT/26 ;the delay's rounds, 26 T-states each
exactNops       equ (exactWaitT%26+2)/4 ;then NOPs: these and one a column of the window's start
ExactCodeSize   equ exactPrologueEnd-exactPrologue+exactNops+32-exactColumns+192*ExactLineSize+3

; ExactPrepare, before Multicolour, picks the window and, on a Pentagon, builds the frame code, puts the window's own
; pixels on the screen and leaves the rest to Multicolour (MulticolourSkip). Out: A = 0 if the picture is exact
; everywhere. Spoils all but IY.
ExactPrepare
        ld a,32
        ld (MulticolourSkip),a
        xor a
        ld (exactBeam),a
        call exactWindow
        ret z                   ;no line's attributes change in a cell: the near picture is the picture
        picture_speed plugin.TurboExact
        call ExactMeasure
        push af
        call ExactOff
        picture_speed plugin.TurboStartup
        pop af
        ld a,1
        ret c                   ;not a Pentagon's frame
        ld (exactBeam),a
        call exactPixels
        ld a,(exactFrom)
        ld (MulticolourSkip),a  ;Multicolour leaves the window
        call exactMake
        ld hl,ExactCode
        ld (exactRun),hl
        ld hl,(exactOutside)
        ld a,h
        or l
        ret

; ExactSpeed selects 3.5 MHz before displaying the prepared raster.
ExactSpeed
        ld a,(exactBeam)
        or a
        ret z
        picture_speed plugin.TurboExact
        ret

; ExactOn sets IM 2 for ExactFrame. Returns Z if there is no frame code. Spoils AF.
ExactOn
        ld a,(exactBeam)
        or a
        ret z
        jp ExactIm2

; ExactFrame, called right after the frame's HALT (IM 2, ExactOn), shows the frame's lines; nothing without the
; frame code. Spoils all but IX, IY.
ExactFrame
exactRun equ $+1
        jp exactNone
exactEnd
exactSP equ $+1
        ld sp,0
exactNone
        ret

; exactWindow counts for each column the lines whose attribute differs from the line's above in the cell, and puts the
; window where most are. Out: Z if none at all; exactFrom, exactOutside (those outside the window). Spoils all but IY.
exactWindow
        ld hl,ExactCounts
        ld b,32
exactClear
        ld (hl),0
        inc hl
        djnz exactClear
        ld hl,Attrs+32
        ld c,191
exactLine
        ld a,l
        and #E0                 ;the line in its cell (Attrs 256-aligned)
        jr nz,exactCompare
        ld de,32
        add hl,de
        jr exactLineNext
exactCompare
        ld d,h
        ld a,l
        sub 32
        ld e,a                  ;DE: the line above
        ld b,32
exactColumn
        ld a,(de)
        cp (hl)
        jr z,exactSame
        push hl
        ld a,l
        and 31
        or low ExactCounts
        ld l,a
        ld h,high ExactCounts
        inc (hl)
        pop hl
exactSame
        inc hl
        inc de
        djnz exactColumn
exactLineNext
        dec c
        jr nz,exactLine
        ld hl,ExactCounts
        ld b,32
        call exactSum
        ld (exactOutside),de
        ld a,d
        or e
        ret z
        ld hl,0                 ;the most, at C
        ld c,l
exactTry
        push hl
        ld a,c
        or low ExactCounts
        ld l,a
        ld h,high ExactCounts
        ld b,exactColumns
        call exactSum
        pop hl
        or a
        sbc hl,de
        add hl,de
        jr nc,exactLess         ;the first of equal sums kept
        ex de,hl
        ld a,c
        ld (exactFrom),a
exactLess
        inc c
        ld a,c
        cp 32-exactColumns-1    ;the last two columns are the slideshow's icon and the sign's
        jr c,exactTry
        ex de,hl
        ld hl,(exactOutside)
        or a
        sbc hl,de
        ld (exactOutside),hl
        or 1                    ;NZ
        ret

; exactSum: DE = the sum of B counts at HL. Spoils AF, B, HL.
exactSum
        ld de,0
exactAdd
        ld a,(hl)
        inc hl
        add a,e
        ld e,a
        jr nc,exactAdded
        inc d
exactAdded
        djnz exactAdd
        ret

; exactPixels puts the file's pixels of the window on the screen. Spoils AF, BC, DE, HL.
exactPixels
        ld a,(exactFrom)
        ld l,a
        ld h,high Pixels
        ld b,192
exactPixelRow
        push bc
        push hl
        ld d,h
        res 7,d                 ;Pixels at #C000: the screen's #4000
        ld e,l
        ld bc,exactColumns
        ldir
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        djnz exactPixelRow
        ret

; exactMake builds the frame code at ExactCode: the prologue, its NOPs for the window's start, a line's code for each
; line (line y's writes line y+1's attributes, the last line's the first's), the JP to exactEnd. Spoils all but IY.
exactMake
        ld hl,exactPrologue
        ld de,ExactCode
        ld bc,exactPrologueEnd-exactPrologue
        ldir
        ld a,(exactFrom)
        add a,exactNops
        jr z,exactNopsDone      ;none (the window at column 0, no NOPs of the delay's)
        ld b,a
        xor a
exactNop
        ld (de),a
        inc de
        djnz exactNop
exactNopsDone
        ld a,(exactFrom)
        ld hl,Attrs+32
        add a,l
        ld l,a
        ld (exactSrc),hl
        ld b,192
exactMakeLine
        push bc
        ld hl,ExactLineCode
        ld bc,ExactLineSize
        push de
        ldir
        pop ix
        push de
        ld hl,(exactSrc)
        ld (ix+1),l
        ld (ix+2),h
        ld a,h
        sub high Attrs          ;the line's cell row: #5800 + row*32 + the window's start + 16
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,ScreenAttrs+exactColumns
        add hl,de
        ld a,(exactFrom)
        add a,l
        ld (ix+14),a
        ld (ix+15),h
        ld hl,(exactSrc)
        ld de,32
        add hl,de
        ld a,h
        cp high (Attrs+192*32)
        jr c,exactSrcSet
        ld de,-192*32
        add hl,de
exactSrcSet
        ld (exactSrc),hl
        pop de
        pop bc
        djnz exactMakeLine
        ex de,hl
        ld (hl),#C3             ;JP exactEnd
        inc hl
        ld (hl),low exactEnd
        inc hl
        ld (hl),high exactEnd
        ret

exactPrologue
        ld (exactSP),sp
        ld bc,exactRounds
exactDelay                      ;26 T-states a round
        dec bc
        ld a,b
        or c
        jr nz,exactDelay
exactPrologueEnd

        include "pentagon-window-line.asm"

        assert Attrs+192*32 <= ExactTable && low Attrs == 0 && low ExactCounts == #20

exactBeam       db 0            ;1: the frame code is built
exactFrom       db 0            ;the window's first column
exactOutside    dw 0
exactSrc        dw 0
