; SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE and ../unzx0/LICENSE)
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/convert-target.asm"
        define GUARD_KEPT
        include "../common/page-guard.asm"
        define PACK_PLUGIN
        define PACK_CALLER

        module ports
Memory         equ #7FFD
ULA            equ #FE
RowAG          equ #FD
        endmodule
        module screen
Line19         equ #5060
Line20         equ #5080
PixelLine      equ #100
        endmodule

        org plugin.At
        pluginHeader pk.Size,plugin.KindConvert,plugin.FlagTurbo,plugin.MachineDirectPaging,0,0
        jp pk.Start

        ; Save the packer's alternate registers across QC's slow calls.
        macro keepWork
        exx
        push bc
        push de
        push hl
        exx
        exa
        push af
        exa
        endm
        macro restoreWork
        exa
        pop af
        exa
        exx
        pop hl
        pop de
        pop bc
        exx
        endm

        module pk
BufferAt        equ #9100
ReadSize        equ #800
ReadPoolSectors equ 26
tailFirstPage   equ 4                 ;page 3 is the output batch
packed
        jr nc,publish
        ld hl,tooLongText
        cp zx0.PackNoSpace
        jr z,failedText
        cp zx0.PackStopped
        jr nz,transportError
GuardFailed
        ld hl,GuardText
        jr failureShown
stopped
        call GuardAsked
        xor a
        jp plugin.Exit
