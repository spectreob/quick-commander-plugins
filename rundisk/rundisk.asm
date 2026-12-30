; SPDX-License-Identifier: MIT
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/page-port.asm"
requiredDevices equ plugin.DeviceNoEsxdos
headerFlags     equ plugin.FlagTurbo
        org plugin.At
        pluginHeader fileSize,plugin.KindRun,headerFlags,plugin.MachineDirectPaging,requiredDevices,0

descriptor      equ #5CDD
romEntry        equ #3D13
romRead         equ #13
window          equ #C000
page1Port       equ #11AF
lastDiskBlock   equ 2560
trackBytes      equ 4096
directoryFiles  equ 128
infoFree        equ #08E1
infoType        equ #08E3
infoCount       equ #08E4
infoLeft        equ #08E5
infoId          equ #08E7
basicEntry      equ #1303
basicClear      equ #1EB7
basicStatement  equ #1B76
basicRamtop     equ #FF00
basicStack      equ #B4         ;its room under RAMTOP
promptRamtop    equ #FF57       ;the ROM's own after a reset
dosTrampoline   equ #3D2F
dosMakeBuffer   equ #294A
dosLoadFile     equ #2920
dosDropBuffer   equ #2970
dosMenu         equ #0239
bootCode        equ #5B80

start
        ld a,plugin.ValLaunchKey
        call plugin.Get
        ld a,l
        ld hl,driveKeys
        ld bc,driveKeysSize
        cpir
        jp z,mounted            ;no file: QC has found no disk in the drive of this key
        ld a,(ix+plugin.BlockEsx)
        or a
        jp nz,refuse
        ld a,plugin.ValMachineCaps
        call plugin.Get
        jp c,refuse
        bit 4,l
        jr z,machineKnown
        ld (tsMachine),a
machineKnown
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "T"
        jr nz,sclTest
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "R"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "D"
        jp nz,refuse
        jr typeKnown
sclTest
        cp "S"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "L"
        jp nz,refuse
        ld (sclInput),a
typeKnown
        push ix
        ld hl,ramInfo
        ld a,plugin.ValRamDisk
        call plugin.Get
        jp c,refuse
        ld a,(ramInfo+plugin.RamDiskTop)
        or a
        jr z,noRam
        ld a,(ramInfo+plugin.RamDiskDrive)
        inc a
        jp z,refuse
        jr ramKnown
noRam
        ld a,(tsMachine)
        or a
        jp nz,noRamDisk
        call profTest
        jp c,refuse
        ld a,1
        ld (profRom),a
ramKnown
        call NeoGsAsk
        ld a,plugin.ValLaunchKey
        call plugin.Get
        ld a,l
        sub "A"
        cp 4
        jr nc,wantEntry
        ld (profWanted),a
        ld a,1
        ld (mountOnly),a
wantEntry
        ld a,(mountOnly)
        or a
        jr z,runEntry
        ld a,(profRom)
        or a
        jr z,entryUnknown
        ld hl,profPanels
        ld a,plugin.ValPanels
        call plugin.Get
        jp c,refuse
        ld a,(profPanels+plugin.PanelsCan)
        and plugin.PanelCanMount
        jp nz,refuse            ;a Gotek was found: QC puts the image there
        jr entryUnknown
runEntry
        ld a,plugin.ValEntry
        call plugin.Get
        jr c,entryUnknown
        ld (selectedEntry),hl
entryUnknown
        pop ix
        call inputHeader
        jp c,badImage
        call findBoot
        jp c,badImage
        ld a,(profRom)
        or a
        jp nz,profRun
        jp writeNative

cancel
        xor a
        jp plugin.Exit
refuse
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
noRamDisk
        ld hl,noRamText
        jr tell
badImage
        ld hl,badImageText
        jr tell
tooManyFiles
        ld hl,tooManyFilesText
        jr tell
doesNotFit
        ld a,plugin.ReasonDiskTooLarge
        jp plugin.Exit
readError
        ld hl,readErrorText
tell
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit


