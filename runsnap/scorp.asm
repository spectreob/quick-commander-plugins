; SPDX-License-Identifier: MIT (see LICENSE)
;
; Scorpion and GMX use #1FFD and #7FFD to leave the mover. Pentagon uses #7FFD
; alone. Only the stack bytes fetched in each mapping are installed there,
; including a handoff that crosses #C000.
scorpPageTable  equ #5B00       ;physical page table used by PageIn and BankIn
scorpWindow     equ #C000
scorpExtended   equ #1FFD
scorpBounce     equ #6000
scorpHalf       equ #2000
scorpFixed      equ #8000
scorpMoveAt     equ #F000
scorpMoveAlt    equ #F200

; Reserve fixed-bank sources first, including bank 2 in the first upper group.
; A standard plugin bank can hold its own final contents without relocation.
scorpBanks
        ld a,plugin.ValPages
        call plugin.Get
        jp c,noMemory
        ld a,l
        ld (scorpPageLimit),a
        ld a,(host)
        cp hostPent
        call z,pentCheckPages
        ld a,(memoryMask)
        cp mask128
        jr nz,scorpFixedBanks
        ld a,(scorpPageTable)
        cp 8
        jr nc,scorpFixedBanks
        cp 2
        jr z,scorpFixedBanks
        cp 5
        jr z,scorpFixedBanks
        ld (scorpHomeBank),a
        ld hl,stageLogical
        ld e,a
        ld d,0
        add hl,de
        ld (hl),0
scorpFixedBanks
        ld a,2
        call scorpNeedStage
        ld a,(host)
        cp hostPent
        jr z,scorpStageScreen
        ld a,(stagePhysical+2)
        cp 16
        jp nc,noMemory
scorpStageScreen
        ld a,5
        call scorpNeedStage
        ld a,(memoryMask)
        cp mask128
        jr nz,scorpStageZero
        ld a,1
scorpAssign
        cp 2
        jr z,scorpAssignNext
        cp 5
        jr z,scorpAssignNext
        call scorpStage
        jr nc,scorpAssignNext
        ld hl,archiveBank
        ld b,a
        ld a,(hl)
        or a
        jp nz,noMemory
        ld (hl),b               ;one bank may use the retained driver's cache
        ld a,sortSpillBit|archiveSpillBit
        ld (freeSpills),a
        ld a,b
scorpAssignNext
        inc a
        cp 8
        jr nz,scorpAssign
scorpStageZero
        xor a
        call scorpStage
        ret nc
        ld a,(memoryMask)
        cp mask128
        jp nz,noMemory
        ret

; Lend pages on the first write, after the confirmation and header checks.
; The host invalidates the indices and the cached drivers. Keep the sorter's
; code, the installer and the saved settings in place throughout file I/O.
acquireLoan
        ld a,(loanPage)
        inc a
        ret nz
        call checkBreak
        call stackCheck
        ld a,(archiveBank)
        or a
        jr z,requestLoan
        ld a,(inputChunk+1)
        cp high smallInputSize
        jp nz,noMemory
requestLoan
        ld hl,0
        ld a,plugin.ValTapeTail
        call plugin.Get
        jp c,noMemory
        ld a,h
        cp high plugin.TapeLoanAt
        jp nz,noMemory
        ld a,l
        ld (loanPage),a
        ld a,(archiveBank)
        or a
        ret z
        ld a,c
        or a
        jp z,noMemory
        ld (archiveCode),a
        ld hl,smallSpill
        ld (sortSpill),hl
        ret

scorpNeedStage
        call scorpStage
        jp c,noMemory
        ret

; A is the destination bank. Return it unchanged, CF if no full page is free.
scorpStage
        push af
        ld hl,stageLogical
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        inc a
        jr nz,scorpStageReady
        ld a,(scorpFreePage)
scorpFreeNext
        ld hl,scorpPageLimit
        cp (hl)
        jr nc,scorpStageFull
        ld l,a
        ld h,high scorpPageTable
        ld b,(hl)
        inc a
        ld (scorpFreePage),a
        ld a,(host)
        cp hostPent
        jr z,scorpPentStage
        ld a,b
        cp 8
        jr c,scorpSkipStage
        ld a,e
        cp 2
        jr nz,scorpAcceptStage
        ld a,(memoryMask)
        cp mask48
        jr nz,scorpAcceptStage
        ; When the stack lies in W3, the intermediate bank also needs a source.
        ld a,b
        and 7
        jr z,scorpAcceptStage
        cp 2
        jr z,scorpAcceptStage
        cp 5
        jr z,scorpAcceptStage
        jr scorpSkipStage
