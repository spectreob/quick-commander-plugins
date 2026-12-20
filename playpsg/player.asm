; SPDX-License-Identifier: MIT (see LICENSE)
;
; PSG player for the shared music view. Each Play consumes one recorded frame. It writes the events in order,
; including repeated writes to R13, and keeps the original register values for a pause or a change of channel order.

Init
        ld hl,(fileLength)
        ld (remaining),hl
        ld a,(fileLength+2)
        ld (remaining+2),a
        ld hl,0
        ld (delay),hl
        ld (CurrentPosition),hl
        xor a
        ld (atEnd),a
        call windowSize
        ld bc,(block)
        ld a,b
        or c
        jr z,firstWindow        ;already in the first window
        ld b,h
        ld c,l
        ld hl,0
        ld (block),hl
        call readBlock
        jp c,readError
        ld h,b
        ld l,c
firstWindow
        ld a,(headerBytes)
        ld e,a
        ld d,0
        or a
        sbc hl,de
        jp c,incomplete
        jp z,incomplete
        ld (windowLeft),hl
        ld hl,File
        add hl,de
        ld (cursor),hl
        ld hl,image
        ld de,image+1
        ld bc,AyRegisters-1
        ld (hl),0
        ldir
        ld a,#C0
        ld (image+AyMixer),a
        ld bc,ports.AyRegister
        ld a,#FF
        out (c),a               ;the first chip on a TurboSound
        call restoreOutput
        ld d,AyEnvelopeShape
        ld e,0
        call writePort
        call byteNext
        cp FrameMark
        jr z,oneFrame
        cp WaitMark
        jp nz,incomplete
        call byteNext
        jp c,argumentMissing
        jr waitMany

Play
        ld a,(atEnd)
        or a
        jr z,playOne
        ld hl,Setup
        bit 0,(hl)
        jr nz,noLoop
        call Init
playOne
        ld a,(Setup)
        and 12
        ld hl,outputOrder
        cp (hl)
        call nz,restoreOutput   ;resume after Mute, or remap a sustained note after C
        ld hl,(delay)
        ld a,h
        or l
        jr z,command
        dec hl
        ld (delay),hl
        ld a,h
        or l
        ret nz

command
        call byteNext
        jr c,readEnd
        cp FrameMark
        jr z,oneFrame
        cp EndMark
        jr z,finished
        push af
        call byteNext
        pop bc                  ;B: command, A: argument (or read error)
        jr c,argumentMissing
        ld e,a
        ld a,b
        cp WaitMark
        jr z,moreFrames
        cp AyRegisters          ;entries for I/O and other hardware have an argument too
        jr nc,command
        ld d,a
        call writeEvent
        jr command

oneFrame
        ld hl,1
        jr delaySet
moreFrames
        ld a,e
        or a
        jr z,command
waitMany
        ld h,0
        ld l,a
        add hl,hl
        add hl,hl               ;four frames per unit
delaySet
        ld (delay),hl
        jp position

readEnd
        cp plugin.ErrEnd
        jr nz,readError
finished                        ;the last writes sound until the next quark
        ld a,1
        ld (atEnd),a
        jp position
noLoop
        set 7,(hl)              ;the shared view's next file
        ret

argumentMissing
        cp plugin.ErrEnd
        jr nz,readError
incomplete
        call Mute
        ld hl,truncatedText
        jr errorText
readError
        call Mute
loadError
        ld hl,0                 ;QC has the error from FnRead
errorText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

; byteNext returns the stream's next byte, or CF with ErrEnd at its declared length. Spoils BC, DE, HL.
byteNext
        ld hl,(windowLeft)
        ld a,h
        or l
        call z,refill
        ret c
        dec hl
        ld (windowLeft),hl
        ld hl,(cursor)
        ld a,(hl)
        inc hl
        ld (cursor),hl
        or a
        ret

; refill reads the next window. Out: HL bytes in this window; CF as byteNext.
refill
        call windowSize
        ld a,h
        or l
        ld a,plugin.ErrEnd
        jr z,streamEnd
        push hl
        ld hl,(block)
        ld de,WindowBytes/256
        add hl,de
        ld (block),hl
        pop bc
        call readBlock
        ret c
        ld h,b
        ld l,c
        ld de,File
        ld (cursor),de
        ld a,h
        or l
        ret nz
        ld a,plugin.ErrEnd
streamEnd
        scf
        ret

; readBlock pages in held data or reads BC bytes from file block HL, muting the AY while the medium is busy.
; On success BC is the byte count.
readBlock
        ld a,(FileEsx)
        cp plugin.InPages
        jr z,pageBlock
        push hl
        push bc
        call Mute
        pop bc
        pop hl
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        ret c
        push bc
        call restoreOutput
        pop bc
        or a
        ret
pageBlock
        ld a,l                  ;blocks #00, #40, #80 and #C0: logical pages 0 to 3
        rlca
        rlca
        and 3
        jp PageIn

