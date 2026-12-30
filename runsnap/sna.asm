; SPDX-License-Identifier: MIT (see LICENSE)

sna48Size       equ 3*#4000+registerSize
sna128Size      equ 8*#4000+registerSize+4
snaAliasSize    equ sna128Size+#4000

loadSNA
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,sna128
        ld hl,sna48Size
        call snaLength
        ld a,#30
        ld (paging),a
        ld a,mask48
        ld b,#C9                ;PC on the snapshot's stack
        jr snaBanks
sna128
        cp sna128Size>>16
        jp nz,badSnapshot
        ; The paging byte follows the first three RAM images. Read its block in advance.
        ld hl,sna48Size/256
        ld bc,low sna128Size
        ld d,high inputBuffer
        ld a,plugin.FnRead
        call plugin.Call
        jp c,readError
        ld a,c
        cp low sna128Size
        jp nz,badSnapshot
        ld hl,(inputBuffer+low sna48Size)
        ld (entryPC),hl
        ld hl,(inputBuffer+low sna48Size+2)
        ld a,h
        or a
        jp nz,needsBasicROM
        ld a,l
        cp #40
        jp nc,badSnapshot
        ld (paging),a
        and 7
        cp 2
        jr z,snaAlias
        cp 5
        ld hl,sna128Size & #FFFF
        jr nz,sna128Length
snaAlias
        ld hl,snaAliasSize & #FFFF
sna128Length
        call snaLength
        ld a,mask128
        ld b,#C3                ;PC in the extension
snaBanks
        ld c,a
        ld a,b
        ld (returnOp),a
        ld a,c
        call prepareBanks
        call openInput
        ld bc,registerSize
        ld de,registers
        call copyInput
        ld a,(registers+regIM)
        and 3
        cp 3
        jp z,badSnapshot
        ld (registers+regIM),a
        ld a,(registers+regBorder)
        and 7
        ld (registers+regBorder),a
        ld a,(registers+regIFF)
        and 4
        ld (registers+regIFF),a
        ld a,(memoryMask)
        cp mask48
        jr nz,snaScreen
        ld hl,(registers+regSP)
        ld a,h
        cp #40
        jp c,badSnapshot
        inc hl
        ld a,h
        or l
        jp z,badSnapshot
snaScreen
        ld a,5
        call copyBank
        ld a,2
        call copyBank
        ld a,(paging)
        and 7
        cp 2
        jr z,snaRepeat
        cp 5
        jr z,snaRepeat
        call copyBank
        jr snaMore
snaRepeat
        ; The fixed window's copy is authoritative if the images disagree.
        ld bc,#4000
snaSkipCopy
        call inputByte
        dec bc
        ld a,b
        or c
        jr nz,snaSkipCopy
snaMore
        ld a,(memoryMask)
        cp mask48
        jr z,snaEnd
        ld b,4
snaSkip
        call inputByte
        djnz snaSkip
        ld a,(paging)
        and 7
        ld (snaCurrent),a
        xor a
snaNext
        cp 2
        jr z,snaAdvance
        cp 5
        jr z,snaAdvance
        ld hl,snaCurrent
        cp (hl)
        jr z,snaAdvance
        push af
        call copyBank
        pop af
snaAdvance
        inc a
        cp 8
        jr nz,snaNext
snaEnd
        call inputEnd
        jp nz,badSnapshot
        ret

snaLength
        ld a,(ix+plugin.BlockLength)
        xor l
        ld l,a
        ld a,(ix+plugin.BlockLength+1)
        xor h
        or l
        jp nz,badSnapshot
        ret

copyBank
        call bankPart
        call copyInput
        scf                     ;literal copying can consume overlapping input
        call nextBankPart
        ret c
        jp copyInput

snaCurrent      db 0
