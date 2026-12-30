; SPDX-License-Identifier: MIT (see LICENSE)
;
; Viewer controls and info line. The bitmap is drawn by the selected renderer.
openDump
        ld (dumpMode),a
openText
        call inDump
        jr nz,viewLook
        ld a,plugin.ValView
        call plugin.Get
        jr c,viewLook
        ld a,l
        ld (textModes),a
viewLook
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,viewColoursSet
        ld hl,#3007
viewColoursSet
        ld (bodyColour),hl
        ld a,plugin.ValControls
        call plugin.Get
        jr c,viewControlsSet
        ld a,l
        and plugin.ControlClick
        ld (Click),a
viewControlsSet
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,viewMouseStart
        ld (MousePlace),hl
viewMouseStart
        call MouseInit
        call ClockInit
        call initWindow
        ifdef TS_VIEW
        call tsLoadFont
        endif
        ld a,(zxActive)
        or a
        call nz,zxStart
        ifdef ATM_VIEW
        call atmPreparePaged
        endif
        ld a,(hrActive)
        or a
        jr z,firstPage
        ld (hrCaller),sp
        call hrDecode
firstPage
        xor a
        call windowPage
        ld a,(launchKey)
        cp "v"
        call z,chooseAutoView
viewModeSetup
        ld a,(zxActive)
        or a
        call z,aceLength
        call inDump
        jr nz,viewDumpSetup
        ld a,1
        ld (viewWasText),a
        ld a,#C2               ;JP NZ: text modes may also use the cut parser
        ld (parseWrapAt-1),a
        ld a,#EB               ;EX DE,HL: restore the text search for a hard line start
        ld (hardStart),a
        ld hl,lineColour
        ld (lineColourAt),hl
        ld a,(textModes)
        call patchColorMode
        call detectCoding
        ifdef WIDE_VIEW
        call wideScanWidth
        endif
        jr viewPaint
viewDumpSetup
        call dumpToText
        call dumpCoding
        ifdef WIDE_VIEW
        xor a
        ld (wideIndent),a
        endif
viewPaint
        ifdef WIDE_VIEW
        call wideOn
        endif
        call paintInfo
        ld a,#FF
        ld (shownPercent),a
        ld (viewerDrawn),a
        jp showStart

chooseAutoView
        ld a,(zxActive)
        ld hl,hrActive
        or (hl)
        ret z
        ld a,(ix+plugin.BlockExtension+2)
        or #20
        cp "t"                  ;a text's type before a picture's length: a packed text of 6912 bytes is a text
        ret z
        ld a,(textBytes+2)
        or a
        jr nz,autoPackedText     ;only the first page of a stream is available yet
        ld hl,(textBytes)
        ld de,-6144
        add hl,de
        ld a,h
        or l
        jr z,decodedPicture
        ld de,6144-6912
        add hl,de
        ld a,h
        or l
        jr z,decodedPicture
        ld de,6912-768
        add hl,de
        ld a,h
        or l
        jr z,decodedPicture
        ld de,768-2048
        add hl,de
        ld a,h
        or l
        jr z,decodedPicture
        ld de,2048-49152
        add hl,de
        ld a,h
        or l
        jr z,decodedPicture
autoPackedText
        call isOrdinaryText
        ret z
        ld a,1
        ld (dumpMode),a
        ret
; Select a screen plugin by the decoded length with the data in the plugin pages.
decodedPicture
        ifdef ATM_VIEW
        ld a,(textBytes+1)
        cp #C0
        call z,atmPicturePages
        endif
        ld hl,"  "
        ld (ix+plugin.BlockExtension),l
        ld (ix+plugin.BlockExtension+1),h
        ld (ix+plugin.BlockExtension+2),l
        ld hl,(textBytes)
        ld (ix+plugin.BlockLength),l
        ld (ix+plugin.BlockLength+1),h
        ld (ix+plugin.BlockLength+2),0
        ld a,plugin.ReasonAs
        jp TxtExit

; Check the bytes up to the end of the first page. A zero high byte here is a valid ASCII byte.
detectCoding
        ld a,1
        call codingWays
        ld hl,Window
        ld de,pageSize
        ld a,(pageLast)
        ld hl,pageNumber
        cp (hl)
        ld hl,Window
        jr nz,encodingScan
        ld de,(pageTailBytes)
