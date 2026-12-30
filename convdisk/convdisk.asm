; SPDX-License-Identifier: MIT (see LICENSE)
        device ZXSPECTRUM128
        include "../plugin.asm"
        module convdisk
        org plugin.At
        pluginHeader fileSize,plugin.KindConvert,plugin.FlagTurbo,0,0,0

window          equ #C000
trackSectors    equ 16
trackBytes      equ trackSectors*256
firstDataSectors equ 64-trackSectors
diskSectors     equ 160*trackSectors
catalogueBytes  equ 9*256
savedCatalogue  equ #10000-catalogueBytes
sclEsxSectors   equ 94          ;23.5 KiB between updates during the firmware write
sclStickSectors equ 144         ;36 KiB, so a read and write fit between counter updates
tailWriteSectors equ 64
tailExtendSectors equ 1008
tailStickSectors equ 5*127*2    ;five complete host batches of 127 blocks
info            equ window+#800
freeAt          equ info+#E1
diskType        equ info+#E3
fileCount       equ info+#E4
freeCount       equ info+#E5
dosId           equ info+#E7
diskName        equ info+#F5

Start
        ld hl,panels
        ld bc,plugin.PanelsSize
        ld a,plugin.ValPanels
        call plugin.Get
        jp c,failed
        ld a,(panels+plugin.PanelsMode)
        or a
        jp nz,wrongSource
        ld a,(panels+plugin.PanelsMedium)
        or a
        jp z,fromDisk
        cp plugin.PanelFolder
        jp nz,wrongSource
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "S"
        jr nz,checkTrd
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jp nz,wrongSource
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "L"
        jp z,fromScl
        jp wrongSource
checkTrd
        cp "T"
        jp nz,wrongSource
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "R"
        jp nz,wrongSource
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "D"
        jp nz,wrongSource
        jp toDisk

fromDisk
        ld a,(panels+plugin.PanelsCan)
        bit 7,a
        assert plugin.PanelSinglePlace == 1<<7
        jr z,diskFolder
        and plugin.PanelCanCard
        jp nz,needCardFolder
        jp needFolder
diskFolder
        ld a,(panels+plugin.PanelsOtherMedium)
        cp plugin.PanelFolder
        jp nz,needFolder
        ld a,plugin.ValPages
        call plugin.Get
        dec l
        ld a,l
        ld (cataloguePage),a
        call readCatalogue
        jp c,rawFailed
        call geometry
        jp c,geometryFailed
        ld a,(panels+plugin.PanelsLetter)
        call ramSize
        ld (imageEnd),hl
        ld hl,window
        ld de,savedCatalogue
        ld bc,catalogueBytes
        ldir
        ld hl,diskName
        ld de,outputName
        ld bc,8
        ldir
        ld hl,outputName
        ld a,(hl)
        cp " "+1
        jr nc,askDiskName
        ld (hl),"D"
        inc hl
        ld (hl),"I"
        inc hl
        ld (hl),"S"
        inc hl
        ld (hl),"K"
askDiskName
        ld hl,output
        ld de,namePrompt
        ld a,plugin.PanelFolder
        call savefile.OpenAt
        jp c,failed
        call beginProgress
        call chooseDiskBatch
        ; Keep the snapshot above the transfer ranges in the last work page.
        ld a,(cataloguePage)
        cp 3
        jr nc,diskToFile
        rrca
        rrca
        add a,64-trackSectors
        ld hl,diskBatch
        cp (hl)
        jr nc,diskToFile
        ld (hl),a
diskToFile
        call stopped
        jp z,cancelDraft
        ld a,(diskBatch)
        call blocks
        jr z,verifyCatalogue
        ld hl,(sectorAt)
        ld bc,(blockBytes)
        ld e,0
        call readDisk
        jp c,draftError
        ld bc,(blockBytes)
        call appendBc
        jp c,draftError
        call advance
        jr diskToFile

