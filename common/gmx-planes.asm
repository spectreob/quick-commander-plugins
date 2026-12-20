; SPDX-License-Identifier: MIT (see LICENSE)
;
; GMX's video planes at #C000, the text viewer's (QViewGMX) and the editor's (TedGMX): GmxPixels the pixels' (bank 3 of
; the extended memory), GmxAttributes their colours' (bank 7), a byte each of 8 pixels; GmxPlane A's. SCR selects
; #39/#79 or #3B/#7B for video. CPU paging selects either pair independently while preserving the displayed screen bit
; (GmxVideoPort's D3). Keeps BC, DE, HL.
GmxPixels
        ld a,3
        jr GmxPlane
GmxAttributes
        ld a,7
GmxPlane
        push bc
        ld bc,#DFFD
        out (c),a
        ld a,#10
        ld b,#1F
        out (c),a
GmxVideoPort equ $+1
        ld a,#11                ;D1: CPU's bank, D3: the displayed screen
        ld b,#7F
        out (c),a
        pop bc
        ret
