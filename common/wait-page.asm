; SPDX-License-Identifier: MIT (see LICENSE)
;
; The page at #C000 while a plugin waits for a key. esxDOS's NMI (the Magic button) writes a mark at #C000 and looks for
; it in #7FFD's pages 0..7: a page above them keeps the mark over its first 7 bytes, and page 0 stays in its place. So
; where #7FFD's higher bits choose the pages (Pentagon 512 and 1024K), page 7 is in for the wait. Include it once in a
; module. Not for a wait whose interrupt or frame code pages.

; WaitPageIn before a wait's HALT: page 7 in, if this machine needs it. Spoils AF, BC, HL.
WaitPageIn
        push de
        ld a,plugin.ValScreens  ;0: #7FFD alone does not page here
        call plugin.Get
        ld a,h
        or l
        jr z,waitPageKept
        ld a,plugin.ValPages
        call plugin.Get
        ld a,3                  ;a 128K has no more
        cp l
        sbc a,a
        jr z,waitPageKept
        ld (waitPaged),a
        ld a,7
        call plugin.BankIn
waitPageKept
        pop de
        ret
; WaitPageOut after the key: the plugin's page again. Keeps AF. Spoils BC, HL.
WaitPageOut
        push af
waitPaged equ $+1
        ld a,0
        or a
        ld a,(plugin.PageNow)
        call nz,plugin.PageIn
        pop af
        ret
