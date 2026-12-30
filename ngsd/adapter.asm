; SPDX-License-Identifier: MIT
; NeoGS-side WC/WCI transport. Command #21 reports completion to a QC host.
; Command #23, the firmware's count of its 32K pages, gets 0: no memory for sound here. The firmware counts 0 too while
; it starts, so a second byte follows, the adapter's sign.
        module adapter
        disp #4000

commandIn       equ #01
dataIn          equ #02
dataOut         equ #03
mailStatus      equ #04
commandAck      equ #05
config          equ #0F
spiControl      equ #11
cardStatus      equ #12
spiOut          equ #13
spiIn           equ #14         ;reads the previous byte and starts a 16 T-state transfer
sector          equ #5000
sign            equ "Q"

entry
        di
        ld sp,#5FF0
        xor a
        out (config),a
        in a,(commandAck)
idle
        in a,(mailStatus)
        rrca
        jr nc,idle      ;wait for a new request, including an overwrite of an unknown command
        in a,(commandIn)
        or a
        jp z,ackIdle
        cp #F3
        jp z,leave
        cp #F4
        jp z,leave
        cp #20
        jp z,find
        cp #21
        jp z,report
        cp #23
        jp z,identify
        cp #10
        jr z,transfer
        cp #12
        jr nz,idle
transfer
        ld (direction),a
        in a,(commandAck)
        ld hl,count
        ld b,5
parameter
        call receive
        jr c,failed
        ld (hl),a
        inc hl
        djnz parameter
        call receive    ;WC/WCI writes one dummy byte after the LBA, with command zero
        jr c,failed
        in a,(commandAck)
block
        call present
        jr c,failed
        ld a,(ready)
        or a
        jr z,failed
        ld a,(direction)
        cp #12
        jr z,writeBlock
        call readSector
        jr c,failed
        ld hl,sector
        ld bc,512
sendBlock
        ld a,(hl)
        call send
        jr c,failed
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,sendBlock
        jr nextBlock
writeBlock
        ld hl,sector
        ld bc,512
receiveBlock
        call receive
        jr c,failed
        ld (hl),a
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,receiveBlock
        call writeSector
        jr c,failed
nextBlock
        ld hl,count
        dec (hl)
        jr z,done
        inc hl
        ld b,4
advance
        inc (hl)
        jr nz,block
        inc hl
        djnz advance
        jr failed
done
        xor a
        jr finish
failed
        ld a,1
finish
        ld (result),a
        call deselect
        jp idle
ackIdle
        in a,(commandAck)
        jp idle
leave
        call deselect
        in a,(commandAck)
        jp 0
find
        in a,(dataIn)   ;an answer the host has left: it would be taken for this one's
        in a,(commandAck)
        xor a
        ld (ready),a
        call initialize
        push af
        call deselect
        pop af
        call send
        jp idle
report
        in a,(commandAck)
        ld a,(result)
        or #A0
        call send
        jp idle
identify
        in a,(dataIn)
        in a,(commandAck)
        xor a
        call send
        ld a,sign
        call send
        jp idle

; Bit 7 is shared by the two directions. Preserve the byte and the caller's counters.
send
        push af
        push hl
        ld hl,#8000
sendWait
        in a,(mailStatus)
        rlca
        jr nc,sendReady
        dec hl
        ld a,h
        or l
        jr nz,sendWait
        pop hl
        pop af
        scf
        ret
sendReady
        pop hl
        pop af
        out (dataOut),a
        or a
        ret
receive
        push hl
        ld hl,#8000
receiveWait
        in a,(mailStatus)
        rlca
        jr c,receiveReady
        dec hl
        ld a,h
        or l
        jr nz,receiveWait
        pop hl
        scf
        ret
receiveReady
        pop hl
        in a,(dataIn)
        or a
        ret

present
        in a,(cardStatus)
        and 2
cardDetect equ $+1
        cp 0
        ret z
        scf
        ret
deselect
        ld a,#81
        out (spiControl),a
        ld a,#FF
        out (spiOut),a
        ret
select
        ld a,1
        out (spiControl),a
        ld a,#FF
        out (spiOut),a
        ret

; Send a command packet from HL. Read at most 16 bytes for R1.
packet
        call deselect
        call select
        ld b,6
packetByte
        ld a,(hl)
        out (spiOut),a
        inc hl
        djnz packetByte
        ld b,16
reply
        in a,(spiIn)
        or a
        ret p
        djnz reply
        scf
        ret

initialize
        xor a
        ld (blockAddress),a
        call deselect
        ld b,12
clocks
        out (spiOut),a
        djnz clocks
        ld e,32
goIdle
        ld hl,cmd0
        call packet
        cp 1
        jr z,ifCond
        dec e
        jr nz,goIdle
        ld a,1                  ;no response to reset
        ret
