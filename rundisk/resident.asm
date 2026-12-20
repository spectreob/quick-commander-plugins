; The virtual disk switches W0 to RAM after a controller access inside TR-DOS.
; The restart at the next PC takes us to the handler. A verified OUT/RET in the
; real ROM switches W0 back and returns to the interrupted instruction stream.
residentImage
        disp 0
        ds #20
        jp dispatch
        ds #38-$
        ei
        reti
        ds #800-$
dispatch
        ld (gameHL),hl
        pop hl
        dec hl
        ld (resume),hl
        dec hl
        dec hl                 ;the controller instruction, two bytes
        ld (site),hl
        ld (gameSP),sp
        ld sp,stack
        ld (gameBC),bc
        ld (gameDE),de
        ld (gameIX),ix
        push af
        pop bc
        ld (gameAF),bc
        ld a,i
        di
        ld hl,escape
        jp po,setExit
        dec hl                 ;EI immediately before the OUT that restores ROM
setExit
        ld (exitAddress),hl
        ld de,(site)
        ld a,d
        cp #3F
        jr nz,findSite
        ld a,e
        cp low sectorIn
        jp z,readLoop
        cp low sectorOut
        jp z,writeLoop
        cp #D7
        jp z,readFromPoll
        cp #BC
        jp z,writeFromPoll
findSite
        ld ix,romSites
        ld b,siteCount
findNext
        ld a,(ix)
        cp e
        jr nz,findSkip
        ld a,(ix+1)
        cp d
        jr z,siteFound
findSkip
        inc ix
        inc ix
        inc ix
        inc ix
        djnz findNext
        jr finish
siteFound
        ld a,(ix+2)
        ld c,(ix+3)
        cp #D3
        jr z,outA
        cp #DB
        jr z,inA
        ld a,(gameBC)
        ld c,a
        ld a,(ix+3)
        cp #60
        jr z,inH
        cp #51
        jr nz,outA
        ld a,(gameDE+1)
        jr outKnown
outA
        ld a,(gameAF+1)
outKnown
        call writeRegister
        jr finish
inA
        call readRegister
        ld (gameAF+1),a
        jr finish
inH
        call readRegister
        ld (gameHL+1),a
        or a
        push af
        pop hl
        ld a,(gameAF)
        and 1
        or l
        ld (gameAF),a
finish
        ld sp,(gameSP)
        ld hl,(resume)
        push hl
        ld hl,(gameAF)
        push hl
        pop af
        ld hl,(gameHL)
        ld bc,(gameBC)
        ld de,(gameDE)
        ld ix,(gameIX)
exitAddress equ $+1
        jp escape

readRegister
        ld hl,wdTrack
        ld a,c
        cp #3F
        jr z,register
        inc hl
        cp #5F
        jr z,register
        inc hl
        cp #7F
        jr z,register
        cp #FF
        jr nz,status
        ld hl,wdSignals
        ld a,(hl)
        ld (hl),#FF
        ret
status
        ld hl,wdStatus
        ld a,(wdIndexMask)
        xor (hl)
        ld (hl),a
register
        ld a,(hl)
        ret

writeRegister
        ld b,a
        ld a,c
        cp #1F
        ld a,b
        jr z,command
        ld hl,wdTrack
        ld a,c
        cp #3F
        jr z,writeValue
        inc hl
        cp #5F
        jr z,writeValue
        inc hl
        cp #7F
        jr z,writeValue
        ld a,b
        ld (wdControl),a
        ret
writeValue
        ld (hl),b
        ret
command
        ld (wdCommand),a
        ld hl,wdStatus
        ld (hl),0
        ld b,a
        ld a,#FF
        ld (wdSignals),a
        ld a,2
        ld (wdIndexMask),a
        ld a,b
        cp #80
        jr nc,transfer
        cp #10
        jr c,restoreTrack
        cp #20
        jr c,seekTrack
        bit 6,a
        jr z,lastDirection
        and #20
        ld (wdDirection),a
        ld a,b
lastDirection
        bit 4,a
        ret z
        ld a,(wdDirection)
        or a
        ld a,(wdTrack)
        jr nz,stepBack
        inc a
        jr nz,trackSet
        ret
