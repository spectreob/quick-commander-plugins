        device ZXSPECTRUM128
        include "../plugin.asm"
        org plugin.At
        pluginHeader fileSize,plugin.KindRun,plugin.FlagCovers,0,plugin.DeviceNoEsxdos,0

fileSize        equ stackTop-plugin.At
window          equ #C000
windowSize      equ #4000
sectorSize      equ 256
trackSectors    equ 16
diskSectors     equ 2560
trackSize       equ trackSectors*sectorSize
fullCopyLimit   equ 512          ;the largest used part for which we offer a full copy
copyWithoutHome equ 1
copyFullTrd     equ 2
dirSize         equ 9*sectorSize
sclHeader       equ window+trackSize
sclHeads        equ sclHeader+9
firstDataSectors equ (windowSize-trackSize)/sectorSize
firstReadSize   equ firstDataSectors*sectorSize
entrySize       equ 16
dirEntries      equ 128
infoSector      equ #800
infoFree        equ #8E1
infoType        equ #8E3
infoCount       equ #8E4
infoLeft        equ #8E5
infoId          equ #8E7
infoName        equ #8F5
sclEntrySize    equ 14
sclCardReadSize equ 4*512
pointKind       equ 13
pointText       equ 14
pointLong       equ 154
pointSize       equ 410
pointCopy       equ 2
pointBuffer     equ window+dirSize ;the unused part of track zero while looking up the pointer
sourceName      equ pointBuffer ;scratch before the input is opened
homeBackup      equ pointBuffer+pointSize
        assert homeBackup+141 <= window+trackSize

        ld hl,mountInput
        ld bc,plugin.MountLongSize
        ld a,plugin.ValMount
        call plugin.Get
        jp c,notMine
        ld a,(mountInput+plugin.MountAction)
        ld (mountResult),a
        cp plugin.MountReturn
        jp z,returnOnly
        call showMounting       ;the reads before a start from the stick's root take seconds
        call prepareSource
        call loadPointer
        jr c,beforeError
        call sameRoot
        jr z,selectOriginal
        call sourceClose
        jp c,cardError
        call returnCopy
        jp c,end
        call showMounting       ;the returned copy's question or name was there
        jr freshImage
beforeError
        cp plugin.ErrNotFound
        jp nz,cardError
freshImage
        ld a,(mountInput+plugin.MountFlags)
        cp plugin.MountOnStick
        jr nz,makeCopy
        ld a,(mountInput+plugin.MountPath+1)
        or a
        jr nz,makeCopy
selectOriginal
        call originalNames
        jp z,mounted
        cp plugin.GotekNoReply
        jp z,cantMount
        ld a,(sameCopy)
        or a
        jp nz,cantMount
        ld hl,mountInput+plugin.MountName
        call percent
        jp nz,cantMount

makeCopy
        ld a,(sourceHandle)
        inc a
        call z,prepareSource
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountScl
        call z,checkTrdTail
        call copyName
        ld hl,copying
        call showLine
        ld ix,draftPath
        ld b,plugin.FileNew
        call openGotek
        jr nc,draftOpened
        cp plugin.ErrExists
        jp z,exists
        jp outputError
draftOpened
        ld a,l
        ld (draftHandle),a
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp 4
        jr c,batchReady
        ld a,3                   ;three whole windows within the call's byte limit
batchReady
        rrca
        rrca
        ld (batchSectors),a
        call copyImage
        push af
        call draftClose
        jr c,closeFailed
        pop af
        jr c,draftFailed
        call sourceClose
        jr c,draftFailed
        call makePointer
        call putPointer
        jr c,outputError         ;the complete copy survives a failed pointer write
        ld a,1
        ld (draftReady),a
        ld hl,draftPath+1
        call choose
        jp z,mounted
        cp plugin.GotekRefused
        jr nz,notSelected
        call removeDraft
        call nc,removePointer
notSelected
        jp cantMount
closeFailed
        pop hl
        jr outputError           ;publication is uncertain
draftFailed
        push af
        call removeDraft
        pop af
        or a
        jr z,copyCancelled
        cp plugin.ErrCancelled
        jr nz,outputError
copyCancelled
        ld hl,breakText
        jr error
outputError
        cp plugin.ErrFull
        jr z,noSpace
cardError
        ld hl,cardText
        jr error
noSpace
        ld hl,spaceText
        jr error
