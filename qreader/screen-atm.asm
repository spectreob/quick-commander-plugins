; SPDX-License-Identifier: MIT (see LICENSE)
;
; ATM2 and BaseConf 640x200. Page 7 holds pixels, page 3 attributes: neither of them QC's nor among the plugin's pages.
; The even and odd byte columns lie in separate halves of each page.
LaneStride      equ 40
LaneOdd         equ #2000
RasterPage      equ 3
AtmModeZX       equ #A3
AtmModeWide     equ #A2

        include "screen-wide.asm"

PresentRows     equ PaintRows
        include "../common/atm-video.asm"

videoPixels
        push hl
        ld l,RasterPage
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

; BankIn changes the physical window without changing the last FnPage. Keeps BC, DE, HL.
atmPixels
        ld a,7
atmPlane
        push bc
        push de
        push hl
        call plugin.BankIn
        pop hl
        pop de
        pop bc
        ret

        macro wideScreenSetup
screenSetup
        wideRowsArgs
        call makeStripRows
        ld a,plugin.ValMachine
        call plugin.Get
        ld a,l
        cp 2                    ;ZX-Evolution
        jr z,atmRepeatReady
        ld a,4
        ld (atmRepeatHeld),a
atmRepeatReady
        ld ix,block
        call FileName
        push bc
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,screenLook
        ld h,#30
screenLook
        ld a,h
        and #7F
        cp #40
        jr c,screenColour
        or #80
screenColour
        ld (infoColour),a
        call takeVideo
        call makeStatusRows
        call videoPixels
initialRasterMapped
        ; The first draw clears every text row in the hidden raster.
        ld hl,#C000+TextRows*VideoStride
        ld bc,(VideoRows-TextRows)*VideoStride
        xor a
        call fillTarget
        pop bc
        ld hl,NameText
        ld de,StatusRow*256+1
        jp print
        endm

initVideoColours
        ld a,3
        call atmPlane
        ld hl,#C000
        call initVideoLane
        ld hl,#C000+LaneOdd
        call initVideoLane
        call atmPixels
        ld hl,#C000
        ld bc,VideoRows*VideoStride
        xor a
        call fillBytes
        jp restorePage
initVideoLane
        ld bc,StatusRow*LaneStride
        ld a,7
        call fillBytes
        ex de,hl
        ld bc,(VideoRows-StatusRow)*LaneStride
        ld a,(infoColour)
        jp fillBytes

; Present through the idle item strip, leaving the glyph shifts intact.
; The two destinations advance separately from the interleaved source.
present
        ld a,(rasterOrigin)
        or a
        jr nz,presentRing
        ld hl,#C000
        ld d,h
        ld e,l
        ld b,VideoRows
        call presentBlock
        jp restorePage
presentRing
        xor a
        ld b,TextRows
        call presentRange
        ld a,TextRows
        ld b,VideoRows-TextRows
        jp presentStatus

; HL and DE are the linear and even-lane addresses, BC the linear length.
; Return both pointers past the copied rows.
presentRows
        push bc
        push de
        call videoPixels
        ld de,PaintBuffer
        call copyBytes
        call atmPixels
        pop de
        pop bc
        push hl
        srl b
        rr c
        ld hl,PaintBuffer
        call presentPair
        res 5,d
        pop hl
        ret

; Deinterleave the source at HL into the two lanes at DE.
presentPair
        push hl
        push bc
        push de
        call presentLane
        pop de
        pop bc
        pop hl
        set 5,d
        inc hl
presentLane
        bit 1,c
        jr nz,presentLaneTail
presentLaneBlock
        dup 6
        ldi
        inc hl
        edup
presentLaneTail
        dup 2
        ldi
        inc hl
        edup
        jp pe,presentLaneBlock
        ret