verifyCatalogue
        ; Retry and Ignore can return success after the source disk was changed.
        call readCatalogue
        jp c,draftError
        ld hl,window
        ld de,savedCatalogue
        ld bc,catalogueBytes
compareCatalogue
        ld a,(de)
        cpi
        jr nz,diskChanged
        inc de
        jp pe,compareCatalogue
        jp publish
diskChanged
        call discardDraft
        ld hl,msgChanged
        jp showError

readCatalogue
        ld a,(cataloguePage)
        ld l,a
        call selectPage
        ld hl,window
        ld bc,catalogueBytes
        call clearSectors
        ld hl,0
        ld bc,catalogueBytes
        ld a,(cataloguePage)
        ld d,a
        ld e,0
        jp sectorCall

toDisk
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelSinglePlace
        jp nz,needTwoPanels
        ld a,(panels+plugin.PanelsOtherMedium)
        or a
        jp nz,needDrive
        ld hl,0
        ld bc,trackBytes
        ld e,plugin.SectorOther
        call readDisk
        jp c,rawFailed
        ld a,(dosId)
        cp #10
        jp nz,nonTrdos
        call geometry
        jp c,geometryFailed
        ld a,(panels+plugin.PanelsOtherLetter)
        call ramSize
        ld (diskEnd),hl
        ld hl,diskName
        ld de,targetName
        ld bc,8
        ldir
        ld de,targetCount
        ld a,(fileCount)
        call decimal

        ld a,(ix+plugin.BlockLength)
        or a
        jp nz,badTrd
        ld l,(ix+plugin.BlockLength+1)
        ld h,(ix+plugin.BlockLength+2)
        ld (imageEnd),hl
        ld de,trackSectors
        or a
        sbc hl,de
        jp c,badTrd
        ld hl,(diskEnd)
        ld de,(imageEnd)
        or a
        sbc hl,de
        jp c,tooLarge
        ld hl,0
        ld bc,trackBytes
        call readFile
        jp c,failed
        call geometry
        jp c,geometryFailed
        call imageCapacity
        ld de,(diskEnd)
        ex de,hl
        or a
        sbc hl,de
        jp c,tooLarge
        ld hl,(imageEnd)
        or a
        sbc hl,de
        jr nc,askOverwrite
        call checkCatalogue
        jp c,badTrd
askOverwrite
        ; The host's prompt makes the source card check its identity again after the wait.
        ld hl,overwrite
        ld bc,overwriteEnd-overwrite
        ld e,plugin.PromptYesNo
        ld a,plugin.FnPrompt
        call plugin.Call
        jp c,failed
        ld a,l
        cp 13
        jr z,overwriteAccepted
        and #DF
        cp "Y"
        ret nz
overwriteAccepted
        call beginProgress
        call chooseDiskBatch
        ld hl,trackSectors
        ld (sectorAt),hl
fileToDisk
        call stopped
        jr z,writeStopped
        ld a,(diskBatch)
        call blocks
        jr z,writeCatalogue
        ld hl,(sectorAt)
        ld bc,(blockBytes)
        call readFile
        jr c,writeFailed
        call writeBlock
        jr c,writeFailed
        call advance
        jr fileToDisk

writeCatalogue
        ld hl,0
        ld (sectorAt),hl
        ld bc,trackBytes
        ld (blockBytes),bc
        call readFile
        jr c,writeFailed
        call writeBlock
        jr c,writeFailed
        ret
writeFailed
        push af
        ld a,(writing)
        or a
        jr nz,writeInterrupted
        pop af
        jp failed
writeInterrupted
        pop af
        cp plugin.ErrCancelled
        jr z,writeStopped
        ; The same warning is needed if the medium failed after a write began.
writeStopped
        ld a,(writing)
        or a
        ret z
        ld hl,stoppedDisk
        ld b,stoppedDiskEnd-stoppedDisk
        call LineShow
        ld hl,#50C0
        ld d,8
