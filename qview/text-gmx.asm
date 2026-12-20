; SPDX-License-Identifier: MIT (see LICENSE)
;
; GMX graphics, using the file window briefly for each video plane.
gmxPitch        equ textColumns*8
gmxFrame        equ gmxPitch*(screenRows+1)
gmxFrames       equ #5C78       ;BASIC FRAMES, low byte
gmxBeamScorpion equ 2082        ;26 T (3.5 MHz) per loop, after raster 184
gmxBeamPentagon equ 2150
gmxMode         db 0
gmxActive       db 0
gmxWindow       db 0
gmxShown        db 0            ;#7FFD D3 of the screen on display
gmxOffset       dw 0
gmxFormerInfo   dw 0
gmxNewInfo      dw 0

gmxPrepare
        ld a,plugin.ValPages
        call plugin.Get
        ret c
        ld a,l
        cp 4
        ret c
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        ld a,l
        bit 2,a
        scf
        ret z
        ld a,h
        and #F0
        ld (gmxMode),a
        ret

wideOn
        ld a,(gmxActive)
        or a
        ret nz
        inc a
        ld (gmxActive),a
        call GmxAttributes
        ld hl,#5800
        ld de,Window+gmxFrame
        ld bc,#180
        ldir
        call GmxPixels
        ld de,Window+gmxFrame
        ld bc,#180
        ldir
        call gmxBlankZx
        ld hl,Window
        ld bc,gmxFrame
        xor a
        call gmxFill
        call GmxAttributes
        ld hl,Window
        ld bc,gmxFrame
        ld a,(bodyColour)
        call gmxFill
        call gmxBackPage
        call gmxTiming
        jp gmxShow

TxtEnd
        xor a
TxtExit
        push af
        ld a,(gmxActive)
        or a
        jr z,gmxExit
        call gmxHide
        xor a
        ld (gmxShown),a
        ld a,#11
        ld (GmxVideoPort),a
        call GmxAttributes
        ld hl,Window+gmxFrame
        ld de,#5800
        ld bc,#180
        ldir
        call GmxPixels
        ld hl,Window+gmxFrame
        ld bc,#180
        ldir
        call gmxBackPage
gmxExit
        pop af
        jp plugin.Exit

; Slow QC calls use the ZX screen with black attributes, keeping the panels hidden.
TxtRead
        ld a,d
        ld (gmxReadPage),a
        ld a,plugin.FnRead
        push hl
        ld hl,plugin.Call
        ld (gmxInvoke),hl
        pop hl
        call gmxSlow
        ret c
        push af
gmxReadPage equ $+1
        ld a,0
        bit 7,a
        jr nz,gmxReadDone
        push hl
        ld h,b
        ld l,c
        dec hl
        ld a,h
        rlca
        rlca
        and 3
        ld hl,gmxReadPage
        add a,(hl)
        ld (gmxWindow),a
        pop hl
gmxReadDone
        pop af
        ret

TxtPut
        push hl
        ld hl,plugin.Put
        ld (gmxInvoke),hl
        pop hl
gmxSlow
        push af
        push bc
        push de
        push hl
        ld a,(gmxActive)
        or a
        call nz,gmxHide
        pop hl
        pop de
        pop bc
        pop af
gmxInvoke equ $+1
        call plugin.Call
        push af
        push bc
        push de
        push hl
        ld a,(gmxActive)
        or a
        call nz,gmxResume
        pop hl
        pop de
        pop bc
        pop af
        ret

gmxResume
        call gmxBlankZx
gmxShow
        ld a,(gmxShown)
        call gmxSelect
        ld hl,(gmxOffset)
        call gmxScrollOut
        ld b,#7E
        ld a,(gmxMode)
        or #88                  ;GMX graphics and turbo while the viewer is active
        out (c),a
        ret
gmxHide
        ld bc,#7EFD
        ld a,(gmxMode)
        out (c),a
        ld hl,0
        call gmxScrollOut
        xor a
        jp gmxSelect
gmxBlankZx
        ld hl,#5800
        ld bc,#300
        xor a
