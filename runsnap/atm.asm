; SPDX-License-Identifier: MIT (see LICENSE)
;
; ATM2: the shadow ports place a copy of the selected BASIC ROM in window 0.
; The MMU has no separate write-protect bit for that copy.
atmSystem       equ #FD77
atmNormal       equ #FF77
atmSystemValue  equ #A3
atmWin0         equ #3FF7
atmWin2         equ #BFF7
atmWin3         equ #FFF7
atmPagePort     equ #7FFD
atmWindow       equ #C000
atmROM48        equ #03
atmROM128       equ #01
atmDosOut       equ #2A53
atmDosReturn    equ #3D2F

atmPrepare
        ld hl,atmWin0
        ld (restoreImage+restorePort-restore),hl
        ld a,(romRam+plugin.RomRamPages+2)
        cpl
        and #7F
        ld (restoreImage+restorePage-restore),a
        ld (atmCopyPage),a
        ld a,(paging)
        ld (atmMoveImage+atmMovePaging-atmMove),a
        and basic48
        ld a,atmROM128
        jr z,atmROMKnown
        ld a,atmROM48
atmROMKnown
        ld (atmROM),a
        ld hl,stagePhysical
        ld de,atmMoveImage+atmMovePages-atmMove
        ld bc,8
        ldir
        ld hl,atmTail
        ld bc,(restoreFetches+6+stackFetches)*512+atmTailSize
        jp prepareTail

atmTail
        out (c),a               ;the ROM copy in window 0
        ld bc,atmNormal
        ld a,atmSystemValue
        out (c),a               ;the shadow ports closed
atmTailSize     equ $-atmTail
        assert atmTailSize <= tailRoom

atmLeave
        di
        ld a,1
        call plugin.PageIn
        ld hl,atmMoveImage
        ld de,atmWindow+atmMove
        ld bc,atmMoveSize
        ldir
        call copyRestore

        ; Enter the DOS ROM for OUT (C),A. The shadow port flag stays set after RET.
        ld a,atmSystemValue
        ld bc,atmSystem
        ld hl,atmDosOut
        call atmShadowOpen
        ld bc,atmPagePort
        ld a,(paging)
        and basic48
        out (c),a
        ld bc,atmWin0
        ld a,(atmROM)
        out (c),a
        ld bc,atmWin3
        ld a,(atmCopyPage)
        out (c),a
        ld hl,0
        ld de,atmWindow
        ld bc,#4000
        ldir
        ld bc,atmWin0
        ld a,(romRam+plugin.RomRamPages+1)
        cpl
        and #7F
        out (c),a
        jp atmMove

atmShadowOpen
        push hl
        jp atmDosReturn

atmROM          db 0
atmCopyPage     db 0

atmMoveImage equ $
        disp #2000
atmMove
        ld ix,atmMovePages
        xor a
atmMoveNext
        ld d,(ix)
        inc d
        jr z,atmMoveSkip
        ld bc,atmWin2
        cpl
        and #7F
        out (c),a
        ld b,high atmWin3
        ld a,d
        dec a
        cpl
        and #7F
        out (c),a
        ld hl,atmWindow
        ld de,#8000
        ld bc,#4000
        ldir
        ld a,ixl
        sub low atmMovePages
atmMoveSkip
        inc ix
        inc a
        cp 8
        jr nz,atmMoveNext
        ld bc,atmWin2
        ld a,#7D
        out (c),a
        ld b,high atmWin3
        ld a,#FF
        out (c),a
        ld bc,atmPagePort
atmMovePaging equ $+1
        ld a,0
        out (c),a
        jp restore

atmMovePages    ds 8,0
atmMoveSize     equ $-atmMove
        assert $ <= restoreAt
        ent