clearDetail
        ld l,#C0
        ld b,32
detailByte
        ld (hl),0
        inc l
        djnz detailByte
        inc h
        dec d
        jr nz,clearDetail
        ld hl,#5AC0
        ld b,32
detailAttr
        ld (hl),7
        inc l
        djnz detailAttr
        ld hl,stoppedDetail
        ld b,stoppedDetailEnd-stoppedDetail
        ld de,22*256
        ld a,plugin.FnPrint
        call plugin.Call
        call AskKeysUp
        ld a,plugin.FnKey
        call plugin.Call
        call WaitPageIn
stopWait
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr z,stopWait
        call WaitPageOut
        ret

writeBlock
        ld a,1
        ld (writing),a
        ld hl,(sectorAt)
        ld bc,(blockBytes)
        ld de,plugin.SectorOther|plugin.SectorWrite
        call sectorCall
        ret c
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelCanTapePanel
        ret z
        ; Some virtual drives can acknowledge a write without storing it.
        ld hl,(sectorAt)
        ld bc,(blockBytes)
        ld de,#100|plugin.SectorOther
        ld a,plugin.FnSector
        call plugin.Call
        ret c
        ld hl,window
verifyPage
        push hl
        ld l,0
        call selectPage
        pop hl
        push hl
        ld de,verifyBuffer
        ld bc,256
        ldir
        pop hl
        push hl
        ld l,1
        call selectPage
        pop hl
        ld de,verifyBuffer
        ld b,0
verifyByte
        ld a,(de)
        cp (hl)
        ld a,plugin.ErrWrite
        scf
        ret nz
        inc hl
        inc de
        djnz verifyByte
        ld a,h
        sub high window
        ld hl,blockBytes+1
        cp (hl)
        jr z,verified
        add a,high window
        ld h,a
        ld l,0
        jr verifyPage
verified
        ld l,0
        call selectPage
        xor a
        ret

; A shortened image may omit unused sectors. Every live file must still
; have its entire extent in the image before we replace the target catalogue.
checkCatalogue
        ld hl,window
        ld b,128
checkEntry
        ld a,(hl)
        or a
        ret z
        cp 1
        jr z,checkNext
        push bc
        push hl
        ld de,13
        add hl,de
        ld c,(hl)
        ld b,0
        inc hl
        ld e,(hl)
        ld d,b
        inc hl
        ld a,c
        or a
        jr z,checkEnd
        ld l,(hl)
        ld h,b
        dup 4
        add hl,hl
        edup
        add hl,de
        add hl,bc
        ex de,hl
        ld hl,(imageEnd)
        or a
        sbc hl,de
        jr c,checkBad
checkEnd
        pop hl
        pop bc
checkNext
        ld de,16
        add hl,de
        djnz checkEntry
        or a
        ret
checkBad
        pop hl
        pop bc
        scf
        ret

fromScl
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelSinglePlace
        jr nz,sclFolder
        ld a,(panels+plugin.PanelsOtherMedium)
        cp plugin.PanelFolder
        jp nz,needFolder
sclFolder
        ld a,(ix+plugin.BlockLength+2)
        or (ix+plugin.BlockLength+1)
        jr nz,sclSignature
        ld a,(ix+plugin.BlockLength)
        cp 9
        jp c,badScl
sclSignature
        ld hl,window
        ld de,sclMagic
        ld b,8
sclSignByte
        ld a,(de)
        cp (hl)
        jp nz,badScl
        inc hl
        inc de
        djnz sclSignByte
        ld a,(hl)
        dec a
        cp 128
        jp nc,badScl
        inc a
        ld (members),a
        inc hl
        ld b,a
        ld de,sclEntries
        push ix
        ld ix,0
