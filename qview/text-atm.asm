; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text renderer for ATM2 and Baseconf. QC supplies the paging and video calls.
AtmLines        equ screenRows+1
        include "../common/atm-text.asm"
atmPlane        equ AtmLines*AtmLane
atmSavedSize    equ 4*atmPlane+AtmShadowSize
atmGap          equ 1            ;leave one slot between the file window and the remaining cached pages
atmBank         equ 5            ;slot 0 and slots 2..4 serve the text window
atmMinPages     equ 16           ;smaller ATMs leave fewer slots and use QC's low-memory page layout
AtmParked       equ #4000
atmMainSaved    equ #C000+atmSavedSize
atmMainSize     equ #1B00
atmScratch      equ #C800       ;outside all text lanes, both on bank 7 and on bank 3
atmScratchSize  equ #1000
atmBackup       equ 6           ;two programs of writes; file cache uses slots 0 and 2..4
atmScratchSaved equ atmMainSaved+atmMainSize
        assert AtmParked+atmSavedSize <= #5800 && atmScratchSaved+atmScratchSize <= #10000

; Install a blank text screen and park the original bytes in the main screen's pixel area.
wideOn
        ld a,(atmActive)
        or a
        ret nz
        ld hl,#4000
        ld de,atmMainSaved
        ld bc,atmMainSize
        call atmCopySaved
        ld hl,AtmParked
        ld de,AtmParked+1
        ld (hl)," "
        ld bc,2*atmPlane-1
        ldir
        inc hl
        ld (hl),b
        inc de
        ld bc,2*atmPlane+AtmShadowSize-1
        ldir
        call atmBlack
        call atmShowText
        call atmParkBackup
        call atmStoreOriginalScratch
        ld a,1
        ld (atmActive),a
        ret

TxtEnd
        xor a
TxtExit
        push af
        ld a,(atmActive)
        or a
        call nz,atmEndView
        pop af
        jp plugin.Exit

; The text cache skips the attributes page. Reads into the plugin's own memory keep their original address.
TxtRead
        ld a,d
        or a
        jr z,atmReadPage
        jp m,atmReadOwn
        inc d
atmReadPage
        ld a,d
        ld (atmReadFirst),a
        call atmReadOwn
        ret c
        push hl
        ld h,b
        ld l,c
        dec hl
        ld a,h
        rlca
        rlca
        and 3
atmReadFirst equ $+1
        add a,0
        ld (atmWindow),a
        call AtmBackPage
        pop hl
        xor a
        ret
atmReadOwn
        ld a,plugin.FnRead
        push hl
        ld hl,plugin.Call
        jr atmSlow
TxtPut
        push hl
        ld hl,plugin.Put
atmSlow
        ld (atmInvoke),hl
        pop hl
        push af
        ld a,(atmActive)
        or a
        jr z,atmInactive
        push bc
        push de
        push hl
        call atmSaveProgram
        call atmRestoreOriginalScratch
        call atmRestoreParked
        call atmRestorePages
        ld de,#C000
        ld hl,AtmParked
        ld bc,atmSavedSize
        call atmCopySaved
        ld bc,#1800             ;only QC's progress or dialog paints visible attributes
        call atmRestoreMain
        pop hl
        pop de
        pop bc
        pop af
atmInvoke equ $+1
        call plugin.Call
        push af
        push bc
        push de
        push hl
        call atmFrameBack
        call atmBlack
        call atmShowText
        call atmParkBackup
        call atmStoreOriginalScratch
        call atmRestoreProgram
        pop hl
        pop de
        pop bc
        pop af
        ret
atmInactive
        pop af
        push hl
        ld hl,(atmInvoke)
        ex (sp),hl
        ret

atmRestoreParked
atmFrameBack
        ld de,AtmParked
        ld hl,#C000
        ld bc,atmSavedSize
        jr atmCopySaved
atmParkBackup
        ld de,#C000
        ld hl,AtmParked
        ld bc,atmSavedSize
atmCopySaved
        push hl
        ld l,atmBank
        call atmSetPage
        pop hl
        ldir
        jp AtmBackPage

atmBlack
        xor a
        ld hl,#5800
        ld (hl),a
        ld de,#5801
        ld bc,#2FF
        ldir
        ret

; Prepare the shadow screen in ZX mode with its bitmap attributes black.
atmShowText
        call AtmExchange
        ld a,plugin.FnScreenSecond
        call plugin.Call
        ld e,AtmModeText
        jp AtmVideoMode          ;(common/atm-text.asm)

atmEndView
        call atmRestoreOriginalScratch
        call atmRestoreParked
        call atmRestorePages
        ld bc,atmMainSize
atmRestoreMain
        ld hl,atmMainSaved
        ld de,#4000
        jp atmCopySaved


; A decoded 48K memory image has two continuation pages. Make them consecutive for ReasonAs.
atmPicturePages
        call atmBlack
        ld l,2
        call atmPictureBank
        ld l,3
atmPictureBank
        ld a,#C0
atmPicturePart
        push hl
        push af
        call atmSetPage
        pop af
        push af
        ld h,a
        ld l,0
        ld de,#4000
        ld bc,#1000
        ldir
        pop af
        pop hl
        push hl
        push af
        dec l
        call atmSetPage
        pop af
        push af
        ld d,a
        ld e,0
        ld hl,#4000
        ld bc,#1000
        ldir
        pop af
        pop hl
        add a,#10
        jr nc,atmPicturePart
        ret

