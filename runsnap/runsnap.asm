; SPDX-License-Identifier: MIT (see LICENSE)
        device ZXSPECTRUM128
        include "../plugin.asm"
        module snap
        org plugin.At
        pluginHeader fileSize,plugin.KindRun,0,plugin.MachineDirectPaging,plugin.DeviceNoEsxdos,0

; The normalized register record has the SNA byte order. The PC is separate.
registerSize    equ 27
regI            equ 0
regAlt          equ 1
regMain         equ 9
regIY           equ 15
regIX           equ 17
regIFF          equ 19
regR            equ 20
regAF           equ 21
regSP           equ 23
regIM           equ 25
regBorder       equ 26
mask48          equ %00100101
mask128         equ #FF
basic48         equ #10
hostBase        equ 0
hostTS          equ 1
hostScorp       equ 2
hostATM         equ 3
hostPent        equ 4

start
        ld a,(ix+plugin.BlockEsx)
        dec a
        jp z,refuse
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "S"
        jr nz,z80Type
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "N"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "A"
        jp nz,refuse
        jr machine
z80Type
        cp "Z"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+1)
        cp "8"
        jp nz,refuse
        ld a,(ix+plugin.BlockExtension+2)
        cp "0"
        jp nz,refuse
        ld (z80Input),a
machine
        ld a,plugin.ValMachine
        call plugin.Get
        jp c,unsupported
        ld a,l
        cp 2
        jr c,pentMachine        ;the 128K Pentagon has the standard Spectrum pager
        cp 4
        jr z,scorpMachine
        cp 2
        jr z,windowRecord
        cp 3
        jp nz,unsupported
windowRecord
        ld hl,romRam
        ld a,plugin.ValRomRam
        call plugin.Get
        jr nc,windowPorts
        cp plugin.ErrNoMemory
        jp z,noMemory
        jp unsupported
windowPorts
        ld a,(romRam+plugin.RomRamPorts+8)
        cp #BF
        jr z,windowHost
        cp #AF
        jr z,tsMachine
        cp #77
        jp nz,unsupported
        ld a,hostATM
        jr setHost
tsMachine
        ld a,hostTS
        jr setHost
scorpMachine
        ld a,hostScorp
        jr setHost
pentMachine
        ld a,hostPent
setHost
        ld (host),a
windowHost
        call RunConfirm
        jp nz,cancel
        call NeoGsAsk
        call RunLoading
        ld a,(z80Input)
        or a
        jr z,snaInput
        call loadZ80
        jr launch
snaInput
        call loadSNA
launch
        ld a,(host)
        cp hostScorp
        jr z,prepareScorp
        cp hostPent
        jr z,preparePent
        call prepareRestore
        ld a,(host)
        or a
        jr z,prepareBase
        cp hostTS
        jr z,prepareTS
        call atmPrepare
        jr preparedROM
prepareTS
        call tsPrepare
        jr preparedROM
prepareBase
        call basePrepare
        jr preparedROM
preparePent
        call pentPrepare
prepareScorp
        call scorpPrepare
preparedROM
        ld a,plugin.FnCloseRead
        call plugin.Call
        jp c,readError
        call checkLoanBreak
        ld a,(host)
        cp hostScorp            ;keeping QC's CMOS fallback can write to a staging page
        jr z,leave
        cp hostPent
        jr z,leave
        ld hl,0
        ld a,plugin.ValRamDisk
        call plugin.Put
        jp c,readError
leave
        call NeoGsSound
        ld a,(host)
        or a
        jp z,baseLeave
        cp hostTS
        jp z,tsLeave
        cp hostATM
        jp z,atmLeave
        jp scorpLeave

cancel
        xor a
        jp plugin.Exit
refuse
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
unsupported
        ld hl,machineText
        jr tell
needsBasicROM
        ld hl,basicOnlyText
        jr tell
noMemory
        ld hl,roomText
        jr tell
badSnapshot
        ld hl,invalidText
        jr tell
readError
        ld hl,readText