sclHeader
        push bc
        ld bc,14
        ldir
        dec hl
        ld c,(hl)
        inc hl
        add ix,bc
        pop bc
        djnz sclHeader
        push ix
        pop de
        pop ix
        ld (sclData),de
        ld bc,-window
        add hl,bc
        ld (sclOffset),hl
        push hl
        ld a,h
        and 1
        ld h,a
        ld (sclSkip),hl
        pop hl
        ld c,h
        ld b,0
        ex de,hl
        add hl,bc
        ld a,(ix+plugin.BlockLength)
        cp e
        ld e,(ix+plugin.BlockLength+1)
        ld d,(ix+plugin.BlockLength+2)
        ex de,hl
        sbc hl,de
        jp c,badScl
        ld hl,diskSectors-trackSectors
        ld de,(sclData)
        or a
        sbc hl,de
        jp c,badScl
        ld (sclFree),hl
        ex de,hl
        ld bc,trackSectors
        add hl,bc
        ld (imageEnd),hl

        push ix
        pop hl
        ld de,outputName
        ld bc,8
        ldir
        ld hl,output
        call savefile.FatNameAt
        ld hl,output
        ld a,plugin.FnCreate
        call plugin.Call
        jp c,failed
        call beginProgress
        ld hl,trackSectors
        ld a,(panels+plugin.PanelsLetter)
        cp "G"
        jr z,sclStick
        cp "S"
        jr nz,sclTrack
        ld a,(ix+plugin.BlockEsx)
        or a
        jr nz,sclTrack
        ; A single native card folder is checked by creation and publication of its draft.
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelSinglePlace
        jr nz,sclPrefetched
        jr sclTrack
sclStick
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelSinglePlace
        jr nz,sclPrefetched
        ld a,(panels+plugin.PanelsOtherLetter)
        cp "G"
        jr nz,sclTrack
; Opening and publishing the draft on this volume checks the source volume too.
sclPrefetched
        call stopped
        jp z,cancelDraft
        call shiftFirstData
        ld a,(firstSectors)
        add a,trackSectors
        ld l,a
        ld h,0
sclTrack
        push hl
        call makeTrack
        pop hl
        ld (sectorAt),hl
        ld b,l
        ld c,0
        call appendBc
        jp c,draftError
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp 4
        jr c,sclPages
        ld a,252               ;leave room for the shifted read within BC
        jr sclCapacity
sclPages
        rrca
        rrca
        sub 2
sclCapacity
        ld b,a
        ld a,(ix+plugin.BlockEsx)
        dec a
        jr nz,sclGotekSize
        ld a,b
        cp 190                 ;keep two writes per read when three pages are available
        jr nz,sclSlowSize
        ld b,2*sclEsxSectors
        jr sclSlowSize
sclGotekSize
        ld a,(panels+plugin.PanelsLetter)
        cp "G"
        jr z,sclStickSize
        ld a,(panels+plugin.PanelsCan)
        bit 7,a                 ;one panel keeps the draft on the active medium
        jr nz,sclStoreSize
        ld a,(panels+plugin.PanelsOtherLetter)
        cp "G"
        jr nz,sclStoreSize
sclStickSize
        ld a,b
        cp sclStickSectors
        jr c,sclSlowSize
        ld b,sclStickSectors
sclSlowSize
        ld hl,(sectorAt)
        ld de,(imageEnd)
        or a
        sbc hl,de
        jr nc,sclStoreSize     ;a complete prefetched SCL goes straight to its tail
        push bc
        ld de,0                ;show the catalogue and prefetched data already written
        call advanceBy
        pop bc
sclStoreSize
        ld a,b
        ld (sclBatch),a
