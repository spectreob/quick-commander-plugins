; SPDX-License-Identifier: MIT (see LICENSE)
;
; ZX Evo and ATM2: the CPU restore runs in the mover's private page at #0000. It puts a short
; tail below the snapshot's stack and jumps to it. The tail maps the ROM in place of that page
; and takes the last registers.
restoreAt       equ #2200
restoreWindow   equ #C000
restoreFetches  equ 4           ;after LD R,A up to the tail
stackFetches    equ 4           ;the common end of the tail
tailRoom        equ 9           ;the longest machine's part

prepareRestore
        call stackCheck
        call stackRegisters
        ld a,(registers+regIM)
        ld hl,imCodes
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        ld (restoreImage+restoreIM-restore),a
        ld hl,registers
        ld de,restoreImage+restoreRegs-restore
        ld bc,registerSize
        ldir
        ld hl,ayPresent
        ld de,restoreImage+restoreAY-restore
        ld bc,18
        ldir
        ret

; HL is the machine's part of the tail, C its length, B twice the opcode fetches
; from LD R,A to the snapshot.
prepareTail
        call stackRefresh
        ld (restoreImage+restoreR-restore),a
        ld b,0
        push bc
        ld de,restoreImage+restoreTail-restore
        ldir
        ld hl,scorpTailFinal
        ld c,scorpTailEnd-scorpTailFinal
        ldir
        pop bc
        ld a,(returnOp)
        cp #C9
        ld a,scorpTailEnd-scorpTailFinal
        jr nz,tailLength
        sub scorpTailEnd-scorpTailPC ;the PC is on the snapshot's stack already
tailLength
        add a,c
        ld e,a
        ld d,b
        ld (restoreImage+restoreCount-restore),de
        ld hl,(registers+regSP)
        or a
        sbc hl,de
        ld (restoreImage+restoreTo-restore),hl
        ld (restoreImage+restoreJump-restore),hl
        ld a,c
        add a,scorpTailData-scorpTailFinal
        ld c,a
        add hl,bc
        ld (restoreImage+restoreStack-restore),hl

; Refuse an entry point the RAM tail would overwrite. Banks 2 and 5 can also be
; addressed through window 3 when selected by the snapshot's #7FFD.
checkTailEntry
        ld a,(returnOp)
        cp #C9
        call z,stackPC
        ld hl,(entryPC)
        call checkTailAddress
        ld a,(paging)
        and 7
        cp 2
        ld d,#80
        jr z,tailAliasKnown
        cp 5
        ret nz
        ld d,#40
tailAliasKnown
        ld a,h
        and #C0
        cp d
        ld a,h
        jr z,tailInFixedWindow
        cp #C0
        ret c
        and #3F
        or d
        jr tailAliasAddress
tailInFixedWindow
        or #C0
tailAliasAddress
        ld h,a
checkTailAddress
        push hl
        ld de,(restoreImage+restoreTo-restore)
        or a
        sbc hl,de
        ld de,(restoreImage+restoreCount-restore)
        or a
        sbc hl,de
        pop hl
        ret nc
        ld hl,tailEntryText
        jp tell

tailEntryText   db "Snapshot starts too close to its stack.",0

; Window 3 is the mover page.
copyRestore
        ld hl,restoreImage
        ld de,restoreWindow+restore
        ld bc,restoreSize
        ldir
        ret

imCodes         db #46,#56,#5E

restoreImage equ $
        disp restoreAt
restore
        ld a,(restoreAY)
        or a
        jr z,restoreCPU
        ld hl,restoreAY+2
        xor a
restoreAYReg
        ld bc,#FFFD
        out (c),a
        ld b,#C0                ;OUTI decrements B before the port write
        outi
        inc a
        cp 16
        jr nz,restoreAYReg
        ld bc,#FFFD
        ld a,(restoreAY+1)
        out (c),a
restoreCPU
        ld hl,restoreTail
restoreTo equ $+1
        ld de,0
restoreCount equ $+1
        ld bc,0
        ldir
        ld sp,restoreRegs+regAlt
        pop hl
        pop de
        pop bc
        exx
        pop af
        ex af,af'
        pop hl
        pop de
        inc sp
        inc sp
        pop iy
        pop ix
        ld a,(restoreRegs+regI)
        ld i,a
        db #ED
restoreIM
        db #46
        ld a,(restoreRegs+regBorder)
        out (#FE),a
restoreR equ $+1
        ld a,0
        ld r,a
restorePort equ $+1
        ld bc,0
restorePage equ $+1
        ld a,0
restoreStack equ $+1
        ld sp,0
restoreJump equ $+1
        jp 0

restoreRegs     ds registerSize,0
restoreAY       ds 18,0
restoreTail     ds tailRoom+scorpTailEnd-scorpTailFinal,0
restoreSize     equ $-restore
        ent