exists
        ld hl,existsText
        jr error
invalidImage
        ld hl,invalidImageText
        jr error
cantMount
        ld hl,mountText
error
        push hl
        call sourceClose
        pop hl
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
end
        call sourceClose
        jp plugin.End
mounted
        call sourceClose
        jr c,cardError
        ld hl,mountResult
        ld a,plugin.ValMount
        call plugin.Put
        jr c,cardError
        ld a,plugin.ReasonImageMounted
        jp plugin.Exit

showMounting
        ld hl,mountInput+plugin.MountName
        ld de,mountingName
        call copyString
        dec de
        ld hl,mountingDots
        call copyString
        ld hl,mounting
        jp showLine

; The panel's short name is used for file I/O. The firmware can accept a long
; name or the short name with the original FAT case bits.
sourcePath
        ld hl,mountInput+plugin.MountPath
        ld de,sourceName
        call copyString
        dec de
        ld hl,mountInput+plugin.MountName
        jp copyString

originalNames
        ld hl,mountLong
        ld a,(hl)
        or a
        jr z,shortName
        push hl
longByte
        ld a,(hl)
        inc hl
        or a
        jr z,longAscii
        cp #7F
        jr c,longByte
        call shortName
        pop hl
        ret z
        cp plugin.GotekNoReply
        jr z,notChosen
        jr choose
longAscii
        pop hl
        jr choose
shortName
        ld hl,mountInput+plugin.MountName
        ld de,firmwareName
        ld a,(mountInput+plugin.MountCase)
        ld c,a
shortByte
        ld a,(hl)
        inc hl
        or a
        jr z,shortDone
        cp "."
        jr nz,shortCase
        srl c
        jr shortStore
shortCase
        bit 3,c
        jr z,shortStore
        cp "A"
        jr c,shortStore
        cp "Z"+1
        jr nc,shortStore
        or #20
shortStore
        ld (de),a
        inc de
        jr shortByte
shortDone
        ld (de),a
        ld hl,firmwareName
choose
        push hl
        call percent
        pop hl
        ld a,plugin.GotekRefused
        jr z,notChosen
        push hl
        call measure
        pop hl
        ld b,d
        ld c,e
        ld a,(draftReady)
        ld e,a
        ld a,plugin.FnGotekSelect
        call plugin.Call
        ld a,plugin.GotekNoReply
        jr c,notChosen
        ld a,l
notChosen
        or a
        ret
percent
        ld a,(hl)
        inc hl
        cp "%"
        ret z
        or a
        jr nz,percent
        inc a
        ret
copyName
        ld hl,mountInput+plugin.MountName
        ld de,draftPath+1
copyBase
        ld a,(hl)
        inc hl
        cp "%"
        jr nz,baseChar
        ld a,"_"
baseChar
        ld (de),a
        inc de
        cp "."
        jr nz,copyBase
        ld hl,trdSuffix
        call copyString
        ld hl,draftPath+1
        ld de,copyingName
        jp copyString

; Validate the input and keep its boot entry before asking about an older copy.
prepareSource
        call sourceOpen
        jp c,cardError
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountScl
        jr nz,readScl
        call readTrd
        jr sourceKnown
readScl
        call readArchive
sourceKnown
        jp c,cardError
        jp nz,invalidImage
        jp bootEntry

readTrd
        ld bc,dirSize
        call sourceReadWindow
        ret c
        ld a,high dirSize
        xor b
        or c
        ret nz
        assert low dirSize == 0
        ld a,(window+infoId)
        cp #10
        jr nz,badHeader
        ld a,(window+infoFree+1)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(window+infoFree)  ;past 15 on some disks: the sum tells the place
        ld e,a
        ld d,0
        add hl,de
        ld (usedSectors),hl
        ld de,-trackSectors
        add hl,de
        jr nc,badHeader
        ld de,trackSectors-diskSectors-1
        add hl,de
        jr c,badHeader
        xor a
        ret
badHeader
        or 1
        ret

readArchive
        ld ix,sclHeader
        ld bc,firstReadSize
        ld a,(mountInput+plugin.MountFlags)
        rrca
        assert plugin.MountOnStick == 1
        jr c,archiveReadSize
        ld b,high sclCardReadSize ;the catalogue fits in four FAT blocks
