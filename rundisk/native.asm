; Publish the catalogue after the payload is in the allocated disk.
nativeFit
        ld hl,(outputBlocks)
        ld a,(sclInput)
        or a
        jr z,nativeTrdFit
        ld de,16
        add hl,de
        jr nativeUsed
nativeTrdFit
        call trdUsed
        ret c
nativeUsed
        dec hl
        ld a,h
        inc a
        jr z,nativeTooLarge
        ld hl,ramInfo+plugin.RamDiskLimit
        cp (hl)
        jr c,nativeFloor
        jr nz,nativeTooLarge
nativeFloor
        ld hl,ramInfo+plugin.RamDiskFormat
        rrca
        rrca
        rrca
        rrca
        cp (hl)
        jr nc,nativeTarget
        ld a,(hl)
nativeTarget
        ld (nativeTracks),a
        ld hl,0
        rlca
        rlca
        rlca
        rlca
        ld h,a
        ld (nativeLimit),hl
        or a
        ret
nativeTooLarge
        scf
        ret

; A usable first free sector bounds the copy. Otherwise take all sectors in the file.
trdUsed
        ld l,(ix+plugin.BlockLength+1)
        ld h,(ix+plugin.BlockLength+2)
        ld (trdBlocks),hl
        ld a,(window+infoFree)
        cp 16
        jr nc,trdFull
        ld a,(window+infoFree+1)
        or a
        jr z,trdFull
        ld l,a
        ld h,0
        dup 4
        add hl,hl
        edup
        ld a,(window+infoFree)
        or l
        ld l,a
        ld de,(trdBlocks)
        call blocksFit
        jr c,trdFull
        ld (outputBlocks),hl
        call trdFilesFit
        jr c,trdFull
        ld hl,(outputBlocks)
        ld de,(window+infoLeft)
        add hl,de
        ld a,l
        and 15
        ld hl,(outputBlocks)
        ret z
        scf
        ret
trdFull
        ld hl,16
        ld de,(trdBlocks)
        call blocksFit
        ret c
        ex de,hl
        ld (outputBlocks),hl
        ret

; CF if a live file ends after the first free sector but within the image.
trdFilesFit
        ld hl,window
        ld b,directoryFiles
trdNext
        ld a,(hl)
        or a
        ret z
        cp 2
        jr c,trdSkip
        push bc
        push hl
        ld bc,13
        add hl,bc
        ld e,(hl)               ;sector count
        ld d,0
        inc hl
        ld c,(hl)               ;start sector
        inc hl
        ld l,(hl)               ;start track
        ld h,0
        dup 4
        add hl,hl
        edup
        add hl,bc
        add hl,de
        ld de,(trdBlocks)
        call blocksFit
        jr c,trdSeparator
        ld de,(outputBlocks)
        call blocksFit
        jr trdChecked
trdSeparator
        or a
trdChecked
        pop hl
        pop bc
        ret c
trdSkip
        ld de,16
        add hl,de
        djnz trdNext
        ret

; CF if HL exceeds DE, keeping both.
blocksFit
        ld a,d
        cp h
        ret nz
        ld a,e
        cp l
        ret

nativeHasFiles
        di
        ld a,(ramInfo+plugin.RamDiskBanks)
        call diskPageIn
        ld a,(window+infoCount)
        push af
        xor a
        call plugin.PageIn
        pop af
        or a
        ret

writeNative
        call nativeFit
        jp c,doesNotFit
        ld a,(sclInput)
        or a
        jr nz,nativeCatalogue
        ld hl,window
        ld de,track
        ld bc,trackBytes
        ldir
        ld hl,(outputBlocks)
        call sectorTrack
        ld (track+infoFree),hl   ;match the copied extent for RAM disk detection
nativeCatalogue
        call nativeHasFiles
        ei
        jr z,nativePrepare
        call confirmReplace
        jp nz,cancel
        call LoadingAgain
        ; Reopen the source after the confirmation before changing D.
        ld hl,0
        ld bc,1
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        jp c,readError
        ld a,plugin.FnCloseRead
        call plugin.Call
        jp c,readError
nativePrepare
        ld a,(nativeTracks)
        ld hl,ramInfo+plugin.RamDiskTracks
        cp (hl)
        jr z,nativeTransfer
        ; Shrinking uses only banks already reserved for D. Publish the new
        ; geometry after copying. Growing still needs the dispatcher to reserve banks.
        jp nc,nativeResize