encodingScan
        ld a,d
        or e
        ret z
encodingByte
        bit 7,(hl)
        jr nz,encodingHigh
        inc hl
        dec de
        ld a,d
        or e
        jr nz,encodingByte
        ret
encodingHigh
        ld a,1
        ld (codingKnown),a
        push hl
        add hl,de
        ld b,h
        ld c,l
        pop hl
        call PageUtf8
        ld a,2
        sbc a,0
        jp codingWays

; An ASCII first page does not determine the code page. A later page may contain UTF-8.
pageEncoding
        ld a,(viewerDrawn)
        or a
        ret z
        ld a,(codingKnown)
        or a
        ret nz
        call inDump
        ret nz
        ld a,(pageNumber)
        ld hl,codingScanned
        cp (hl)
        ret c
        ret z
        ld (hl),a
        call detectCoding
        ld a,(codingKnown)
        or a
        ret z
        jp drawModes

inDump
        ld a,(dumpMode)
        or a
        ret

paintInfo
        ifdef WIDE_VIEW
        call wideClearInfo
        else
        ld hl,#50E0
        call clearRow
        ld hl,#5800
        ld de,#5801
        ld bc,screenRows*32-1
        ld a,(bodyColour)
        ld (hl),a
        ldir
        ld hl,#5AE0
        ld de,#5AE1
        ld bc,31
        ld a,(infoColour)
        ld (hl),a
        ldir
        endif
paintInfoName
        push ix
        pop hl
        ld b,8
        call printInfoStart
        ld a,(inputType)
        cp plugin.InPages       ;a converter's text in the pages: the name alone (its extension TXT is the lookup's,
        jr z,nameShown          ;not the file's)
        ld a,#F3
        call printOne
        ld b,3
        call printString
nameShown
        call inDump
        jr nz,showClock
        call printTextLength
showClock
        ld a,50
        ld (clockFrames),a
        ld de,infoRow*256+infoClockCol
        ifdef WIDE_VIEW
        call inDump
        jr z,showClockAt
        ld e,textColumns-8      ;the dump has no mode indicators
showClockAt
        endif
        jp ClockDraw

drawModes
        call inDump
        ret nz
        ld de,infoRow*256+infoModesCol
        call printAt
        ld hl,codingText
        ld a,(coding)
        ifdef WIDE_VIEW
        ld b,4
        endif
        call selectMode
        ld hl,wrapText
        ld a,(textModes)
        and 3
        ifdef WIDE_VIEW
        ld b,3
        endif
selectMode
        add a,a
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ifndef WIDE_VIEW
        ld b,4
        endif
        jp printString

switchCoding
        call inDump
        jp nz,keyLoop
        ld a,1
        ld (codingKnown),a
        ld a,(coding)
        xor 1
        inc a
        call codingWays
        call forgetBlocks
        call drawModes
        jp showStart

saveTextModes
        ld a,(textModes)
        ld l,a
        ld h,0
        ld a,plugin.ValView
        jp putViewSetting

endKey
        cp 7
        jp z,TxtEnd
        ld a,plugin.ReasonNext
        jp TxtExit

waitInput
        ei
waitInputFrame
        ifdef ATM_VIEW
        call atmCommit
        jr nc,waitWithPointer
        ld a,(MouseHeld)
        or a
        jr z,afterWait
waitWithPointer
        endif
        ifndef WIDE_VIEW
        call WaitPageIn
        endif
        push ix
        call MousePoll
        call MousePointer
        pop ix
waitKey
        halt
        push ix
        call MousePointer
        pop ix
        ifdef TS_VIEW
        call tsFlip             ;the pointer is off before moving or copying rows
        endif
        ifdef ATM_VIEW
afterWait
        endif
        ld a,(clockFrames)
        dec a
        ld (clockFrames),a
        call z,showClock
        ld a,plugin.FnKey
        call plugin.Call
        call z,mouseRepeat
        or a
        jr z,waitInputFrame
        ifndef WIDE_VIEW
        call WaitPageOut
        endif
        call m,mouseKey
        or a
        jr z,waitInputFrame
        push af
        call Beep
        pop af
        ret

dispatchKey
        pop hl
