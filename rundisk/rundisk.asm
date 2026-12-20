; SPDX-License-Identifier: MIT
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/page-port.asm"
requiredDevices equ plugin.DeviceNoEsxdos
headerFlags     equ plugin.FlagCovers|plugin.FlagTurbo
        org plugin.At
        pluginHeader fileSize,plugin.KindRun,headerFlags,plugin.MachineDirectPaging,requiredDevices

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
dosTrampoline   equ #3D2F
dosMakeBuffer   equ #294A
dosLoadFile     equ #2920
dosDropBuffer   equ #2970
dosMenu         equ #0239
bootCode        equ #5B80

start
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
        ld a,plugin.ValMachine
        call plugin.Get
        jp c,refuse
        ld a,h
        and #FC
        ld (cmosClosed),a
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
        ld a,(tsMachine)
        or a
        jr nz,ramKnown
        ld a,(ramInfo+plugin.RamDiskDrive)
        inc a
        jp z,refuse
        ld a,(ramInfo)
        or a
        jp z,refuse
ramKnown
        ld a,plugin.ValLaunchKey
        call plugin.Get
        ld a,l
        cp " "
        jr z,mountOnlySet
        sub "A"
        cp 4
        jr nc,wantEntry
mountOnlySet
        ld a,1
        ld (mountOnly),a
wantEntry
        ld a,(mountOnly)
        or a
        jr nz,entryUnknown
        ld a,l
        cp "<"
        jr z,entryUnknown
        ld a,plugin.ValEntry
        call plugin.Get
        jr c,entryUnknown
        ld (selectedEntry),hl
entryUnknown
        pop ix
        ld a,(tsMachine)
        or a
        jr z,nativeInput
        ld a,(ramInfo+plugin.RamDiskTop)
        cp ramFirst
        jr nz,newTs
        call checkRom
        ld a,romUnknown
        jr nz,tsVerified
        ld a,ramReused
        jr tsVerified
newTs
        call verify
tsVerified
        ei
        ld (result),a
        ld hl,unknown
        cp romUnknown
        jp z,tell
        ld hl,busy
        cp vdosBusy
        jp z,tell
        ld hl,clockError
        cp noCmos
        jp z,tell
        jr validateInput

nativeInput
        ld a,ramReused
        ld (result),a
validateInput
        call inputHeader
        jp c,badImage
        call findBoot
        jp c,badImage
        ld a,(tsMachine)
        or a
        jr z,nativeCapacity
        ld a,160
        ld (ramInfo+plugin.RamDiskTracks),a
        ld (ramInfo+plugin.RamDiskFormat),a
        ld a,10
        ld (ramInfo+plugin.RamDiskLimit),a
        ld a,ramFirst
        ld (ramInfo+plugin.RamDiskBanks),a
nativeCapacity
        jp writeNative

cancel
        xor a
        jp plugin.Exit
refuse
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
badImage
        ld hl,badImageText
        jr tell
tooManyFiles
        ld hl,tooManyFilesText
        jr tell
doesNotFit
        ld a,plugin.ReasonDiskTooLarge
        jp plugin.Exit
notEnough
        ld hl,notEnoughText
        jr tell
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
        ld a,(window+infoFree)
        cp 16
        jp nc,headerBad
        ld a,(window+infoFree+1)
        or a
        jr z,headerBad
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(window+infoFree)
        or l
        ld l,a
        ld (sourceBlocks),hl
        ld (outputBlocks),hl
        ld hl,window
        ld (directoryAt),hl
        jp lengthCheck
headerBad
        scf
        ret
blocksFit
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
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
        ld hl,(directoryAt)
        ld b,directoryFiles
bootNext
        ld a,(hl)
        or a
        ret z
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
        ld de,16
        add hl,de
        djnz bootNext
        or a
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

confirmReplace
        ld a,(ramInfo+plugin.RamDiskDrive)
        add a,"A"
        ld (replaceDrive),a
        ld hl,replaceText
        ld b,replaceEnd-replaceText
        ld de,23*256
        ld a,plugin.FnPrint
        call plugin.Call
        ld a,plugin.FnKey
        call plugin.Call
        ld c,askDark
askFlash                        ;line 23 bright cyan and blue on black by turns, 20 frames each, as QC's questions
        ld a,c
        xor askDark^askBright
        ld c,a
        call askColour
        ld b,20
keyNext
        halt
        push bc
        ld a,plugin.FnKey
        call plugin.Call
        pop bc
        jr nz,askKey
        djnz keyNext
        jr askFlash
askKey
        ld c,a
        ld a,askGrey            ;answered: grey, as QC's messages
        call askColour
        ld a,c
        and #DF
        cp "Y"
        ret z
        cp 13
        ret
; askColour: line 23's attributes A. Spoils B, HL.
askColour
        ld hl,#5AE0
        ld b,32
askCell
        ld (hl),a
        inc l
        djnz askCell
        ret
askDark         equ 1           ;blue on black
askBright       equ #45         ;bright cyan on black
askGrey         equ 7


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

toDosMenu
        ld hl,basicEntry
        push hl
        ld hl,dosMenu
        push hl
        ei
        jp dosTrampoline

bootStart
        disp bootCode
        ld hl,#5D3B
        ld de,#5D3C
        ld bc,basicRamtop-#B4-#5D3B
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

unknown          db "Unknown TR-DOS.",0
busy             db "vDOS already in use.",0
clockError       db "CMOS not available.",0
badImageText     db "Invalid TRD or SCL.",0
tooManyFilesText db "Too many files.",0
notEnoughText    db "Not enough memory to stage the image.",0
readErrorText    db "Can't read the image.",0
replaceText      db "Replace RAM disk "
replaceDrive     db "D"
                 db "? Yes No"
                 ds 51-($-replaceText)," "
replaceEnd
tsMachine        db 0
bootName         db "BOOT    "
sclSign          db "SINCLAIR"
result           db #FF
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
        include "native.asm"
        include "install.asm"
imageEnd
track           equ imageEnd
catalogStage    equ track+trackBytes
fileSize        equ track-plugin.At+trackBytes+160
        assert fileSize <= plugin.SizeMost
        savebin "RUNDISK",plugin.At,imageEnd-plugin.At