publish
        call flushStagedOutput
        jp c,failed
        ld a,#FD
        in a,(#FE)
        rra
        jr nc,stopped           ;A while the last batch was written
        call input.BreakKey
        jr nz,stopped
        ld de,0
        ld a,plugin.FnClose
        call GuardAsked
        call plugin.Call
        jr nc,stopped
        jr failed
; The packer's work overwrites the code past PackHeld: a failure of it is told from here.
transportError                  ;A the host's error of the read or the write that failed
transportCode equ $+1
        ld a,0
failed
        cp plugin.ErrWrite
        jr nz,failedExit
        ld de,writeText
invalidFile
        ex de,hl
failedText
        call GuardAsked
failureShown
        ld a,plugin.ValError
        call plugin.Put
failedExit
        call GuardAsked
        ld a,plugin.ReasonError
        jp plugin.Exit

GuardPage       equ 8                   ;past the pages of the input read ahead
GuardPanels     equ savefile.Panels
GuardBuffer     equ zx0.ScratchEnd-512  ;a sector read again is copied there after the call
        guardCheckCode

; Select one of the two working pages while preserving the parse state.
Map
        push af
currentPage equ $+1
        cp #FF
        jr z,mapped
        ld (currentPage),a
        push hl
        push bc
        call plugin.PageIn
        pop bc
        pop hl
mapped
        pop af
        ret

; The resident switch is faster in the optimizer. Register the current page with
; FnPage before a slow call so that QC returns to it.
syncPage
        push hl
        ld a,(currentPage)
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

; Read ahead in groups of eight sectors. The optimizer often asks for an older
; literal sector that the previous load already fetched.
Read
        ld a,(ringPage)
        or a
        jp nz,readStagedOrPrefix
        push hl
        push bc
        ld hl,(readFrom)
        ex de,hl
        or a
        sbc hl,de
        jr c,readCacheMiss
        ld a,h
        or a
        jr nz,readCacheMiss
        ld a,(readSectors)
        sub l
        jr c,readCacheMiss
        cp b
        jr nc,readCacheCopy
readCacheMiss
        add hl,de
        ld (readFrom),hl
        keepWork
        call syncPage
        call readPlace
        ld a,plugin.FnRead
        call GuardCall
        restoreWork
        jp c,transportFailed
        ld a,c
        add a,255
        ld a,b
        adc a,0
        ld (readSectors),a
        pop bc
        cp b
        jp c,transportFailed
        push bc
        ld l,0
readCacheCopy
        ld a,l
readPage equ $+1
        add a,high ReadBuffer
        ld h,a
        ld l,0
        pop bc
        pop de
        ld c,0
        ldir
        di
        ret
readFrom        dw 0
readSectors     db 0


readStagedOrPrefix
        ld a,(prefixKept)
        or a
        jp z,readStaged
        ld a,d
        or e
        jp nz,readStaged
        ld a,b
        dec a
        jp nz,readStaged
        ex de,hl
        ld hl,BufferAt
        ld bc,256
        jp CopySectors

; PackWrite: a sector earlier than nextSector is a correction to a control byte already emitted.
Write
        ld a,(workingPages)
        cp 4
        jp nc,writeStaged
writeDirect
        push bc
        keepWork
        call syncPage
        ld a,h
        ld (writePage),a
        ex de,hl
        ld de,(nextSector)
        or a
        sbc hl,de
        add hl,de              ;Z still tells append
        ld c,0
        jr nz,writeCorrection
        push hl
        ld e,b
        ld d,0
        add hl,de
        ld (nextSector),hl
        pop hl
        ld a,(zx0.PackLast)
        or a
        jr z,writeCounted
        dec b
        ld c,a
writeCounted
        ld e,0
        jr callWrite
writeCorrection
        ld e,1
callWrite
writePage equ $+1
        ld d,0
        ld a,plugin.FnWrite
        call GuardCall
        restoreWork
        pop bc
        jp c,transportFailed
        di
        ret
transportFailed
        ld (transportCode),a
        ld e,zx0.PackFailed
        jp zx0.PackAbort

length          dw 0
nextSector      dw 0
tooLongText     db "Too long.",0
writeText       db "The disk failed.",0
        endmodule

        module zx0
PackRead        equ pk.Read
PackWrite       equ pk.Write
        endmodule
        include "../unzx0/pack.asm"
        module pk
readTail
        ld a,(tailLoaded)
        or a
        ret nz
        keepWork
        ld hl,64
        ld bc,(tailBytes)
        ld de,tailFirstPage<<8
        ld a,plugin.FnRead
        call GuardCall
        restoreWork
        jp c,transportFailed
        ld a,#FF
        ld (currentPage),a      ;the last destination page is selected
        ld (tailLoaded),a
        di
        ret
bulkSlot
        ld a,l
        rlca
        rlca
        or a
        jr z,bulkPage
        add a,tailFirstPage-1
bulkPage
        ld (stagedPage),a
        jp z,stagedCopy
        call readTail
        jp stagedCopy
tailBytes       dw 0
tailLoaded      db 0
        assert $ <= zx0.PackHeld
        assert BufferAt+zx0.OutSectors*256 <= #A300
        ; Startup runs before the sector with pending output bits can use this space.
        ds zx0.PackHeld-$
        endmodule
        packBoot
        module pk
; A single staging page loses its first block on the first refill. Before
; any output arrives, a pending sector can keep the start of that block.
PrimePrefix
        ld a,(workingPages)
        cp 5
        ret nc
        xor a
        call Map
        ld hl,#C000
        ld de,BufferAt
        ld bc,256
        call CopySectors
        ld a,1
        ld (prefixKept),a
        ret
        assert $ <= BufferAt
        ds BufferAt-$
        ; The draft is named before the packer uses the output scratch.
nameOutput
        push ix
        pop hl
        ld de,name+1
        ld bc,8
        ldir
        ld a,(ix+plugin.BlockExtension+2)
        cp " "
        ld a,(hl)
        jr z,typeReady
        cp "A"
        jr c,typeReady
        cp "Z"+1
        jr nc,typeReady
        or #20
typeReady
        cp " "
        jr nz,typeSet
        ld a,"C"
typeSet
        ld (name+11),a
        ld (name+13),a
        checkConvertTarget failedText
        push af
        cp plugin.PanelFolder
        jr nz,defaultReady
        ld hl,"Z"|"X"<<8
        ld (name+9),hl
        ld a,"0"
        ld (name+11),a
defaultReady
        call GuardStart
        pop af
        ld hl,name
        ld de,packPrompt
        call savefile.OpenAt
        jp nc,created
        cp plugin.ErrCancelled
        jp nz,failed
        xor a
        jp plugin.Exit
name            db 0,"        ","z_ ","_ "
packPrompt      db "Pack file: ",0
        convertTargetText
memoryText      db "Not enough memory.",0
packedText      db "A .ZX0 file: not packed again.",0
        endmodule
        include "../common/save-file.asm"
        module pk
; Use the prefetched page as the ring when the whole input fits there.
; Larger inputs keep that page intact and use page 2 for the ring.
setupInput
        ld a,(workingPages)
        cp 3
        ret c
        ld a,(zx0.PackLengthHigh)
        or a
        jr nz,useStaging
        ld de,#4001
        sbc hl,de
        ret c
        ; HL is the tail length minus one. Its last page determines
        ; how many consecutive banks the single read needs.
        ld a,h
        cp #40
        jr c,useStaging
        rlca
        rlca
        and 3
        add a,tailFirstPage+1
        ld b,a
        ld a,(workingPages)
        cp b
        jr c,useStaging
        inc hl
        ld (tailBytes),hl
useStaging
        ld a,2
        ld (ringPage),a
        ret

Start
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "Z"
        jr nz,ordinaryFile
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "X"
        jr nz,ordinaryFile
        ld a,(ix+plugin.BlockExtension+2)
        cp "0"
        ld hl,packedText
        jp z,failedText
ordinaryFile
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        cp #FF
        ld de,tooLongText
        jp z,invalidFile
        ld (zx0.PackLengthHigh),a
        or h
        or l
        ld de,emptyText
        jp z,invalidFile
        ld (length),hl
        push hl
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        ld (workingPages),a
        cp 2
        pop hl
        ld de,memoryText
        jp c,invalidFile
        call setupInput
        jp nameOutput
created
        call savefile.StopHint
        call GuardAsked
        call GuardKeep
        ld a,(ringPage)
        ld h,1
        ld l,a
        ld (zx0.PackPorts),hl
        ld hl,#FFFF
        ld (zx0.PackSpace),hl
        ld hl,(length)
        ld de,packed            ;Pack returns there: its output overwrites this code
        push de
        jp zx0.Pack
emptyText       db "Empty file.",0
        guardStartCode

        ds zx0.ScratchEnd-$
; With three or more pages the upper part of the pool stages the
; copy from the source page to the ring.
ReadBuffer      equ BufferAt+zx0.OutSectors*256
        assert ReadPoolSectors*256-zx0.OutSectors*256 == ReadSize
        assert zx0.PackReadSectors*256 <= ReadSize

; Retain the current 16K source block in page 0. Transfer the part needed
; through ReadBuffer, splitting at a source block boundary if necessary.
readStaged
        ld (stagedTo),hl
        ld (stagedSector),de
        ld a,b
        ld (stagedLeft),a
stagedNext
        ld hl,(stagedSector)
        ld a,l
        and #C0
        ld l,a
        ld a,(tailBytes+1)
        or a
        jp nz,bulkSlot
        ld a,(workingPages)
        cp 5
        ld a,0
        ld de,stagedBlock
        jr c,stagedSlot
        bit 6,l
        jr z,stagedSlot
        ld a,4                  ;keep the previous 16K while packing the next
        ld de,stagedBlockNext
stagedSlot
        ld (stagedPage),a
        ex de,hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        push hl
        ex de,hl
        or a
        sbc hl,bc
        pop de
        jr z,stagedCopy
        add hl,bc
        ex de,hl
        ld (hl),d
        dec hl
        ld (hl),e
        ex de,hl
        keepWork
        ld bc,#4000
        ld a,(stagedPage)
        ld d,a
        ld a,plugin.FnRead
        call GuardCall
        restoreWork
        jp c,transportFailed
        ld a,(stagedPage)
        ld (currentPage),a      ;FnRead left its destination selected
        di
stagedCopy
        ld a,(stagedPage)
        call Map
        ld hl,(stagedSector)
        ld a,l
        and #3F
        ld h,a
        ld a,64
        sub h
        ld b,a
        ld a,(stagedLeft)
        cp b
        jr nc,stagedPart
        ld b,a
stagedPart
        sub b
        ld (stagedLeft),a
        ld e,b
        ld d,0
        push hl
        ld hl,(stagedSector)
        add hl,de
        ld (stagedSector),hl
        pop hl
        set 7,h
        set 6,h
        ld l,0
        ld c,l
        ld de,ReadBuffer
        push bc
        call CopySectors
        ld a,(ringPage)
        call Map
        ld de,(stagedTo)
        ld hl,ReadBuffer
        pop bc
        call CopySectors
        ld (stagedTo),de
        ld a,(stagedLeft)
        or a
        jp nz,stagedNext
        ret

; Copy BC bytes (a whole number of sectors) from HL to DE.
CopySectors
        dup 16
        ldi
        edup
        jp pe,CopySectors
        ret

ringPage        db 0
stagedSector    dw 0
stagedBlock     dw 0
stagedBlockNext dw #FFFF
stagedPage      db 0
stagedTo        dw 0
stagedLeft      db 0

; Batch the packer's writes in page 3. A correction can then update a
; staged sector in RAM, or use the writer's ordinary rewrite after flush.
writeStaged
        push bc
        ld (stagedOutSource),hl
        ld (stagedOutSector),de
        ld hl,(nextSector)
        or a
        sbc hl,de
        jr nz,stagedCorrection
        ld a,b
        ld (stagedOutLeft),a
        ld c,b
        ld b,0
        ex de,hl
        add hl,bc
        ld (nextSector),hl
stagedWriteNext
        ld a,(stagedOutCount)
        ld c,a
        ld a,64
        sub c
        ld b,a
        ld a,(stagedOutLeft)
        cp b
        jr nc,stagedOutPart
        ld b,a
stagedOutPart
        sub b
        ld (stagedOutLeft),a
        ld a,b
        add a,c
        ld (stagedOutCount),a
        ld a,c
        add a,#C0
        ld d,a
        ld e,0
        ld a,3
        call Map
        ld hl,(stagedOutSource)
        ld c,0
        call CopySectors
        ld (stagedOutSource),hl
        ld a,(stagedOutCount)
        cp 64
        jr nz,stagedOutContinues
        call flushStagedOutput
        jp c,transportFailed
stagedOutContinues
        ld a,(stagedOutLeft)
        or a
        jr nz,stagedWriteNext
stagedWriteBack
        call restoreTables
        pop bc
        ret

stagedCorrection
        ld h,d
        ld l,e
        ld bc,(stagedOutWritten)
        or a
        sbc hl,bc
        jr c,stagedCorrectionDisk
        ld a,l
        add a,#C0
        ld d,a
        ld e,0
        ld hl,(stagedOutSource)
        ld a,3
        call Map
        ld bc,256
        ldir
        jr stagedWriteBack
stagedCorrectionDisk
        pop bc
        ld hl,(stagedOutSource)
        ld de,(stagedOutSector)
        jp writeDirect

flushStagedOutput
        ld a,(stagedOutCount)
        or a
        ret z
        keepWork
        ld b,a
        ld c,0
        call syncPage
        ld hl,(stagedOutWritten)
        ld a,(stagedOutLeft)
        or a
        jr nz,stagedWholeSectors
        ld a,(zx0.PackLast)
        or a
        jr z,stagedWholeSectors
        dec b
        ld c,a
stagedWholeSectors
        ld de,#0300
        ld a,plugin.FnWrite
        call GuardCall
        restoreWork
        ret c
        ld hl,(stagedOutWritten)
        ld a,(stagedOutCount)
        ld e,a
        ld d,0
        add hl,de
        ld (stagedOutWritten),hl
        xor a
        ld (stagedOutCount),a
        di
        ret

restoreTables
        ld a,1
        jp Map

; The output grows from the bottom. A refill takes the free sectors
; above it without changing the amount read into the ring at a time.
readPlace
        ld a,(zx0.BufferedSectors)
        ld b,a
        add a,high BufferAt
        ld d,a
        ld (readPage),a
        ld a,ReadPoolSectors
        sub b
        ld b,a
        ld c,0
        ret

; The next output sector can overwrite the first sector of the input
; cache. Keep the remaining sectors at their original addresses and the output-sector index in A.
CheckReadCache
        push af
        or a
        jr nz,checkReadOverlap
        ld (prefixKept),a
checkReadOverlap
        add a,high BufferAt
        ld hl,readPage
        cp (hl)
        jr nz,readCacheKept
        ld a,(readSectors)
        or a
        jr z,readCacheKept
        dec a
        ld (readSectors),a
        inc (hl)
        ld hl,(readFrom)
        inc hl
        ld (readFrom),hl
readCacheKept
        pop af
        ret

prefixKept      db 0
workingPages    db 0
stagedOutSource dw 0
stagedOutSector dw 0
stagedOutWritten dw 0
stagedOutCount  db 0
stagedOutLeft   db 0

        endmodule

        module input
BreakKey
        push bc
        push de
        push hl
        keepWork
        call pk.GuardAsked
        ld a,plugin.FnKey
        call plugin.Call
        restoreWork
        di
        pop hl
        pop de
        pop bc
        cp 7
        jr z,breakPressed
        xor a
        ret
breakPressed
        or a
        ret
        endmodule

        module panel
ProgressOf
        ld e,a
ProgressTotal equ $+1
        ld bc,0
        xor a
relative
        sbc hl,bc
        inc a
        jr nc,relative
        dec a
        cp 17
        jr c,bounded
        ld a,16
bounded
        ld c,a                  ;3 squares a 4 sixteenths, to the nearest
        add a,a
        add a,c
        add a,2
        rrca
        rrca
        and #1F
        cp e
        ret z
Dots
; Draw squares E through A-1 in the pixel rows at IX. Preserve AF.
        push af
        sub e
        ld b,a
        ld d,0
dot
        push de
        or a
        rr e
        push ix
        pop hl
        push af
        add hl,de
        pop af
        ld a,%01110000          ;the left dot from the second pixel, clear of the scroll box
        ld c,%00010000          ;a pixel row of it is the one above it less this
        jr nc,leftDot
        ld a,%01110111          ;the right one, the left kept
        ld c,%00010001
leftDot
        ld (hl),a
        inc h
        sub c
        ld (hl),a
        inc h
        sub c
        ld (hl),a
        pop de
        inc e
        djnz dot
        pop af
        ret
RowDots         equ 2*plugin.InfoCells
        assert RowDots == 16-16/4
        endmodule

        packSearchTail

        module pk
        align #100
Nodes
        ds 8*256                 ;one byte per parse node in each field
        endmodule
        packWorkTail
        module pk
        guardCopyCode
        guardData
Stack
        ds #E1
Size            equ $-plugin.At
        assert Size < #3E00     ;FnCreate keeps the writer's state beyond the swapped image
        assert zx0.PackHeld+256 <= #A300
        savebin "PACK",plugin.At,Size
        endmodule
