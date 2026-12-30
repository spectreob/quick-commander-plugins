; SPDX-License-Identifier: MIT (see LICENSE)
;
; A NeoGS whose SD card is on runs the card's program in place of the sound firmware. A plugin that starts a program and
; does not return to QC puts the firmware back, so the program finds the board playing. A board with no such program
; gets no command: #F3 would take its music away.
neoGsCommand    equ #BB         ;General Sound's command port
neoGsFirmware   equ #F3         ;the card's program ends, the firmware starts: it answers in 0.17 s

; NeoGsAsk remembers if the card is on. Call it while QC still answers and the plugin's pages are QC's to keep. Spoils
; AF, BC, DE, HL.
NeoGsAsk
        ld hl,"N"|"S"<<8
        ld e,"D"
        ld a,plugin.ValTag
        call plugin.Get
        ret c
        ld a,l
        ld (neoGsOn),a
        ret

; NeoGsSound puts the firmware back. Call it past the last read, right before the program: the files of the NeoGS's
; card are gone. Spoils AF.
NeoGsSound
neoGsOn equ $+1
        ld a,0
        or a
        ret z
        ld a,neoGsFirmware
        out (neoGsCommand),a
        ret
