; SPDX-License-Identifier: MIT
; Install or re-enable a WC-compatible RAM disk D. Return A = status.
ramReady        equ 0
ramReused       equ 1
romUnknown      equ 2
vdosBusy        equ 3
notTsConf       equ 4
needFullRam     equ 5
noCmos          equ 6

descriptor      equ #5CDD
romEntry        equ #3D13
romRead         equ #13
cmosLock        equ #EFF7
cmosSelect      equ #DFF7
cmosData        equ #BFF7
virtualPort     equ #29AF
pagePort        equ #13AF
window          equ #C000
descriptorBank  equ #FE
residentBank    equ #FF
driveBit        equ 8
driveType       equ 5
ramFirst        equ #C0
romChecksum     equ #5190
trapRestart     equ #E7
sectorOut       equ #3FD1
sectorIn        equ #3FEC
writeDone       equ #3FCE
readDone        equ #3FE9
escape          equ #104F
markerOffset    equ #40

verify
        call probeState
        cp 2
        ret nc
        push af
        call checkRom
        pop bc
        ld a,romUnknown
        ret nz
        ld a,b
        ret

probeState
        call cmosRead
        ld (previousCmos),a
        cp #FF
        ld a,noCmos
        ret z
        di
        ld bc,pagePort
        in a,(c)
        push af
        ld a,descriptorBank
        out (c),a
        ld hl,window+#10
        ld de,signature
        ld b,signatureEnd-signature
        call matches
        ld bc,pagePort
        jr nz,checkEmpty
        ld a,(window+11)
        cp driveType
        jr nz,checkWc
        ld a,residentBank
        out (c),a
        ld hl,window+markerOffset
        ld de,marker
        ld b,markerEnd-marker
        call matches
        ld bc,pagePort
        jr nz,occupied
        ld e,ramReused
        jr restoreProbe