scorpPentStage
        ld a,b
        cp 8
        jr nc,scorpAcceptStage
        ld a,(memoryMask)
        cp mask48
        jr nz,scorpSkipStage
        ld a,b
        or a
        jr z,scorpSkipStage
        cp 2
        jr z,scorpSkipStage
        cp 5
        jr nz,scorpAcceptStage
scorpSkipStage
        ld a,(scorpFreePage)
        jr scorpFreeNext
scorpAcceptStage
        ld a,(scorpFreePage)
        dec a
        ld hl,stageLogical
        add hl,de
        ld (hl),a
        ld hl,stagePhysical
        add hl,de
        ld (hl),b
scorpStageReady
        pop af
        or a
        ret
scorpStageFull
        pop af
        scf
        ret

; The bytes below the saved stack must not reach the ROM.
stackCheck
        ld hl,(registers+regSP)
        ld a,h
        or l
        ret z
        ld de,#4020
        or a
        sbc hl,de
        ret nc
        ld hl,scorpStackText
        jp tell

; The registers and the interrupt state of the tail.
stackRegisters
        ld hl,(entryPC)
        ld (scorpTailPC),hl
        ld hl,(registers+regAF)
        ld (scorpTailAF),hl
        ld hl,(registers+regMain+4)
        ld (scorpTailBC),hl
        ld a,(registers+regIFF)
        or a
        jr z,stackDisabled
        ld a,#FB
stackDisabled
        ld (scorpTailEI),a
        ret

; B is twice the opcode fetches after LD R,A. Return the value for it.
stackRefresh
        ld a,(registers+regR)
        rlca
        sub b
        rrca
        ret

scorpPrepare
        call stackCheck
        ld hl,(registers+regSP)
        ld a,(returnOp)
        cp #C9
        jr nz,scorpTailAddress
        call stackPC
        inc de
        ex de,hl
scorpTailAddress
        ld a,(stackTailLength)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld (scorpTailStart),hl
        ld (scorpMoverImage+scorpPreOut-scorpMover),hl
        ld (scorpMoverImage+scorpFinalJump-scorpMover),hl
        ld a,(stackTailLength)
        sub scorpTailEnd-scorpTailData
        ld e,a
        ld d,0
        add hl,de
        ld (scorpMoverImage+scorpFinalStack-scorpMover),hl
        call stackRegisters
        ld a,(paging)
        ld (scorpTailPaging),a
        ld a,(registers+regIM)
        ld hl,imCodes
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        ld (scorpMoverImage+scorpMoverIM-scorpMover),a
        ld a,(stackRefreshAdjust)
        ld b,a
        call stackRefresh
        ld (scorpMoverImage+scorpRefresh-scorpMover),a
        ld a,(registers+regI)
        ld (scorpMoverImage+scorpMoverI-scorpMover),a
        ld a,(registers+regBorder)
        ld (scorpMoverImage+scorpMoverBorder-scorpMover),a
        ld hl,registers
        ld de,scorpMoverImage+scorpMoverRegs-scorpMover
        ld bc,registerSize
        ldir

        ld hl,(scorpTailStart)
        ld de,scorpMoveAt
        inc hl                  ;the two bytes fetched in the upper mapping
        ld a,h
        cp high scorpMoveAt
        jr nz,scorpMovePlace
        ld de,scorpMoveAlt
scorpMovePlace
        ld (scorpMoverAt),de
        ld hl,scorpMoverRegs-scorpMover
        add hl,de
        inc hl                  ;skip I
        ld (scorpMoverImage+scorpMoverStack-scorpMover),hl
        ld hl,(scorpMoverAt)
        ld de,-scorpWindow
        add hl,de
        ld (scorpMoverImage+scorpFirstCount-scorpMover),hl
        ld hl,(scorpMoverAt)
        ld de,scorpMoverSize
        add hl,de
        ld (scorpMoverImage+scorpLastFrom-scorpMover),hl
        res 6,h
        ld (scorpMoverImage+scorpLastTo-scorpMover),hl
        ld hl,0
        ld de,(scorpMoverImage+scorpLastFrom-scorpMover)
        or a
        sbc hl,de
        ld (scorpMoverImage+scorpLastCount-scorpMover),hl

        ld de,(scorpTailStart)
        inc de
        inc de
        ld a,(host)
        cp hostPent
        jr z,scorpFinalPart
        ld a,(stagePhysical+2)
        and 7
        ld (scorpTailBank),a
        ld hl,scorpTail
        ld b,scorpTailFinal-scorpTail
        call scorpTailPart
