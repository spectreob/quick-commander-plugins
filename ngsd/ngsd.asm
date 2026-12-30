; SPDX-License-Identifier: MIT
        device zxspectrum128
        include "../plugin.asm"
        module ngsd
        org plugin.At
        pluginHeader ngsd.Size,plugin.KindUnset,0,0,0,0
entry
        ld hl,"N"|"S"<<8
        ld bc,#00FF             ;older hosts leave C unchanged
        ld e,"D"
        ld a,plugin.ValTag
        call plugin.Get
        jp c,notNeoGS
        ld a,h
        and plugin.TagRescan
        ld (rescan),a
        dec l
        jr nz,enable
        bit 2,h
        jp nz,existingCard
        inc c
        jr z,offReady
        ld a,plugin.RescanStorage
        ld (rescanStorage),a
offReady
        call breakPressed
        jp z,cancelled
        call unload
        jp c,ioFailed
        ld bc,longPoll
        call delay
switched
        ld a,(rescan)
        or a
        jr nz,rescanDrivers
        ld hl,msgRestart
        ld bc,msgRestartEnd-msgRestart
        ld e,plugin.PromptFlash
        ld a,plugin.FnPrompt
        call plugin.Call
        jr nc,restartShown
        ; The floppy overlay set can print the notice without the panel file service.
        ld hl,msgRestart
        ld b,msgRestartEnd-msgRestart
        ld de,23<<8
        ld a,plugin.FnPrint
        call plugin.Call
waitRestart
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr z,waitRestart
restartShown
        ld a,plugin.ReasonEnd
        jp plugin.Exit
rescanDrivers
rescanStorage equ $+1
        ld a,0
        or plugin.ReasonRescanDrivers
        jp plugin.Exit
enable
        ld hl,"N"|"G"<<8
        ld e,"S"
        ld a,plugin.ValTag
        call plugin.Get
        dec l
        jp nz,notNeoGS
        bit 1,h
        jr z,firmware
        call canReplace
        jp c,busyStorage
firmware
        xor a
        out (dataPort),a
        ld a,#1D
        out (commandPort),a
        ld bc,longPoll
        call answerWait
        jp c,notNeoGS
        cp #8B
        jp nz,notNeoGS
        ld hl,image
        call upload
        jr c,restoreSound
        ld a,1
        ld (startedAdapter),a
checkCard
        ld a,#20
        call command
        jr c,restoreSound
        call cardWait
        jr c,cardWaitFailed
        or a
        jr z,cardReady
        ld hl,msgCard
        dec a
        jr z,cardFailed
        ld hl,msgInitialize
cardFailed
        ld a,(startedAdapter)
        or a
        jr z,error
        call unload
        jr c,restoreSound
        jr error
cardReady
        ld a,(rescanStorage)
        or a
        jr z,cardConfirmed
        call verifyCard
        jr c,cardFailed
cardConfirmed
        call breakPressed
        jp nz,switched
cancelled
        ld a,(startedAdapter)
        or a
        call nz,unload
        xor a
        jp plugin.Exit
cardWaitFailed
        cp cancelledWait
        jr z,cancelled
        jr restoreSound
breakPressed
        ld a,plugin.FnKey
        call plugin.Call
        cp keyBreak
        ret
existingCard
        call canReplace
        jr nc,checkCard
busyStorage
        ld hl,msgBusy
        jr error
canReplace
        ld a,h
        and plugin.TagRescan|plugin.TagFixedStorage
        cp plugin.TagRescan|plugin.TagFixedStorage
        scf
        ret nz
        ld a,plugin.RescanStorage
        ld (rescanStorage),a
        or a
        ret
        assert plugin.TagStorage == 1<<1 && plugin.TagFixedStorage == 1<<2
restoreSound
        ld a,#80
        out (boardControl),a
        ld hl,msgIo
        ld a,(rescan)
        or a
        jr z,error
        ld bc,msgIoEnd-msgIo-1
        ld e,plugin.PromptFlash
        ld a,plugin.FnPrompt
        call plugin.Call
        xor a
        ld (rescanStorage),a
        jp rescanDrivers
ioFailed
        ld hl,msgIo
        jr error
notNeoGS
        ld hl,msgNeoGS
error
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

commandPort     equ #BB
dataPort        equ #B3
boardControl    equ #33
longPoll        equ #C000
bytePoll        equ #0100
cardError       equ 4
cancelledWait   equ 5
keyBreak        equ 7           ;FnKey returns Edit's code for Break

msgBusy         db "Cannot switch from hard disk.",0
msgCard         db "No SD card.",0
msgRead         db "Cannot read NeoGS SD card.",0
msgFat          db "Only FAT supported.",0
msgInitialize   db "Cannot initialize NeoGS SD card.",0
msgNeoGS        db "Needs NeoGS.",0
msgRestart      db "Restart QC to see the change."
msgRestartEnd
msgIo           db "NeoGS did not respond.",0
msgIoEnd
rescan          db 0
startedAdapter  db 0

upload
        ; The firmware is already running. A reboot can stall on a legacy card.
        ld a,#32
        call command
        ret c
        ld a,#3A
        call command
        ret c
        xor a
        out (dataPort),a
        ld a,#14
        call command
        ret c
        ld a,4
        call send
        ret c
        xor a
        call send
        ret c
        ld a,#40
        call send
        ret c
        ld de,1024
