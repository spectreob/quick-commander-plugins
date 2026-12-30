; SPDX-License-Identifier: MIT (see LICENSE)
;
; The Pentagon's page table holds the exact #7FFD values for this paging mode.
; Any bank using bit 5 identifies the 1024K layout, where that bit cannot lock paging.
pentPort        equ #7FFD

pentCheckPages
        ld a,(scorpPageLimit)
        ld b,a
        ld hl,scorpPageTable
        xor a
pentPageBits
        or (hl)
        inc hl
        djnz pentPageBits
        and #E0
        ld (pentBankBits),a
        ld a,(memoryMask)
        cp mask48
        jr z,pent48Pages
        ld a,(pentBankBits)
        or a
        ret nz
        ld hl,pent128Text
        jp tell
pent48Pages
        ld a,(scorpPageLimit)
        cp 3
        jr nc,pentFirstPage
        ld a,(pentBankBits)
        or a
        jp nz,noMemory
        ld hl,pentPagesText
        jp tell
pentFirstPage
        xor a
        ld (scorpFreePage),a
        ret

pentPrepare
        ld a,pentTailSize
        ld (stackTailLength),a
        ld a,10*2               ;the intermediate #1FFD bridge is skipped
        ld (stackRefreshAdjust),a
        ld hl,pentPort
        ld (scorpMoverImage+stackPort-scorpMover),hl
        ld a,(pentBankBits)
        ld hl,paging
        bit 5,a
        jr z,pentKeepLock
        res 5,(hl)
pentKeepLock
        ld a,(hl)
        and #3F
        ld (scorpMoverImage+stackPageValue-scorpMover),a
        ret

pentBankBits    db 0
pent128Text     db "Needs 256K of RAM.",0
pentPagesText   db "Needs 256K or QC.OVR on SD.",0
