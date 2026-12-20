; ATM2's MMU can keep its shadow ports open after a TR-DOS call.
; The 48 BASIC copy and the service page leave the game's W3 and #7FFD alone.
        module atmTape

system          equ #FD77
normalSystem    equ #FF77
systemValue     equ #A3
win0            equ #3FF7
win1            equ #7FF7
win2            equ #BFF7
win3            equ #FFF7
rom48Dos        equ #83
window          equ #C000
romOut          equ #2A53
romReturn       equ #3D2F

; The ROM check runs while QC still owns paging and the active window has BASIC 48.
CheckROM
        ld a,2
        call tr.page
        ld hl,0
        ld de,window
        ld bc,#4000
        ldir
        call tr.tsTape.romSums
        ld bc,#AFB8            ;ATM BIOS 1.07.13
        or a
        sbc hl,bc
        ld bc,#176C
        jr z,checkUpper
        ld bc,#F1EE-#AFB8      ;Sinclair BASIC 48 from the 128 ROM set
        or a
        sbc hl,bc
        ld bc,#E4A8
        jr z,checkUpper
        ld bc,#191E-#F1EE      ;standalone BASIC 48
        or a
        sbc hl,bc
        ret nz
        ld bc,#56B9
checkUpper
        ex de,hl
        or a
        sbc hl,bc
        ret

Prepare
        ld a,1
        call tr.page
        ld hl,tr.tsTape.logicImage
        ld de,window
        ld bc,tr.tsTape.logicSize
        ldir
        ld hl,win1
        ld (window+tr.tsTape.logicPort1-tr.tsTape.Logic),hl
        ld hl,win2
        ld (window+tr.tsTape.logicPort2-tr.tsTape.Logic),hl
        ld hl,resetImage
        ld de,window+tr.tsTape.resetImage-tr.tsTape.Logic
        ld bc,resetSize
        ldir
        ld a,1
        ld (window+tr.tsTape.atmMode-tr.tsTape.Logic),a
        ld hl,#4000
        ld (window+tr.tsTape.tapePosition-tr.tsTape.Logic),hl
        ld a,(tr.tsTape.romCount)
        ld (window+tr.tsTape.logicCount-tr.tsTape.Logic),a
        ld c,a
        ld hl,tr.tsTape.romPages+4
        ld de,window+tr.tsTape.logicPages-tr.tsTape.Logic
        ldir
        ld a,4
        call tr.page
        call tr.tsTape.selectBootHeader
        ld a,2
        call tr.page
        call shadowOpen
        ld hl,tr.tsTape.gateImage
        ld de,window+tr.tsTape.romRoom
        ld bc,tr.tsTape.gateSize
        ldir
        ld hl,win2
        ld (window+tr.tsTape.gatePort),hl
        ld hl,#023E
        ld (window+tr.tsTape.gateRead2),hl
        ld a,(tr.tsTape.romPages+1)
        call ramCode
        ld (window+tr.tsTape.gateBank),a
        ld hl,window+tr.tsTape.romLoad
        ld de,window+tr.tsTape.nativeLoad
        ld bc,tr.tsTape.romContinue-tr.tsTape.romLoad
        ldir
        ld hl,tr.tsTape.hookImage
        ld de,window+tr.tsTape.romLoad
        ld bc,tr.tsTape.hookSize
        ldir
        ld hl,tr.tsTape.GateReset
        call tr.tsTape.putJump
        call tr.tsTape.tapeKeyboard
        call tr.baseTape.InstallAtmDos
        ld a,(tr.tsTape.romPages+2)
        call ramCode
        ld bc,win0
        out (c),a
        ld bc,win3
        ld a,#FF
        out (c),a
        ld hl,tr.baseTape.bootImage
        ld de,#5B00
        ld bc,tr.baseTape.bootSize
        ldir
        jp #5B00

ramCode
        cpl
        and #7F
        ret

shadowOpen
        ld a,systemValue
        ld bc,system
        ld hl,romOut
        push hl
        jp romReturn

resetImage
        ld bc,win2
        ld a,#7D
        out (c),a
        ld bc,win0
        ld a,rom48Dos
        out (c),a
        ld bc,normalSystem
        ld a,systemValue
        out (c),a
        rst 0
resetSize       equ $-resetImage
        assert resetSize <= tr.tsTape.resetSize

        endmodule