inputHeader
        ld a,(sclInput)
        or a
        jp nz,readSclHeader
        ld a,(window+infoId)
        cp #10
        jr nz,headerBad
        ld hl,window
        ld (directoryAt),hl
        ret
headerBad
        scf
        ret

readSclHeader
        ld hl,window
        ld de,sclSign
        ld b,8
        call matches
        jr nz,headerBad
        ld a,(hl)
        or a
        jr z,headerBad
        cp directoryFiles+1
        jp nc,tooManyFiles
        ld (sclCount),a
        inc hl
        ld hl,track
        ld de,track+1
        ld bc,trackBytes-1
        ld (hl),0
        ldir
        ld hl,window+9
        ld de,track
        ld bc,16
        ld a,(sclCount)
sclNext
        push af
        push bc
        ld bc,14
        ldir
        pop bc
        push hl
        ld h,b
        ld l,c
        call sectorTrack
        ld a,l
        ld (de),a
        inc de
        ld a,h
        ld (de),a
        inc de
        pop hl
        dec hl
        ld a,(hl)
        inc hl
        add a,c
        ld c,a
        jr nc,sclNoCarry
        inc b
sclNoCarry
        pop af
        dec a
        jr nz,sclNext
        ld a,h
        and #3F
        ld h,a
        ld (sourceOffset),hl
        ld a,l
        neg
        ld (lastPadding),a
        ld hl,lastDiskBlock
        or a
        sbc hl,bc
        ret c
        ld (track+infoLeft),hl
        ld h,b
        ld l,c
        call sectorTrack
        ld (track+infoFree),hl
        ld a,#16
        ld (track+infoType),a
        ld a,(sclCount)
        ld (track+infoCount),a
        ld a,#10
        ld (track+infoId),a
        push bc
        ld hl,track+#8EA
        ld b,9
sclBlank
        ld (hl)," "
        inc hl
        djnz sclBlank
        ld de,track+#8F5
        push ix
        pop hl
        ld bc,8
        ldir
        pop bc
        ld hl,-16
        add hl,bc
        jp nc,headerBad
        ld (outputBlocks),hl
        ld de,(sourceOffset)
        ld a,e
        add a,#FF
        ld a,d
        adc a,0
        ld e,a
        ld d,0
        add hl,de
        ld (sourceBlocks),hl
        ld hl,track
        ld (directoryAt),hl
lengthCheck
        ld hl,(sourceBlocks)
        ld b,h
        ld c,l
        ld a,(lastPadding)
        or a
        jr z,sizeLow
        dec bc
sizeLow
        neg
        ld e,a
        ld a,(ix+plugin.BlockLength)
        cp e
        ld a,(ix+plugin.BlockLength+1)
        sbc a,c
        ld a,(ix+plugin.BlockLength+2)
        sbc a,b
        ret
sectorTrack
        ld a,l
        and 15
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld l,a
        ret

findBoot
        ld hl,(selectedEntry)
        ld a,h
        or l
        jr z,searchBoot
        dec hl
        ld de,directoryFiles
        or a
        sbc hl,de
        ccf
        ret c
        add hl,de
        dup 4
        add hl,hl
        edup
        ld de,(directoryAt)
        add hl,de
        ld a,(hl)
        cp 2
        ret c
        push hl
        ld de,8
        add hl,de
        ld a,(hl)
        or #20
        cp "b"
        jr z,chosenBasic
        cp "c"
        pop hl
        scf
        ret nz
        push hl
        ld de,10
        add hl,de
        ld a,(hl)
        pop hl
        cp #60
        ret c                   ;the launcher and stack are below #6000
        jr keepBoot
chosenBasic
        pop hl
        jr keepBoot
searchBoot
        call catalogueStart
bootNext
        call catalogueEntry
        jr z,searchSingle
        jr c,bootAdvance
        push hl
        push bc
        ld de,bootName
        ld b,8
        call bootMatches
        jr nz,skipBoot
        ld a,(hl)
        and #DF
        cp "B"
        jr nz,skipBoot
        pop bc
        pop hl
