; SPDX-License-Identifier: MIT (see LICENSE)
;
; Read ahead into free 16K pages, grouping consecutive pages in one host call.
; When the retained archive takes a staging bank, use the unwritten spill
; buffers for read-ahead until they are needed for decoded data.
inputSize       equ #800
smallInputSize  equ #200
smallStagePages equ 6           ;five upper banks and the standard buffer
windowSize      equ #4000
noPage          equ #FF
archiveOutput   equ #FE
loanSize        equ plugin.TapeLoanAt-#C000
spillSize       equ windowSize-loanSize
; The cached QDRIVERS.SCL can be discarded. Leave the installer, sorter and
; other services below it, and QC's saved settings above it.
archiveDataAt   equ #D500
archiveDataEnd  equ #FE00
archiveSize     equ archiveDataEnd-archiveDataAt
archiveSpillSize equ windowSize-archiveSize
sortSpillBit    equ 1
archiveSpillBit equ 2

openInput
        ld a,(ix+plugin.BlockLength+2)
        cp 9
        jp nc,badSnapshot
        ; The high two bytes of the byte length, rounded up to 256.
        ld h,(ix+plugin.BlockLength+2)
        ld l,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength)
        or a
        jr z,lastBlockKnown
        inc hl
lastBlockKnown
        ld (inputBlocks),hl
        ld a,plugin.ValPages
        call plugin.Get
        jp c,noMemory
        ld a,l
        ld (pageCount),a
        cp smallStagePages
        call z,smallInput
        ld a,(pageCount)
        cp 3
        jr c,oneInputPage
        sub 3
        ld c,a
        ld hl,stageLogical
        ld b,8
checkInputPage
        ld a,(hl)
        cp noPage
        jr z,checkInputNext
        cp c
        jr nc,oneInputPage
checkInputNext
        inc hl
        djnz checkInputPage
        ld a,3
        ld (inputPages),a
        ld a,c
        jr firstInputPage
oneInputPage
        ld a,(pageCount)
        dec a
firstInputPage
        ld (inputPage),a
        jp refill

smallInput
        ld a,(host)
        cp hostScorp
        jr z,narrowInput
        cp hostPent
        ret nz
narrowInput
        ld hl,smallInputSize
        ld (inputChunk),hl
        ret

; End of the declared file, including the bytes already fetched.
inputEnd
        ld hl,(inputAt)
        ld de,(inputLimit)
        or a
        sbc hl,de
        ret nz
        ld hl,(inputBlock)
        ld de,(inputBlocks)
        or a
        sbc hl,de
        ret

; Exact-length input into DE, copying in spans within the current buffer.
copyInput
        push bc
        ld hl,(inputLimit)
        ld bc,(inputAt)
        or a
        sbc hl,bc
        pop bc
        jr z,copyRefill
        sbc hl,bc
        jr c,copyPart
        ld hl,(inputAt)
        call copySpan
        ld (inputAt),hl
        ret
copyPart
        add hl,bc
        push hl
        push bc
        ld b,h
        ld c,l
        ld hl,(inputAt)
        call copySpan
        ld (inputAt),hl
        pop bc
        pop hl
        ld a,c
        sub l
        ld c,a
        ld a,b
        sbc a,h
        ld b,a
copyRefill
        call refill
        jr copyInput

; BC is nonzero. Group the copies to avoid a taken repeat on each byte.
copySpan
        ld a,c
        and 15
        jr z,copyGroup
copyRemainder
        ldi
        ret po
        dec a
        jr nz,copyRemainder
copyGroup
        dup 16
        ldi
        edup
        jp pe,copyGroup
        ret

; Next input byte in A, preserving all other registers.
inputByte
        push hl
inputNext
        ld hl,(inputAt)
        ld a,(inputLimit)
        cp l
        jr nz,inputOne
        ld a,(inputLimit+1)
        cp h
        jr nz,inputBlockCheck
        call refill
        jr inputNext
inputBlockCheck
        ; A packed block can expand for a long time within a spill read.
        ld a,(bufferSpills)
        or a
        call nz,checkPackedBreak
inputOne
        ld a,(hl)
        inc hl
        ld (inputAt),hl
        pop hl
        ret