archiveReadSize
        call sourceRead
        ret c
        ld hl,8
        sbc hl,bc
        jr nc,badHeader
        ld (sclReadBytes),bc
        ld hl,sclHeader
        ld de,sclSign
        ld b,8
signedByte
        ld a,(de)
        cp (hl)
        jr nz,badHeader
        inc hl
        inc de
        djnz signedByte
        ld a,(hl)
        dec a
        cp dirEntries
        jr nc,badHeader
        inc a
        ld (sclFiles),a
        ld l,a
        ld h,0
        add hl,hl
        ld e,l
        ld d,h
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de
        ld de,9
        add hl,de
        ex de,hl
        ld hl,(sclReadBytes)
        or a
        sbc hl,de
        jr c,badHeader
        ld (sclReadBytes),hl
        ld hl,sclHeader
        add hl,de
        ld (sclDataAt),hl
        call archiveCatalogue
        jr c,badHeader

; Keep the file positioned after the prefix. Read only the part that did not fit in the initial window.
archivePrefix
        ld hl,(usedSectors)
        ld a,h
        or a
        ld a,windowSize/sectorSize
        jr nz,prefixBounded
        cp l
        jr c,prefixBounded
        ld a,l
prefixBounded
        ld (prefixSectors),a
        sub trackSectors
        ld b,a
        ld c,0
        ld hl,(sclReadBytes)
        or a
        sbc hl,bc
        ld hl,(sclReadBytes)
        jr c,prefixShort
        ld h,b
        ld l,c
prefixShort
        push hl
        ld b,h
        ld c,l
        ld a,h
        or l
        jr z,prefixMoved
        ld hl,(sclDataAt)
        ld de,window+trackSize
        ldir
prefixMoved
        pop hl
        ld a,(prefixSectors)
        ld b,a
        ld c,0
        ld de,trackSize
        add hl,de
        push bc
        call sourceReadRest
        jp exactRead

; Look at one track starting at the first free sector. A short read is the file's end.
checkTrdTail
        ld hl,(usedSectors)
        ld a,(mountInput+plugin.MountFlags)
        cp plugin.MountOnStick
        jr nz,probeTrdTail
        ld a,h
        or a
        jr nz,probeTrdTail
        ld a,l
        cp firstDataSectors+1
        jr c,probeShortTrd
probeTrdTail
        call sourceSeek
        jp c,cardError
        ld bc,trackSize
        call sourceReadWindow
        jp c,cardError
        ld hl,window
        jr tailByte
probeShortTrd
        ; Read the rest of the used sectors and the probe track together.
        add a,trackSectors
        ld b,a
        ld c,0
        ld hl,dirSize
        call sourceReadRest
        jp c,cardError
        ld (trdPrefixBytes),bc
        ld h,b
        ld l,c
        ld a,(usedSectors)
        ld d,a
        ld e,0
        or a
        sbc hl,de
        jp c,cardError
        ld b,h
        ld c,l
        ld hl,window
        add hl,de
tailByte
        ld a,b
        or c
        jr z,quickHome
        ld a,(hl)
        or a
        jr nz,tailData
        inc hl
        dec bc
        jr tailByte
tailData
        ld hl,(usedSectors)
        ld de,-(fullCopyLimit+1)
        add hl,de
        ld a,copyWithoutHome
        jr c,tailChoice
        ld hl,fullText
        call askYesNo
        jp c,end
        ld a,copyWithoutHome
        jr nz,tailChoice
        ld a,copyFullTrd
tailChoice
        ld (copyMode),a
        ret

; A 640 KiB quick copy can only replace an original up to that size.
quickHome
        ld a,(mountInput+plugin.MountFlags)
        cp plugin.MountOnStick
        ret nz
        ld hl,diskSectors
        call sourceSeek
        jp c,cardError
        ld ix,sclFiles          ;unused for TRD, outside its prefetched bytes
        ld bc,1
        call sourceRead
        jp c,cardError
        ld a,c
        or a
        ret z
        ld a,copyWithoutHome
        jr tailChoice

        include "catalogue.asm"
        include "return.asm"

copyImage
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountScl
        ld hl,(usedSectors)
        jr nz,archivePayload
        ld a,(trdPrefixBytes+1)
        or a
        jr nz,trdPayload
        push hl
        ld hl,0
        call sourceSeek
        pop hl
        ret c
        ld a,(copyMode)
        cp copyFullTrd
        jr nz,copyNext
        jp copyFull
