; SPDX-License-Identifier: MIT
; A Scorpion ZS-256 or a GMX with ProfROM: its ROM puts an image file of a FAT32 partition in a drive itself (RST 8,
; DB #81: its disk BIOS), emulating the disk controller for programs that go past TR-DOS. Nothing is copied. The ROM's
; TR-DOS takes the image from the settings sector each time a drive is chosen, so the image stays in the drive till
; another takes its place, as one put there by the ROM's Navigator. The drive is the one the Navigator's own setting
; "Automount on drive" names, where a SMUC board is there: the ROM tells an image in A or B from the real drive by the
; board's register. Without the board it is C, as it is where the setting can't be read. A drive's letter names another
; one for a mount alone: the setting stays. QC stays on the screen after such a mount, with a line telling the drive.
; The native card and hard disk use separate ROM devices. Compare the catalogue before saving the mount.
scorpionMachine equ 4           ;plugin.ValMachine's
dosHook         equ #3DCB       ;a CALL to ProfROM's drive selection in place of TR-DOS's LD (#5CF6),A
profRead        equ #24         ;HddDRd: 512-byte sectors of what was mounted last, counted from 1
profByName      equ 8           ;+the drive
profAgain       equ #80         ;+the drive: what the settings sector has for it
profDefault     equ 2           ;drive C
profNumber      equ #0101       ;a page of the ROM past the first two: its number
profTable       equ #0110       ;a monitor's page: the low byte of the address of #0100 to read for each 64K of the ROM
profMonitor     equ 2           ;the monitor's page of the first 64K, the other ones' 6, 10 and 14
profNavigator   equ 9
romPorts        equ #3FF0       ;ProfROM's TR-DOS: OUT (C),A: RET, then IN A,(C): RET
romPortIn       equ romPorts+3
smucVersion     equ #5FBA
smucDrives      equ #7FBA       ;bits 7 and 6: drives A and B are the real ones

; profTest: CF if the machine is not a Scorpion with ProfROM. Spoils AF, BC, DE, HL.
profTest
        ld a,plugin.ValMachine
        call plugin.Get
        ret c
        ld a,l
        cp scorpionMachine
        scf
        ret nz
        ld hl,dosHook
        call profDosRead
        ld a,(profDosBytes)
        cp #CD
        scf
        ret nz
        or a
        ret

; profDosRead: 16 bytes of the TR-DOS ROM at HL to profDosBytes. Keeps IX.
profDosRead
        push ix
        di
        push hl
        ld hl,descriptor
        ld de,savedDescriptor
        ld bc,16
        ldir
        pop hl
        ld c,romRead
        call romEntry
        ld hl,descriptor
        ld de,profDosBytes
        ld bc,16
        ldir
        ld hl,savedDescriptor
        ld de,descriptor
        ld bc,16
        ldir
        ei
        pop ix
        ret

; profRun: the image checked, its program chosen: find the image among the ROM's devices, mount it and run the program.
profRun
        call ProfNamed
        jr nc,profTryDevices
        ld a,c
        cp ProfHard2
        ld hl,ProfCopyToHD1
        jp z,tell
        and ProfSecondMask
        cp ProfSecondCard
        jr z,profFailed
        jp refuse
profTryDevices
        call ProfSourceDevices
profDevice
        ld a,(hl)
        or a
        jr z,profFailed
        inc hl
        push hl
        ld (ProfUnit),a
        ld a,"0"
profPart
        ld (ProfPartition),a
        ld b,ProfNoSettings
        call ProfMounted
        jr c,profNextPart
        call profSame
        jr z,profFound
        ld hl,profVerifyText
        ld (profNotice),hl
        call profRestore        ;the probe mounted a different image in this drive
profNextPart
        ld a,(ProfPartition)
        inc a
        cp "0"+ProfParts
        jr nz,profPart
        pop hl
        jr profDevice
profFailed
        ld hl,(profNotice)
        jp tell
profFound
        pop hl
        ld a,(mountOnly)
        or a
        jr nz,profOnlyMount
        ld hl,0
        ld a,plugin.ValRamDisk
        call plugin.Put         ;QC's last work with its disk: the image may take drive A
profOwnDrive
        call profChoose
        jr profWrite
profOnlyMount
        ld a,(profWanted)
        cp profNoDrive
        jr z,profOwnDrive
        call profTry
        jr nc,profWrite
        ld a,(profWanted)
        add a,"A"
        ld (profRefused),a
        ld hl,profRefusal
        jp tell
profWrite
        call ProfSave           ;the settings written: TR-DOS takes the image from them
        jr nc,profReadyDrive
        call profRestore
        ld hl,profSaveText
        jp tell
profReadyDrive
        ld a,(mountOnly)
        or a
        jr nz,profTold
        ld a,(profDrive)
        ld (ramInfo+plugin.RamDiskDrive),a
        xor a
        call plugin.BankIn
        jp startBasic

; profTold: the panels again, line 23 telling the image and its drive till a key.
profTold
        ld de,profDone
        call ProfFile
        ld hl,profDoneIn
        ld bc,profDoneEnd-profDoneIn
        ldir
        ld a,(profDrive)
        add a,"A"
        ld (de),a
        inc de
        ld a,"."
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,profDone
        jp tell

; profChoose: profDrive the ROM's own choice, C if it will not take an image there. Spoils all but IX.
profChoose
        call profSetting
        ret c
        cp profDefault
        ret z
        ld d,a
        call profBoard          ;without it the ROM has no use for its setting
        ret c
        ld a,d
        jr profTaken
; profTry: profDrive = A, CF if the ROM will not take an image there, profDrive C then. C and D are never real drives.
; Spoils all but IX.
profTry
        cp profDefault
        jr nc,profTaken
        ld d,a
        call profBoard
        jr c,profKeepDefault
        ld a,d
profTaken
        push af
        cp profDefault
        call nz,profRestore     ;restore the probe drive before changing it
        pop af
        ld (profDrive),a
        cp profDefault
        ret nc
        ld b,ProfNoSettings
        call ProfMounted
        jr c,profKeepDefault
        ld bc,smucDrives
        call profIn
        ld hl,profDrive
        bit 0,(hl)
        jr z,profRealDrive
        add a,a
profRealDrive
        add a,a
        ret nc                  ;the ROM's TR-DOS will take the image there
profKeepDefault
        call profRestore
        ld a,profDefault
        ld (profDrive),a
        scf
        ret

; profBoard: CF if there is no SMUC, by the ROM's own check, or no way to read its ports. Keeps D, IX.
profBoard
        push de
        ld hl,romPorts
        call profDosRead
        pop de
        ld hl,(profDosBytes+romPortIn-romPorts)
        ld bc,#78ED             ;IN A,(C)
        or a
        sbc hl,bc
        scf
        ret nz
        ld a,(profDosBytes+romPortIn-romPorts+2)
        cp #C9
        scf
        ret nz
        ld bc,smucVersion
        call profIn
        cp #FF                  ;no board
        ccf
        ret

; profSetting: A the drive of the Navigator's setting "Automount on drive" (0..3), CF if it is not known. The setting
; is a byte of the ROM's own memory page, its address is taken from the Navigator's command that reads it
; (profCommand). The Navigator is page 9 of the ROM: in the third 64K, chosen on a GMX by #7EFD, else by a read of one
; of #0100, #0104, #0108 and #010C with the monitor's page in, as the ROM's table there tells. Nothing is written but
; the paging ports.
; Spoils all but IX.
profSetting
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        ld bc,#7EFD
        bit 1,l
        jr z,profPlanes
        bit 2,l
        scf
        ret z                   ;#7EFD's byte is not known
        di
        in a,(c)
        rrca
        rrca
        rrca
        xor h
        and #80                 ;the turbo's bit as it is now
        xor h
        and #F0
        ld h,a
        and #8F
        or #60
        out (c),a
        push hl
        ld b,#DF
        ld a,7
        out (c),a
        ld b,#7F
        ld a,#10
        out (c),a
        ld b,#1F
        out (c),a
        call profSearch
        pop hl
        ld bc,#7EFD
        out (c),h
        jr profSettingRead
profPlanes
        di
        ld b,#7F
        ld a,#10
        out (c),a
        call profMonitorIn
        ld a,(profNumber)
        ld e,a
        and #F3
        cp profMonitor
        scf
        jr nz,profSettingRead
        ld hl,profTable+profNavigator/4
        call profPlane
        ld a,e
        rrca
        rrca
        and 3
        or low profTable
        ld l,a
        push hl
        ld bc,#1FFD
        ld a,#10
        out (c),a
        call profSearch
        call profMonitorIn
        pop hl
        call profPlane
profSettingRead
        call ProfBack
        ei
        ret
; profMonitorIn: the monitor's page of the ROM at #0000, the ROM's memory page at #C000. Keeps AF, DE. Spoils BC, L.
profMonitorIn
        ld bc,#1FFD
        ld l,#12
        out (c),l
        ret
; profPlane: the 64K of the ROM the table's byte at HL is for. Keeps F, H.
profPlane
        push af
        ld a,(hl)
        and #F3
        jr nz,profNoPlane       ;another ROM's bytes
        ld l,(hl)
        ld a,(hl)
profNoPlane
        pop af
        ret

; profSearch: profSetting's with the Navigator's page at #0000 and the ROM's memory page at #C000. The command must be
; there once.
profSearch
        ld a,(profNumber)
        cp profNavigator
        scf
        ret nz
        ld hl,0
        ld bc,#4000-7
profSearchNext
        ld a,(profCommand)
        cpir
        jr nz,profSearched
        push hl
        push bc
        inc hl
        inc hl
        ld de,profCommand+1
        ld b,profCommandEnd-profCommand-1
profSearchByte
        ld a,(de)
        cp (hl)
        jr nz,profSearchOther
        inc de
        inc hl
        djnz profSearchByte
profSearchOther
        pop bc
        pop hl
        jr nz,profSearchOn
        ld e,(hl)
        inc hl
        ld d,(hl)
        dec hl
        ld (profAt),de
        ld de,profTimes
        ld a,(de)
        inc a
        ld (de),a
profSearchOn
        ld a,b
        or c
        jr nz,profSearchNext
profSearched
        ld a,(profTimes)
        dec a
        scf
        ret nz
        ld hl,(profAt)
        ld a,h
        cp #C0
        ret c
        ld a,(hl)
        and 3
        ret
profCommand     db #3A,#E6,#03,#47,#CB,#F8 ;LD A,(nn): AND 3: LD B,A: SET 7,B, nn left out
profCommandEnd
profAt          dw 0
profTimes       db 0
profDosBytes    ds 16,0

; profIn: A from the board's port BC, read by the TR-DOS ROM: the port answers with it in alone. Spoils F, HL.
profIn
        di
        call profInRom
        ei
        ret
profInRom
        ld hl,romPortIn
        push hl
        jp dosTrampoline

; profRestore: the ROM's drive profDrive as the settings sector has it: an image, or the real drive. Keeps IX.
profRestore
        ld a,(profDrive)
        or profAgain
        ld b,ProfNoSettings
        jr profMountCall
; ProfMounted: the image ProfDisk names in drive profDrive, B the call's flags. CF, NZ: the ROM has not found it. Keeps
; IX.
ProfMounted
        ld a,(profDrive)
        or profByName
profMountCall
        ld de,ProfDisk
; profService: the ROM's service with its arguments in A, B and DE. Keeps IX.
profService
        push ix
        ld c,ProfMount
        rst 8
        db ProfBios
        call ProfBack
        pop ix
        ret nc
        or 1
        scf
        ret
; profSame: Z if the mounted image's catalogue is the file's: a TRD's 9 sectors, an SCL's files. Keeps IX.
profSame
        ld hl,(directoryAt)
        ld bc,infoFree+#1F
        ld a,(sclInput)
        or a
        jr z,profCompare
        ld a,(sclCount)
        ld l,a
        ld h,0
        dup 4
        add hl,hl
        edup
        ld b,h
        ld c,l
        ld hl,(directoryAt)
profCompare
        ld de,1
profSector                      ;HL the file's, BC its bytes left, DE the image's sector
        push ix
        push bc
        push de
        push hl
        ld hl,profBuffer
        ld bc,1*256+profRead
        rst 8
        db ProfBios
        call ProfBack
        pop hl
        pop de
        pop bc
        pop ix
        jr c,profOther
        push de
        ld de,profBuffer
profByte
        ld a,(de)
        inc de
        cpi
        jr nz,profByteOther
        jp po,profByteOther     ;BC 0 (Z): all the same
        ld a,d
        cp high profBuffer+2
        jr nz,profByte
        ld a,e
        cp low profBuffer
        jr nz,profByte
        pop de
        inc de
        jr profSector
profByteOther
        pop de
        ret
profOther
        or 1
        ret

profText        db "ProfROM can't mount this image (FAT32 only).",0
profVerifyText  db "ProfROM can't verify this image.",0
profSaveText    db "ProfROM can't save the disk mount.",0
profNotice      dw profText
profRom         db 0            ;not 0: ProfROM mounts, no RAM disk
profDrive       db profDefault
profNoDrive     equ #FF
profWanted      db profNoDrive  ;the drive's letter pressed, from 0
profPanels      ds plugin.PanelsSize
profRefusal     db "No images in drive "
profRefused     db "A: use C or D.",0
profDoneIn      db " is now in drive "
profDoneEnd
profDone        ds 8+1+3+profDoneEnd-profDoneIn+3 ;NAME.EXT, profDoneIn, the letter, a full stop, 0
        include "../common/profrom.asm"

savedDescriptor ds 16,0
