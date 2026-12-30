; SPDX-License-Identifier: MIT (see LICENSE)
;
; The three Z80 versions share a 30-byte register record. V1 uses one RAM stream
; spanning three banks. V2 and V3 give each bank its own (possibly packed) block.

z80HeaderSize   equ 30
z80V2Size       equ 23
z80V3Size       equ 54
z80V3Extra      equ 55
edMarker        equ #ED

loadZ80
        call openInput
        ld de,z80Header
        ld bc,z80HeaderSize
        call copyInput
        call z80Registers
        ld hl,(z80Header+6)
        ld (entryPC),hl
        ld a,h
        or l
        jr nz,z80V1
        call z80Extension
        jp z80Blocks

z80V1
        ld a,#30
        ld (paging),a
        ld a,mask48
        call prepareBanks
        ld a,(z80Header+12)
        and #20
        jr nz,z80V1Packed
        ld a,5
        call copyBank
        ld a,2
        call copyBank
        xor a
        call copyBank
        jr z80End
z80V1Packed
        ld a,5
        call unpackBank
        ld a,2
        call unpackBank
        xor a
        call unpackBank
        ld a,(repeatCount)
        or a
        jp nz,badSnapshot
        ld hl,z80V1End
        ld b,4
v1EndByte
        call inputByte
        cp (hl)
        jp nz,badSnapshot
        inc hl
        djnz v1EndByte
z80End
        call inputEnd
        jp nz,badSnapshot
        ret

z80Extension
        ld de,z80ExtraSize
        ld bc,2
        call copyInput
        ld hl,(z80ExtraSize)
        ld a,h
        or a
        jp nz,badSnapshot
        ld a,l
        cp z80V2Size
        jr z,extensionLength
        cp z80V3Size
        jr z,extensionLength
        cp z80V3Extra
        jp nz,badSnapshot
extensionLength
        ld b,h
        ld c,l
        ld de,z80Extra
        call copyInput
        ld hl,(z80Extra)
        ld (entryPC),hl
        ld a,(z80Extra+54)      ;zero in a V2 or 54-byte V3 header
        or a
        jp nz,unsupportedZ80
        ld a,(z80ExtraSize)
        cp z80V2Size
        ld a,(z80Extra+2)
        jr nz,z80Mode
        ; V2 has 128K and 128K + Interface 1 at 3 and 4. Those
        ; slots move up by one in V3. The extended codes agree.
        cp 3
        jr c,z80Mode
        cp 5
        jr c,z80V2Shift
        cp 7
        jp c,unsupportedZ80
        jr z80Mode
z80V2Shift
        inc a
z80Mode
        cp z80ModeCount
        jp nc,unsupportedZ80
        ld e,a
        ld d,0
        ld hl,z80Modes
        add hl,de
        ld a,(hl)
        or a
        jp z,unsupportedZ80
        cp mask48
        jr z,z80Ext48
z80Ext128
        ld a,(z80Extra+3)
        cp #40
        jp nc,badSnapshot
        ld (paging),a
        ld a,mask128
        jr z80ExtBanks
z80Ext48
        ld a,(z80Extra+5)
        bit 7,a                 ;modified 48K mode identifies a 16K machine
        jp nz,unsupportedZ80
        ld a,#30
        ld (paging),a
        ld a,mask48
z80ExtBanks
        ld (z80Missing),a
        call prepareBanks
        ld a,1
        ld (ayPresent),a
        ld a,(z80Extra+6)
        and #0F
        ld (aySelect),a
        ld hl,z80Extra+7
        ld de,ayRegisters
        ld bc,16
        ldir
        ret

z80Blocks
        ld de,z80Block
        ld bc,3
        call copyInput
        ld a,(z80Block+2)
        ld b,a
        ld a,(memoryMask)
        cp mask48
        ld a,b
        jr nz,z80Bank128
        cp 4
        ld a,2
        jr z,z80BankKnown
        ld a,b
        cp 5
        ld a,0
        jr z,z80BankKnown
        ld a,b
        cp 8
        ld a,5
        jr z,z80BankKnown
        jp badSnapshot
z80Bank128
        sub 3
        cp 8
        jp nc,badSnapshot
z80BankKnown
        push af
        ld hl,bankMasks
        ld e,a
        ld d,0
        add hl,de
        ld a,(z80Missing)
        and (hl)
        jp z,badSnapshot
        ld a,(z80Missing)
        xor (hl)
        ld (z80Missing),a
        ld hl,(z80Block)
        inc hl
        ld a,h
        or l
        pop bc                  ;B = bank
        ld a,b
        jr z,z80Literal
        dec hl
        ld (packedLeft),hl
        ld a,1
        ld (packedBounded),a
        ld a,b
        call unpackBank
        ld hl,(packedLeft)
        ld a,(repeatCount)
        or h
        or l
        jp nz,badSnapshot
        jr z80NextBlock