uploadByte
        ld a,(hl)
        call send
        ret c
        inc hl
        dec de
        ld a,d
        or e
        jr nz,uploadByte
        xor a
        out (dataPort),a
        ld a,#13
        call command
        ret c
        ld a,#40
        call send
        ret c
        xor a
        jp command
delay
        dec bc
        ld a,b
        or c
        jr nz,delay
        ret
unload
        ld a,#F3
        jp command

command
        out (commandPort),a
        push bc
        ld bc,longPoll
commandWait
        in a,(commandPort)
        rrca
        jr nc,mailTaken
        dec bc
        ld a,b
        or c
        jr nz,commandWait
        jr mailTimeout

send
        out (dataPort),a
        push bc
        ld bc,bytePoll
sendWait
        in a,(commandPort)
        rlca
        jr nc,mailTaken
        dec bc
        ld a,b
        or c
        jr nz,sendWait
mailTimeout
        pop bc
ioError
        ld a,cardError
        scf
        ret
mailTaken
        pop bc
        ret

bootBytes       equ 11
bootCluster     equ 13
bootReserved    equ 14
bootFats        equ 16
bootSectors     equ 19
bootFatSize     equ 22
bootSectors32   equ 32
bootFatSize32   equ 36
bootSign        equ 510
partitionAt     equ 446
partitionBytes  equ 16
partitionType   equ 4
partitionLba    equ 8
partitions      equ 4

; Look for a FAT boot sector at block zero or in the primary partitions.
; The host validates the full volume geometry when it mounts the card.
verifyCard
        ld bc,0
        ld de,0
        call readSector
        ld hl,msgRead
        ret c
        call fatBoot
        ret z
        ld hl,sector+partitionAt
        ld de,partitionTable
        ld bc,partitions*partitionBytes
        ldir
        ld ix,partitionTable
        ld b,partitions
verifyPart
        ld a,(ix+partitionType)
        or a
        jr z,nextPart
        ld e,(ix+partitionLba)
        ld d,(ix+partitionLba+1)
        ld a,(ix+partitionLba+2)
        or d
        or e
        or (ix+partitionLba+3)
        jr z,nextPart
        push bc
        ld c,(ix+partitionLba+2)
        ld b,(ix+partitionLba+3)
        call readSector
        pop bc
        ld hl,msgRead
        ret c
        push bc
        call fatBoot
        pop bc
        ret z
nextPart
        ld de,partitionBytes
        add ix,de
        djnz verifyPart
        ld hl,msgFat
        scf
        ret

; FAT12, FAT16 and FAT32 use the same initial BPB. In exFAT these fields are zero.
fatBoot
        ld hl,(sector+bootSign)
        ld de,#AA55
        or a
        sbc hl,de
        jr nz,notFAT
        ld hl,(sector+bootBytes)
        ld de,512
        sbc hl,de
        jr nz,notFAT
        ld hl,(sector+bootReserved)
        ld a,h
        or l
        jr z,notFAT
        ld a,(sector+bootFats)
        or a
        jr z,notFAT
        ld a,(sector+bootCluster)
        or a
        jr z,notFAT
        ld b,a
        dec a
        and b
        jr nz,notFAT
        ld hl,(sector+bootSectors)
        ld a,h
        or l
        jr nz,fatSize
        ld hl,(sector+bootSectors32)
        ld de,(sector+bootSectors32+2)
        ld a,h
        or l
        or d
        or e
        jr z,notFAT
fatSize
        ld hl,(sector+bootFatSize)
        ld a,h
        or l
        jr nz,isFAT
        ld hl,(sector+bootFatSize32)
        ld de,(sector+bootFatSize32+2)
        ld a,h
        or l
        or d
        or e
        jr z,notFAT
isFAT
        xor a
        ret
notFAT
        or 1
        ret

; One WC/WCI read at BC:DE into sector.
readSector
        ld a,1
        out (dataPort),a
        ld a,#10
        call command
        ret c
        ld a,e
        call send
        ret c
        ld a,d
        call send
        ret c
        ld a,c
        call send
        ret c
        ld a,b
        call send
        ret c
        xor a
        out (commandPort),a
        call send
        ret c
        ld hl,sector
        ld de,512
        ld bc,longPoll
verifyByte
        in a,(commandPort)
        rlca
        jr c,verifyRead
        dec bc
        ld a,b
        or c
        jr nz,verifyByte
        jp ioError
verifyRead
        in a,(dataPort)
        ld (hl),a
        inc hl
        dec de
        ld a,d
        or e
        jp z,command
        ld bc,bytePoll
        jr verifyByte

; A card may take a second to start: six waits last longer at 14 MHz too.
cardWait
        ld d,6
cardWaitMore
        ld bc,0
        call answerWait
        ret nc
        push de
        call breakPressed
        pop de
        jr z,waitCancelled
        dec d
        jr nz,cardWaitMore
        jp ioError
waitCancelled
        ld a,cancelledWait
        scf
        ret
answerWait
        in a,(commandPort)
        and #81
        cp #80
        jr z,answer
        dec bc
        ld a,b
        or c
        jr nz,answerWait
        jp ioError
answer
        in a,(dataPort)
        or a
        ret
image
        include "adapter.asm"
fileEnd
sector          equ fileEnd
partitionTable  equ sector+512
Size            equ partitionTable+partitions*partitionBytes-plugin.At+64
        savebin "NGSD",plugin.At,fileEnd-plugin.At
        endmodule