gmxFill
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        dec bc
        ldir
        ret

gmxSwitchPage
        ld a,l
        ld (gmxWindow),a
gmxPage
        ld a,plugin.FnPage
        jp plugin.Call
gmxBackPage
        push hl
        ld a,(gmxWindow)
        ld l,a
        call gmxPage
        pop hl
        ret


wideScrollUp
        ld bc,gmxPitch
        jr gmxScheduleScroll
wideScrollDown
        ld bc,gmxFrame-gmxPitch
gmxScheduleScroll
        ld (gmxPending),bc
        ret

; Prepare the text row before entering the timed section, including any slow file read.
gmxScroll
        ld bc,(gmxPending)
        ld a,b
        or c
        ret z
        ld hl,0
        ld (gmxPending),hl
        push bc
        ld de,infoRow*256
        call gmxCell
        ld (gmxFormerInfo),hl
        pop bc
        ld hl,(gmxOffset)
        add hl,bc
        call gmxWrap
        ld (gmxOffset),hl
        ld de,infoRow*256
        call gmxCell
        ld (gmxNewInfo),hl
        call gmxMakeCopy
        call gmxBeamWait
        call GmxPixels
        di
        ld (gmxCopySp),sp
        jp gmxCopyCode

gmxMoveInfo
gmxCopySp equ $+1
        ld sp,0
        ei
        call GmxAttributes
        ld hl,(gmxNewInfo)
        ld a,(infoColour)
        call gmxFillRow
        ld hl,(gmxFormerInfo)
        ld a,(bodyColour)
        and #78
        ld c,a
        rrca
        rrca
        rrca
        and 7
        or c
        call gmxFillRow
gmxBeamCommit
        ld hl,(gmxOffset)
        call gmxScrollOut       ;the beam is already past the old info row
        jp gmxBackPage

; The two ZX timings have 312 and 320 lines. Measure in the ZX mode at 3.5 MHz, where WAIT is disabled.
; At 70,800 T an IM 1 interrupt has changed FRAMES in the shorter timing alone.
gmxTiming
        xor a
        call gmxSpeed
        halt
        ld a,(gmxFrames)
        ld d,a
        ld bc,2720
        call gmxDelay
        ld a,(gmxFrames)
        cp d
        ld hl,gmxBeamPentagon
        jr z,gmxTimingSet
        ld hl,gmxBeamScorpion
gmxTimingSet
        ld (gmxBeamDelay),hl
        ret

gmxBeamWait
        halt
        ld a,8
        call gmxSpeed
gmxBeamDelay equ $+1
        ld bc,gmxBeamPentagon
        call gmxDelay
        ld a,#88
        jr gmxSpeed

gmxDelay
        dec bc
        ld a,b
        or c
        jr nz,gmxDelay
        ret

gmxSpeed
        ld d,a
        ld bc,#7EFD
        ld a,(gmxMode)
        and #70
        or d
gmxSpeedOut
        out (c),a
        ret

; Fill one attribute strip during blanking. Save the viewer stack before pushing bytes to video RAM.
gmxFillRow
        di
        ld (gmxFillSp),sp
        ld de,gmxPitch
        add hl,de
        ld sp,hl
        ld d,a
        ld e,a
        ld b,gmxPitch/32
gmxFillBurst
        dup 16
        push de
        edup
        djnz gmxFillBurst
gmxFillSp equ $+1
        ld sp,0
        ei
        ret
        assert gmxPitch%32 == 0

gmxScrollOut
        ld bc,#7AFD
        out (c),l
        ld b,#7C
        out (c),h
        ret

wideClearInfo
        ld de,infoRow*256
        call gmxCell
        push hl
        call GmxPixels
        ld bc,gmxPitch
        xor a
        call gmxFill
        call GmxAttributes
        pop hl
        ld bc,gmxPitch
        ld a,(infoColour)
        call gmxFill
        jp gmxBackPage