keepBoot
        ld de,bootDescriptor
        ld bc,16
        ldir
        or a
        ret
skipBoot
        pop bc
        pop hl
bootAdvance
        ld de,16
        add hl,de
        djnz bootNext

; Without boot, a second BASIC entry makes the choice ambiguous. Group continuations have numeric types.
searchSingle
        call catalogueStart
        ld de,0
singleNext
        call catalogueEntry
        jr z,singleDone
        jr c,singleAdvance
        push hl
        push de
        ld de,8
        add hl,de
        ld a,(hl)
        and #DF
        cp "B"
        pop de
        pop hl
        jr nz,singleAdvance
        ld a,d
        or e
        ret nz
        ld d,h
        ld e,l
singleAdvance
        push de
        ld de,16
        add hl,de
        pop de
        djnz singleNext
singleDone
        ld a,d
        or e
        ret z
        ex de,hl
        jr keepBoot

; HL: first entry, B: entry limit, C: zero on TRD or the SCL count.
catalogueStart
        ld hl,(directoryAt)
        ld a,(sclCount)
        ld c,a
        or a
        jr nz,catalogueCount
        ld a,directoryFiles
catalogueCount
        ld b,a
        ret

; Entry at HL. Z: end of a TRD, CF: skip an unused or deleted entry, NZ and NC: live entry.
catalogueEntry
        ld a,(hl)
        cp 2
        jr nc,liveEntry
        or a
        jr nz,skipEntry
        or c
        ret z
skipEntry
        scf
        ret
liveEntry
        or a
        ret
matches
        ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz matches
        ret

bootMatches
        ld a,(hl)
        cp "a"
        jr c,bootChar
        cp "z"+1
        jr nc,bootChar
        and #DF
bootChar
        ld c,a
        ld a,(de)
        cp c
        ret nz
        inc de
        inc hl
        djnz bootMatches
        ret

; confirmReplace: Z if D's files may go. Keeps IX.
confirmReplace
        ld a,(ramInfo+plugin.RamDiskDrive)
        add a,"A"
        ld (replaceDrive),a
        ld hl,replaceText
        ld b,replaceEnd-replaceText
        jp Ask
keyNext         equ AskKey      ;the wait for the answer

finishRun
        ld a,(mountOnly)
        or a
        jr z,startBasic
        ei
        ld hl,0
        ld a,plugin.FnPage
        call plugin.Call
        ld a,plugin.ReasonImageMounted
        jp plugin.Exit