; loadPages starts with page 0 and checks how many pages the remaining bytes need. Pages 1-3 are read from
; the final one back, so B is also the destination page. Return with page 0 ready for Init.
loadPages
        cp plugin.InPages
        ret z
        ld a,(remaining+2)
        or a
        ret nz
        ld hl,(remaining)
        dec hl
        ld a,h
        cp #C0                  ;the rest is empty or longer than 48K
        ret nc
        rlca
        rlca
        and 3
        inc a
        ld b,a                  ;last page
        inc a                   ;number of pages, including page 0
        call HasPages
        ret c
loadPage
        push bc
        ld d,b
        ld a,b
        rrca
        rrca
        ld h,a
        ld l,0
        ld bc,WindowBytes
        call ReadFrom
        pop bc
        jp c,loadError
        djnz loadPage
        ld a,plugin.InPages
        ld (FileEsx),a
        xor a
        jp PageIn

; windowSize takes at most 16K from remaining (24 bits) and returns its size in HL. Spoils AF, BC.
windowSize
        ld hl,(remaining)
        ld bc,WindowBytes
        xor a
        sbc hl,bc
        ld a,(remaining+2)
        sbc a,0
        jr c,lastWindow
        ld (remaining),hl
        ld (remaining+2),a
        ld h,b
        ld l,c
        ret
lastWindow
        ld hl,(remaining)
        ld bc,0
        ld (remaining),bc
        ret

; writeEvent stores a register's original value, then directs the single write to the chosen channel.
writeEvent
        ld a,d
        cp AyMixer
        jr nz,valueSaved
        ld a,e
        or #C0                  ;the mixer's I/O bits stay as QC's at rest
        ld e,a
valueSaved
        ld hl,image
        ld c,d
        ld b,0
        add hl,bc
        ld (hl),e
        ld a,(outputOrder)
        or a
        jr z,writePort
        ld hl,acbMap
        ld c,%00010010          ;lower mixer bits in the pairs for B and C
        cp 4
        jr z,mapChosen
        ld hl,bacMap
        ld c,%00001001          ;lower mixer bits in the pairs for A and B
mapChosen
        ld a,d
        cp AyMixer
        jr z,mapMixer
        ld c,d
        add hl,bc
        ld d,(hl)
        jr writePort
mapMixer
        ld a,e
        rrca
        xor e
        and c                   ;the bits that differ in each pair
        ld c,a
        add a,a
        xor c
        xor e
        ld e,a
writePort
        ld bc,ports.AyRegister
        out (c),d
        ld b,high ports.AyData
        out (c),e
writeDone
        ret

; Restore sustained notes after a pause or a channel-order change without restarting the envelope.
restoreOutput
        ld a,(Setup)
        and 12
        ld (outputOrder),a
        ld hl,image
        ld de,imageOut
        ld bc,AyRegisters
        ldir
        ld a,#80
        ld (imageOut+AyEnvelopeShape),a
        ld ix,imageOut
        jp OutputChip

Mute
        ld a,#FF
        ld (outputOrder),a
        ld d,AyMixer
        ld e,a
        call writePort
        ld d,AyVolumeA
muteVolume
        ld e,0
        call writePort
        inc d
        ld a,d
        cp AyVolumeC+1
        jr c,muteVolume
        ret

; The position bar covers the file in groups of 256-byte blocks, scaled to at most 255 positions.
countPositions
        ld a,(fileLength)
        or a
        ld hl,(fileLength+1)
        jr nz,positions
        dec hl                  ;the block of the last byte
positions
        ld b,0
positionScale
        ld a,h
        or a
        jr nz,positionsHalve
        ld a,l
        cp #FF
        jr nz,positionsSet
positionsHalve
        srl h
        rr l
        inc b
        jr positionScale
positionsSet
        inc a
        ld (positionCount),a
        ld a,b
        ld (blockShift),a
        ret

position
        ld a,(cursor+1)
        sub high File           ;0..64, including a cursor wrapped after the last byte of a window
        ld e,a
        ld d,0
        ld hl,(block)
        add hl,de
        ld a,(blockShift)
        or a
        jr z,positionSet
        ld b,a
positionHalve
        srl h
        rr l
        djnz positionHalve
positionSet
        ld (CurrentPosition),hl
        ret

acbMap
        db 0,1,4,5,2,3,6,7,8,10,9,11,12,13
bacMap
        db 2,3,0,1,4,5,6,7,9,8,10,11,12,13
truncatedText
        db "Incomplete PSG even","t"+#80

fileLength
        db 0,0,0
headerBytes
        db 0
remaining
        db 0,0,0                ;bytes beyond the current window
windowLeft
        dw 0
cursor
        dw 0
block
        dw 0                    ;the window's file offset in 256-byte blocks
delay
        dw 0
atEnd
        db 0
outputOrder
        db 0
image
        ds AyRegisters
imageOut
        ds AyRegisters
positionCount
        db 0
blockShift
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
