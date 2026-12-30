; SPDX-License-Identifier: MIT (see LICENSE)
;
; TS-Conf 320x240, packed 4-bit pixels in a 512x512 ring. A redraw uses
; the other half of the ring. Line moves update only the edges and status.
        include "screen-wide.asm"

TsConfig        equ #00AF
TsVideoPage     equ #01AF
TsXOffset       equ #02AF
TsYOffset       equ #04AF
TsPalette       equ #07AF
TsPage3         equ #13AF
TsMode          equ #91
TsBanks         equ 8
TsRaster        equ 3           ;logical page of the linear monochrome redraw
TsSave          equ #C000+TextRows*VideoStride
TsPairs         equ #5700       ;four tables of two-pixel patterns
TsStage         equ PaintBuffer ;unused while the finished raster is expanded
TsStatusRows    equ VideoRows-StatusRow
ScrollSave      equ UpStates+32*StateSize
        assert ScrollSave+PageTrailMost*PagePlaceSize <= TailHeights
        assert StatusBuffer+TsStatusRows*VideoStride <= TsPairs
        assert TsPairs+4*256 <= #5B00 && TsSave+#1B00 <= #10000
        assert RowHigh-RowLow == 64 && StripRows+TsStatusRows <= RowHigh-RowLow
        assert VideoRows < 256 && VideoStride*4 <= 256

; Use only pages assigned by the host. Find eight consecutive physical
; banks aligned to eight, leaving the first four logical banks for the reader.
findTsVideo
        ld a,plugin.ValPages
        call plugin.Get
        ld b,l
        ld l,TsRaster+1
        ld de,0
findTsBank
        ld a,l
        cp b
        jr nc,noTsVideo
        ld a,plugin.FnPage
        call plugin.Call
        push bc
        ld bc,TsPage3
        in a,(c)
        pop bc
        cp d
        jr nz,findTsStart
        inc d
        dec e
        jr z,foundTsVideo
        jr findTsNext
findTsStart
        ld e,0
        ld d,a
        and TsBanks-1
        jr nz,findTsNext
        inc d
        ld e,TsBanks-1
findTsNext
        inc l
        jr findTsBank
noTsVideo
        call restorePage
        scf
        ret
foundTsVideo
        ld a,d
        sub TsBanks
        ld (tsPlane),a
        or a
        jp restorePage

videoPixels
        push hl
        ld l,TsRaster
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

        macro wideScreenSetup
screenSetup
        ld ix,block
        call FileName
        push bc
        ld a,plugin.FnScreenMain
        call plugin.Call
        ; Keep the panels visible until the blank TS raster is ready.
        ; The renderer's tables then reuse the ZX bitmap and attributes.
        xor a
        ld b,VideoRows
        call tsBlankRows
        halt
        call tsShow
        call RefreshWideTables
        call makeTsPairs
        call makeTsStatusColours
        call makeStatusRows
        ld hl,StatusBuffer
        ld bc,TsStatusRows*VideoStride
        xor a
        call fillBytes
        pop bc
        ld hl,NameText
        ld de,StatusRow*256+1
        jp print

; Expand each two-bit group of the monochrome source to one packed byte.
; Ink uses the normal ZX palette's white, and paper uses black.
makeTsPairs
        ld hl,TsPairs
        ld c,1
tsPairTable
        ld a,l
        ld b,c
tsPairRotate
        rlca
        rlca
        djnz tsPairRotate
        and 3
        add a,low tsPairColours
        ld e,a
        ld d,high tsPairColours
        ld a,(de)
        ld (hl),a
        inc l
        jr nz,tsPairTable
        inc h
        inc c
        ld a,c
        cp 5
        jr nz,tsPairTable
        ret
tsPairColours
        db 0,7,#70,#77
        assert low tsPairColours <= #FC

; Convert the host's ZX attribute to the four packed paper/ink pairs.
makeTsStatusColours
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,tsLookReady
        ld h,#30
tsLookReady
        ld a,h
        and #7F
        ld (infoColour),a
        and #40
        rrca
        rrca
        rrca
        ld d,a
        ld a,h
        and 7
        or d
        ld c,a                  ;ink
        ld a,h
        rrca
        rrca
        rrca
        and 7
        or d
        ld b,a                  ;paper
        ld hl,tsStatusColours
        call tsColourPair       ;paper in the left nibble
        ld a,c                  ;then ink
tsColourPair
        rlca
        rlca
        rlca
        rlca
        ld d,a
        or b
        ld (hl),a
        inc hl
        ld a,d
        or c
        ld (hl),a
        inc hl
        ret
        endm

        align 4
tsStatusColours
        ds 4

; The screen is complete before its origin is published.
curtainDown
        ld a,1
        ld (curtain),a
        ret

