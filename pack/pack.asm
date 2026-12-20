; SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE and ../unzx0/LICENSE)
        device ZXSPECTRUM128
        include "../plugin.asm"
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
        pluginHeader pk.Size,plugin.KindConvert,plugin.FlagTurbo,plugin.MachineDirectPaging,0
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
Start
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        ld (workingPages),a
        cp 2
        ld hl,memoryText
        jp c,failedText
        ld a,0
        jr z,ringReady
        ld a,2                  ;keep the first 16K on page 0 as the initial staging block
ringReady
        ld (ringPage),a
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
        jp nameOutput
created
        call savefile.StopHint
        ld a,(ringPage)
        ld h,1
        ld l,a
        ld (zx0.PackPorts),hl
        ld hl,#FFFF
        ld (zx0.PackSpace),hl
        ld hl,(length)
        call zx0.Pack
        jr nc,publish
        ld hl,tooLongText
        cp zx0.PackNoSpace
        jr z,failedText
        cp zx0.PackStopped
        jr nz,failed
stopped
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
        call plugin.Call
        jr c,failed
        xor a
        jp plugin.Exit
badTarget
        ld hl,badOutput
        jr failedText

invalidFile
        ex de,hl
failedText
        ld a,plugin.ValError
        call plugin.Put
failed
        ld a,plugin.ReasonError
        jp plugin.Exit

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
        call plugin.Call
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
        call plugin.Call
        restoreWork
        pop bc
        jp c,transportFailed
        di
        ret
transportFailed
        ld e,zx0.PackFailed
        jp zx0.PackAbort

length          dw 0
nextSector      dw 0
memoryText      db "Not enough memory: needs 256K or esxDOS.",0
tooLongText     db "Too long.",0
packedText      db "A .ZX0 file: not packed again.",0
        endmodule

        module zx0
PackRead        equ pk.Read
PackWrite       equ pk.Write
        endmodule
        include "../unzx0/pack.asm"
        module pk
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
        xor a
        call savefile.Target
        jp c,badTarget
        push af
        cp plugin.PanelFolder
        jr nz,defaultReady
        ld hl,"Z"|"X"<<8
        ld (name+9),hl
        ld a,"0"
        ld (name+11),a
defaultReady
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
badOutput       db "Not into an SCL or a tape.",0
        endmodule
        include "../common/save-file.asm"
        module pk
        ds zx0.ScratchEnd-$
ReadBuffer
        assert zx0.PackReadSectors*256 <= ReadSize
        ; Empty input is rejected before any read uses this buffer.
emptyText       db "Empty file.",0
        ds ReadSize-($-ReadBuffer)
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
        call plugin.Call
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
        ldir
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
        call plugin.Call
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

; Use the tail of the output buffer for a larger read while it is free.
ReadAhead       equ 16
ReadStart       equ BufferAt+(zx0.OutSectors-ReadAhead)*256
readPlace
        ld a,(zx0.BufferedSectors)
        cp zx0.OutSectors-ReadAhead+1
        ld bc,ReadSize
        ld d,high ReadBuffer
        jr nc,readPlaceSet
        ld bc,ReadAhead*256
        ld d,high ReadStart
readPlaceSet
        ld a,d
        ld (readPage),a
        ret

; On reaching the borrowed tail, forget any input that the stream now replaces.
CheckReadCache
        or a
        jr nz,checkReadOverlap
        ld (prefixKept),a
        ret
checkReadOverlap
        cp zx0.OutSectors-ReadAhead
        ret nz
        ld a,(readPage)
        cp high ReadStart
        jr nz,readCacheKept
        xor a
        ld (readSectors),a
readCacheKept
        ld a,zx0.OutSectors-ReadAhead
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
        ld bc,(ProgressTotal)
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
        jr c,rightDot
        ld (hl),%01110000       ;start the left dot at the second pixel, clear of the scroll box
        inc h
        ld (hl),%01100000
        inc h
        ld (hl),%01010000
        jr dotDone

rightDot
        ld (hl),%01110111       ;and one on the right
        inc h
        ld (hl),%01100110
        inc h
        ld (hl),%01010101
dotDone
        pop de
        inc e
        djnz dot
        pop af
        ret
ProgressTotal
        dw 0
        endmodule

        packSearchTail

        module pk
        align #100
Nodes
        ds 8*256                 ;one byte per parse node in each field
        endmodule
        packWorkTail
        module pk
Stack
        ds Nodes+8*256+#180-$
Size            equ $-plugin.At
        assert Size < #3E00     ;FnCreate keeps the writer's state beyond the swapped image
        assert zx0.PackHeld+256 <= #A300
        savebin "PACK",plugin.At,Size
        endmodule