startBasic
        di
        ld sp,#5FE8
        call NeoGsSound
        ld iy,#5C3A
        im 1
        ld a,#3F
        ld i,a
        ld a,7
        out (#FE),a
        exx
        ld hl,#2758
        exx
        ld hl,#5D26
        ld (#5C51),hl
        ld a,#C9
        ld (#5CC2),a
        ld a,(ramInfo+plugin.RamDiskDrive)
        inc a
        jr nz,basicDrive
        ld a,4
basicDrive
        dec a
        ld (#5CF6),a
        ld (#5D19),a
        ld (bootStart+bootDrive-bootCode),a
        ld h,a
        ld l,a
        ld (#5CF8),hl
        ld a,(#5D16)
        and #FC
        or l
        ld (#5D16),a
        xor a
        ld (#5CD6),a
        ld (#5D10),a
        ld a,(bootDescriptor)
        or a
        jr z,toDosMenu
        ld hl,bootDescriptor
        ld de,descriptor
        ld bc,16
        ldir
        ld a,(descriptor+15)
        ld (#5CF5),a
diskBootReady
        ld a,(#5D19)
        ld bc,1
        ei
        call romEntry
        ld a,(descriptor+8)
        or #20
        cp "c"
        jr z,codeFile
        ld hl,bootStart
        ld de,bootCode
        ld bc,bootEnd-bootStart
        ldir
        ld hl,basicEntry
        push hl
        ld hl,bootCode
        push hl
        ld bc,basicRamtop
        jp basicClear
codeFile
        ld hl,0
        push hl
        ld hl,(descriptor+9)
        push hl
        ld de,(descriptor+14)
        ld a,(descriptor+13)
        ld b,a
        ld a,h
        neg
        cp b
        jr nc,codeFits
        ld b,a
codeFits
        ld c,5
        jp romEntry

; TR-DOS's prompt as after its own start: no program, the memory and the screen clear, RAMTOP the ROM's. QC's left the
; largest programs no room there.
toDosMenu
        ld hl,(#5C53)           ;PROG
        ld (#5C4B),hl           ;VARS
        ld (hl),#80
        inc hl
        ld (#5C59),hl           ;E_LINE
        ld (hl),13
        inc hl
        ld (hl),#80
        inc hl
        ld (#5C61),hl           ;WORKSP, STKBOT, STKEND
        ld (#5C63),hl
        ld (#5C65),hl
        ld hl,5*256+35
        ld (#5C09),hl           ;REPDEL, REPPER
        ld hl,promptStart
        ld de,bootCode
        ld bc,promptEnd-promptStart
        ldir
        ld hl,basicEntry
        push hl
        ld hl,bootCode
        push hl
        ei
        ld bc,promptRamtop
        jp basicClear

promptStart
        disp bootCode
        ld hl,(#5C65)
        ld d,h
        ld e,l
        inc de
        ld bc,basicRamtop-basicStack-#5D60 ;(STKEND is past TR-DOS's variables, #5D3B, by a few bytes)
        ld (hl),0
        ldir
        ld hl,dosMenu
        push hl
        jp dosTrampoline
        ent
promptEnd

bootStart
        disp bootCode
        ld hl,#5D3B
        ld de,#5D3C
        ld bc,basicRamtop-basicStack-#5D3B
        ld (hl),0
        ldir
        ld hl,bootLine
        push hl
        ld hl,dosDropBuffer
        push hl
        ld hl,dosLoadFile
        push hl
        ld hl,dosMakeBuffer
        push hl
        jp dosTrampoline
bootLine
bootDrive equ $+1
        ld a,0
        ld (#5CF6),a
        ld (#5D19),a
bootReady
        ld hl,(#5C61)
        ld a,(hl)
        dec hl
        ld l,(hl)
        ld h,a
        ld (#5C42),hl
        xor a
        ld (#5C44),a
        jp basicStatement
        ent
bootEnd

noRamText        db "No RAM disk D.",0
badImageText     db "Invalid TRD or SCL.",0
tooManyFilesText db "Too many files.",0
readErrorText    db "Can't read the image.",0
replaceText      db "Replace RAM disk "
replaceDrive     db "D"
                 db "?"
replaceEnd
tsMachine        db 0
bootName         db "BOOT    "
sclSign          db "SINCLAIR"
sclInput         db 0
sclCount         db 0
sourceBlocks     dw 0
outputBlocks     dw 0
directoryAt      dw 0
sourceOffset     dw 0
lastPadding      db 0
mountOnly        db 0
selectedEntry    dw 0
ramInfo          ds plugin.RamDiskSize,0
bootDescriptor   ds 16,0
        define ASK_SOURCE_AGAIN
        include "../common/ask.asm"
        include "../common/neogs-sound.asm"
        include "native.asm"
        include "profrom.asm"
        include "mounted.asm"
imageEnd
track           equ imageEnd
catalogStage    equ track+trackBytes
profBuffer      equ catalogStage
mountedPath     equ track       ;the ROM's path, 0 after it
mountedPathSize equ 512
mountedLine     equ mountedPath+mountedPathSize
mountedTold     equ mountedLine+mountedChars+1
mountedLink     equ mountedTold+mountedChars+3
mountedLinkSize equ 256
mountedPanel    equ mountedLink+mountedLinkSize ;the panel's folder, ValFolder's 256 bytes
        assert mountedPanel+256 <= catalogStage
fileSize        equ track-plugin.At+trackBytes+512+160 ;the stack's room last
        assert fileSize <= plugin.SizeMost
        savebin "RUNDISK",plugin.At,imageEnd-plugin.At
