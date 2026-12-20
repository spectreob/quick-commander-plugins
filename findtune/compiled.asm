; SPDX-License-Identifier: MIT (see LICENSE)
;
; Player signatures and lengths from Ay_Emul by Sergey Bulba (Players.pas).
; A signature selects the candidate offsets. The corresponding module check still has to pass.
playerMax       equ 1909
maskSkip        equ #FF

tryPlayer
        ld hl,(StructureLimit)
        ld de,1191+12           ;the shortest player and a module header
        or a
        sbc hl,de
        ret c
        ld de,stpMask
        call matchPlayer
        jr z,tryStp
        ld de,stcMask
        call matchPlayer
        jr z,tryStc
        ld de,ascMask1
        call matchPlayer
        jr z,tryAsc
        ld de,ascMask2
        call matchPlayer
        jr z,tryAsc
        ld de,ascMask3
        call matchPlayer
        jr z,tryAsc
        ld de,ascMask4
        call matchPlayer
        ret nz
tryAsc
        ld hl,ascLengths
        ld de,checkAsc
        jr tryOffsets
tryStc
        ld hl,stcLengths
        ld de,checkStc
        jr tryOffsets
tryStp
        ld hl,stpLengths
        ld de,checkStp
tryOffsets
        ld (playerLengths),hl
        ld (playerCheck),de
        call fetchPlayerTail
playerNext
        ld hl,(playerLengths)
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld (playerLengths),hl
        ld a,b
        or c
        ret z
        call shiftModule
        jr nc,playerNext
        call checkPlayerModule
        jp c,formatFound
        call unshiftModule
        jr playerNext

checkPlayerModule
        ld hl,(playerCheck)
        jp (hl)

; Mask bytes match literally, except #FF followed by the number of bytes to skip (0 ends the mask).
; Each caller has at least 1191+12 bytes in the original window; the masks are at most 96 bytes.
matchPlayer
        ld a,(de)
        inc de
        ld h,high Window
        ld l,a
maskNext
        ld a,(de)
        inc de
        cp maskSkip
        jr z,maskGap
        cp (hl)
        ret nz
        inc hl
        jr maskNext
maskGap
        ld a,(de)
        inc de
        or a
        ret z
        add a,l
        ld l,a                  ;the masks are within the first 256 bytes
        jr maskNext

; Keep the start of the second window if the file is that long, once per matching player.
fetchPlayerTail
        ld hl,(lengthBlocks)
        ld a,h
        or a
        jr nz,tailMaximum
        ld h,l
        ld a,(lengthLow)
        ld l,a
        ld de,WindowSize
        or a
        sbc hl,de
        ret c
        ret z
        ld de,playerMax
        or a
        sbc hl,de
        add hl,de
        jr c,tailCount
tailMaximum
        ld hl,playerMax
tailCount
        ld (playerTailLength),hl
        ld b,h
        ld c,l
        ld a,(paged)
        or a
        jr nz,tailPaged
        ld hl,WindowSize/256
        ld d,high playerTail
        call readInto
        ld (playerTailLength),bc
        ret
tailPaged
        push bc
        ld l,1
        ld a,plugin.FnPage
        call plugin.Call
        pop bc
        ld hl,Window
        ld de,playerTail
        ldir
        xor a
        jp PageIn

; Save the player prefix and bring the candidate to Window as required by the shared header checks.
shiftModule
        ld hl,(firstWindowEnd)
        ld de,Window
        or a
        sbc hl,de
        or a
        sbc hl,bc
        jr c,badOffset
        ld de,12
        or a
        sbc hl,de
        jr c,badOffset
        add hl,de
        ld (playerShiftLength),hl
        ld (playerOffset),bc
        ld hl,Window
        ld de,playerHead
        ldir
        ld de,Window
        ld bc,(playerShiftLength)
        ldir
        ld hl,(playerTailLength)
        ld bc,(playerOffset)
        or a
        sbc hl,bc
        jr nc,appendTail
        add hl,bc
        ld b,h
        ld c,l
appendTail
        push bc
        ld a,b
        or c
        jr z,tailAdded
        ld hl,playerTail
        ldir
tailAdded
        pop bc
        ld hl,(playerShiftLength)
        add hl,bc
        ld (StructureLimit),hl
        scf
        ret
badOffset
        or a
        ret

; The part of the window above the shifted candidate can be copied back in reverse order.
unshiftModule
        ld bc,(playerShiftLength)
        ld hl,Window-1
        add hl,bc
        ld de,(firstWindowEnd)
        dec de
        lddr
        ld hl,playerHead
        ld de,Window
        ld bc,(playerOffset)
        ldir
        ret

stpMask
        db 0,#21,maskSkip,2,#C3,maskSkip,2,#C3,maskSkip,2,#ED,maskSkip,3,#C3,maskSkip,3
        db "KSA SOFTWARE COMPILATION OF ",maskSkip,25,maskSkip,0
stcMask
        db 0,#0B,0,#0E,0,#7E,#80,#81,#80,#80,#10,#1F,#18,#4C,0,#18,#4F,0,#18,#39,0
        db "SOUND TRACKER COMPILATION OF ",maskSkip,10," BY ",maskSkip,12,maskSkip,0
ascMask1
        db 14,#C3,maskSkip,2,#C3,maskSkip,2
        db "ASM COMPILATION OF ",maskSkip,20," BY ",maskSkip,20,#CD,#52,0,maskSkip,0
ascMask2
        db 11,#C3,maskSkip,2,#C3,maskSkip,2,#C3,maskSkip,2
        db "ASM COMPILATION OF ",maskSkip,20," BY ",maskSkip,20
        db #AF,#21,maskSkip,2,#11,maskSkip,2,#01,maskSkip,2,#77,#ED,#B0,maskSkip,0
ascMask3
        db 0,#CD,maskSkip,2,#C3,maskSkip,2,#C3,maskSkip,2
        db "ASM COMPILATION OF ",maskSkip,20," BY ",maskSkip,20
        db #AF,#21,maskSkip,2,#11,maskSkip,2,#01,maskSkip,2,#77,#ED,#B0,maskSkip,0
ascMask4
        db 20,"ASM COMPILATION OF ",maskSkip,20," BY ",maskSkip,20
        db #CD,#52,0,#3B,#3B,#D1,#21,#8D,4,#19,#E9,#AF,maskSkip,0

stpLengths
        dw 1896,1909,0
ascLengths
        dw 1559,1529,1649,1191,1228,1518,0
stcLengths
        dw #4A8,0

playerLengths   dw 0
playerCheck     dw 0
playerTailLength dw 0
playerShiftLength dw 0
playerOffset    dw 0