sclCopy
        call stopped
        jp z,cancelDraft
        ld a,(sclBatch)
        call blocks
        jp z,sclGrow
        ld a,b
        ld (sclLeft),a
        ; Start reads on a FAT block and allow for the shifted SCL data.
        ld hl,(sectorAt)
        ld a,(sclOffset+1)
        and #FE
        ld e,a
        ld d,0
        add hl,de
        ld de,-trackSectors
        add hl,de
        inc b
        inc b
        inc b
        res 0,b
        ld de,0
        ld a,plugin.FnRead
        call plugin.Call
        jp c,draftError
        ld hl,(sclSkip)
        ld de,(blockBytes)
        add hl,de
        ex de,hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld a,plugin.ErrRead
        jp c,draftError
        ld hl,(sclSkip)
        ld (sclWriteAt),hl
; Keep the larger read. On esxDOS publish progress between smaller writes from the same pages.
sclWriteNext
        ld a,(sclLeft)
        ld b,a
        ld a,(ix+plugin.BlockEsx)
        dec a
        jr nz,sclWriteCount
        ld a,b
        cp sclEsxSectors+1
        jr c,sclWriteCount
        ld b,sclEsxSectors
sclWriteCount
        ld a,b
        ld (blockBytes+1),a
        ld c,0
        ld hl,(sclWriteAt)
        ld de,plugin.WriteOffset
        ld a,h
        rlca
        rlca
        and 3
        ld d,a
        ld a,h
        and #3F
        ld h,a
        ld a,plugin.FnWrite
        call plugin.Call
        jp c,draftError
        call advance
        ld hl,blockBytes+1
        ld a,(sclLeft)
        sub (hl)
        ld (sclLeft),a
        jp z,sclCopy
        call stopped
        jp z,cancelDraft
        ld hl,(sclWriteAt)
        ld de,sclEsxSectors*256
        add hl,de
        ld (sclWriteAt),hl
        jr sclWriteNext

sclGrow
        ld hl,diskSectors
        ld (imageEnd),hl
        ld hl,(sectorAt)
        bit 0,l
        jr z,sclTailTarget
        ld bc,256               ;whole blocks are extended from an even sector
        ld (blockBytes),bc
        call zeroAppend
        jp c,draftError
        call advance
sclTailTarget
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelSinglePlace
        ld a,(panels+plugin.PanelsLetter)
        jr nz,sclTailMedium
        ld a,(panels+plugin.PanelsOtherLetter)
sclTailMedium
        ld de,tailStickSectors
        cp "G"
        jr z,sclExtendStart
        ld de,tailExtendSectors
        ld a,(ix+plugin.BlockEsx)
        dec a
        jr nz,sclExtendStart
        ; esxDOS writes slowly: reuse one zero buffer for short appends, so the counter moves.
        ld l,0
        call selectPage
        ld hl,window
        ld bc,tailWriteSectors*256
        call clear
sclTailWrite
        call stopped
        jp z,cancelDraft
        ld a,tailWriteSectors
        call blocks
        jp z,publish
        call appendBc
        jp c,draftError
        call advance
        jr sclTailWrite
sclExtendStart
        ld (sclWriteAt),de      ;the data writes are finished; the tail uses this as its limit
sclExtend
        call stopped
        jp z,cancelDraft
        ld hl,(imageEnd)
        ld de,(sectorAt)
        or a
        sbc hl,de
        jp z,publish
        ld de,(sclWriteAt)
        sbc hl,de
        add hl,de
        jr c,sclExtendCount
        ex de,hl
sclExtendCount
        push hl
        srl h                   ;512-byte blocks
        rr l
        ld b,h
        ld c,l
        ld de,plugin.WriteExtend
        ld a,plugin.FnWrite
        call plugin.Call
        pop de
        jp c,draftError
        call advanceBy
        jr sclExtend

; The first work page already holds the start of the SCL. Leave room for the TRD catalogue and move the
; contiguous prefix backwards so one append writes both. Larger archives continue at sectorAt.
shiftFirstData
        ld hl,(sclData)
        ld de,firstDataSectors
        or a
        sbc hl,de
        jr nc,firstBounded
        add hl,de
        ex de,hl