trdPayload
        ld a,(copyMode)
        cp copyFullTrd
        jp z,copyFullPrefix
        ld a,l
        jr padPrefix
archivePayload
        ld a,(prefixSectors)
padPrefix
        bit 0,a
        jr z,writePrefix
        ; An odd prefix contains all the data. Include its zero pad in the same FAT block.
        call padWindow
writePrefix
        ld b,a
        ld c,0
        push bc
        call draftWrite
        pop de
        ret c
        ld e,d
        ld d,0
        ld hl,(usedSectors)
        or a
        sbc hl,de
copyNext
        ld a,h
        or a
        jr nz,streamChunk
        ld a,l
        or a
        jp z,extendImage
        bit 0,a
        jr z,streamChunk
        cp windowSize/sectorSize
        jr c,oddChunk
streamChunk
        call chunkOf
        push hl
        ld a,(draftHandle)
        ld e,a
        ld a,(sourceHandle)
        ld l,a
        ld h,plugin.FileCopy
        call fileProgress
        pop hl
        ret c
        jr copyNext

oddChunk
        ld b,a
        ld c,0
        call sourceReadExact
        ret c
        ; Finish with the input device before writing the last block.
        push bc
        call sourceClose
        pop bc
        ret c
        ld a,b
        call padWindow
        ld b,a
        ld c,0
        call draftWrite
        ret c
        jr extendImage

padWindow
        ld h,a
        ld l,0
        ld de,window
        add hl,de
        ld bc,sectorSize
        push af
        call clearBytes
        ld hl,(usedSectors)
        inc hl
        ld (usedSectors),hl
        pop af
        inc a
        ret

sourceReadExact
        push bc
        call sourceReadWindow
exactRead
        pop hl
        ret c
        sbc hl,bc
        ret z
        ld a,plugin.ErrRead
        scf
        ret

; FileRead reports the exact final byte count, even for an image trimmed within a sector.
copyFullPrefix
        ld hl,(trdPrefixBytes)
        ld b,h
        ld c,l
        ld a,(usedSectors)
        add a,trackSectors
        cp h
        jr nz,fullReady
        ld bc,windowSize
        call sourceReadRest
        ret c
fullReady
        ld h,diskSectors/(windowSize/sectorSize)
        push hl
        jr fullWrite

copyFull
        ld b,diskSectors/(windowSize/sectorSize)
fullNext
        push bc
        ld bc,windowSize
        call sourceReadWindow
        jr c,fullDone
        ld a,b
        or c
        jr z,fullDone
fullWrite
        push bc
        call draftWrite
        pop hl
        jr c,fullDone
        pop bc
        ld a,h
        cp high windowSize
        jr nz,fullComplete
        djnz fullNext
        ; A 640 KiB copy cannot replace a longer source.
        ld bc,1
        call sourceReadWindow
        ret c
        ld a,c
        or a
        ret z
        ld a,copyWithoutHome
        ld (copyMode),a
fullComplete
        or a
        ret
fullDone
        pop bc
        ret
        assert diskSectors % (windowSize/sectorSize) == 0

extendImage
        ld de,(usedSectors)
        ld hl,diskSectors
        or a
        sbc hl,de
extendNext
        ld a,h
        or l
        ret z
        ld a,254                 ;the size-only form always reuses page 0
        call boundedChunk
        push hl
        ld ix,0                  ;allocate the free sectors without writing data
        ld a,(draftHandle)
        ld l,a
        ld h,plugin.FileWrite
        call fileProgress
        pop hl
        ret c
        jr extendNext

chunkOf
batchSectors equ $+1
        ld a,windowSize/sectorSize
boundedChunk
        inc h
        dec h
        jr nz,chunkTaken
        cp l
        jr c,chunkTaken
        ld a,l
        res 0,a
chunkTaken
        ld b,a
        ld c,0
        ld e,a
        ld d,c
        or a
        sbc hl,de
        ret

clearBytes
        ld (hl),0
        ld d,h
        ld e,l
        inc de
        dec bc
        ldir
        ret

progress
        ld hl,dotStep
        inc (hl)
        bit 0,(hl)
        jr z,progressKey
        ld a,(dotColumn)
        ld e,a
        add a,5
        ld (dotColumn),a
        ld d,23
        ld hl,dot
        ld b,1
        ld a,plugin.FnPrint
        call plugin.Call