scorpFinalPart
        ld hl,scorpTailFinal
        ld a,(paging)
        and 7
        ld (scorpTailBank),a
        ld b,scorpTailEnd-scorpTailFinal
scorpTailPart
        ld a,(hl)
        push bc
        push hl
        push de
        push af
        call scorpTailAddressIn
        pop af
        ld (de),a
        pop de
        pop hl
        pop bc
        inc hl
        inc de
        djnz scorpTailPart
        ret

; Read the 48K SNA's PC. DE points at its high byte on return.
stackPC
        ld de,(registers+regSP)
        call scorpStackByte
        ld c,a
        inc de
        call scorpStackByte
        ld h,a
        ld l,c
        ld (entryPC),hl
        ret

; Read an SNA 48K PC byte before modifying any bank. Preserve BC and DE.
scorpStackByte
        push bc
        push de
        xor a
        ld (scorpTailBank),a
        call scorpTailAddressIn
        ld a,(de)
        pop de
        pop bc
        ret

; DE is the virtual address. Map its staging bank, or return the spill address.
scorpTailAddressIn
        ld a,d
        cp #80
        ld a,5
        jr c,scorpTailBankKnown
        ld a,d
        cp #C0
        ld a,2
        jr c,scorpTailBankKnown
        ld a,(scorpTailBank)
scorpTailBankKnown
        set 7,d
        set 6,d
        or a
        jr z,scorpTailSort
        ld hl,archiveBank
        cp (hl)
        jp nz,selectBank
        ld hl,archiveDataAt-scorpWindow
        add hl,de
        jr c,scorpTailArchiveSpill
        ld a,h
        cp high archiveDataEnd
        jr nc,scorpTailArchiveSpill
        ex de,hl
        jp archiveIn
scorpTailArchiveSpill
        ld hl,archiveSpill-scorpWindow-archiveSize
        jr scorpTailSpillAt
scorpTailSort
        ld a,(loanPage)
        inc a
        jr z,scorpTailPageZero
        ld a,d
        cp high plugin.TapeLoanAt
        jr nc,scorpTailSpill
        ld a,(loanPage)
        jp plugin.PageIn
scorpTailSpill
        ld hl,(sortSpill)
        ld bc,-plugin.TapeLoanAt
        add hl,bc
scorpTailSpillAt
        add hl,de
        ex de,hl
        ret
scorpTailPageZero
        xor a
        jp selectBank

scorpLeave
        di
        call scorpAY
        xor a
scorpCopyNext
        ld (scorpDestination),a
        cp 2
        jr z,scorpCopySkip
        cp 5
        jr z,scorpCopySkip
        ld hl,scorpHomeBank
        cp (hl)
        jr z,scorpCopySkip
        ld e,a
        ld d,0
        ld hl,stageLogical
        add hl,de
        ld a,(hl)
        inc a
        jr nz,scorpCopyFull
        ld a,(scorpDestination)
        or a
        jr nz,scorpCopyBorrowedArchive
        call scorpCopySplit
        jr scorpCopySkip
scorpCopyBorrowedArchive
        ld hl,archiveBank
        cp (hl)
        jr nz,scorpCopySkip
        call scorpCopyArchive
        jr scorpCopySkip
scorpCopyFull
        dec a
        ld (scorpSource),a
        ld hl,scorpWindow
        ld bc,scorpHalf
        call scorpCopyHalf
        ld hl,scorpWindow+scorpHalf
        ld bc,scorpHalf
        call scorpCopyHalf
scorpCopySkip
        ld a,(scorpDestination)
        inc a
        cp 8
        jr nz,scorpCopyNext

        ld a,(stageLogical+5)
        call plugin.PageIn
        ld hl,scorpWindow
        ld de,#4000
        ld bc,#1B00
        ldir
        ld de,inputBuffer
        ld bc,#100
        ldir
        ld de,#5C00
        ld bc,#2400
        ldir
        ld a,(stageLogical+2)
        call plugin.PageIn      ;no pager calls after the screen's printer buffer is restored
        ld hl,inputBuffer
        ld de,#5B00
        ld bc,#100
        ldir
        ld hl,(scorpMoverAt)
        ld d,h
        ld e,l
        res 6,d
        ld bc,scorpMoverSize
        ldir                    ;the copy that belongs underneath the temporary mover
        ld hl,scorpMoverImage
        ld de,(scorpMoverAt)
        push de
        ld bc,scorpMoverSize
        ldir
        ret