firstBounded
        ld a,e
        ld (firstSectors),a
        or a
        ret z
        ld b,a
        ld c,0
        ld l,0
        call selectPage
        ld hl,(sclOffset)
        ld de,window-1
        add hl,de
        add hl,bc
        ex de,hl
        ld hl,window+trackBytes-1
        add hl,bc
        ex de,hl
        lddr
        ret
        assert 9+128*14+firstDataSectors*256 <= #4000

makeTrack
        ld l,0
        call selectPage
        ld hl,window
        ld bc,trackBytes
        call clear
        ld hl,sclEntries
        ld de,window
        ld bc,trackSectors
        ld a,(members)
makeEntry
        push af
        push bc
        ld bc,14
        ldir
        pop bc
        push hl
        ex de,hl
        call trdosPosition
        ld (hl),e
        inc hl
        ld (hl),d
        dec hl
        dec hl
        ld a,(hl)
        add a,c
        ld c,a
        jr nc,nextEntry
        inc b
nextEntry
        inc hl
        inc hl
        inc hl
        ex de,hl
        pop hl
        pop af
        dec a
        jr nz,makeEntry
        call trdosPosition
        ld (freeAt),de
        ld hl,(sclFree)
        ld (freeCount),hl
        ld a,#16
        ld (diskType),a
        ld a,#10
        ld (dosId),a
        ld a,(members)
        ld (fileCount),a
        ld hl,outputName
        ld de,diskName
        ld bc,8
        ldir
        ld hl,info+#EA
        ld b,9
password
        ld (hl)," "
        inc hl
        djnz password
        ret
trdosPosition
        ld a,c
        and 15
        ld e,a
        ld a,c
        and #F0
        or b
        rrca
        rrca
        rrca
        rrca
        ld d,a
        ret

geometry
        ld a,(dosId)
        cp #10
        ld a,0
        scf
        ret nz
        ld a,(diskType)
        ld hl,diskSectors
        cp #16
        ret z
        ld hl,diskSectors/2
        cp #17
        ret z
        scf
        ret

; A floppy type declares a standard capacity. A RAM disk can declare its
; actual track count through the first free sector and the free sector count.
imageCapacity
        ld a,(ramTracks)
        or a
        ret z
        push hl
        ld hl,(freeAt)
        ld a,l
        cp trackSectors
        jr nc,nominalCapacity
        ld l,h
        ld h,0
        dup 4
        add hl,hl
        edup
        or l
        ld l,a
        ld de,(freeCount)
        add hl,de
        jr c,capacityOverflow
        ld a,l
        or a
        jr nz,nominalCapacity
        ld a,h
        or a
        jr z,nominalCapacity
        pop de
        ret
capacityOverflow
        pop de
        ld hl,#FFFF
        ret
nominalCapacity
        pop hl
        ret

; The RAM disk's allocation defines its size independently of its catalogue.
ramSize
        sub "A"
        push af
        push hl
        ld hl,ramInfo
        ld bc,plugin.RamDiskSize
        ld a,plugin.ValRamDisk
        call plugin.Get
        pop hl
        pop bc
        ret c
        ld a,(ramInfo+plugin.RamDiskDrive)
        cp b
        ret nz
        ld a,(ramInfo+plugin.RamDiskTracks)
        or a
        ret z
        ld (ramTracks),a
        ld h,0
        ld l,a
        dup 4
        add hl,hl
        edup
        ret

chooseDiskBatch
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelCanTapePanel
        ld a,64
        jr nz,keepDiskBatch    ;verify virtual writes in a second page
        ld a,plugin.ValPages
        call plugin.Get
        ld a,64
        dec l
        jr z,keepDiskBatch
        add a,a
        dec l
        jr z,keepDiskBatch
        add a,64
        dec l
        jr z,keepDiskBatch
        ld a,240               ;fifteen whole tracks in four windows
keepDiskBatch
        ld (diskBatch),a
        ret

