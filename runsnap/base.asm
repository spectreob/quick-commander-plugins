; SPDX-License-Identifier: MIT (see LICENSE)
;
; BaseConf: the mover runs in a private page at #0000. The tail puts the window's own
; setting back, read from the board: the ROMs are again selected by #7FFD and TR-DOS.
baseWin0        equ #3FF7
baseWin0Page    equ #37F7
baseWin2        equ #BFF7
baseWin2Page    equ #B7F7
baseWin3        equ #FFF7
baseWin3Page    equ #F7F7
baseConfPort    equ #EFF7
basePagePort    equ #7FFD
baseWindow      equ #C000
baseRegPages    equ 0           ;the registers behind #xxBD or #xxBE: the windows' pages, four a ROM
baseRegRAM      equ 8           ;a bit a window: RAM
baseRegFollow   equ 9           ;a bit a window: selected by #7FFD, TR-DOS in ROM
baseRegConf     equ #0B         ;the live #EFF7

; Patch the relocatable mover and the tail before closing the input.
basePrepare
        ld a,(paging)
        ld (baseMoveImage+baseMovePaging-baseMove),a
        and basic48
        ld d,1                  ;window 0's bit
        jr z,baseMapKnown
        ld d,1<<4
baseMapKnown
        rrca
        rrca                    ;the ROM bit -> 0 or 4
        push af
        call baseRegisters
        pop af
        ld b,a
        in a,(c)
        and #3F
        ld e,a
        ld b,baseRegRAM
        in a,(c)
        and d
        jr z,baseIsROM
        set 6,e
baseIsROM
        inc b
        assert baseRegFollow == baseRegRAM+1
        in a,(c)
        and d
        jr z,baseIsExact
        set 7,e
baseIsExact
        ld a,e
        ld (restoreImage+restorePage-restore),a
        ld hl,baseWin0
        ld (restoreImage+restorePort-restore),hl
        in a,(#BF)
        ld (baseTailShadow),a
        ld hl,stagePhysical
        ld de,baseMoveImage+baseMovePages-baseMove
        ld bc,8
        ldir
        ld hl,baseTail
        ld bc,(restoreFetches+4+stackFetches)*512+baseTailSize
        jp prepareTail

baseTail
        out (c),a               ;window 0 as the machine had it
baseTailShadow equ $+1
        ld a,0
        out (#BF),a
baseTailSize    equ $-baseTail
        assert baseTailSize <= tailRoom

; C is the port of the board's registers, A the live #EFF7: #xxBD since the firmware of
; 2020, #xxBE before it.
baseRegisters
        ld bc,baseRegConf*256+#BD
        in a,(c)
        cp #FF
        ret nz
        inc c
        in a,(c)
        ret

baseLeave
        di
        ld a,1
        call plugin.PageIn
        ld hl,baseMoveImage
        ld de,baseWindow+baseMove
        ld bc,baseMoveSize
        ldir
        call copyRestore

        in a,(#BF)
        ld hl,baseWindow+baseMoveClosed
        ld (hl),a
        or 1
        out (#BF),a
        call baseRegisters
        and #F7                 ;ROM in window 0
        or 4                    ;the #7FFD lock is a lock in 128K mode
        ld (baseWindow+baseMoveConf),a

        ld bc,basePagePort
        ld a,(paging)
        and basic48
        out (c),a
        ld bc,baseWin3
        ld a,#7F
        out (c),a               ;exact pages, not #7FFD's
        ld bc,baseWin0
        out (c),a
        ld b,high baseWin0Page
        ld a,(romRam+plugin.RomRamPages+1)
        cpl
        out (c),a
        jp baseMove

baseMoveImage equ $
        disp #2000
baseMove
        ld ix,baseMovePages
        xor a
baseMoveNext
        ld d,(ix)
        inc d
        jr z,baseMoveSkip
        ld bc,baseWin2Page
        cpl
        out (c),a
        ld bc,baseWin3Page
        ld a,d
        dec a
        cpl
        out (c),a
        ld hl,baseWindow
        ld de,#8000
        ld bc,#4000
        ldir
        ld a,ixl
        sub low baseMovePages
baseMoveSkip
        inc ix
        inc a
        cp 8
        jr nz,baseMoveNext
        ld bc,baseWin2
        ld a,#7D               ;RAM bank 2 in window 2
        out (c),a
        ld bc,baseWin3
        ld a,#FF
        out (c),a
baseMoveClosed equ $+1
        ld a,0
        and #FE
        out (#BF),a
        ld bc,baseConfPort
baseMoveConf equ $+1
        ld a,0
        out (c),a
        in a,(#BF)
        or 1
        out (#BF),a
        ld bc,basePagePort
baseMovePaging equ $+1
        ld a,0
        out (c),a
        jp restore

baseMovePages   ds 8,0
baseMoveSize    equ $-baseMove
        assert $ <= restoreAt
        ent
