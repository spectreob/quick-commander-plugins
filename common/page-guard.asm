; SPDX-License-Identifier: MIT (see LICENSE)
;
; Long work in the plugin's pages, where #7FFD's higher bits choose them (Pentagon 512 and 1024K). esxDOS's NMI (the
; Magic button) finds only #7FFD's pages 0..7 again: amid the work in a page above them its first 7 bytes go to page 0,
; page 0 stays in the window and takes what the plugin writes. Page 0 is QC's own. Its first bytes, QC's font, do not
; change while a plugin runs, so they tell of such an NMI till the end. A copy of page 0 in a spare page lets QC go on.
; The macros below hold the code, each once in one module, wherever the plugin has room: guardStartCode may be
; overwritten after GuardStart. The plugin defines GuardPanels (ValPanels' record, read already: asked again it takes
; tenths of a second) and GuardFailed (where to go after an NMI: any stack; GuardText is for its message). With
; GUARD_KEPT defined it has guardCopyCode too and defines GuardPage (the spare page) and GuardBuffer (256 bytes of main
; memory free after each call, at a whole 256): page 0 is as it was by GuardFailed. Without it only its first bytes are.
guardHeaderSize equ 7
guardWindow     equ #C000

        macro guardStartCode
; GuardStart before the work. Page 0 is kept from GuardKeep on. Spoils AF, BC, DE, HL.
GuardStart
        ld a,plugin.ValScreens  ;0: #7FFD alone does not page here
        call plugin.Get
        ld a,h
        or l
        ret z
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp 4                    ;a 128K has no page above 7
        ret c
        ld b,a
        ld a,(GuardPanels+plugin.PanelsCan)
        and plugin.PanelCanTapePanel ;esxDOS's tape: no NMI of its without it
        ret z
        ld a,b
        ld (guardPages),a
        ld a,(plugin.PageNow)
        push af
        xor a
        call plugin.BankIn
        ld hl,guardWindow
        ld de,guardHeader
        ld bc,guardHeaderSize
        ldir
        jp guardPageBack
        endm

        macro guardCheckCode
; GuardCall is plugin.Call for a call that reads or writes a file: page 0 checked before and after it, and kept again
; for the work that follows (0.2 s). FnClose has no work after it: GuardAsked before it and after is enough.
GuardCall
        call GuardAsked
        call plugin.Call
        push af
        call GuardCheck
        jp c,GuardFailed
        pop af
        ifndef GUARD_KEPT
        ret
        else
; GuardKeep: page 0 copied into the spare page, if there is one. Keeps all.
GuardKeep
        push af
        ld a,(guardPages)
        cp GuardPage+2          ;the last page may be the plugin's own
        jr c,guardNoCopy
        push bc
        push de
        push hl
        call guardKeepPage
        pop hl
        pop de
        pop bc
guardNoCopy
        pop af
        ret
        endif

GuardAsked
        call GuardCheck
        ret nc
        jp GuardFailed

; GuardCheck: CF an NMI has come amid the work: page 0 is as it was kept, the work is spoilt. Else keeps A. Keeps BC,
; DE, HL.
GuardCheck
        push bc
        push de
        push hl
        ld e,a
        ld a,(guardPages)
        or a
        jr z,guardClean
        push de
        ld a,(plugin.PageNow)
        push af
        xor a
        call plugin.BankIn
        ld hl,guardWindow
        ld de,guardHeader
        ld b,guardHeaderSize
guardCompare
        ld a,(de)
        cp (hl)
        jr nz,guardMet
        inc de
        inc l
        djnz guardCompare
        pop af
        call plugin.PageIn
        pop de
guardClean
        ld a,e
        or a
        jr guardChecked
guardMet
        pop af
        pop de
        ifdef GUARD_KEPT
        ld a,(guardNone)
        or a
        ld de,GuardPage<<8
        call z,guardCopy
        endif
        xor a
        call plugin.BankIn
        ld hl,guardHeader
        ld de,guardWindow
        ld bc,guardHeaderSize
        ldir
        ld a,(plugin.PageNow)
        call plugin.PageIn
        scf
guardChecked
        pop hl
        pop de
        pop bc
        ret
guardPageBack
        pop af
        jp plugin.PageIn
        endm

        macro guardCopyCode
; guardKeepPage copies page 0 into the spare page. An NMI amid it leaves its mark in the spare page, its first byte 1,
; and a piece of the copy is missing: again then. Page 0 begins with 0, the font's space. Spoils AF, BC, DE, HL.
guardKeepPage
        ld de,GuardPage         ;from page 0
        call guardCopy
        ld a,(guardNone)
        or a
        ret z
        call GuardCheck         ;page 0's first bytes put back
        jr guardKeepPage

; guardCopy copies the page D into the page E, one of them 0 for QC's page 0. guardNone takes the copy's first byte.
; Spoils AF, BC, DE, HL.
guardCopy
        ld a,(plugin.PageNow)
        push af
        ld b,high guardWindow
guardBlock
        push bc
        push de
        ld a,d
        call guardIn
        pop de
        pop bc
        push bc
        push de
        ld h,b
        ld l,0
        ld de,GuardBuffer
        call guardMove
        pop de
        push de
        ld a,e
        call guardIn
        pop de
        pop bc
        push bc
        push de
        ld d,b
        ld e,0
        ld hl,GuardBuffer
        call guardMove
        pop de
        pop bc
        inc b
        jr nz,guardBlock
        ld a,(guardWindow)      ;the page E is still in
        ld (guardNone),a
        jp guardPageBack
guardMove
        ld bc,256
guardMoved
        ldir
        ret
guardIn
        or a
        jp z,plugin.BankIn
        jp plugin.PageIn
guardNone       db 1            ;0: the spare page has a whole copy of page 0
        endm

        macro guardData
guardPages      db 0            ;the plugin's pages, 0: no guard on this machine
guardHeader     ds guardHeaderSize
GuardText       db "Magic was pressed: try again.",0
        endm
