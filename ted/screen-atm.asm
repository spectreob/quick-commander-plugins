; SPDX-License-Identifier: MIT (see LICENSE)
;
; TedATM's screen: the ATM Turbo 2+ and BaseConf text mode, 80x25 (common/atm-text.asm, as the text viewer's QViewATM):
; rows 0..22 the text, white on blue, 23 the status line and 24 the keys, black on yellow; the cursor its cell's colours
; complemented. While it is shown QC's text lanes are parked in plugin memory. They are restored
; before leaving the editor.

AtmLines        equ 25
atmPlaneSize    equ AtmLines*AtmLane
atmParkedSize   equ 4*atmPlaneSize+AtmShadowSize
TextColour      equ #0F         ;white on blue
BarColour       equ #30         ;black on yellow
CursorFlip      equ #3F         ;the ink and the paper swapped, their brightness kept (QViewATM's pointer's)
atmRow          equ 64          ;a row's lane from the one above (atmRowAt's)

; screenPrepare: ERS's cp866 font checked. Out: CF as AtmFontCheck.
screenPrepare   equ AtmFontCheck

; screenOn: blank lanes in place of QC's, the second screen in text mode.
screenOn
        ld a,(atmShown)
        dec a
        ret z
        dec a
        jr z,atmTextOn
        ld hl,AtmParked
        ld de,AtmParked+1
        ld (hl)," "
        ld bc,2*atmPlaneSize-1
        ldir
        inc hl
        ld (hl),b
        inc de
        ld bc,2*atmPlaneSize+AtmShadowSize-1
        ldir
        call AtmExchange
atmTextOn
        ld a,plugin.FnScreenSecond
        call plugin.Call
        ld e,AtmModeText
        call AtmVideoMode
        ld a,1
        ld (atmShown),a
        ret

; screenCover: before QC writes the file. QC leaves the text mode on and takes it off itself for a question on a disk
; error. screenOn comes after the write.
screenCover
        ld a,2
        ld (atmShown),a
        ret

; screenOff: the Spectrum's mode and main screen, with QC's lanes restored.
screenOff
        ld a,(atmShown)
        or a
        ret z
        xor a
        ld (atmShown),a
        ld e,AtmModeZX
        call AtmVideoMode
        ld a,plugin.FnScreenMain
        call plugin.Call
        jp AtmExchange

; AtmBackPage: the text's page (0) at #C000 again (atm-text.asm's). Keeps BC, DE, HL.
AtmBackPage
        push hl
        ld hl,0
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

; rowPrint prints Columns characters from HL on row D: the codes (the even columns' plane, then the odd ones'), then
; the row's colours. Spoils AF, BC, DE, HL.
rowPrint
        push hl
        call atmRowAt
        call AtmCharPage
        pop de
        ld b,Columns/2
atmRowCodes
        ld a,(de)
        inc de
        call AtmCode
        ld (hl),a               ;an even column's
        set 5,h
        ld a,(de)
        inc de
        call AtmCode
        ld (hl),a               ;the odd one's, the other plane
        res 5,h
        inc hl
        djnz atmRowCodes
        ld d,c                  ;(atmRowAt's: the row)
        call atmRowAt
        ld a,c
        cp Rows
        ld a,TextColour
        jr c,atmRowColour
        ld a,BarColour
atmRowColour
        call AtmAttribute
        ld c,a
        call AtmAttrPage
        ld b,Columns/2
atmRowColours
        set 5,h
        ld (hl),c               ;an even column's in the odd plane
        res 5,h
        inc hl
        ld (hl),c               ;an odd one's a byte on in the even plane
        djnz atmRowColours
        jp AtmBackPage
; atmRowAt: HL the even plane's row (row D, C its number too). Spoils AF.
atmRowAt
        ld c,d
        ld l,d
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,high AtmEven
        ld h,a
        ld a,l
        add a,low AtmEven
        ld l,a
        ret nc
        inc h
        ret
        assert (AtmEven & #2000) == 0 && (AtmOdd ^ AtmEven) == #2000

; shiftRows shifts the text's rows a row up (A 1) or down (-1), the cursor off: their codes alone, in both planes, a
; row's Columns/2 bytes each (the rest of a lane not the text's), the colours being the same; the row uncovered is
; drawRow. The text viewer's QViewATM scrolls its ring of rows' programs (qview/text-atm.asm), which the editor's rows,
; printed in place, have not. Spoils AF, BC, DE, HL.
shiftRows
        push af
        call AtmCharPage
        pop af
        ld hl,AtmEven+atmRow    ;up: each row's codes from the one under it, from the top
        ld de,AtmEven
        ld bc,atmRow
        ld a,Rows-1
        jp p,atmShiftSet
        ld hl,AtmEven+(Rows-2)*atmRow ;down: from the one above it, from the bottom
        ld de,AtmEven+(Rows-1)*atmRow
        ld bc,-atmRow
        xor a
atmShiftSet
        ld (drawRow),a
        ld a,Rows-1
atmShiftRow
        push af
        push bc
        call atmLaneCodes
        set 5,h
        set 5,d
        call atmLaneCodes
        res 5,h
        res 5,d
        pop bc
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        pop af
        dec a
        jr nz,atmShiftRow
        ld (step),a
        jp AtmBackPage
atmLaneCodes                    ;a row's codes in a plane, HL's to DE's, both kept
        push hl
        push de
        ld bc,Columns/2
        ldir
        pop de
        pop hl
        ret

; cursorFlip complements the cursor's cell's colours (cursorRow, cursorColumn). Spoils AF, BC, DE, HL.
cursorFlip
        ld a,(cursorRow)
        ld d,a
        ld a,(cursorColumn)
        ld e,a
        call AtmCell            ;its code's place
        ld a,h
        xor #20                 ;its colour in the other plane
        ld h,a
        bit 0,e
        jr z,atmCursorAt
        inc hl                  ;an odd column's a byte on
atmCursorAt
        call AtmAttrPage
        ld a,(hl)
        xor CursorFlip
        ld (hl),a
        jp AtmBackPage

atmShown        db 0            ;1 the text mode on, 2 QC may have taken it off (screenCover)

        include "../common/atm-text.asm"
        include "../common/gluk-cmos.asm"
        include "../common/baseconf-latch.asm"