checkPackedBreak
        push bc
        push de
        push hl
        call checkLoanBreak
        pop hl
        pop de
        pop bc
        ret

refill
        push bc
        push de
        push hl
        ; A single-page window can feed its own output until the decoder
        ; moves past the unread source. inputBlock is already at that source.
        ld hl,(windowAt)
        or a
        sbc hl,de
        call c,dropOwnWindow
        call checkLoanBreak
        ld hl,(inputBlock)
        ld de,(inputBlocks)
        or a
        sbc hl,de
        jp nc,badSnapshot
        ld hl,(windowLeft)
        ld a,h
        or l
        jr nz,windowCopy
        ld a,(inputPage)
        cp noPage
        call z,findInputPage
        cp noPage
        jp z,readBuffer

windowRead
        ld (windowPage),a
        ld d,a
        ld hl,outputPage
        cp (hl)
        jr nz,windowReadSize
        ld a,noPage             ;this window can be filled only before output starts
        ld (inputPage),a
windowReadSize
        ld a,(inputPages)
        rrca
        rrca
        ld b,a
        ld c,0
        call readInput
        ld hl,#C000
        ld (windowAt),hl
        ld h,b
        ld l,c
windowCopy
        ld bc,(inputChunk)
        or a
        sbc hl,bc
        jr nc,windowSizeKnown
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
windowSizeKnown
        ld (windowLeft),hl
        ld a,(windowPage)
        push bc
        call plugin.PageIn
        ld hl,(windowAt)
        ld de,inputBuffer
        pop bc
        push bc
        call copySpan
        pop bc
        ld a,h
        or l
        jr nz,keepWindowAt
        ld h,high #C000
        ld a,(windowPage)
        inc a
        ld (windowPage),a
keepWindowAt
        ld (windowAt),hl
        ld hl,inputBuffer
bufferReady
        ld d,h
        add hl,bc
        ld (inputLimit),hl
        ld a,(inputAt)          ;byte offset when restarting a partial block
        ld h,d
        ld l,a
        ld (inputAt),hl
        ld hl,(inputBlock)
        ld a,c
        add a,#FF
        ld a,b
        adc a,0
        ld e,a
        ld d,0
        add hl,de
        ld (inputBlock),hl
        ld a,(outputPage)
        cp noPage
        call nz,mapOutputPage
        pop hl
        pop de
        pop bc
        ret

readBuffer
        ld d,high inputBuffer
        ld bc,(inputChunk)
        ld a,(freeSpills)
        or a
        jr z,readBufferAt
        cp archiveSpillBit
        ld b,high (smallInputSize+spillSize)
        jr c,readBufferAt
        ld b,high (smallInputSize+spillSize+archiveSpillSize)
        jr nz,readBufferAt
        ld d,high archiveSpill
        ld b,high archiveSpillSize
readBufferAt
        ld (bufferSpills),a
        push de
        call readInput
        pop hl
        ld l,0
        jr bufferReady

readInput
        ld hl,(inputBlock)
        ld a,plugin.FnRead
        call plugin.Call
        jp c,readError
        ld a,b
        or c
        jp z,readError
        ret

checkLoanBreak
        ld a,(loanPage)
        inc a
        ret z
checkBreak
        ld a,plugin.FnKey
        call plugin.Call
        cp 7                    ;Break or Edit
        jp z,cancel
        ret

; Once the read-ahead page becomes an output, choose another staged bank
; that has not been started. A borrowed prefix cannot hold a full window.
findInputPage
        ld a,(unwritten)
        ld c,a
        ld hl,stageLogical+7
        ld b,8
findInputNext
        sla c
        jr nc,findInputSkip
        ld a,(hl)
        cp noPage
        jr nz,findInputReady
findInputSkip
        dec hl
        djnz findInputNext
        ld a,noPage
findInputReady
        ld (inputPage),a
        ret