; The parser supplied a complete row of character codes and attributes.
widePaintRow
        call gmxScroll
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
        call gmxCell
        push hl
        call GmxPixels
        ex de,hl
        ld a,high GmxFont
        assert low wideRowData == 0 && textColumns%8 == 0 && gmxPitch%8 == 0
gmxPaintRaster
        ld b,a
        ld hl,wideRowData
gmxPaintPixels
        dup 7
        ld c,(hl)
        inc l
        ld a,(bc)
        ld (de),a
        inc e
        edup
        ld c,(hl)
        inc l
        ld a,(bc)
        ld (de),a
        inc de                  ;8-byte groups start on an 8-byte boundary
        ld a,l
        cp textColumns
        jr nz,gmxPaintPixels
        ld a,b
        inc a
        cp high GmxFontEnd
        jr nz,gmxPaintRaster
        call GmxAttributes
        pop de
        ld a,8
gmxPaintColour
        ld hl,wideRowData+#80
        call Ldi32
        call Ldi32
        call Ldi16
        dec a
        jr nz,gmxPaintColour
        jp gmxBackPage

; Print B characters from HL on line D at column E.
WidePrint
        push hl
        push bc
        call gmxCell
        push hl
        call GmxPixels
        pop de
        pop bc
        pop hl
gmxPrintNext
        ld a,(hl)
        cp #F3
        jr nz,gmxPrintCode
        ld a,#FA
gmxPrintCode
        push bc
        push de
        push hl
        ex de,hl
        ld c,a
        ld b,high GmxFont
        ld de,textColumns
gmxPrintRaster
        ld a,(bc)
        ld (hl),a
        add hl,de
        inc b
        ld a,b
        cp high GmxFontEnd
        jr nz,gmxPrintRaster
        pop hl
        pop de
        pop bc
        inc hl
        inc de
        djnz gmxPrintNext
        jp gmxBackPage

        include "../qviewgmx/font.asm"
gmxPending      dw 0

; Past the font (QViewGMX's description's room before it, its alignment's): the cell's address, the pointer.
gmxWrap
        ld bc,-gmxFrame
        add hl,bc
        ret c
        ld bc,gmxFrame
        add hl,bc
        ret

; HL = the address of visible row D, column E, on either plane.
gmxCell
        ld a,d
        add a,a
        add a,a
        add a,d
        srl a
        ld h,a
        ld a,0
        rra
        ld l,a
        ld bc,(gmxOffset)
        add hl,bc
        call gmxWrap
        ld b,0
        ld c,e
        add hl,bc
        set 7,h
        set 6,h
        ret

MousePointer
        ld a,(MouseVisible)
        or a
        ret z
        call wideMouseCoords
        call gmxCell
        call GmxAttributes
        ld de,textColumns
        ld b,8
gmxPointerLine
        ld a,(hl)
        xor #3F
        ld (hl),a
        add hl,de
        djnz gmxPointerLine
        jp gmxBackPage

; Prepare ascending 16-byte copies while the beam is unconstrained. When run late in the frame, each copy
; stays behind the beam even if it starts before the last raster of the old body row has been scanned.
gmxCopyBlock    equ ExactLineSize-5
gmxCopyBytes    equ (gmxPitch/16)*gmxCopyBlock+3

gmxMakeCopy
        push ix
        ld hl,(gmxNewInfo)
        ld bc,16
        add hl,bc
        ex de,hl
        ld hl,(gmxFormerInfo)
        ld ix,gmxCopyCode
        ld a,gmxPitch/16
gmxCopyNext
        push af
        push hl
        push de
        push ix
        pop de
        ld hl,ExactLineCode
        ld bc,gmxCopyBlock
        ldir
        pop hl
        ld (ix+14),l
        ld (ix+15),h
        ld bc,16
        add hl,bc
        ex (sp),hl
        ld (ix+1),l
        ld (ix+2),h
        add hl,bc
        pop de
        ld bc,gmxCopyBlock
        add ix,bc
        pop af
        dec a
        jr nz,gmxCopyNext
        ld (ix),#C3
        ld (ix+1),low gmxMoveInfo
        ld (ix+2),high gmxMoveInfo
        pop ix
        ret