atmRestorePages
        ld e,AtmModeZX
        call AtmVideoMode
        ld a,plugin.FnScreenMain
        call plugin.Call
        jp AtmExchange

; The producer used consecutive data pages. Move just the part in the skipped slot into
; the next bank beyond the four page windows. The cache's copy buffer is free for paged text.
atmPagedBank    equ 4
atmPreparePaged
        ld a,(inputType)
        cp plugin.InPages
        ret nz
        ld hl,(textBytes)
        ld de,-pageSize
        add hl,de
        ret nc
        ld a,h
        or l
        ret z
        dec hl
        ld a,h
        cp high pageSize
        jr nc,atmPagedWhole
        srl a
        inc a
        jr atmPagedCount
atmPagedWhole
        ld a,pageSize/packedInputSize
atmPagedCount
        ld b,a
        ld de,Window
atmPagedCopy
        push bc
        push de
        ld l,atmGap
        call atmSetPage
        pop hl
        push hl
        ld de,ZxInput
        ld bc,packedInputSize
        ldir
        ld l,atmPagedBank
        call atmSetPage
        pop de
        ld hl,ZxInput
        ld bc,packedInputSize
        ldir
        pop bc
        djnz atmPagedCopy
        jp AtmBackPage
        assert packedInputSize == 512 && Window == #C000

; Return the currently mapped cache slot after borrowing either screen page.
atmWindow       db 0
atmSwitchPage
        push hl
        ld a,(inputType)
        cp plugin.InPages
        jr nz,atmCachedWindow
        ld a,l
        cp atmGap
        jr nz,atmSelectWindow
        ld l,atmPagedBank
        jr atmSelectWindow
atmCachedWindow
        ld a,l
        or a
        jr z,atmSelectWindow
        inc l
atmSelectWindow
        ld a,l
        ld (atmWindow),a
        call atmSetPage
        pop hl
        ret
AtmBackPage
        push hl
        ld a,(atmWindow)
        ld l,a
        call atmSetPage
        pop hl
        ret
atmSetPage
        ld a,plugin.FnPage
        jp plugin.Call

wideScrollUp
        ld a,(atmTop)
        inc a
        cp screenRows
        jr c,atmTopSet
        xor a
        jr atmTopSet
wideScrollDown
        ld a,(atmTop)
        dec a
        jp p,atmTopSet
        ld a,screenRows-1
atmTopSet
        ld (atmTop),a
        ret

wideClearInfo
        call AtmCharPage
        ld a," "
        ld hl,AtmEven+infoRow*64
        call atmInfoPlane
        ld hl,AtmOdd+infoRow*64
        call atmInfoPlane
        call AtmAttrPage
        ld a,(infoColour)
        call AtmAttribute
        ld hl,AtmEven+infoRow*64+1
        call atmInfoPlane
        ld hl,AtmOdd+infoRow*64
        call atmInfoPlane
        jp AtmBackPage

atmInfoPlane
        ld b,textColumns/2
atmInfoByte
        ld (hl),a
        inc hl
        djnz atmInfoByte
        ret

; Print B characters from HL on line D at column E.
WidePrint
        push hl
        call AtmCharPage
        pop hl
atmPrintNext
        push de
        push hl
        push bc
        call AtmCell
        ex de,hl
        pop bc
        pop hl
        ld a,(hl)
        cp #F3                  ;QC's dot
        jr nz,atmPrintCode
        ld a,#FA                ;cp866 middle dot
atmPrintCode
        call AtmCode
        ld (de),a
        inc hl
        pop de
        inc e
        djnz atmPrintNext
        jp AtmBackPage
atmActive       db 0
        include "text-wide.asm"

widePaintRow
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
        ld hl,atmTop
        add a,(hl)
        cp screenRows
        jr c,atmStageRow
        sub screenRows
atmStageRow
        call atmRowAt
        push hl
        call AtmCharPage
        pop de
        push de
        ld hl,AtmCode
        ld (atmConvert),hl
        ld hl,wideRowData+textColumns-2
        call atmMakeLane
        call atmNextLane
        ld hl,wideRowData+textColumns-1
        call atmMakeLane
        call atmEndProgram
        call AtmAttrPage
        pop de
        ld hl,AtmAttribute
        ld (atmConvert),hl
        ld hl,wideRowData+#80+textColumns-2
        call atmMakeLane
        call atmNextLane
        ld hl,wideRowData+#80+textColumns-1
        call atmMakeLane
        call atmEndProgram
        ld a,1
        ld (atmPending),a
        jp AtmBackPage

        include "text-cell.asm"
        include "text-atm-commit.asm"

; The pointer is a colour complement on one cell. A second call restores the attribute before any screen update.
MousePointer
        ld a,(MouseVisible)
        or a
        ret z
        call wideMouseCoords
        call AtmCell
        ld a,h
        xor #20                 ;attributes use the opposite plane from the codes
        ld h,a
        bit 0,e
        jr z,atmPointerAt
        inc hl                  ;odd attributes begin one byte later
atmPointerAt
        call AtmAttrPage
        ld a,(hl)
        xor #3F                 ;complement ink and paper, keep their brightness bits
        ld (hl),a
        jp AtmBackPage