stepBack
        or a
        ret z
        dec a
        jr trackSet
seekTrack
        ld a,(wdData)
        jr trackSet
restoreTrack
        xor a
trackSet
        ld (wdTrack),a
        or a
        ret nz
        ld a,4
        ld (wdStatus),a       ;head at track 0
        ret
transfer
        ld b,a
        xor a
        ld (wdIndexMask),a
        ld a,b
        and #F0
        cp #D0
        ret z
        ld a,#7F              ;DRQ before the ROM's transfer loop
        ld (wdSignals),a
        ret

readFromPoll
        ld a,(wdSignals)
        cp #7F
        jp nz,findSite
        ld hl,(gameHL)
        inc hl
        ld (gameHL),hl
readLoop
        ld hl,readDone
        ld (resume),hl
        call bufferAddress
        jp c,transferError
        ld a,(wdCommand)
        and #F0
        cp #C0
        jr z,readAddress
        cp #80
        jp nz,transferError
        push hl
        call mediaAddress
        pop de
        jp c,transferError
        push de
        ld de,sectorBuffer
        ld bc,256
        ldir
        call mediaBack
        pop de
        ld hl,sectorBuffer
        ld bc,256
        ldir
        ex de,hl
        jr transferDone
readAddress
        ld a,(wdTrack)
        ld (hl),a
        inc hl
        call side
        ld (hl),a
        inc hl
        ld a,1
        ld (hl),a
        inc hl
        ld (hl),1
        inc hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        jr transferDone

writeFromPoll
        ld a,(wdSignals)
        cp #7F
        jp nz,findSite
        ld hl,(gameHL)
        inc hl
        ld (gameHL),hl
writeLoop
        ld hl,writeDone
        ld (resume),hl
        call bufferAddress
        jp c,transferError
        ld de,sectorBuffer
        ld bc,256
        ldir
        push hl
        call mediaAddress
        jr c,writeError
        ex de,hl
        ld hl,sectorBuffer
        ld bc,256
        ldir
        call mediaBack
        pop hl
transferDone
        ld (gameHL),hl
        xor a
        ld (gameBC+1),a
        ld (wdStatus),a
        dec a
        ld (wdSignals),a
        ld hl,#8080           ;the ROM's INTRQ test has just completed
        ld (gameAF),hl
        jp finish
writeError
        pop hl
transferError
        ld a,#10
        ld (wdStatus),a    ;record not found
        ld a,#FF
        ld (wdSignals),a
        jp finish
bufferAddress
        ld hl,(gameHL)
        dec hl                ;INI/OUTI has already advanced once
        ld a,h
        cp #40
        ret c
        cp #FF
        ccf
        ret nc
        ld a,l
        or a
        ret z
        scf
        ret

; 4 sides in each 16 KiB bank, 16 256-byte sectors per side.
mediaAddress
        ld a,(wdTrack)
        cp 80
        ccf
        ret c
        add a,a
        ld d,a
        call side
        or d
        ld d,a
        ld a,(wdSector)
        dec a
        cp 16
        ccf
        ret c
        ld e,a
        ld a,d
        and 3
        rlca
        rlca
        rlca
        rlca
        or e
        or #C0
        ld h,a
        ld l,0
        ld a,d
        rrca
        rrca
        and #3F
        add a,#C0
        ld d,a
        ld bc,#13AF
        in a,(c)
        ld (gamePage),a
        out (c),d
        or a
        ret
mediaBack
        ld bc,#13AF
        ld a,(gamePage)
        out (c),a
        ret
side
        ld a,(wdControl)
        cpl
        and #10
        rlca
        rlca
        rlca
        rlca
        ret

resume      dw 0
site        dw 0
gameSP      dw 0
gameAF      dw 0
gameBC      dw 0
gameDE      dw 0
gameHL      dw 0
gameIX      dw 0
gamePage    db 0
wdControl   db #3E
wdDirection db 0
wdTrack     db 0
wdSector    db 1
wdData      db 0
wdStatus    db 0
wdIndexMask db 0
wdSignals   db #FF
wdCommand   db 0

        include "sites.asm"
        ds 32
stack
sectorBuffer
        ds 256
residentEnd
        ent
residentSize equ residentEnd
        assert residentEnd <= escape-1