; Shift the visible lanes by scrollWidth rows, leaving the hidden raster in its ring.
moveAtm
        ld a,(videoOwned)
        or a
        ret z
        halt
        ; Count the repeat from the transfer, allowing one frame for the next HALT.
        ld a,(FrameLow)
        dec a
        ld (holdAt),a
        ld a,(scrollWidth)
        call rasterOffset
        srl h
        rr l
        ex de,hl                ;DE: the displacement within each lane
        ld hl,TextRows*LaneStride
        sbc hl,de               ;RR cleared carry: the byte count is a multiple of 80
        ld b,h
        ld c,l
        call scrollingUp
        ld hl,#C000+TextRows*LaneStride-1
        jr z,moveAtmEnd
        ld hl,#C000
        set 6,d
        set 7,d
        ex de,hl
        jr moveAtmLanes
moveAtmEnd
        push hl
        sbc hl,de
        pop de
moveAtmLanes
        call atmPixels
        push bc
        push hl
        push de
        call moveAtmLane
        pop de
        pop hl
        pop bc
        set 5,d
        set 5,h
        call moveAtmLane
        jp restorePage
moveAtmLane
        call scrollingUp
        jp nz,copyBytes
moveAtmBack
        dup 8
        ldd
        edup
        jp pe,moveAtmBack
        ret

; Halve the linear raster offset. Carry selects the odd lane.
halfAddress
        srl h
        rr l
        set 7,h
        res 5,h
        ret

; Only the newly exposed raster rows and the status need to be copied.
scrollPresent
        push af                 ;Z: the position field did not change
        ld a,(videoOwned)
        or a
        jr z,scrollPresentMain
        ld a,(scrollWidth)
        ld b,a
        call scrollingUp
        ld a,0
        jr z,scrollPresentAt
        ld a,TextRows
        sub b
scrollPresentAt
        call presentRange
        pop af
        jr z,presented
        jp presentPosition
presentStatus
        call presentRange
presented
        jp restorePage
scrollPresentMain
        pop af
        jp screenMain

; Copy B logical rows starting at A. A text range can wrap in RasterPage.
presentRange
        push af
        call rasterOffset
        call halfAddress
        set 6,h
        ex de,hl
        pop af
        cp TextRows
        jr nc,presentFrom
        call rasterRingRow
        ld c,a
        ld a,TextRows
        sub c
        cp b
        jr nc,presentContiguous
        ld h,a
        ld a,b
        sub h
        push af
        ld b,h
        ld a,c
        call presentFrom
        pop af
        ld b,a
        xor a
        jr presentFrom
presentContiguous
        ld a,c
presentFrom
        call rasterOffset
        set 7,h
        set 6,h
presentBlock
        ld a,b
        sub PresentRows
        jr c,presentLast
        push af
        ld bc,PresentRows*VideoStride
        call presentRows
        pop af
        ld b,a
        jr nz,presentBlock
        ret
presentLast
        ld a,b
        push hl
        call rasterOffset
        ld b,h
        ld c,l
        pop hl
        jp presentRows

; A is a text row, or the scroll delta reduced modulo TextRows.
rasterRingRow
        ld hl,rasterOrigin
        add a,(hl)
        jr c,rasterWrap
        cp TextRows
        ret c
rasterWrap
        sub TextRows
        ret

rasterOrigin db 0

        assert PaintRows >= HoldMost && PaintRows >= VideoRows-TextRows
        assert LaneStride%8 == 0 && (VideoStride-PositionX)/2 == 10

; All layout writes go into RasterPage; the live page stays visible until
; the transfer, which runs from a frame's start into the visible 640 pages.
curtainDown
        xor a
        ld (rasterOrigin),a
; Show the cleared 640 screen before drawing: the ZX bitmap holds the buffers.
takeVideo
        ld hl,videoOwned
        ld a,(hl)
        or a
        ret nz
        inc (hl)
        ld bc,#2E0              ;row 23 keeps a read's notice while the pages move
        call blackZxRows
        call initVideoColours
        call atmModeAgain
        jp RefreshWideTables