checkWc
        inc a
        jr nz,occupied
        ld hl,window+8
        ld a,driveType
        cp (hl)
        jr z,occupied
        inc hl
        cp (hl)
        jr z,occupied
        inc hl
        cp (hl)
        jr z,occupied
        ld a,(previousCmos)
        and driveBit
        jr nz,occupied
        ld a,residentBank
        out (c),a
        ld hl,(window+1)
        ld de,#0890
        or a
        sbc hl,de
        jr nz,occupied
        ld hl,(window+9)
        ld de,#0C8B
        or a
        sbc hl,de
        jr nz,occupied
        ld hl,(window+#21)
        ld de,#0897
        or a
        sbc hl,de
        jr nz,occupied
        ld a,1
        ld (extendWc),a
        ld e,ramReady
        jr restoreProbe
checkEmpty
        ld a,(previousCmos)
        and #0F
        jr nz,occupied
        call emptyBank
        jr nz,occupied
        ld a,residentBank
        out (c),a
        call emptyBank
        ld e,ramReady
        jr z,restoreProbe
occupied
        ld e,vdosBusy
restoreProbe
        pop af
        out (c),a
        ld a,e
        ret

; The caller has verified the ROM and both banks, then finished all media I/O.
makeDisk
        or a
        ret nz

        di
        ld bc,pagePort
        in a,(c)
        push af
        ld a,(extendWc)
        or a
        jr z,makeResident
        ld a,descriptorBank
        out (c),a
        ld a,driveType
        ld (window+11),a
        jp made
makeResident
        ld a,residentBank
        out (c),a
        ld hl,residentImage
        ld de,window
        ld bc,residentSize
        ldir
        ld hl,sitesImage
        ld b,siteCount
trapNext
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        inc hl
        inc hl
        inc de
        inc de
        set 7,d
        set 6,d
        ld a,trapRestart
        ld (de),a
        djnz trapNext
        ld hl,escapeImage
        ld de,window+escape-1
        ld bc,4
        ldir
        ld hl,marker
        ld de,window+markerOffset
        ld bc,markerEnd-marker
        ldir

        ld bc,pagePort
        ld a,descriptorBank
        out (c),a
        call clearBank
        ld hl,window+8
        ld (hl),#FF
        inc hl
        ld (hl),#FF
        inc hl
        ld (hl),#FF
        inc hl
        ld (hl),driveType
        ld hl,signature
        ld de,window+#10
        ld bc,signatureEnd-signature
        ldir
made
        ld bc,pagePort
        pop af
        out (c),a
        ret
publish
        di
        push af
        ld a,(previousCmos)
        or driveBit
        call cmosWrite
        ld bc,virtualPort
        ld a,(previousCmos)
        or driveBit
        and #0F
        out (c),a
        pop af
        ret
matches
        ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz matches
        ret

; Do not overwrite any firmware or a running virtual drive.
emptyBank
        ld hl,window
        ld d,(hl)
        ld a,d
        inc a
        jr z,emptyNext
        dec a
        ret nz
emptyNext
        ld a,(hl)
        cp d
        ret nz
        inc hl
        ld a,h
        or l
        jr nz,emptyNext
        ret

; 128 bursts of 128 bytes, interrupts disabled by the caller.
clearBank
        ld (clearStack),sp
        ld sp,0
        ld hl,0
        ld b,128
clearBlock
        dup 64
        push hl
        edup
        djnz clearBlock
clearStack equ $+1
        ld sp,0
        ret

; The standard ROM copies 16 bytes without a disk-controller access.
; Validate the full ROM, including all intervening instructions.
checkRom
        di
        ld hl,descriptor
        ld de,savedDescriptor
        ld bc,16
        ldir
        ld hl,0
        ld de,#FFFF
checksumBlock
        push de
        push hl
        push ix
        push iy
        ld c,romRead
        call romEntry
        di
        pop iy
        pop ix
        pop hl
        pop de
        push hl
        ld hl,descriptor
        ld b,16
checksumByte
        ld a,(hl)
        inc hl
        push hl
        xor d
        ld l,a
        ld h,high crcHigh
        ld a,(hl)
        xor e
        ld d,a
        inc h
        ld e,(hl)
        pop hl
        djnz checksumByte
        pop hl
        ld bc,16
        add hl,bc
        bit 6,h
        jr z,checksumBlock
        ld hl,romChecksum
        or a
        sbc hl,de
        ld hl,savedDescriptor
        ld de,descriptor
        ld bc,16
        ldir
        ret

cmosRead
        call cmosOpen
        ld bc,cmosData
        in a,(c)
        push af
        call cmosClose
        pop af
        ret
cmosWrite
        push af
        call cmosOpen
        ld bc,cmosData
        pop af
        out (c),a
cmosClose
        ld bc,cmosLock
        ld a,(cmosClosed)
        out (c),a
        ret
cmosOpen
        ld bc,cmosLock
        ld a,(cmosClosed)
        set 7,a
        out (c),a
        ld bc,cmosSelect
        ld a,#B0
        out (c),a
        ret

signature
        db 0,"vTR-DOS MDLn2!",0
signatureEnd
marker
        db "TS-RAMD",1
markerEnd
extendWc
        db 0
previousCmos
        db 0
cmosClosed
        db 0
savedDescriptor
        ds 16,0
escapeImage
        ei
        out (#1F),a
        ret
        include "resident.asm"
sitesImage equ residentImage+romSites

        macro crcTable bitShift
crcIndex = 0
        dup 256
crcWord = crcIndex << 8
        dup 8
        if crcWord & #8000
crcWord = ((crcWord << 1) ^ #1021) & #FFFF
        else
crcWord = (crcWord << 1) & #FFFF
        endif
        edup
        db (crcWord >> bitShift) & #FF
crcIndex = crcIndex+1
        edup
        endm
        align 256,0
crcHigh
        crcTable 8
crcLow
        crcTable 0