screenMain
        ld a,(curtain)
        or a
        ret z
        xor a
        ld (curtain),a
        ld hl,(tsOrigin)
        ld a,h
        xor 1
        ld h,a
        ld (tsTarget),hl
        ld hl,#C000
        ld b,TextRows
        xor a
        call tsExpandRows
        ld a,TextRows
        ld b,StatusRow-TextRows
        call tsBlankRows
        call tsWriteStatus
        halt
        ld hl,(tsTarget)
        ld (tsOrigin),hl
        jp tsShow

tsShow
        ld bc,TsXOffset
        xor a
        out (c),a
        inc b
        out (c),a
        call tsShowOrigin
        ld b,high TsPalette
        ld a,#0F
        out (c),a
        ld b,high TsVideoPage
        ld a,(tsPlane)
        out (c),a
        ld b,high TsConfig
        ld a,TsMode
        out (c),a
        ret

tsShowOrigin
        ld hl,(tsOrigin)
        ld bc,TsYOffset
        out (c),l
        inc b
        out (c),h
        ret

tsShowZx
        ld a,plugin.FnScreenMain
        call plugin.Call
        ld bc,TsYOffset
        xor a
        out (c),a
        inc b
        out (c),a
        ld b,high TsConfig
        out (c),a
        ret

screenExit
        xor a
screenExitReason
        push af
        ld hl,#5800             ;black attributes
        ld bc,#300
        xor a
        call fillBytes
        halt
        call tsShowZx
        pop af
        jp plugin.Exit

; A slow call. The renderer's workspace under the ZX screen is kept in TsSave. The picture stays and QC shows the black
; ZX screen for a question on a disk error.
screenRead
        call videoPixels
        ld hl,#4000
        ld de,TsSave
        ld bc,#1B00
        call copyBytes
        call restorePage
        ld hl,#5800
        ld bc,#300
        xor a
        jp fillBytes