scorpCopySplit
        ld a,(loanPage)
        ld (scorpSource),a
        ld hl,scorpWindow
        ld bc,scorpHalf
        call scorpCopyHalf
        ld hl,scorpWindow+scorpHalf
        ld bc,loanSize-scorpHalf
        call scorpCopyHalf
        ld hl,(sortSpill)
        ld de,plugin.TapeLoanAt
        ld bc,spillSize
        ldir
        ret

scorpCopyArchive
        ld a,archiveOutput
        ld (scorpSource),a
        ld hl,scorpWindow-archiveDataAt
        ld (scorpCopyBias),hl
        ld hl,archiveDataAt
        ld bc,scorpHalf
        call scorpCopyHalf
        ld hl,archiveDataAt+scorpHalf
        ld bc,archiveSize-scorpHalf
        call scorpCopyHalf
        ld hl,0
        ld (scorpCopyBias),hl
        ld hl,archiveSpill
        ld de,scorpWindow+archiveSize
        ld bc,archiveSpillSize
        ldir
        ret

; Bounce through the upper half of the screen bank. The paging driver stays
; callable in #5B00..#5BFF until banks 5 and 2 are the only ones left.
scorpCopyHalf
        push hl
        push bc
        ld a,(scorpSource)
        call mapOutputPage
        pop bc
        pop hl
        push bc
        push hl
        ld de,scorpBounce
        ldir
        ld a,(scorpDestination)
        call plugin.BankIn
        pop de
        pop bc
scorpCopyBias equ $+1
        ld hl,0
        add hl,de
        ex de,hl
        ld hl,scorpBounce
        ldir
        ret

scorpAY
        ld a,(ayPresent)
        or a
        ret z
        ld hl,ayRegisters
        xor a
scorpAYNext
        ld bc,#FFFD
        out (c),a
        ld b,#C0
        outi
        inc a
        cp 16
        jr nz,scorpAYNext
        ld bc,#FFFD
        ld a,(aySelect)
        out (c),a
        ret

scorpTail                      ;OUT (C),A to #1FFD is installed by the mover
        ld b,#7F
scorpTailPaging equ $+1
        ld a,0
        out (c),a
scorpTailFinal
        pop bc
        pop af
scorpTailEI
        nop
        ret
scorpTailData
scorpTailBC     dw 0
scorpTailAF     dw 0
scorpTailPC     dw 0
scorpTailEnd
scorpTailSize   equ 2+scorpTailEnd-scorpTail
pentTailSize    equ 2+scorpTailEnd-scorpTailFinal
        assert scorpTailSize == 18 && pentTailSize == 12

stackTailLength db scorpTailSize
stackRefreshAdjust db 14*2

scorpStackText  db "Snapshot stack must reach #4020.",0
scorpPageLimit  db 0
scorpFreePage   db 1
scorpHomeBank   db #FF
scorpTailBank   db 0
scorpTailStart  dw 0
scorpMoverAt    dw 0
scorpSource     db 0
scorpDestination db 0

scorpMoverImage equ $
        disp scorpMoveAt
scorpMover
        ld hl,scorpWindow
        ld de,scorpFixed
scorpFirstCount equ $+1
        ld bc,0
        ldir
scorpLastFrom equ $+1
        ld hl,0
scorpLastTo equ $+1
        ld de,0
scorpLastCount equ $+1
        ld bc,0
        ldir
scorpPreOut equ $+1
        ld hl,0
        ld (hl),#ED
        inc hl
        ld (hl),#79
scorpMoverStack equ $+1
        ld sp,0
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
scorpMoverI equ $+1
        ld a,0
        ld i,a
        db #ED
scorpMoverIM
        db #46
scorpMoverBorder equ $+1
        ld a,0
        out (#FE),a
scorpRefresh equ $+1
        ld a,0
        ld r,a
stackPort equ $+1
        ld bc,scorpExtended
stackPageValue equ $+1
        ld a,0
scorpFinalStack equ $+1
        ld sp,0
scorpFinalJump equ $+1
        jp 0
scorpMoverRegs  ds registerSize,0
scorpMoverSize  equ $-scorpMover
        assert scorpMoverSize < #100
        ent