progressKey
        ld a,plugin.FnKey
        call plugin.Call
        cp 7                     ;Edit or Break
        jr z,copyBreak
        or a
        ret
copyBreak
        xor a
        scf
        ret

sourceOpen
        call sourcePath
        ld ix,sourceName
        ld b,plugin.FileReadOnly
        ld hl,plugin.FileOpen*256+plugin.FileHere
        call file
        ret c
        ld a,l
        ld (sourceHandle),a
        ret
sourceSeek
        ld c,h                   ;BCDE: HL sectors converted to bytes
        ld d,l
        ld b,0
        ld e,b
        ld a,(sourceHandle)
        ld l,a
        ld h,plugin.FileSeek
        jr file
; Read up to BC bytes into a window that already holds HL bytes.
sourceReadRest
        ex de,hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ret z
        ld b,h
        ld c,l
        ld ix,window
        add ix,de
        push de
        call sourceRead
        pop hl
        ret c
        add hl,bc
        ld b,h
        ld c,l
        ret

sourceReadWindow
        ld ix,window
sourceRead
        ld a,(sourceHandle)
        ld l,a
        ld h,plugin.FileRead
        jr file
draftWrite
        ld ix,window
        ld a,(draftHandle)
        ld l,a
        ld h,plugin.FileWrite
fileProgress
        call file
        jp nc,progress
        ret
draftClose
        ld a,(draftHandle)
        jr close
sourceClose
        ld a,(sourceHandle)
        cp #FF
        ret z
        ld hl,sourceHandle
        ld (hl),#FF
close
        ld l,a
        ld h,plugin.FileClose
        jr file
openGotek
        ld hl,plugin.FileOpen*256+plugin.FileGotek
        jr file
removeDraft
        ld ix,draftPath
        jr remove
removePointer
        ld ix,pointPath
remove
        ld hl,plugin.FileUnlink*256+plugin.FileGotek
file
        ld a,plugin.FnFile
        jp plugin.Call
showLine
        push hl
        call measure
        ld a,e
        add a,a
        add a,a
        add a,e
        ld (dotColumn),a
        ld e,plugin.PromptLine
        pop hl
prompt
        push de
        push hl
        call measure
        ld b,d
        ld c,e
        pop hl
        pop de
        ld a,plugin.FnPrompt
        jp plugin.Call

copyString
        ld a,(hl)
        inc hl
        ld (de),a
        inc de
        or a
        jr nz,copyString
        ret
measure
        ld de,0
measureByte
        ld a,(hl)
        inc hl
        or a
        ret z
        inc de
        jr measureByte

sclSign         db "SINCLAIR"
bootName        db "boot    B"
trdSuffix       db "TRD",0
pointPath       db "/QC_TMP.CFG",0
backupName      db "QC_BACK.TRD",0
dot             db "."
cardText        db "Card error.",0
breakText       db "Break.",0
spaceText       db "No space.",0
existsText      db "The TRD exists already.",0
invalidImageText db "The image is damaged or too large.",0
mountText       db "Can't mount this image.",0
mounting        db "Mounting "
mountingName    ds 12+4
mountingDots    db "...",0
copying         db "Copying to "
copyingName     ds 13
saveText        db "Save changes to "
saveName        ds 13
keepText        db "Keep "
keepName        ds 13
fullText        db "Full copy, up to 2 min",0
returnText      db "Can't return "
returnName      ds 13
returnSuffix    db ". Check Gotek root.",0

mountInput      ds plugin.MountSize
mountLong       ds 256
mountResult     ds plugin.MountResultSize
; Only one of the returned, selected and new copy names is used at a time.
copyPath
draftPath       db "/"
firmwareName    ds 13
sourceHandle    db #FF
draftHandle     db 0
draftReady      db 0
dotStep         db 0
dotColumn       db 90
sclFiles        db 0
sclReadBytes    dw 0
sclDataAt       dw 0
prefixSectors   db 0
usedSectors     dw 0
trdPrefixBytes  dw 0
copyMode        db 0
sameCopy        db 0
pointHandle     db 0
backedUp        db 0
stack           ds 128
stackTop
        assert stackTop <= #A300
        assert 9+sclEntrySize*dirEntries <= sclCardReadSize && sclCardReadSize <= firstReadSize
        savebin "GTKMOUNT",plugin.At,stackTop-plugin.At
