; SPDX-License-Identifier: MIT (see LICENSE)
;
; The page is switched only on a link action or during its redraw. During an
; ordinary redraw the parser and renderer call their original routines.

keyTab
        xor a
        db #21                  ;(LD HL,nn over the next line)
keyLinkClick
        ld a,LinkClick
linkScan
        call linkCall
        ifdef READER_WIDE
        jr z,linkUnavailable
        endif
linkScanAgain
        call drawScreen
        ld a,LinkFinish
        call linkCall
        jr c,linkScanHit
        jr z,linkScanAgain
        ret                     ;Tab, or a click outside a link
linkScanHit
        jr z,linkUnavailable
        jr linkLookup

keyLinkEnter
        ld a,LinkTake
        call linkCall
        ret nc
linkLookup
        ifdef READER_WIDE
        push bc
        push de
        push hl
        call screenRead
        pop hl
        pop de
        pop bc
        endif
        ld a,plugin.FnFindLink
        call plugin.Call
        push af
        ld a,LinkRestore
        call linkCall
        pop af
        jr c,linkFailed
        ld a,plugin.ReasonOpenLink
        ifdef READER_WIDE
        jp screenExitReason
        else
        jp plugin.Exit
        endif
linkFailed
        ifdef READER_WIDE
        push af
        call curtainAgain
        call screenMain
        pop af
        endif
        cp plugin.ErrNotAllowed
        jr z,linkUnavailable
        ld hl,linkMissingText
        assert plugin.ErrRead < plugin.ErrNotAllowed && plugin.ErrNotFound > plugin.ErrNotAllowed
        jr nc,linkShortNotice
        ld hl,linkReadText
linkShortNotice
        ld b,PositionField
        ld de,StatusRow*256+PositionX
        jr linkNotice
linkUnavailable
        ld hl,linkUnavailableText
        ld b,22
        ifdef READER_WIDE
        ld de,StatusRow*256+PositionX
        else
        ld de,StatusRow*256+PositionX-30
        endif
linkNotice
        call print
        ifdef READER_TS
        call tsWriteVisibleStatus
        else
        ifdef READER_GMX
        call gmxWriteShownStatus
        else
        ifdef READER_ATM
        call presentPosition
        endif
        endif
        endif
        scf
        ret
LinkInvert      equ #AE         ;XOR (HL)
LinkDraw        equ #B6         ;OR (HL)
linkMissingText db "  File not found"
linkReadText    db " Can't read file"
linkUnavailableText db "Needs 256K and QC.OVR."

linkFocusedKey
        push af
        cp "0"
        jr z,linkKeyReady
        sub 13
        cp 2
        jr c,linkKeyReady
        ld a,LinkBlur
        call linkCall
        call drawScreen
linkKeyReady
        pop af
        ld hl,keyTable
        ret

        macro linkHooks
linkCall
linkDisabled equ $
        cp a                    ;NOPs once the font trailer is in the link page
        ret
        push hl
        push af
linkBankNumber equ $+1
        ld l,LinkBank
        xor a                   ;FnPage
        call plugin.Call
        pop af
        pop hl
linkBankEntry equ $+1
        call LinkPage+LinkEntryOffset
        push af
        ld a,(mapped)
        call mapPage
        pop af
        ret

linkLineHook
        ld a,LinkLine
        call linkCall
linkLineAction
        jp classLine
linkMdOpenHook
        ld a,LinkMdOpen
        jr linkMdStyle
linkMdCloseHook
        ld a,LinkMdClose
linkMdStyle
        push hl
        push bc
        call linkCall
        pop bc
        pop hl
        jp emitStyle
linkHtmlHook
        ld (inStyle),a
        push hl
        push de
        push bc
        ld a,LinkHtmlTag
        call linkCall
        pop bc
        pop de
        pop hl
        ret
linkSpanHook
        pop af
        pop hl                  ;after the run in the marked line
        push hl
        push af
        push bc
        ifdef READER_WIDE
        push de
        else
        ld e,c
        ld d,0
        ld c,b
        ld b,d
        endif
        ld a,LinkSpan
        call linkCall
        ifdef READER_WIDE
        pop de
        endif
        pop bc
        jp nc,underlineRun
; The selected link: its run in black on white, in place of the line under it. A run starts with an empty column and has
; none after it: that column is set, white already past another run of the link, and the rest inverted a pixel further.
        push bc
        ifdef READER_WIDE
        push de
        ld bc,1
        call linkRows
        pop de
        pop bc
        inc de
        else
        ld b,1
        call linkRows
        pop bc
        inc c
        endif
        ld a,LinkInvert
        ld (rectangleInk),a
        call linkRows
        ld a,LinkDraw
        ld (rectangleInk),a
        ret
        ifndef READER_WIDE
linkClipViewport
linkClipTop equ $+1
        ld a,0
        ld b,TextRows
        ret
        endif
        endm
        ifdef READER_WIDE
        linkHooks
        endif