atmModeAgain
        halt
        ld a,plugin.FnScreenSecond
        call plugin.Call
        ld e,AtmModeWide
        jp AtmVideoMode

screenMain
        call takeVideo
        halt
        jp present

screenRead
        ld a,(bandActive)
        cp 2
        call z,flushItemRaster
        ld hl,bufferDirection
        ld a,(videoOwned)
        or (hl)
        ret z                   ;the displayed notice survives consecutive reads outside a scroll
        ld a,(hl)
        or a
        call nz,saveScrollRaster
blackZxScreen                   ;a question comes over black, the picture stays till then
        ld bc,#300
blackZxRows
        ld hl,#5800
        xor a
        jp fillBytes

; The Spectrum's screen, for good.
parkVideo
        ld hl,videoOwned
        xor a
        cp (hl)
        ret z
        ld (hl),a
        ld e,AtmModeZX
        call AtmVideoMode
        ld a,plugin.FnScreenMain
        jp plugin.Call

curtainAgain
        ld a,(videoOwned)
        or a
        jr z,atmPictureStays
        ld a,(#5AE0)            ;the graphics stayed: a question colours line 23
        or a
        call nz,atmModeAgain
atmPictureStays
        call RefreshWideTables
        ld a,(bufferDirection)
        or a
        jp nz,reloadScrollRaster
        ld a,(drawItem)         ;a read inside a page: its rest drawn behind the cleared 640
        or a
        call nz,takeVideo
        ld a,(bandActive)
        cp 2
        ret nz
        call videoPixels
        ld hl,(paintVideo)
        ld de,PaintBuffer
        jp paintCopy

ScrollSave equ UpStates+32*StateSize
        assert ScrollSave+ScrollRows*VideoStride <= ScreenCopy

screenExit
        xor a
screenExitReason
        push af
        call blackZxScreen
        call parkVideo
        pop af
        jp plugin.Exit

MouseRasterRemap equ atmPixels
MouseRasterEnd  equ restorePage
MouseRasterReady
        ld a,(videoOwned)
        or a
        ret
MouseRasterStart
        call atmPixels
        ld a,d
        ld c,e
        call pixelAddress
        call halfAddress
        jr nc,mouseAtmLane
        set 5,h
mouseAtmLane
        ex de,hl
        ret

        macro MouseRasterNext
        ld a,d
        xor #20
        ld d,a
        and #20
        jr nz,.done
        inc de
.done
        endm

        macro MouseRasterDown
        ld a,e
        add a,LaneStride
        ld e,a
        jr nc,.done
        inc d
.done
        endm

videoOwned db 0

        ; The transfer routines and the long-line splitter are copied just above the scratch fields.
        macro atmPositionTransfer
positionTransferSource
        disp BuffersEnd
presentPosition
        call atmPixels
        ld hl,StatusBuffer+PositionX
        ld de,#C000+StatusRow*LaneStride+PositionX/2
        ld a,VideoRows-StatusRow
positionLaneRow
        push af
        push hl
        push de
        ld bc,(VideoStride-PositionX)/2
        call presentPair
        pop de
        pop hl
        ld bc,VideoStride
        add hl,bc
        ex de,hl
        ld c,LaneStride
        add hl,bc
        ex de,hl
        pop af
        dec a
        jr nz,positionLaneRow
        jp restorePage

saveScrollRaster
        or a
        jr mapScrollRaster
reloadScrollRaster
        scf
mapScrollRaster
        push af
        ld l,ChecksPage
        ld a,plugin.FnPage
        call plugin.Call
        pop af
        ld hl,ScrollBuffer
        ld de,ScrollSave
        jr nc,copyScrollRaster
        ex de,hl
copyScrollRaster
        ld bc,ScrollRows*VideoStride
        call copyBytes
        jp restorePage
        splitLineCode
SplitLineEnd
        ent
        endm