nativeTransfer
        ld a,(sclInput)
        or a
        ld hl,(outputBlocks)
        ld bc,16
        jr nz,nativePayload
        sbc hl,bc
        ld bc,4096
nativePayload
        ld (nativePayloadBlocks),hl
        ld (nativePayloadOffset),bc
        ld a,(sclInput)
        or a
        jr z,nativeClear
        ld hl,(sourceOffset)
        ld (nativePayloadOffset),hl
nativeClear
        ; An existing disk keeps an empty catalogue if the read is interrupted.
        ; The new vDOS is published only once the whole image is ready.
        di
        ld a,(ramInfo+plugin.RamDiskBanks)
        call diskPageIn
        xor a
        ld (window),a
        ld (window+infoCount),a
        ld (window+#8F4),a
        ld hl,#0100
        ld (window+infoFree),hl
        ld hl,(nativeLimit)
        ld de,16
        or a
        sbc hl,de
        ld (window+infoLeft),hl
        xor a
        call plugin.PageIn
        ei
nativeRead
        ld a,(nativePayloadBlocks+1)
        cp 2                    ;from 128K up the copy takes a second or more at 3.5 MHz
        call nc,RunLoading
        ld hl,(nativePayloadOffset)
        ld bc,(nativePayloadBlocks)
        ld a,b
        or c
        jr z,nativeDone
        ld de,16
        ld a,plugin.FnReadRam
        call plugin.Call
        jr nc,nativeDone
        ld hl,breakText
        cp plugin.ErrCancelled
        jp z,tell
        jp readError

nativeDone
        di
        ld a,(ramInfo+plugin.RamDiskBanks)
        call diskPageIn
        ld hl,track
        ld de,window
        ld bc,4096
        ldir
        ld hl,(nativeLimit)
        ld de,(nativePayloadBlocks)
        or a
        sbc hl,de
        ld de,16
        sbc hl,de
        ld (window+infoLeft),hl
        ld a,#16
        ld (window+infoType),a
        call ersImageName
        xor a
        call plugin.PageIn
        ei
        ld a,(mountOnly)
        or a
        jp nz,finishRun
        ld hl,0
        ld a,plugin.ValRamDisk
        call plugin.Put
        xor a
        call plugin.BankIn
        jp finishRun

nativeResize
        ; The dispatcher must reserve the resized disk before any transfer.
        di
        ld a,(ramInfo+plugin.RamDiskBanks)
        call diskPageIn
        xor a
        ld (window),a
        ld (window+infoCount),a
        ld (window+#8F4),a
        ld hl,#0100
        ld (window+infoFree),hl
        ld hl,(nativeLimit)
        ld de,16
        or a
        sbc hl,de
        ld (window+infoLeft),hl
        xor a
        call plugin.PageIn
        ei
        ld a,plugin.ReasonRamResize
        jp plugin.Exit

; BaseConf's RAM disk may have an ERS track table in the next physical page.
; Its image name uses the last byte of eleven successive 256-byte blocks.
ersImageName
        ld a,(ramInfo+plugin.RamDiskPorts+7)
        cp #F7                  ;BaseConf's #F7F7
        ret nz
        ld a,(ramInfo+plugin.RamDiskTop)
        inc a
        cp #A8                  ;room below for the entire 160-track disk
        ret c
        call plugin.BankIn
        ld hl,#FFFF
        ld a,(hl)
        cp "R"
        ret nz
        dec h
        ld a,(hl)
        cp "D"
        ret nz
        dec h
        ld (hl),0               ;no name if this publication is interrupted
        push ix
        pop de
        ld hl,plugin.BlockExtension+2
        add hl,de
        ex de,hl
        ld hl,#F3FF
        ld b,11
ersChar
        ld a,(de)
        ld (hl),a
        dec de
        inc h
        djnz ersChar            ;#FDFF, the presence byte, comes last
        ret

diskPageIn
        ld c,a
        ld a,(tsMachine)
        or a
        ld a,c
        jp z,plugin.BankIn
        physicalPage ramInfo+plugin.RamDiskPorts+6,a
        ret

breakText           db "Break.",0
trdBlocks           dw 0
nativeTracks        db 0
nativeLimit         dw 0
nativePayloadOffset dw 0
nativePayloadBlocks dw 0
