; SPDX-License-Identifier: MIT (see LICENSE)
;
; Scorpion GMX 640x200. The display has one byte per eight pixels in each
; plane, with consecutive raster rows. The narrow font page is supplied by the
; host at launch. Compose an item's rasters with the font mapped in, then copy
; the completed bytes to video RAM.

        include "screen-wide.asm"


        macro wideScreenSetup
; Before the font is loaded: a black frame for the font's call. The graphics stay through the reads, the Spectrum's
; screen is black under them for QC's questions.
screenBegin
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ld a,h
        and #F0
        ld (screenMode),a
        call gmxTiming
        call zeroGmxScroll
        call GmxAttributes
        ld de,0
        call fillGmxPlane
        call restorePage
        halt
        call graphicsOn
        jp blackZxScreen

screenSetup
        ld ix,block
        call FileName
        push bc
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,screenLook
        ld h,#30
screenLook
        ld a,h
        ld (infoColour),a
        call GmxPixels          ;the frame may be on display
        ld de,0
        call fillGmxPlane
        call initVideoColours
        call otherVideo
        call initVideoColours
        call otherVideo
        call restoreTarget
        call showVideo
        ld hl,StatusBuffer
        ld bc,StatusBytes
        xor a
        call fillBytes
        call RefreshWideTables
        call makeStatusRows
        pop bc
        ld hl,NameText
        ld de,StatusRow*256+1
        jp print

initVideoColours
        call GmxAttributes
        ld de,#0707
        call fillGmxPlane
        ld hl,#C000+StatusRow*VideoStride
        ld bc,StatusBytes
        ld a,(infoColour)
        ld d,a
        ld e,a
        jp fillStrip

; Initialise the plane in 2 KiB strips so interrupts run between the fills.
fillGmxPlane
        ld hl,#C000
fillGmxPage
        ld bc,#800
        call fillStrip
        ld a,h
        or a
        jr nz,fillGmxPage
        ret

; GMX can put INT on either edge of sync. Count the Spectrum-mode frame at 3.5 MHz.
gmxTiming
        and #70
        call writeVideoMode
        halt
        ld hl,FrameLow
        ld a,(hl)
        ld bc,21                ;21 passes of 256 DJNZ (~70,100 T at 3.5 MHz)
gmxTimingWait
        djnz gmxTimingWait
        dec c
        jr nz,gmxTimingWait
        cp (hl)
        jr nz,gmxTimingDone     ;312 lines: INT is at the end of sync
        ld hl,(gmxSyncAfter-gmxSyncOrigin-2)*256+#18 ;JR gmxSyncAfter
        ld (gmxSyncOrigin),hl
gmxTimingDone
        ld a,(screenMode)
        jp writeVideoMode
        endm

screenExit
        xor a
screenExitReason
        push af
        call screenLeave
        pop af
        jp plugin.Exit

screenLeave
        call blackZxScreen
        ld a,(screenMode)
        call writeVideoMode
        ld a,plugin.FnScreenMain
        call plugin.Call
        jp zeroGmxScroll

writeVideoMode
        ld bc,#7EFD
        out (c),a
        ret

; Z if the graphics are still on after a slow call (QC takes them off for a question on a disk error).
screenKept
        ld a,#7E
        in a,(#FD)
        cpl
        and 8                   ;D3 reads back as written
        ret

; Slow reads lift the curtain to the ZX screen if QC does so. The GMX page under
; construction stays hidden, even if QC changes the display latch.
screenRead
        ld a,(bandActive)
        cp 2
        call z,flushItemRaster
        ld a,(bufferDirection)
        or a
        jr nz,saveScrollRaster
screenReadZx
        jp blackZxScreen        ;(the status line's buffer there: a question on a disk error stands on black)

; A slow call can use the ZX bitmap. Preserve the scroll strip in its
; checkpoint bank, or flush the current item to the GMX pixels and reload it.
ScrollSave equ UpStates+32*StateSize
        assert ScrollSave+ScrollRows*VideoStride <= ScreenCopy
saveScrollRaster
        call mapChecks
        ld hl,ScrollBuffer
        ld de,ScrollSave
        call copyScrollRaster
        jr screenReadZx

curtainAgain
        call blackZxScreen
        call RefreshWideTables
        ld a,(bufferDirection)
        or a
        jr nz,reloadScrollRaster
        ld a,(bandActive)
        cp 2
        jr nz,curtainShow
        call GmxPixels
        ld hl,(paintVideo)
        ld de,PaintBuffer
        ld bc,(paintBytes)
        call copyBytes
        call restorePage
        jr curtainShow
reloadScrollRaster
        call mapChecks
        ld hl,ScrollSave
        ld de,ScrollBuffer
        call copyScrollRaster
        jr curtainShow

curtainShow
        call screenKept
        call nz,showVideo
        jp gmxReadStatus

copyScrollRaster
        ld bc,ScrollRows*VideoStride
        call copyBytes
        jp restorePage

blackZxScreen
        ld hl,#5800
        ld bc,#300
        xor a
        jp fillBytes

showVideo
        call showGmxScroll
        call selectVideo
graphicsOn
        ld a,(screenMode)
        or #88
        jp writeVideoMode

curtainDown
        ld hl,curtain
        ld a,(hl)
        or a
        ret nz
        inc (hl)
        call otherVideo
        call GmxPixels
        call clearGmxGap
        call gmxWriteStatus
        jp initGmxStatusColour

otherVideo
        ld hl,GmxVideoPort
        ld a,(hl)
        xor 2
        ld (hl),a
        ret

screenMain
        xor a
        ld hl,curtain
        cp (hl)
        ret z
        ld (hl),a
        ld hl,GmxVideoPort
        ld a,(hl)
        and #F7
        ld b,a
        and 2
        add a,a
        add a,a
        or b
        ld (hl),a
        call resetGmxOrigin
selectVideo
        ld a,(GmxVideoPort)
        and 8
        ld a,plugin.FnScreenMain
        jr z,videoSelected
        inc a
        assert plugin.FnScreenSecond == plugin.FnScreenMain+1
videoSelected
        jp plugin.Call

; The status row of the picture on display, also while the next page is drawn behind it.
gmxWriteShownStatus
        ld a,(curtain)
        or a
        jp z,gmxWriteStatus
        call shownVideo
        call gmxWriteStatus
shownVideo                      ;the pair on display as the target (curtain 0), and back
        ld hl,curtain
        ld a,(hl)
        xor 1
        ld (hl),a
        jr otherVideo

MouseRasterRemap equ GmxPixels
MouseRasterEnd  equ restorePage
MouseRasterStart
        call GmxPixels
        ld a,d
        ld c,e
        call pixelAddress
        ex de,hl
        ret

screenMode db 0
        include "screen-gmx-scroll.asm"
writeVisibleStatus equ gmxWriteStatus
