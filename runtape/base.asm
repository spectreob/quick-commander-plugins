; BaseConf: Sinclair 128/48 in flash pages #06/#07, native ERS for disk calls.
        module baseTape

memoryPort equ #7FFD
win0 equ #3FF7
win0Page equ #37F7
win0ReadOnly equ #3BF7        ;bit 0: this #7FFD map's W0 is not written (not on ATM2)
win3 equ #FFF7
win3Page equ #F7F7
rom48Real equ #83
rom128Real equ #81
screenPage equ #10
rom128Stock equ #39
rom48Stock equ #38
rom48Of128 equ #3A             ;the 128K's own BASIC 48, programs tell the machine by it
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
        ld bc,#F1EE-#191E       ;the 128K's BASIC 48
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
        ; The copies replace both W0 descriptors. Keep the native map and the latch that opens the shadow ports.
        ld c,a
        ld b,0
        ld d,1
        call readMap
        ld (resetMap128),a
        ld b,4
        ld d,#10
        call readMap
        ld (resetMap48),a
        ld b,6                  ;W2's page in the BASIC 48 map, where the gate runs the logic
        in a,(c)
        ld (resetPage2),a
        ld b,#12                ;the two maps' write-protect bits
        in a,(c)
        ld (resetProtect),a
        in a,(#BF)
        ld (resetBF),a
        ld (closedPorts),a
        or 1
        out (#BF),a
        ld hl,resetBytes
        ld c,resetSize
        call tr.tsTape.InstallReset
        ld a,(tr.tsTape.romCount)
        ld (window+tr.tsTape.logicCount-tr.tsTape.Logic),a
        ld c,a
        ld hl,tr.tsTape.romPages+4
        ld de,window+tr.tsTape.logicPages-tr.tsTape.Logic
        ldir                    ;B is zero after copying resetBytes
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
        ld a,(tr.tsTape.romPages+4) ;the prepared tape's first page, past QC: its ROM is out of W0
        call direct3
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
        call basic48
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
        ld hl,window+tr.tsTape.gateOpen
        call openPorts
        ld hl,window+tr.tsTape.gateResetOpen
        call openPorts
        ld hl,window+tr.tsTape.gateClose
        call putClosed
        ld hl,bridgeOpen+dosOffset
        call openPorts
        ld hl,bridgeClose+dosOffset
        call putClosed
        call tr.tsTape.romHooked
        call tr.tsTape.tapeKeyboard ;its keypad's routines give their place to InstallDos' code
        call InstallDos
        ld a,(tr.tsTape.romPages+3)
        call copy0
        call default3
        ld hl,bootImage
        ld de,#5B00
        ld bc,bootSize
        ldir
        jp #5B00

; B selects W0 in the chosen map, D is its bit in the RAM and paging masks. Return the xFF7 descriptor in A.
readMap
        in a,(c)
        and #3F
        ld e,a
        ld b,8                  ;RAM mask, then the mask of windows that follow #7FFD or TR-DOS
        in a,(c)
        and d
        jr z,readFollow
        set 6,e
readFollow
        inc b
        in a,(c)
        and d
        jr z,mapRead
        set 7,e
mapRead
        ld a,e
        ret

; A = the flash page of the BASIC 48 for the copy. BASIC 128 takes the 128K's own, if the flash has it: programs look
; for its difference at #0B52. BASIC 48 alone keeps the plain one.
basic48
        ld a,(runMap+bootOffset)
        or a
        ld a,rom48Stock
        ret nz
        ld bc,win3
        ld a,rom48Of128
        out (c),a
        call tr.tsTape.romSums
        call default3
        ld bc,#E4A8
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        ld a,rom48Stock
        ret nz
        ld bc,#3C1D             ;with the ZX Evolution's NMI
        sbc hl,bc
        jr z,basic48Own
        ld bc,#F1EE-#3C1D       ;Sinclair's
        or a
        sbc hl,bc
        ret nz
basic48Own
        ld a,rom48Of128
        ret

; LD A,n: OUT (#BF),A at HL, the paging ports open or as QC found them.
openPorts
        ld a,(closedPorts)
        or 1
        jr putPorts
putClosed
closedPorts equ $+1
        ld a,0
putPorts
        ld (hl),#3E
        inc hl
        ld (hl),a
        inc hl
        ld (hl),#D3
        inc hl
        ld (hl),#BF
        ret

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
; copy0: the copy in page A in W0, read-only as a ROM: BASIC's own calculator writes to its first bytes.
copy0
        push af
        ld a,#7F
        call put0
        pop af
        cpl
        ld bc,win0Page
        out (c),a
        ld b,high win0ReadOnly
        ld a,1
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
        ld bc,memoryPort
        xor a
        out (c),a
        ld bc,win0ReadOnly
resetProtect equ $+1
        ld a,0
        ld h,a
        out (c),a
        ld b,high win0
resetMap128 equ $+1
        ld a,0
        out (c),a
        ld bc,memoryPort
        ld a,screenPage
        out (c),a
        ld bc,win0ReadOnly
        ld a,h
        rrca
        rrca
        rrca
        rrca
        out (c),a
        ld b,high win0
resetMap48 equ $+1
        ld a,0
        out (c),a
        ld b,#B7
resetPage2 equ $+1
        ld a,0
        out (c),a
resetBF equ $+1
        ld a,0
        out (#BF),a
resetSize equ $-resetBytes
        assert resetSize <= tr.tsTape.ResetRoom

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