tell
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

; Assign only free physical pages outside the Spectrum's 128K.
; The input, mover and ROM copies are excluded by ValRomRam.
prepareBanks
        ld (memoryMask),a
        ld (unwritten),a
        ld c,a
        ld a,(host)
        cp hostScorp
        jp z,scorpBanks
        cp hostPent
        jp z,scorpBanks
        cp hostTS
        ld a,4
        jr nz,firstPage
        ld a,2
firstPage
        ld (freePage),a
        ld a,(romRam+plugin.RomRamCount)
        jr nz,pageLimit
        add a,2
pageLimit
        add a,4
        ld (freeLimit),a
        ld hl,stageLogical
        ld de,stagePhysical
        ld b,8
assignBank
        rrc c
        ld a,#FF
        jr nc,bankAssigned
        push bc
        push hl
findPage
        ld a,(freePage)
        ld hl,freeLimit
        cp (hl)
        jp nc,noMemory
        ld b,a
        ld a,(host)
        cp hostTS
        jr nz,readPageNumber
        ld a,(romRam+plugin.RomRamGroup)
        ld c,a
        ld a,b
        sub c
        cp 4
        jr nc,readPageNumber
        ld hl,freePage
        inc (hl)
        jr findPage
readPageNumber
        ld hl,(freePage)
        ld h,0
        ld bc,romRam+plugin.RomRamPages
        add hl,bc
        ld b,(hl)
        ld hl,freePage
        inc (hl)
        ld a,b
        cp 8
        jr c,findPage
        ld (de),a
        ld a,(hl)
        dec a
        pop hl
        pop bc
bankAssigned
        ld (hl),a
        inc hl
        inc de
        djnz assignBank
        ret

; Map the staging page for bank A without changing the saved ZX display state.
selectBank
        call stagePage
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
        jp c,noMemory
        ret

; The logical plugin page for snapshot bank A.
stagePage
        call stageValue
        cp noPage
        jp z,noMemory
        ret
stageValue
        ld hl,stageLogical
        add a,l
        ld l,a
        jr nc,bankAddress
        inc h
bankAddress
        ld a,(hl)
        ret

roomText        db "Not enough memory.",0
invalidText     db "Bad snapshot.",0
readText        db "Cannot read snapshot.",0
registers       ds registerSize,0
entryPC         dw 0
paging          db 0
returnOp        db 0
z80Input        db 0
memoryMask      db 0
host            db hostBase
freePage        db 0
freeLimit       db 0
stageLogical    ds 8,#FF
stagePhysical   ds 8,#FF
romRam          ds plugin.RomRamSize,0
ayPresent       db 0
aySelect        db 0
ayRegisters     ds 16,0

        include "../common/neogs-sound.asm"
        include "input.asm"
        include "sna.asm"
        include "z80.asm"
        include "restore.asm"
        include "base.asm"
        include "ts.asm"
        include "scorp.asm"
        include "pent.asm"
        include "atm.asm"

; Snapshot input starts after the question and Loading line have been drawn.
        align 256
inputBuffer
; Machine detection finishes before the input buffer is written.
machineText     db "Needs ZX Evo, Scorpion, GMX, ATM2 or Pentagon.",0
        define RUN_CONFIRM_REUSE_INPUT
        include "../common/run-confirm.asm"
; The SNA probe writes only the first block of the input buffer.
basicOnlyText   db "Snapshot needs TR-DOS ROM.",0
        assert basicOnlyText >= inputBuffer+#100
        RunConfirmName
NameText
imageEnd
spillBuffer     equ inputBuffer+inputSize
smallSpill      equ inputBuffer+smallInputSize
archiveSpill    equ smallSpill+spillSize
fileSize        equ archiveSpill+archiveSpillSize+192-plugin.At
        assert low (inputSize|smallInputSize|spillSize|archiveSpillSize) == 0
        assert fileSize <= plugin.SizeMost
        savebin "RUNSNAP",plugin.At,imageEnd-plugin.At
        endmodule
