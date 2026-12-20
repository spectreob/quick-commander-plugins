; Publish the catalogue after the payload is in the allocated disk.
nativeFit
        ld hl,(outputBlocks)
        ld a,(sclInput)
        or a
        ld de,16
        jr z,nativeTrdFit
        add hl,de
        jr nativeUsed
nativeTrdFit
        push hl
        ld de,(window+infoLeft)
        add hl,de
        ld a,l
        and 15
        pop hl
        scf
        ret nz
nativeUsed
        ld (nativeUsedBlocks),hl
        dec hl
        ld a,h
        inc a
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
nativeCatalogue
        ld a,(result)
        or a
        jr z,nativePrepare
        call nativeHasFiles
        ei
        jr z,nativePrepare
        call confirmReplace
        jp nz,cancel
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
        ld a,(result)
        or a
        jr z,nativeRead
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
        ld a,(tsMachine)
        or a
        jr z,nativePublished
        ld a,(result)
        or a
        jr nz,nativePublished
        call makeDisk
        call publish
nativePublished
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
nativeUsedBlocks    dw 0
nativeTracks        db 0
nativeLimit         dw 0
nativePayloadOffset dw 0
nativePayloadBlocks dw 0