nextKey
        ld c,(hl)
        inc hl
        inc c
        dec c
        jp z,lineDown
        cp c
        jr z,keyFound
        inc hl
        inc hl
        jr nextKey
keyFound
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)

mouseRepeat
        ld hl,MouseHeld
        ld a,#FA
        in a,(#DF)
        cpl
        and 7
        jr nz,mouseRepeatKey
        ld (hl),a
mouseRepeatKey
        ld a,(hl)
        ret
mouseKey
        cp plugin.KeyMouse|plugin.MouseRight
        jr nz,mouseOther
        ld a,7
        ret
mouseOther
        cp plugin.KeyMouse|plugin.MouseLeft
        ret c
        cp plugin.KeyMouse+8
        ret nc
        call mouseAction
        ld (MouseHeld),a        ;repeat the original command until the button is released
        ret
mouseAction
        ifdef WIDE_VIEW
        call WideMouseCoords
        ld h,d
        ld l,e
        ld a,h
        cp infoRow
        jr z,mouseAtmInfo
mousePageLeft   equ textColumns/8
mousePageRight  equ textColumns-mousePageLeft
mouseHalf       equ (screenRows+1)/2
        else
        ld hl,(MousePlace)
        ld a,h
        cp screenRows*8
        jr nc,mouseInfo
mousePageLeft   equ 40
mousePageRight  equ 216
mouseHalf       equ 96
        endif
        ld a,l
        cp mousePageLeft
        ld a,8
        ret c
        ld a,l
        cp mousePageRight
        ld a,9
        ret nc
        ld a,h
        cp mouseHalf
        ld a,10
        adc a,0
        ret
        ifdef WIDE_VIEW
mouseAtmInfo
        ld a,l
        cp 12
        ld a,13
        ret c
        ld a,l
        sub infoModesCol
        jr c,mouseNoMode
        cp 4
        ld a,"c"
        ret c
        ld a,"w"
        ret
mouseNoMode
        xor a
        ret
        else
mouseInfo
        ld a,l
        srl a
        srl a
        ld l,a
        ld de,mouseInfoKeys
mouseInfoNext
        ld a,(de)
        inc de
        cp l
        jr z,mouseNone
        jr nc,mouseInfoSet
        inc de
        jr mouseInfoNext
mouseInfoSet
        ld a,(de)
        ret
mouseNone
        xor a
        ret

mouseInfoKeys   db 15,13,42,1,47,"c",52,"w",64,1
        endif

; The position uses character columns on ATM and five pixels per character on Spectrum.

printAt
        ld (printPlace),de
        ret
printSpaces
        ld a," "
        call printOne
        djnz printSpaces
        ret
printOne
        ld (printCharacter),a
        push bc
        push hl
        push af
        ld hl,printCharacter
        ld b,1
        call printAtPlace
        pop af
        pop hl
        pop bc
        ret
printString
printAtPlace
        push de
        ld de,(printPlace)
        ld a,b
        ifndef WIDE_VIEW
        add a,a
        add a,a
        add a,b
        endif
        add a,e
        ld (printPlace),a
        ifdef WIDE_VIEW
        call WidePrint
        else
        ld a,plugin.FnPrint
        call plugin.Call
        endif
        pop de
        ret

        include "text-helpers.asm"

toggleClick
        ld a,(Click)
        xor plugin.ControlClick
        ld (Click),a
        ld l,a
        ld h,0
        ld a,plugin.ValControls
        call putViewSetting
        jp showTop

; Hrust's second bank can be live while changing QC's viewing settings.
putViewSetting
        push af
        ld a,(hrActive)
        or a
        jr z,putPlainSetting
        ld a,(hrOutPage)
        or a
        jr z,putPlainSetting
        call hrSaveShadow
        pop af
        call TxtPut
        call hrRestoreShadow
        jp paintInfo
putPlainSetting
        pop af
        jp TxtPut
        include "../common/click.asm"

autoDump        db 0
dumpMode        db 0
bodyColour      db 7
infoColour      db #30
textModes       db 0
coding          db 0
codingKnown     db 0
codingScanned   db 0
viewerDrawn     db 0
Click           db 0
clockFrames     db 1
printPlace      dw 0
printCharacter  db 0

percentOfText   db "% of "
codingText      db "DOS ","UTF "
wrapText        db "<=> ",">=< ",">W< ","<=> "
