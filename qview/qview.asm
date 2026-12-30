; SPDX-License-Identifier: MIT (see LICENSE)
;
; Text and hex viewer. An Enter launch keeps the text detector's extension rules.
; V selects the view, Caps Shift+V forces text and H forces a hex dump.
;
        device ZXSPECTRUM128
        include "../plugin.asm"
        module txt

Window          equ #C000       ;the file's first 16K
ScanSize        equ 4096        ;the bytes looked at, as QC's check
StackRoom       equ 96

        ifndef WIDE_VIEW
TxtExit         equ plugin.Exit
TxtEnd          equ plugin.End
TxtRead         equ plugin.Call
TxtPut          equ plugin.Put
        endif

        org plugin.At
        ifdef ATM_VIEW
qvFlags         equ plugin.FlagCovers|plugin.FlagTurbo
        pluginHeader Size,plugin.KindView,qvFlags,plugin.MachineAtmVideo|plugin.MachineDirectPaging,0,plugin.PagesAtm
        else
        ifdef GMX_VIEW
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineGmxVideo|plugin.MachineDirectPaging,0,4
        else
        ifdef TS_VIEW
qvFlags         equ plugin.FlagCovers|plugin.FlagTurbo
        pluginHeader Size,plugin.KindView,qvFlags,plugin.MachineTsVideo|plugin.MachineDirectPaging,0,0
        else
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
        endif
        endif
        endif
Start
        assert Start == plugin.Entry
        ifdef WIDE_VIEW
        ifdef ATM_VIEW
        call AtmFontCheck
        jp c,notText
        else
        ifndef TS_VIEW
        call gmxPrepare
        endif
        endif
        endif
        ld (entryStack),sp
        ld a,plugin.ValLaunchKey
        call plugin.Get
        jp c,detect
        ld a,l
        cp "/"
        jp z,notText            ;let the unpacker pass the data to the sprite plugin
        ld (launchKey),a
        or #20
        cp "v"
        jr nz,converterChecked
        push hl
        call encodedListing
        pop hl
        jp c,notText            ;let the extension-qualified converter use the original window
converterChecked
        ld a,(launchKey)
        ifdef WIDE_VIEW
        cp "h"
        jr z,atmTextChecked
        push hl
        call AceTrimBlock
        pop hl
        jp c,notText            ;let the bitmap viewer use the same input pages
atmTextChecked
        endif
        bit 0,h                 ;LaunchAutoText: check the original window without changing it
        jr nz,nextText
        assert plugin.LaunchAutoText == 1
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr z,selectView
        ifndef WIDE_VIEW
        call SingleSpectrum
        jr c,packedProbe
        jr z,selectView        ;without a second screen, use the plain text and hex paths
packedProbe
        endif
        call zxProbe
        call hrProbe
        ld a,(launchKey)
        cp "h"
        jr z,probeContent
        or #20
        cp "v"
        jr nz,selectView
probeContent
        call probeUnmarked
selectView
        ld a,(launchKey)
        cp "h"
        jp z,openDump
        cp "V"
        jp z,openText
        ld a,(zxActive)
        ld hl,hrActive
        or (hl)
        jp nz,openText
        ld a,(launchKey)
        cp "v"
        jr nz,detect
        ld (autoDump),a
        ld a,(ix+plugin.BlockExtension)
        or #20
        cp "c"
        jr nz,autoText
        ld a,(ix+plugin.BlockExtension+1)
        cp " "
        jr nz,detect
autoText
        call isOrdinaryText
        jp z,openText
        jp openDump
nextText
        call isOrdinaryText
        jp z,openText
        ifdef WIDE_VIEW
        ld a,plugin.ReasonNotText
        jp plugin.Exit          ;QView checks the content in the same way: QC needn't load it
        else
        jr notText
        endif
detect
        call DetectText
        jp z,openText
        ld a,(autoDump)
        or a
        jp nz,openDump
notText
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

encodedListing
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "A"
        jr z,possibleZasm
        cp "X"
        jr nz,otherListing
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "A"
        jr nz,otherListing
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "S"
        jp z,IdentifyXas
        jr otherListing
possibleZasm
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "S"
        jr nz,otherListing
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "M"
        jp z,IdentifyZasm
