; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker Pro header validation shared by its player and the music detector.
; The files of common/ have no module of their own: a plugin includes them in its module.

StpHeaderModule    equ #C000
StpHeaderPositions equ 1

; CF for an STP header whose positions are in the window and whose loop names one of them.
CheckStpHeader
; the positions: some, the loop's one of them, in the file's window
        ld hl,(StpHeaderModule+StpHeaderPositions)
        ld a,h
        cp #40
        jr nc,stpHeaderBad
        ld de,StpHeaderModule
        add hl,de
        ld a,(hl)
        or a
        jr z,stpHeaderBad
        inc hl
        cp (hl)
        jr c,stpHeaderBad
        jr z,stpHeaderBad
        scf
        ret
stpHeaderBad
        or a
        ret
