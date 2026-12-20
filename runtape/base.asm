; BaseConf: Sinclair 128/48 in flash pages #06/#07, native ERS for disk calls.
        module baseTape

memoryPort equ #7FFD
win0 equ #3FF7
win0Page equ #37F7
win3 equ #FFF7
win3Page equ #F7F7
rom48Real equ #83
rom128Real equ #81
screenPage equ #10
rom128Stock equ #39
rom48Stock equ #38
window equ #C000

; Only install the hooks over the known BASIC ROMs. Read flash through W3
; while QC's W0 remains mapped. The tape reader refills its input afterwards.
CheckROM
        di
        in a,(#BF)
        push af
        or 1
        out (#BF),a
        ld bc,win3
        ld a,rom48Stock
        out (c),a
        call tr.tsTape.romSums
        ld bc,#191E
        or a
        sbc hl,bc
        ld bc,#56B9
        jr z,basic48Sum
        ld bc,#F1EE-#191E       ;the plain Sinclair BASIC 48
        or a
        sbc hl,bc
        jr nz,romChecked
        ld bc,#E4A8
basic48Sum
        ex de,hl
        sbc hl,bc
        jr nz,romChecked
        ld bc,win3
        ld a,rom128Stock
        out (c),a
        call tr.tsTape.romSums
        ld bc,#F556
        or a
        sbc hl,bc
        jr nz,romChecked
        ex de,hl
        ld bc,#C558
        sbc hl,bc
romChecked
        call default3
        pop bc
        ld a,b
        out (#BF),a
        ei
        ret

Prepare
        ld a,1
        call tr.page
        ld hl,tr.tsTape.logicImage
        ld de,window
        ld bc,tr.tsTape.logicSize
        ldir
        ld hl,#77F7
        ld (window+tr.tsTape.logicPort1-tr.tsTape.Logic),hl
        ld hl,#B7F7
        ld (window+tr.tsTape.logicPort2-tr.tsTape.Logic),hl
        ld hl,win3Page
        ld (window+tr.tsTape.logicPort3-tr.tsTape.Logic),hl
        call tr.basePort
        ld (window+tr.tsTape.logicConfig-tr.tsTape.Logic),a
        ld hl,resetBytes
        ld de,window+tr.tsTape.resetImage-tr.tsTape.Logic
        ld bc,resetSize
        ldir
        ld a,(tr.tsTape.romCount)
        ld (window+tr.tsTape.logicCount-tr.tsTape.Logic),a
        ld c,a
        ld hl,tr.tsTape.romPages+4
        ld de,window+tr.tsTape.logicPages-tr.tsTape.Logic
        ldir                    ;B is zero after copying resetBytes
        in a,(#BF)
        ld (window+tr.tsTape.resetImage-tr.tsTape.Logic+resetBF-resetBytes),a
        or 1
        out (#BF),a
        xor a
        call put7
        ld a,rom128Stock
        call put0
        ld a,(tr.tsTape.romPages+2)
        call direct3
        call copyRom
        call tr.check128
        jr nz,want48
        ld a,(tr.want128)
        or a
        jr z,want48
        ld hl,tr.tsTape.boot128Ready
        ld (window+#0241),hl
        ld a,#C3
        ld (window+#0240),a
        xor a
        jr startMode
want48
        ld a,4                  ;the prepared tape's first page
        call tr.page
        call tr.tsTape.selectBootHeader
        ld a,(tr.tsTape.romPages+2)
        call direct3
        ld a,screenPage
startMode
        ld (runMap+bootOffset),a
        ld a,(tr.tsTape.romPages+2)
        call copy0
        call default3
        ld a,screenPage
        call put7
        ld a,rom48Stock
        call put0
        ld a,(tr.tsTape.romPages+3)
        call direct3
        call copyRom
        ld hl,tr.tsTape.gateImage
        ld de,window+tr.tsTape.romRoom
        ld bc,tr.tsTape.gateSize
        ldir
        ld hl,#B7F7
        ld (window+tr.tsTape.gatePort),hl
        ld hl,#023E              ;W2 is page 2 in the native map
        ld (window+tr.tsTape.gateRead2),hl
        ld a,(tr.tsTape.romPages+1)
        cpl
        ld (window+tr.tsTape.gateBank),a
        ld hl,window+tr.tsTape.romLoad
        ld de,window+tr.tsTape.nativeLoad
        ld bc,tr.tsTape.romContinue-tr.tsTape.romLoad
        ldir
        ld hl,tr.tsTape.hookImage
        ld de,window+tr.tsTape.romLoad
        ld bc,tr.tsTape.hookSize
        ldir
        ld a,#C3
        ld (window),a
        ld hl,tr.tsTape.GateReset
        ld (window+1),hl
        call InstallDos
        ld a,(tr.tsTape.romPages+3)
        call copy0
        call default3
        ld hl,bootImage
        ld de,#5B00
        ld bc,bootSize
        ldir
        jp #5B00

put7
        ld bc,memoryPort
        out (c),a
        ret
put0
        ld bc,win0
        out (c),a
        ret
copyRom
        ld hl,0
        ld de,window
        ld bc,#4000
        ldir
        ret
copy0
        push af
        ld a,#7F
        call put0
        pop af
        cpl
        ld bc,win0Page
        out (c),a
        ret
direct3
        push af
        ld bc,win3
        ld a,#7F
        out (c),a
        pop af
        cpl
        ld b,high win3Page
        out (c),a
        ret
default3
        ld bc,win3
        ld a,#FF
        out (c),a
        ret

resetBytes
        ld bc,#B7F7
        ld a,#FD
        out (c),a
        ld bc,win0
        ld a,rom48Real
        out (c),a
resetBF equ $+1
        ld a,0
        out (#BF),a
        rst 0
resetSize equ $-resetBytes
        assert resetSize <= tr.tsTape.resetSize

bootImage equ $
        disp #5B00
bootStart
        ld d,0
bootNext
        ld a,d
        cp 2
        jr z,bootSkip
        cp 5
        jr z,bootSkip
        or screenPage
        ld bc,memoryPort
        out (c),a
        push de
        ld hl,window
        ld de,window+1
        ld bc,#3FFF
        ld (hl),l
        ldir
        pop de
bootSkip
        inc d
        bit 3,d
        jr z,bootNext
runMap equ $+1
        ld a,screenPage
        ld bc,memoryPort
        out (c),a
        or a
        ld hl,tr.tsTape.boot128Image
        ld bc,tr.tsTape.boot128Size
        jr z,bootCopy
        ld hl,tr.tsTape.boot48Image
        ld bc,tr.tsTape.boot48Size
bootCopy
        ld de,#8000
        ldir
        jp #8000
bootSize equ $-bootStart
        ent
bootOffset equ bootImage-bootStart

        include "basedos.asm"
        endmodule