otherListing
        or a
        ret
        include "../common/listing-identify.asm"

; ZX0's history takes this code: the viewer calls it only without ZX0. Hrust's matches from the previous page pass
; through ZxCopy (detect's 256 bytes): the ACEdit code, used after decoding, lies past it.
        include "../common/text-detect.asm"
        include "text-ace.asm"
        assert ZxCopy+zxCopySize <= aceLength

; Explicit viewing also accepts streams made without a packed-file extension.
probeUnmarked
        ld a,(zxActive)
        ld hl,hrActive
        or (hl)
        ret nz
        call hrTry
        ld a,(hrActive)
        or a
        ret nz
        ld a,(ix+plugin.BlockLength+2)
        or a
        ret nz
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,h
        cp high pageSize
        jr c,probeEndMarker
        ret nz
        ld a,l
        or a
        ret nz
probeEndMarker
        ld de,-2
        add hl,de
        ret nc
        ld de,#C000
        add hl,de
        ret c
        ld a,(hl)
        cp #55
        jr z,unmarkedEnd
        cp #AA
        ret nz
unmarkedEnd
        inc hl
        cp (hl)
        ret nc
        ld a,1
        ld (zxUnmarked),a
        ld (zxActive),a
        ret

; The normal 4K content check for a V launch on an unlinked file.
isOrdinaryText
        ld a,(zxActive)
        ld hl,hrActive
        or (hl)
        jr z,autoRawLength
        ld de,(textBytes)
        ld a,(textBytes+2)
        jr autoLengthReady
autoRawLength
        ld e,(ix+plugin.BlockLength)
        ld d,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
autoLengthReady
        ld hl,zxActive
        inc (hl)
        dec (hl)
        call z,AceTrim          ;ZX0's history takes AceTrim
        or a
        jr nz,autoScanFull
        ld a,d
        cp high ScanSize
        jr c,textTrim
autoScanFull
        ld de,ScanSize
        jr textScan

textTrim
        ld hl,Window-1
        add hl,de
autoTrimLast
        ld a,d
        or e
        jr z,autoNotText
        ld a,(hl)
        dec hl
        or a
        jr z,autoTrimOne
        cp #1A
        jr nz,trimEnd
autoTrimOne
        dec de
        jr autoTrimLast
trimEnd
        ld hl,-16
        add hl,de
        jr nc,autoNotText
textScan
        ld b,d
        inc b
        ld h,d
        ld l,e
        dec hl
        add hl,hl
        add hl,hl
        ld c,h
        ld hl,Window
textByte
        ld a,(hl)
        inc hl
        cp " "
        jr nc,textNext
        cp 10
        jr z,textLine
        cp 13
        jr z,textLine
        dec a
        cp 9
        jr c,textNext
        sub 13
        cp 7
        jr c,textNext           ;14..20: ACEdit's bright colours
        dec c
        jp m,autoNotText
        jr textNext
textLine
        ld a,b
        or a
        jr z,textNext
        dec b
textNext
        dec de
        ld a,d
        or e
        jr nz,textByte
        ld a,b
        or a
        ret
autoNotText
        or 1
        ret

; Recognise ZX0 before the decoder reuses the start-up code for its history.
zxProbe
        ld a,(ix+plugin.BlockExtension)
        or #20
        cp "z"
        ret nz
        ld a,(ix+plugin.BlockExtension+1)
        or #20
        cp "x"
        jr nz,zxTyped
        ld a,(ix+plugin.BlockExtension+2)
        cp "0"
        ret nz
        ld a,(launchKey)
        or a
        ret z
        jr zxSet
zxTyped
        cp "_"|#20
        ret nz
        ld a,(launchKey)
        ld b,a
        ld a,(ix+plugin.BlockExtension+2)
        or #20
        cp "r"
        jp z,zxRcs
        inc b
        dec b
        jr nz,zxSet
        cp "t"
        ret nz
zxSet
        ld a,1
        ld (zxActive),a
        ret



        ifndef WIDE_VIEW
        include "../common/single-screen.asm"
        endif
        include "text-view.asm"
        include "text-engine.asm"
        include "text-utf8.asm"
        include "text-dump.asm"
        include "text-window.asm"
launchKey       db 0
zxActive        db 0
hrActive        db 0
aceShown        db 0            ;ACEdit's picture rows, 0 none
        include "text-zx0.asm"
        include "text-hrust.asm"
; The packed formats share this tail. ZX0 uses it with the inactive Hrust code;
; Hrust also uses the following inactive ZX0 history code for its saved input.
HrustTailInput
        ifdef GMX_VIEW
; The small Hrust input is consumed before the GMX scroll code is generated.
gmxCopyCode     equ HrustTailInput
        ds 1256                 ;the generated row copier and the mouse code
        assert gmxCopyBytes <= $-gmxCopyCode
        else
        ds 1024
        endif
ZxInactiveEnd
        include "text-zx0-history.asm"
ZxHistoryEnd
        include "../common/clock.asm"
        ifdef WIDE_VIEW
        ifdef ATM_VIEW
        include "text-atm.asm"
        else
        ifdef TS_VIEW
        include "text-ts.asm"
        else
        include "text-gmx.asm"
        endif
        include "text-wide.asm"
        endif
        define CELL_MOUSE 1
        else
        define MOUSE_NEXT_LINE NextLine
        endif
        include "../common/view-mouse.asm"
        ifndef WIDE_VIEW
        include "../common/wait-page.asm"
        endif
        ifdef GMX_VIEW
        include "../common/view-pointer-wide.asm"
        MouseWidePointer
        endif
        ifdef TS_VIEW
        define MOUSE_TEXT_PAIR
        include "../common/view-pointer-cell.asm"
        MouseCellShapeData
        endif
ZxAfterMouse
        ifdef GMX_VIEW
InitGmxMouse
        ld hl,gmxMouseImage
        ld de,GmxMouseAt
        ld bc,GmxMouseEnd-GmxMouseAt
        ldir
        ret

; Hrust has finished before wideOn. Its input tail has room past the generated row copier.
GmxMouseAt      equ gmxCopyCode+gmxCopyBytes
gmxMouseImage
        disp GmxMouseAt
        MouseWideData
GmxMouseEnd
        ent
        assert GmxMouseEnd <= ZxInactiveEnd
        endif
; A typed RCS stream goes to UnZX0 for Enter and V. Packed text can reuse this entry-only code.
zxRcs
        ld a,b
        or a
        jr z,zxPicture
        cp "v"
        jp nz,zxSet
zxPicture
        jp notText

        align 256
        ifdef WIDE_VIEW
Font64
wideRowData      ds #80+textColumns
        else
        include "font64.asm"
        endif

; Replace the name until printPercent can show the final length and restore it.
showUnpacking
        ld a,#FF
        ld (ShownLength+2),a
        ld hl,unpackingText
        ld b,unpackingTextEnd-unpackingText
printInfoStart
        ld de,infoRow*256+infoNameColumn
        call printAt
        jp printString
unpackingText
        db "Unpacking..."
unpackingTextEnd

        include "text-switch.asm"

; The single-page decoder can borrow a larger input buffer before it starts evicting output.
zxSeedSetup
        ld a,(slotCount)
        dec a
        ret nz
        ld a,64
        ld (forgetCount),a
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,zxSeedEnable
        ld a,(ix+plugin.BlockLength+1)
        cp firstInputSize/256
        ret c
zxSeedEnable
        ld hl,zxSeedInput
        ld (zxReadInput),hl
        ret
zxSeedInput
        ld hl,readPackedInput
        ld (zxReadInput),hl
        ld hl,Window
        push bc
        ldir
        pop bc
        ld l,b
        ld h,c
        or a
        ret

zxFirstInput
        ld a,(slotCount)
        ld b,wideInputSize/256
        dec a
        jr nz,zxWideReady
        ld b,firstInputSize/256
zxWideReady
        ld a,high ZxWideInput
        call zxSetInput
        jp zxRefill

zxNarrowInput
        ld a,high ZxInput
        ld b,packedInputSize/256
        call zxSetInput
        ld de,(zxInputEnd)
        or a
        sbc hl,de
        add hl,de
        jr nz,zxRepositionInput
        ; An empty buffer needs no read until the decoder runs out of bits.
        ld hl,ZxInput+packedInputSize
        ld a,d
        cp high (ZxWideInput+firstInputSize)
        jr z,zxNarrowEnd
        dec h                   ;a short final read cannot be followed by another
zxNarrowEnd
        ld (zxInputEnd),hl
        ret
zxRepositionInput
        push hl
        ld a,h
        sub high ZxWideInput
        ld e,a
        ld d,0
        ld hl,(zxInputStart)
        add hl,de
        ld (zxInputBlock),hl
        call zxRefill
        pop de
        ld l,e
        ld de,(zxInputEnd)
        or a
        sbc hl,de
        jp nc,zxFallback
        add hl,de
        ret

        ifdef WIDE_VIEW
        include "../common/baseconf-latch.asm" ;(the clock's ClockReadGluk calls it: past the font, as the Hrust
        ifndef ATM_VIEW         ;routines below; QViewTS's and QViewGMX's pointer cell so too, QViewGMX's description's
        include "text-cell.asm" ;room before the font: text-atm.asm has its own)
        endif
        endif
; These Hrust routines fit before the line buffer, keeping the font and the screen cache at their aligned addresses.
; Use LDIR when the two ranges stay in the current bank and the match fits the declared length.
MatchFar
        ld a,b
        or c
        jp z,Broken
        push hl
hrBankEnd equ $+1
        ld hl,#FFFF
        or a
        sbc hl,de
        jr c,hrMatchOverflow
        sbc hl,bc
hrMatchOverflow
        pop hl
        jp c,hrMatchSlow
        add hl,de
        jr nc,hrMatchPrevious
        ld a,h
        cp high Window
        jr c,hrMatchPrevious
        ldir
        ret
hrMatchPrevious
        or a
        sbc hl,de               ;restore the signed offset for the paged path
        jp hrMatchSlow

; The last bank ends at hrLimit. In other banks leave the exact end at #10000 to the paged path.
hrSetBankEnd
        push hl
        ld hl,(hrLimit)
        ld a,h
        rlca
        rlca
        and 3
        push hl
        ld hl,hrOutPage
        cp (hl)
        pop hl
        jr c,hrPastBank
        jr nz,hrFullBank
        set 7,h
        set 6,h
        jr hrBankEndReady
hrPastBank
        ld hl,Window
        jr hrBankEndReady
hrFullBank
        ld hl,#FFFF
hrBankEndReady
        ld (hrBankEnd),hl
        pop hl
        ret
        ifdef GMX_VIEW
        include "text-gmx-page.asm"
        include "../common/pentagon-window-line.asm" ;(gmxMakeCopy's template: past the font, as text-cell's code)
        endif
ImageEnd
        align 256
LineBuffer      ds 128
RowStarts       ds offsetSize*(screenRows+1)
RowStartsEnd

        align 256
BlockStarts     ds 256
packedInputSize equ 512
wideInputSize   equ 1024
firstInputSize  equ 2048
ZxWideInput     equ (hrProbe+#FF)&#FF00
        assert ZxWideInput+firstInputSize <= ZxInactiveEnd
ZxInput         ds packedInputSize
ZxCopy          equ detect
ZxStack         ds 128
        assert ZxCopy+zxCopySize <= isOrdinaryText && packedInputSize == hrInputSize
ZxStackEnd
; Keep a minimum of single-bank history in the plugin, where slow calls preserve it.
        ifdef GMX_VIEW
zxHistoryMinimum equ #110B
        else
        ifdef ATM_VIEW
zxHistoryMinimum equ #175F
        else
        ifdef TS_VIEW
zxHistoryMinimum equ #1AC7
        else
zxHistoryMinimum equ #1A20
        endif
        endif
        endif
ZxHistoryTail
        if zxHistoryLocalSize < zxHistoryMinimum
        ds zxHistoryMinimum-zxHistoryLocalSize
        endif
ZxHistoryTailEnd
        ifdef ATM_VIEW
StoreBuffer     ds 256
        endif
MemoryEnd
        endmodule

Size            equ txt.MemoryEnd+txt.StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        ifndef WIDE_VIEW
        savebin "QVIEW",plugin.At,txt.ImageEnd-plugin.At
        endif