z80Literal
        call copyBank
z80NextBlock
        ld a,(z80Missing)
        or a
        jr nz,z80Blocks
        jp z80End

unpackBank
        call bankPart
unpackNext
        call unpackByte
        ld (de),a
        inc de
        dec bc
        ld a,b
        or c
        jr nz,unpackNext
        call nextBankPart       ;CF clear: packed output can overtake input
        ret c
        jr unpackNext

unpackByte
        ld hl,repeatCount
        ld a,(hl)
        or a
        jr nz,unpackRepeat
        call packedByte
        cp edMarker
        ret nz
        ld a,(packedBounded)
        or a
        jr z,unpackPair
        ld hl,(packedLeft)
        ld a,h
        or l
        ld a,edMarker
        ret z                   ;a single ED may end a block
unpackPair
        call packedByte
        cp edMarker
        jr z,unpackRun
        ld hl,(inputAt)
        dec hl
        ld (inputAt),hl
        ld hl,(packedLeft)
        inc hl
        ld (packedLeft),hl
        ld a,edMarker
        ret
unpackRun
        call packedByte
        or a
        jp z,badSnapshot
        ld (repeatCount),a
        call packedByte
        ld (repeatByte),a
        ld hl,repeatCount
unpackRepeat
        dec (hl)
        ld a,(repeatByte)
        ret

packedByte
        ld a,(packedBounded)
        or a
        jp z,inputByte
        ld hl,(packedLeft)
        ld a,h
        or l
        jp z,badSnapshot
        dec hl
        ld (packedLeft),hl
        jp inputByte

z80Registers
        ld a,(z80Header+10)
        ld (registers+regI),a
        ld hl,(z80Header+19)
        ld (registers+regAlt),hl
        ld hl,(z80Header+17)
        ld (registers+regAlt+2),hl
        ld hl,(z80Header+15)
        ld (registers+regAlt+4),hl
        ld hl,(z80Header+21)
        ld a,l
        ld l,h
        ld h,a
        ld (registers+regAlt+6),hl
        ld hl,(z80Header+4)
        ld (registers+regMain),hl
        ld hl,(z80Header+13)
        ld (registers+regMain+2),hl
        ld hl,(z80Header+2)
        ld (registers+regMain+4),hl
        ld hl,(z80Header+23)
        ld (registers+regIY),hl
        ld hl,(z80Header+25)
        ld (registers+regIX),hl
        ld a,(z80Header+27)
        or a
        ld a,0
        jr z,z80IFF1
        ld a,4
z80IFF1
        ld b,a
        ld a,(z80Header+28)
        or a
        ld a,0
        jr z,z80IFF2
        ld a,4
z80IFF2
        cp b
        jp nz,unsupportedZ80
        ld (registers+regIFF),a
        ld a,(z80Header+12)
        cp #FF
        jr nz,z80Flags
        ld a,1                  ;compatibility value in early V1 files
        ld (z80Header+12),a
z80Flags
        rrca
        ld b,a
        and #80
        ld hl,z80Header+11
        res 7,(hl)
        or (hl)
        ld (registers+regR),a
        ld a,b
        and 7
        ld (registers+regBorder),a
        ld hl,(z80Header)
        ld a,l
        ld l,h
        ld h,a
        ld (registers+regAF),hl
        ld hl,(z80Header+8)
        ld (registers+regSP),hl
        ld a,(z80Header+29)
        and 3
        cp 3
        jp z,badSnapshot
        ld (registers+regIM),a
        ld a,#C3
        ld (returnOp),a
        ret

unsupportedZ80
        ld hl,z80ModeText
        jp tell

z80V1End        db 0,#ED,#ED,0
; V3 hardware modes 0..13. Only the standard ZX memory layouts are used.
z80Modes
        db mask48,mask48,0,mask48       ;48K, Interface 1, SamRam, M.G.T.
        db mask128,mask128,mask128      ;128K, Interface 1, M.G.T.
        db mask128,mask128,mask128,mask128 ;+3, +3 alias, Pentagon, Scorpion
        db 0,mask128,mask128            ;Didaktik, +2, +2A
z80ModeCount    equ $-z80Modes
z80ModeText     db "Unsupported Z80 snapshot mode.",0
z80Header       ds z80HeaderSize,0
z80ExtraSize    dw 0
z80Extra        ds z80V3Extra,0
z80Block        ds 3,0
z80Missing      db 0
packedLeft      dw 0
packedBounded   db 0
repeatCount     db 0
repeatByte      db 0