; Each decoded bank is one page. If a full bank was unavailable, stage it
; in the borrowed range and finish it in the plugin's own memory.
bankPart
        ld e,a
        ld d,0
        ld hl,bankMasks
        add hl,de
        ld a,(hl)
        cpl
        ld hl,unwritten
        and (hl)
        ld (hl),a
        ld a,e
        call stageValue
        cp noPage
        jr z,lentBank
        ld (outputPage),a
        ld hl,inputPage
        sub (hl)
        jr c,mapOutput
        ld hl,inputPages
        cp (hl)
        jr nc,mapOutput
        dec (hl)
        ld (hl),1
        jr nz,retireWindow
        ld hl,(windowLeft)
        ld a,h
        or l
        jr nz,retireInputPage
        ld a,(unwritten)
        ld hl,repeatCount
        or (hl)
        jr nz,retireInputPage
        ; On the last bank, reload the exhausted window before output begins.
        ; A repeat carried from the previous bank could write before any read.
        call rewindBuffer
        jr mapOutput
retireWindow
        call dropWindow         ;several pages may overlap output farther ahead
retireInputPage
        ld a,noPage
        ld (inputPage),a
mapOutput
        ld a,(outputPage)
        call plugin.PageIn
        ld de,#C000
        ld bc,windowSize
        ret

lentBank
        ld a,e
        push af
        call acquireLoan
        pop af
        or a
        jr nz,lentArchive
        ld a,(loanPage)
        ld (outputPage),a
        call plugin.PageIn
        ld de,#C000
        ld bc,loanSize
        ret
lentArchive
        ld a,archiveOutput
        ld (outputPage),a
        call archiveIn
        ld de,archiveDataAt
        ld bc,archiveSize
        ret

nextBankPart
        ld a,0
        adc a,0
        ld (literalSpill),a
        ld a,(outputPage)
        cp noPage
        scf
        ret z
        cp archiveOutput
        jr z,archivePart
        ld hl,loanPage
        cp (hl)
        jr z,sortPart
        call dropOwnWindow
        scf
        ret
sortPart
        ld de,(sortSpill)
        ld a,sortSpillBit
        call sealSpill
        ld bc,spillSize
        jr spillPart
archivePart
        ld de,archiveSpill
        ld a,archiveSpillBit
        call sealSpill
        ld bc,archiveSpillSize
spillPart
        ld a,noPage
        ld (outputPage),a
        or a
        ret

dropOwnWindow
        ld hl,windowPage
        ld a,(outputPage)
        cp (hl)
        ret nz
dropWindow
        ld hl,0
        ld (windowLeft),hl
        ret

; DE is the spill's output address. Forward literal copying can keep unread
; input at or above DE. Otherwise restart at the current block and byte.
sealSpill
        ld hl,freeSpills
        ld b,a
        cpl
        and (hl)
        ld (hl),a
        ld hl,bufferSpills
        ld a,b
        and (hl)
        ret z
        ld a,(literalSpill)
        or a
        jr z,discardSpill
        ld hl,(inputAt)
        sbc hl,de
        ret nc
discardSpill
        ld hl,bufferSpills
        ld (hl),0
        push de
        call rewindBuffer
        pop de
        ret
rewindBuffer
        ld hl,(inputAt)
        ld de,(inputLimit)
        push hl
        or a
        sbc hl,de
        pop hl
        ret z
        ld (inputLimit),hl
        ld a,e
        add a,#FF
        ld a,d
        adc a,0
        sub h                   ;round the buffer end up, the current block down
        ld e,a
        ld d,0
        ld hl,(inputBlock)
        sbc hl,de
        ld (inputBlock),hl
        ret

mapOutputPage
        cp archiveOutput
        jp nz,plugin.PageIn
; ValTapeTail's C is already encoded for QC's pager.
archiveIn
        push de
        ld a,(archiveCode)
        call plugin.BankIn
        pop de
        ret

bankMasks       db 1,2,4,8,16,32,64,128
unwritten       db 0
inputPage       db noPage
inputPages      db 1
pageCount       db 0
outputPage      db noPage
windowPage      db 0
windowAt        dw 0
windowLeft      dw 0
loanPage        db noPage
archiveBank     db 0
archiveCode     db 0
freeSpills      db 0
bufferSpills    db 0
literalSpill    db 0
sortSpill       dw spillBuffer
inputChunk      dw inputSize
inputBlock      dw 0
inputBlocks     dw 0
inputAt         dw 0
inputLimit      dw 0
