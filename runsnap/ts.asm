; SPDX-License-Identifier: MIT (see LICENSE)
;
; TS-Conf: the mover's private page lies in window 0 by exact addressing. The tail gives the
; window back to the machine's ROMs, selected by #7FFD and TR-DOS.
tsPage0         equ #10AF
tsPage1         equ #11AF
tsPage2         equ #12AF
tsPage3         equ #13AF
tsMemConfig     equ #21AF
tsRomGroup      equ #40         ;128K span, normal ROM selection
tsRamExact      equ #4C         ;128K span, exact Page0, protected RAM
tsPagePort      equ #7FFD
tsWindow        equ #C000

tsPrepare
        ld hl,tsMemConfig
        ld (restoreImage+restorePort-restore),hl
        ld a,(paging)
        ld (tsMoveImage+tsMovePaging-tsMove),a
        and basic48
        rrca
        rrca
        rrca
        rrca                    ;the ROM bit -> 0 or 1
        or tsRomGroup
        ld (restoreImage+restorePage-restore),a
        ld hl,stagePhysical
        ld de,tsMoveImage+tsMovePages-tsMove
        ld bc,8
        ldir
        ld hl,tsTail
        ld bc,(restoreFetches+6+stackFetches)*512+tsTailSize
        jp prepareTail

tsTail
        out (c),a               ;MemConfig: ROM in window 0
        ld b,high tsPage0
        xor a                   ;the first ROM group
        out (c),a
tsTailSize      equ $-tsTail
        assert tsTailSize <= tailRoom

tsLeave
        di
        ld a,1
        call plugin.PageIn
        ld hl,tsMoveImage
        ld de,tsWindow+tsMove
        ld bc,tsMoveSize
        ldir
        call copyRestore
        ld bc,tsPage0
        ld a,(romRam+plugin.RomRamPages+1)
        out (c),a
        ld b,high tsMemConfig
        ld a,tsRamExact
        out (c),a
        jp tsMove

tsMoveImage equ $
        disp #2000
tsMove
        ld ix,tsMovePages
        xor a
tsMoveNext
        ld d,(ix)
        inc d
        jr z,tsMoveSkip
        ld bc,tsPage2
        out (c),a
        ld b,high tsPage3
        dec d
        out (c),d
        ld hl,tsWindow
        ld de,#8000
        ld bc,#4000
        ldir
        ld a,ixl
        sub low tsMovePages
tsMoveSkip
        inc ix
        inc a
        cp 8
        jr nz,tsMoveNext
        ld bc,tsPage1
        ld a,5
        out (c),a
        ld b,high tsPage2
        ld a,2
        out (c),a
        ld bc,tsPagePort
tsMovePaging equ $+1
        ld a,0
        out (c),a
        jp restore

tsMovePages     ds 8,0
tsMoveSize      equ $-tsMove
        assert $ <= restoreAt
        ent