curtainAgain
        ld a,(#5AE0)            ;a question colours line 23
        or a
        jr z,tsReadShown
        halt
        call tsShow
tsReadShown
        call videoPixels
        ld hl,TsSave
        ld de,#4000
        ld bc,#1B00
        call copyBytes
        jp restorePage

; Publish the new offset after IRQ, then replace the small strip the beam
; will reach first. The status strip sits below the last body row.
scrollPresent
        ld a,(scrollPending)
        or a
        ret z
        xor a
        ld (scrollPending),a
        ld a,(scrollWidth)
        ld e,a
        ld d,0
        ld hl,(tsOrigin)
        ld a,(bufferDirection)
        cp ScrollUp
        jr nz,tsStepDown
        sbc hl,de
        jr tsStepReady
tsStepDown
        add hl,de
tsStepReady
        ld a,h
        and 1
        ld h,a
        ld (tsTarget),hl
        ld (tsOrigin),hl
tsWait
        halt
tsPublish
        call tsShowOrigin
        ld a,(scrollWidth)
        ld b,a
        ld hl,(bufferUsed)
        ld a,(bufferDirection)
        cp ScrollUp
        jr z,tsIncomingTop
        ld a,l
        sub b
        ld c,a
        ld a,TextRows
        sub b
        jr tsIncoming
tsIncomingTop
        ld a,(bufferCount)
        sub l
        ld c,a
        xor a
tsIncoming
        push af
        ld a,c
        call bandAddress
        pop af
        call tsExpandRows
        ld a,TextRows
        ld b,StatusRow-TextRows
        call tsBlankRows
        jp tsWriteStatus

; StatusBuffer holds all fields. Erase only the field that print will replace.
clearStatusField
        ld hl,StatusBuffer
        ld b,0
        add hl,bc
        ld a,TsStatusRows
tsClearField
        push af
        push hl
        ld bc,(printColumns)
        xor a
        call fillBytes
        pop hl
        ld bc,VideoStride
        add hl,bc
        pop af
        dec a
        jr nz,tsClearField
        ret

writeVisibleStatus
        ld a,(curtain)
        or a
        ret nz
tsWriteVisibleStatus
        ld hl,(tsOrigin)
        ld (tsTarget),hl
tsWriteStatus
        ld hl,StatusBuffer
        ld a,StatusRow
        ld b,TsStatusRows
tsStatusRow
        push af
        push bc
        call tsVideoRow
        ld b,high tsStatusColours
        ld ixl,VideoStride
tsStatusByte
        ld a,(hl)
        inc hl
        dup 4
        rlca
        rlca
        ld ixh,a
        and 3
        or low tsStatusColours
        ld c,a
        ld a,(bc)
        ld (de),a
        inc e
        ld a,ixh
        edup
        dec ixl
        jr nz,tsStatusByte
        pop bc
        pop af
        inc a
        djnz tsStatusRow
        jp restorePage

; A: row relative to tsTarget. Map its physical page, DE = packed row.
; Preserve BC and HL. Mask the high bits for wraparound at line 512.
tsVideoRow
        push bc
        push hl
        ld hl,(tsTarget)
        ld e,a
        ld d,0
        add hl,de
        ld a,l
        and 63
        or #C0
        ld d,a
        ld e,0
        ld a,l
        rlca
        rlca
        and 3
        bit 0,h
        jr z,tsVideoBank
        or 4
tsVideoBank
        ld hl,tsPlane
        add a,(hl)
        ld bc,TsPage3
        out (c),a
        pop hl
        pop bc
        ret

; A/B: destination row/count, HL: source in TsRaster or below #C000.
tsExpandRows
        push af
        push bc
        bit 7,h
        jr z,tsExpandDirect
        bit 6,h
        jr z,tsExpandDirect
        push af
        call videoPixels
        ld de,TsStage
        ld bc,VideoStride
        ldir
        pop af
        push hl
        ld hl,TsStage
        jr tsExpandAddress
tsExpandDirect
        push hl
tsExpandAddress
        call tsVideoRow
        ld ixl,VideoStride
tsExpandByte
        ld a,(hl)
        inc hl
        ld c,a
        ld b,high TsPairs
        dup 3
        ld a,(bc)
        ld (de),a
        inc e
        inc b
        edup
        ld a,(bc)
        ld (de),a
        inc e
        dec ixl
        jr nz,tsExpandByte
        ld de,VideoStride
        pop hl
        bit 7,h
        jr z,tsExpandNext
        bit 6,h
        jr nz,tsExpanded
tsExpandNext
        add hl,de
tsExpanded
        pop bc
        pop af
        inc a
        djnz tsExpandRows
        jp restorePage

tsBlankRows
        push af
        push bc
        call tsVideoRow
        ex de,hl
        ; Each packed row has whole 32-byte blocks. Seed its first byte, then copy 31 and the remaining blocks.
        assert ((VideoStride*4)&31) == 0
        ld (hl),0
        ld d,h
        ld e,l
        inc de
        ld bc,VideoStride*4-1
        call Ldi32+2
        call fillBlocks
        pop bc
        pop af
        inc a
        djnz tsBlankRows
        jp restorePage

MouseRasterEnd  equ restorePage
        macro MouseTsRasterCode
MouseRasterStart
        ld hl,(tsOrigin)
        ld (tsTarget),hl
        ld a,l
        add a,StatusRow
        and 63
        or #C0
        ld (mouseTsStatusY),a
        ld a,d
        push de
        call tsVideoRow
        ld bc,TsPage3
        in a,(c)
        ld (mouseTsPage),a
        pop bc
        ld e,c
        ld a,b
        cp StatusRow
        ld a,#77
        jr c,mouseTsSetInk
mouseTsStatusInk
        ld a,(tsStatusColours+3)
mouseTsSetInk
        ld (MouseRasterInk),a
        ret

MouseRasterRemap
        ld bc,TsPage3
mouseTsPage equ $+1
        ld a,0
        out (c),a
        ret

MouseRasterDown
        inc d
        call z,mouseTsNextBank
        ld a,d
mouseTsStatusY equ $+1
        cp 0
        ret nz
        jr mouseTsStatusInk

MouseRasterEraseDown
        inc d
        ret nz
mouseTsNextBank
        ld d,#C0
        push bc
        ld bc,TsPage3
        in a,(c)
        inc a
        and TsBanks-1
        ld b,a
        ld a,(tsPlane)
        or b
        ld b,high TsPage3
        out (c),a
        pop bc
        ret
        endm

; A host dot (0..191) to the live raster (0..VideoRows-1).
tsMouseY
        push hl
        ld l,a
        srl a
        srl a
        add a,l
        pop hl
        ret

; At the start of an upward hold, prepare the first checkpoint block
; above the measured slots while the initial key delay is still running.
; A zero cache end marks the block being prepared for the first time.
tsPrimePrevious
        ld a,(bufferDirection)
        cp ScrollUp
        ret nz
        ld hl,(upCacheFrom)
        ld a,h
        or l
        ret nz
        ld hl,(slotsTop)
        ld a,h
        or l
        ret z
        ld de,15
        add hl,de
        ld a,l
        and #F0
        ld l,a
        ld de,0
        ld (upCacheTo),de
        ld (upCacheFrom),hl
        inc hl
        ld (prevNext),hl
        ret

tsAdvancePrevious
        ld hl,(upCacheFrom)
        ld a,h
        or l
        ret z
        ex de,hl
        ld hl,(upCacheTo)
        ld a,h
        or l
        jr z,tsPromotePrevious  ;the first prepared block
        ld hl,(topIndex)
        or a
        sbc hl,de
        ret nc                  ;the two blocks may both be needed for this step
tsPromotePrevious
        ld (upCacheTo),de
        ld hl,-16
        add hl,de
        ld (upCacheFrom),hl
        inc hl
        ld (prevNext),hl
        jp upAhead

tsOrigin dw 0
tsTarget dw 0
tsPlane db 0
scrollPending db 0
