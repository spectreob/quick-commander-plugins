; SPDX-License-Identifier: MIT (see LICENSE)
        device ZXSPECTRUM128
        include "../plugin.asm"
        module runcode
        org plugin.At
        pluginHeader fileSize,plugin.KindRun,0,plugin.MachineDirectPaging,0,0

headerSize      equ 17
window          equ #C000
headerType      equ window+8
headerStart     equ window+9
headerLength    equ window+11
headerSectors   equ window+13
headerChecksum  equ window+15
programMin      equ #6000

start
        ld a,(ix+plugin.BlockExtension)
        cp "$"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "C"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+2)
        cp " "
        jp nz,refuse
        ld a,(ix+plugin.BlockLength)
        cp headerSize
        jp nz,badHeader
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,badHeader
        ld a,(ix+plugin.BlockLength+1)
        or a
        jp z,badHeader
        ld a,(headerType)
        and #DF
        cp "C"
        jp nz,refuse

        ld hl,0
        ld de,window
        ld b,headerSize-2
sumByte
        ld a,(de)
        add a,l
        ld l,a
        jr nc,sumNext
        inc h
sumNext
        inc de
        djnz sumByte
        add a,h                 ;HL = 257 * the sum of the first 15 bytes
        ld h,a
        ld bc,105
        add hl,bc
        ld de,(headerChecksum)
        or a
        sbc hl,de
        jp nz,badHeader

        ld hl,(headerStart)
        ld a,h
        cp high programMin
        jp c,lowAddress
        ld (stubImage+destination-stub),hl
        ld (finalImage+program-final),hl
        ld de,(headerLength)
        ld a,d
        or e
        jp z,badHeader
        ld (stubImage+remaining-stub),de
        add hl,de
        jr nc,rangeFits
        ld a,h
        or l
        jp nz,badHeader
rangeFits
        ld (stubImage+programEnd-stub),hl

        ld a,e
        add a,#FF
        ld a,d
        adc a,0
        cp (ix+plugin.BlockLength+1)
        jp nz,badHeader
        ld b,a
        ld hl,(headerSectors)
        ld a,h
        or l
        jr z,countFits          ;the size is authoritative when the count is absent
        ld a,b
        cp h
        jr nz,oldCount
        ld a,l
        or a
        jr z,countFits
oldCount
        ld a,b
        cp l
        jr nz,badHeader
        ld a,h
        or a
        jr nz,badHeader
countFits
        push bc
        call RunConfirm
        pop bc
        jr nz,cancel
        push bc
        call NeoGsAsk
        pop bc
        ld a,b
        and #C0
        rlca
        rlca
        inc a                   ;the header adds 17 bytes beyond whole sectors
        ld c,a
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp c
        jr c,noMemory

        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr z,ready
        call LoadingAgain
        ld b,(ix+plugin.BlockLength+1)
        ld c,headerSize
        ld hl,0
        ld d,l
        push bc
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        jr c,readError
        or a
        sbc hl,bc
        jr nz,readError
        ld a,plugin.FnCloseRead
        call plugin.Call
        jr c,readError
ready
        ld hl,0
        ld a,plugin.ValRamDisk
        call plugin.Put
        jr c,readError
        ld a,plugin.FnScreenMain
        call plugin.Call
leave
        di
        call NeoGsSound
        ld hl,stubImage
        ld de,stub
        ld bc,stubSize
        ldir
        ld hl,finalImage
        ld de,final
        ld bc,finalSize
        ldir
        jp stub

cancel
        xor a
        jp plugin.Exit
refuse
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
badHeader
        ld hl,badText
        jr tell
lowAddress
        ld hl,addressText
        jr tell
noMemory
        ld hl,memoryText
        jr tell
readError
        ld hl,readText
tell
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

badText         db "Bad Hobeta file.",0
addressText     db "Code starts below #6000.",0
memoryText      db "Not enough memory.",0
readText        db "Cannot read Hobeta file.",0
        define ASK_SOURCE_AGAIN
        include "../common/run-confirm.asm"
        include "../common/neogs-sound.asm"

; The 128K paging table excludes bank 0 from the plugin's pages. Bounce through the first pixel row's memory so
; the same loop can write both the fixed banks and bank 0. No reads from the medium after this point.
stubImage
        disp #5D3B
stub
        ld sp,#5FE8
        ld hl,programMin
        ld de,window
        call clearRange
nextChunk
sourcePage equ $+1
        ld a,0
        call plugin.PageIn
source equ $+1
        ld hl,window+headerSize
        xor a
        sub l
        ld c,a
        ld b,0
        jr nz,chunkLimit
        inc b
chunkLimit
        ex de,hl
remaining equ $+1
        ld hl,0
        or a
        sbc hl,bc
        jr nc,chunkSized
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
chunkSized
        ld (remaining),hl
        ex de,hl
        push bc
        ld de,#4000
        ldir
        ld a,h
        or a
        jr nz,sourceReady
        ld h,high window
        ld a,(sourcePage)
        inc a
        ld (sourcePage),a
sourceReady
        ld (source),hl
        xor a
        call plugin.BankIn
        pop bc
        ld hl,#4000
destination equ $+1
        ld de,0
        ldir
        ld (destination),de
        ld hl,(remaining)
        ld a,h
        or l
        jr nz,nextChunk

        ld hl,(program)
        ld a,h
        cp high window
        jr c,afterPrefix
        ex de,hl
        ld hl,window
        call clearRange
afterPrefix
programEnd equ $+1
        ld hl,0
        ld a,h
        or l
        jr z,clearScreen
        ld a,h
        cp high window
        jr nc,tail
        ld hl,window
tail
        ld de,0
        call clearRange
clearScreen
        ld hl,#4000
        ld de,#5B00
        call clearRange
        jp final
; Clear HL through DE-1, including a range ending at #10000 (DE=0).
clearRange
        push hl
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld a,b
        or c
        ret z
        xor a
        ld (hl),a
        dec bc
        ld a,b
        or c
        ret z
        ld d,h
        ld e,l
        inc de
        ldir
        ret
stubSize        equ $-stub
        ent
        assert stub+stubSize < #5F00

finalImage
        disp #5B80
final
        ld bc,#6000-stub-1
        ld hl,stub
        ld de,stub+1
        ld (hl),0
        ldir                    ;the loader and its old stack, as after a disk code load
        ld sp,#5FE8
        ld a,#C9
        ld (#5CC2),a            ;TR-DOS may call the BASIC ROM again
        xor a
        out (#FE),a
        ld a,#3F
        ld i,a
        ld iy,#5C3A
        ld hl,#2758
        exx
        im 1
program equ $+2
        ld ix,0
        ei
        jp (ix)
finalSize       equ $-final
        ent
        assert final+finalSize <= plugin.PageIn

fileEnd
fileSize        equ fileEnd-plugin.At+160 ;stack and interrupts
        savebin "RUNCODE",plugin.At,fileEnd-plugin.At
        endmodule