; Clear each requested range. A missing sector can leave it untouched.
readDisk
        push de
        push bc
        push hl
        ld d,0
clearPages
        ld l,d
        call selectPage
        ld hl,window
        ld a,b
        sub 64
        jr c,clearLastPage
        push af
        push de
        ld bc,#4000
        call clearSectors
        pop de
        pop af
        ld b,a
        ld c,0
        inc d
        or a
        jr nz,clearPages
        jr readCleared
clearLastPage
        call clearSectors
readCleared
        pop hl
        pop bc
        pop de
        ld d,0
sectorCall
        ld a,plugin.FnSector
        jp plugin.Call

; Fill B sectors downwards, starting at HL+BC. The whole 16K window
; uses 256 groups, counted as zero in B. Interrupts use the plugin stack.
clearSectors
        ld (clearStack),sp
        add hl,bc
        sla b
        sla b
        ld de,0
        di
        ld sp,hl
clearGroup
        dup 32
        push de
        edup
        djnz clearGroup
clearStack equ $+1
        ld sp,0
        ei
        ret

clear
        xor a
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        dec bc
; Copy a nonempty range forward, including overlap with DE below HL or the
; one-byte overlap used by clear.
copyBytes
        ld a,c
        and 15
        jr z,copyGroups
        push bc
        ld b,0
        ld c,a
        ldir
        pop bc
        ld a,c
        and #F0
        ld c,a
        or b
        ret z
copyGroups
        dup 16
        ldi
        edup
        jp pe,copyGroups
        ret
selectPage
        ld a,plugin.FnPage
        jp plugin.Call
readFile
        push bc
        ld de,0
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        ret c
        or a
        sbc hl,bc
        ret z
        ld a,plugin.ErrRead
        scf
        ret
appendBc
        ld de,0
        ld a,plugin.FnWrite
        jp plugin.Call
zeroAppend
        push bc
        ld l,0
        call selectPage
        ld hl,window
        call clear
        pop bc
        jr appendBc
publish
        ld e,0
        ld a,plugin.FnClose
        call plugin.Call
        ret nc
        jp failed
cancelDraft
        ld a,plugin.ErrCancelled
draftError
        push af
        call discardDraft
        pop af
        jp failed
discardDraft
        ld e,1
        ld a,plugin.FnClose
        jp plugin.Call
stopped
        ld a,plugin.FnKey
        call plugin.Call
        cp 7
        ret z
        cp plugin.KeyMouse|plugin.MouseRight
        ret

; Process up to a window. The count is returned in B and recorded in bytes.
blockSize
        ld a,64
blocks
        ld hl,(imageEnd)
        ld de,(sectorAt)
        or a
        sbc hl,de
        ld b,a
        ld a,h
        or a
        jr nz,blockReady
        ld a,l
        cp b
        jr nc,blockReady
        ld b,a
blockReady
        ld c,0
        ld (blockBytes),bc
        ld a,b
        or a
        ret
advance
        ld a,(blockBytes+1)
        ld e,a
        ld d,0
advanceBy
        ld hl,(sectorAt)
        add hl,de
        ld (sectorAt),hl
        srl h
        rr l
        srl h
        rr l
        ld de,kib
        call decimalWord
        ld a,LineGrey
        call LineColour
        ld hl,progress
        ld de,23*256
        ld b,progressEnd-progress
        ld a,plugin.FnPrint
        jp plugin.Call
beginProgress
        ld hl,0
        ld (sectorAt),hl
        ld hl,progress
        ld b,progressEnd-progress
        jp LineShow
decimal
        ld l,a
        ld h,0
decimalWord
        ld bc,100
        call digit
        ld c,10
        call digit
        ld a,l
        add a,"0"
        ld (de),a
        ret
digit
        ld a,"0"-1
        or a
digitNext
        inc a
        sbc hl,bc
        jr nc,digitNext
        add hl,bc
        ld (de),a
        inc de
        ret

