; SPDX-License-Identifier: MIT (see LICENSE)
;
; ATM text has no private second screen: the main one's odd lane overlaps QC.
; Behind the text lanes each plane holds 24 programs for a pair of rows' lanes.
; Twenty LD HL,nn / PUSH HL pairs paint a lane in 420 T-states.
atmRowCode      equ (20*4+3)*2
        assert screenRows*atmRowCode <= atmScratchSize
        assert AtmEven+infoRow*64+AtmLane <= atmScratch && atmScratch+atmScratchSize <= AtmShadow
atmTop          db 0
atmPending      db 0
atmCommitRow    dw 0
atmCommitCode   dw 0
atmCommitLeft   db 0

; A is the row in the software ring. HL is its first program in either plane.
atmRowAt
        ld h,0
        ld l,a
        add hl,hl
        ld d,h
        ld e,l                  ;2 x row
        add hl,hl               ;4 x row
        push hl
        add hl,hl
        ld b,h
        ld c,l                  ;8 x row
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ;128 x row
        add hl,bc               ;136 x row
        add hl,bc
        add hl,bc
        add hl,bc               ;160 x row
        pop bc
        add hl,bc
        add hl,de               ;166 x row
        ld de,atmScratch
        add hl,de
        ret

; HL is the last column's byte, stepping backwards by two. DE is the program.
atmMakeLane
        ld b,textColumns/4
atmMakePair
        ld a,#21
        ld (de),a
        inc de
        ld a,(hl)
        call atmConvertCode
        ld c,a
        dec l
        dec l
        ld a,(hl)
        call atmConvertCode
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        ld a,#E5
        ld (de),a
        inc de
        dec l
        dec l
        djnz atmMakePair
        ret
atmNextLane
        ld a,#EB                ;EX DE,HL / LD SP,HL / NOP
        ld (de),a
        inc de
        ld a,#F9
        ld (de),a
        inc de
        xor a
        ld (de),a
        inc de
        ret
atmEndProgram
        ld a,#C3
        ld (de),a
        inc de
        ld a,low atmProgramDone
        ld (de),a
        inc de
        ld a,high atmProgramDone
        ld (de),a
        inc de
        ret
atmConvertCode
atmConvert equ $+1
        jp AtmCode

atmCommit
        ld a,(atmPending)
        or a
        ret z
        xor a
        ld (atmPending),a
        ; Set the extended ports to their base before the direct low-bank writes.
        call AtmCharPage
        call AtmAttrPage
        ld a,(atmTop)
        call atmRowAt
        ld de,AtmEven+textColumns/2
        ld a,screenRows
        ld (atmCommitLeft),a
        halt
        di
        push ix
atmCommitNext
        ld (atmCommitRow),de
        ld (atmCommitCode),hl
        ld bc,#7FFD
        ld a,#1F
        out (c),a
        ld b,d
        ld c,e
        set 5,d
        call atmRunProgram
        ld hl,(atmCommitCode)
        ld de,(atmCommitRow)
        ld bc,#7FFD
        ld a,#1B
        out (c),a
        ld b,d
        set 5,b
        ld c,e
        inc e
        call atmRunProgram
        ld hl,(atmCommitCode)
        ld bc,atmRowCode
        add hl,bc
        ld de,(atmCommitRow)
        ld bc,64
        ex de,hl
        add hl,bc
        ex de,hl
        ld bc,atmScratch+screenRows*atmRowCode
        ld a,h
        cp b
        jr nz,atmCommitNoWrap
        ld a,l
        cp c
        jr nz,atmCommitNoWrap
        ld hl,atmScratch
atmCommitNoWrap
        ld a,(atmCommitLeft)
        dec a
        ld (atmCommitLeft),a
        jr nz,atmCommitNext
        pop ix
        ei
        call AtmBackPage
        scf                     ;this path has already waited for the next frame
        ret

; HL is the program, BC and DE point one byte past their respective lanes.
atmRunProgram
        push hl
        pop ix
        ld (atmLaneSp),sp
        ld h,b
        ld l,c
        ld sp,hl
        jp (ix)
atmProgramDone
atmLaneSp equ $+1
        ld sp,0
        ret

; Only #4000 is needed as a bridge. Bank 3's original scratch bytes are
; restored while QC runs, then backed up again before resuming the viewer.
atmStoreOriginalScratch
        call AtmAttrPage
        call atmScratchRead
        ld de,atmScratchSaved
        ld l,atmBank
        jr atmScratchSave
atmRestoreOriginalScratch
        ld hl,atmScratchSaved
        ld a,atmBank
        call atmSavedRead
        call AtmAttrPage
        jp atmScratchWrite

atmSaveProgram
        call AtmCharPage
        call atmScratchRead
        ld de,#C000
        ld l,atmBackup
        call atmScratchSave
        call AtmAttrPage
        call atmScratchRead
        ld de,#D000
        ld l,atmBackup
atmScratchSave
        call atmSetPage
        ld hl,AtmParked
        ld bc,atmScratchSize
        ldir
        jp AtmBackPage
atmRestoreProgram
        ld hl,#C000
        ld a,atmBackup
        call atmSavedRead
        call AtmCharPage
        call atmScratchWrite
        ld hl,#D000
        ld a,atmBackup
        call atmSavedRead
        call AtmAttrPage
        call atmScratchWrite
        jp AtmBackPage
atmSavedRead
        push hl
        ld l,a
        call atmSetPage
        pop hl
        jr atmScratchReadTo
atmScratchRead
        ld hl,atmScratch
atmScratchReadTo
        ld de,AtmParked
        ld bc,atmScratchSize
        ldir
        ret
atmScratchWrite
        ld hl,AtmParked
        ld de,atmScratch
        ld bc,atmScratchSize
        ldir
        ret
