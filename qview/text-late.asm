; SPDX-License-Identifier: MIT (see LICENSE)
;
; Settings changed under a video mode QC's calls cannot run in: kept here and put at the viewer's exit.
; LateKeep: Put's A and HL, called first by the viewer's TxtPut. ValView and ValControls are kept and TxtPut's caller
; goes on with NC; for another value it comes back with the registers as they were.
LateKeep
        cp plugin.ValView
        jr z,lateKeepView
        cp plugin.ValControls
        ret nz
        ld h,1
        ld (lateControls),hl
        jr lateKept
lateKeepView
        ld h,1
        ld (LateView),hl
lateKept
        pop hl
        xor a
        ret
; LatePut puts what was kept, after the mode is off. Spoils AF, BC, DE, HL.
LatePut
        ld hl,(LateView)
        ld a,plugin.ValView
        call latePutOne
        ld hl,(lateControls)
        ld a,plugin.ValControls
latePutOne
        dec h
        ret nz
        jp plugin.Put
LateView        dw 0            ;H 1: L is to be put
lateControls    dw 0