ifCond
        ld hl,cmd8
        call packet
        jr c,initFailed
        cp 5                    ;idle + illegal command: SD 1.x or MMC
        jr z,legacy
        cp 1
        jr nz,initFailed
        in a,(spiIn)
        nop
        nop
        in a,(spiIn)
        nop
        nop
        in a,(spiIn)
        cp 1
        jr nz,initFailed
        in a,(spiIn)
        cp #AA
        jr nz,initFailed
        ld a,#40                ;HCS only when CMD8 succeeded
        jr activateMode
legacy
        xor a
activateMode
acmdHcs equ acmd41+1
        ld (acmdHcs),a
        ld de,7168
activate
        ld hl,cmd55
        call packet
        jr c,initFailed
        cp 5
        jr z,tryMmc
        cp 2
        jr nc,initFailed
        ld hl,acmd41
        call packet
        jr c,initFailed
        or a
        jr z,sdReady
        cp 1
        jr nz,initFailed
        call activateDelay
        jr nz,activate
initFailed
        ld a,2                  ;the card answered reset but did not initialize
        scf
        ret
tryMmc
        ld a,(acmdHcs)
        or a
        jr nz,initFailed
mmc
        ld hl,cmd1
        call packet
        jr c,initFailed
        or a
        jr z,setBlock
        cp 1
        jr nz,initFailed
        call activateDelay
        jr nz,mmc
        jr initFailed
activateDelay
        ld b,0
activateWait
        djnz activateWait
        dec de
        ld a,d
        or e
        ret
sdReady
        ld a,(acmdHcs)
        or a
        jr z,setBlock
        ld hl,cmd58
        call packet
        jr c,initFailed
        or a
        jr nz,initFailed
        in a,(spiIn)
        ld c,a
        nop
        in a,(spiIn)
        nop
        nop
        in a,(spiIn)
        nop
        nop
        in a,(spiIn)
        ld a,c
        and #40
        ld (blockAddress),a
        jr nz,initialized
setBlock
        ld hl,cmd16
        call packet
        jr c,initFailed
        or a
        jr nz,initFailed
initialized
        in a,(cardStatus)       ;compare with this sample on either socket polarity
        and 2
        ld (cardDetect),a
        ld a,1
        ld (ready),a
        xor a
        ret

; Form a big-endian argument from the little-endian LBA. SDSC uses bytes.
sectorCommand
        ld (ioPacket),a
        ld hl,(lba)
        ld de,(lba+2)
        ld a,(blockAddress)
        or a
        jr nz,addressReady
        ld b,9
byteAddress
        add hl,hl
        rl e
        rl d
        ret c
        djnz byteAddress
addressReady
        ld a,d
        ld (ioPacket+1),a
        ld a,e
        ld (ioPacket+2),a
        ld a,h
        ld (ioPacket+3),a
        ld a,l
        ld (ioPacket+4),a
        ld hl,ioPacket
        call packet
        or a
        ret z
        scf
        ret

readSector
        ld a,#51
        call sectorCommand
        ret c
        ld hl,0
readToken
        in a,(spiIn)
        cp #FE
        jr z,readData
        inc a
        jp nz,initFailed
        dec hl
        ld a,h
        or l
        jr nz,readToken
        scf
        ret
readData
        ld hl,sector
        ld bc,spiIn
        inir
        nop
        inir
        nop
        in a,(spiIn)
        nop
        nop
        in a,(spiIn)
        call present
        ret c
        or a
        jp deselect

writeSector
        ld a,#58
        call sectorCommand
        ret c
        ld a,#FE
        out (spiOut),a
        ld hl,sector
        ld bc,spiOut
        otir
        nop
        otir
        ld a,#FF
        out (spiOut),a
        nop
        nop
        out (spiOut),a
        ld b,16
writeReply
        in a,(spiIn)
        cp #FF
        jr nz,writeToken
        djnz writeReply
        scf
        ret
writeToken
        and #1F
        cp 5
        jp nz,initFailed
        ld de,4
        ld hl,0
writeBusy
        in a,(spiIn)
        inc a
        jr z,writeComplete
        dec hl
        ld a,h
        or l
        jr nz,writeBusy
        dec e
        jr nz,writeBusy
        scf
        ret
writeComplete
        call present
        ret c
        or a
        jp deselect

cmd0    db #40,0,0,0,0,#95
cmd1    db #41,0,0,0,0,#FF
cmd8    db #48,0,0,1,#AA,#87
cmd55   db #77,0,0,0,0,#FF
acmd41  db #69,0,0,0,0,#FF
cmd58   db #7A,0,0,0,0,#FF
cmd16   db #50,0,0,2,0,#FF
ioPacket db 0,0,0,0,0,#FF
ready   db 0
blockAddress db 0
result  db 1
direction db 0
count   db 0
lba     dd 0
codeEnd
        assert codeEnd-entry <= 1024
        defs 1024-(codeEnd-entry),0
        ent
        endmodule