geometryFailed
        ld hl,msgTrdos
        or a
        jr z,showError
        ld hl,msgGeometry
        jr showError
nonTrdos
        ld hl,msgTrdos
        jr showError
rawFailed
        cp plugin.ErrUnknown
        jr z,sectorUnavailable
        cp plugin.ErrNotAllowed
        jr nz,failed
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp 4                    ;128K gives a plugin at most three work pages
        jr c,memory128
sectorUnavailable
        ld hl,msgSector
        jr showError
memory128
        ld hl,msg128
        jr showError
wrongSource
        ld hl,msgSource
        jr showError
needFolder
        ld hl,msgFolder
        jr showError
needCardFolder
        ld hl,msgCardFolder
        jr showError
needTwoPanels
        ld hl,msgTwoPanels
        jr showError
needDrive
        ld hl,msgDrive
        jr showError
tooLarge
        ld hl,msgLarge
        jr showError
badTrd
        ld hl,msgTrd
        jr showError
badScl
        ld hl,msgScl
        jr showError
failed
        cp plugin.ErrCancelled
        ret z
        cp plugin.ErrNoMemory
        jr z,memory128
        ld hl,msgFull
        cp plugin.ErrFull
        jr z,showError
        ld hl,msgRead
        cp plugin.ErrRead
        jr z,showError
        ld hl,msgWrite
        cp plugin.ErrWrite
        jr z,showError
        ld a,plugin.ReasonError
        jp plugin.Exit
showError
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

        include "../common/ask.asm"
        include "../common/save-file.asm"

namePrompt      db "Save TRD: ",0
msg128          db "Not available on 128K.",0
msgSector       db "The disk service is unavailable.",0
msgSource       db "Choose an SCL, TRD or disk.",0
msgFolder       db "Open a folder in the other panel.",0
msgCardFolder   db "Press SS+S to open the other panel's folder.",0
msgTwoPanels    db "Press F to show both panels.",0
msgDrive        db "A TRD goes to a disk: open A-D in the other panel.",0
msgGeometry     db "Use a double-sided 40- or 80-track disk.",0
msgTrdos        db "Not a TR-DOS disk.",0
msgLarge        db "Image is larger than the disk.",0
msgChanged      db "Disk changed.",0
msgTrd          db "Invalid TRD image.",0
msgScl          db "Invalid SCL image.",0
msgFull         db "No space.",0
msgRead         db "Read error.",0
msgWrite        db "Write error.",0
stoppedDisk     db "Stopped. The disk is not complete."
stoppedDiskEnd
stoppedDetail   db "Old catalogue may describe changed data."
stoppedDetailEnd
overwrite       db "Write over "
targetName      ds 8
                db " ("
targetCount     ds 3
                db " files)"
overwriteEnd
progress        db "Converted: "
kib             db "000 KiB"
                ds 51-($-progress)," "
progressEnd
sclMagic        db "SINCLAIR"
output          db 0
outputName      db "DISK    "
                db "TRD"
                dw #8000
panels          ds plugin.PanelsSize
ramInfo         ds plugin.RamDiskSize
ramTracks       db 0
cataloguePage   db 0
diskEnd         dw 0
diskBatch       db 0
imageEnd        dw 0
sectorAt        dw 0
blockBytes      dw 0
sclOffset       dw 0
sclSkip         dw 0
sclFree         dw 0
sclData         dw 0
firstSectors    db 0
sclBatch        db 0
sclWriteAt      dw 0
sclLeft         db 0
members         db 0
writing         db 0
; Verification of an existing TRD and SCL conversion are separate operations.
verifyBuffer
sclEntries      ds 128*14
stack           ds 128
fileSize        equ $-plugin.At
        assert overwriteEnd-overwrite <= AskMost
        savebin "CONVDISK",plugin.At,fileSize
        endmodule
