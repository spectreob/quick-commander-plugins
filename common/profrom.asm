; SPDX-License-Identifier: MIT (see LICENSE)
;
; ProfROM's disk service on a Scorpion ZS-256 or a GMX (RST 8, DB #81): a file of a FAT32 partition by its name in
; the ROM's form, HD2,0:\FOLDER\GAME.TRD (its device, its partition). Compare each candidate on the source devices.
ProfBios        equ #81
ProfMount       equ #2F         ;HddMntE
ProfNoSettings  equ 4           ;B: the settings sector not written
ProfParts       equ 4           ;a device's partitions
ProfZcStorage   equ 4           ;QC's first Z-Controller card
ProfSecondCard  equ 6           ;QC storage for the second Z-Controller slot
ProfSecondMask  equ #FE         ;QC storages 6 and 7 are outside ProfROM's path lookup
ProfHard2       equ 7

; ProfNamed: ProfDisk the file of the block IX points at, its device and partition to be set. CF: QC does not know the
; file's folder. Keeps IX. Spoils the others.
ProfNamed
        call ProfStorage
        jr c,profFolder
        ld a,c
        and ProfSecondMask
        cp ProfSecondCard
        scf
        ret z                   ;the ROM would look up this path on the first slot
        ld a,c
        cp plugin.TagPanelExternal
        jr nz,profFolder
        bit 2,h
        assert plugin.TagFixedStorage == 1<<2
        scf
        ret z                   ;the ROM's paths do not address a tagged external drive
profFolder
        ld hl,profPath
        ld a,plugin.ValFolder
        call plugin.Get
        ret c
        ld de,profPath
        add hl,de
        ex de,hl                ;past the folder's path
        call ProfFile
        xor a
        ld (de),a
        ld hl,profPath
profSlash
        ld a,(hl)
        or a
        ret z
        cp "/"
        jr nz,profNext
        ld (hl),#5C
profNext
        inc hl
        jr profSlash

; ProfStorage: C is the storage of the plugin's input panel. CF when unavailable.
ProfStorage
        ld hl,0
        ld bc,0
        ld e,l
        ld a,plugin.ValTag
        jp plugin.Get

; ProfSourceDevices: HL the ROM devices to try after ProfNamed accepts the source. Keeps IX.
ProfSourceDevices
        call ProfStorage
        ld hl,ProfDevices
        ret c
        ld a,c
        cp plugin.TagPanelExternal
        jr nz,profSourceCard
        ld hl,ProfHardDevices
        ret
profSourceCard
        cp ProfZcStorage
        ret nz
        ld hl,ProfCardDevices
        ret

; ProfFile: the file's name, NAME.EXT, to DE, DE past it. Keeps IX. Spoils the others.
ProfFile
        push ix
        pop hl
        ld b,8
        call profName
        ld a,"."
        ld (de),a
        inc de
        push ix
        pop hl
        ld bc,plugin.BlockExtension
        add hl,bc
        ld b,3
; profName: the characters of a padded name at HL, B at most, to DE. Spoils AF, B, HL.
profName
        ld a,(hl)
        cp " "
        ret z
        ld (de),a
        inc hl
        inc de
        djnz profName
        ret

; ProfSave: ProfDisk mounted by the plugin's ProfMounted, the ROM's settings written. On a card put in after the
; machine's start the ROM's first call only makes its settings sector and fails, the second mounts. CF: refused.
ProfSave
        call profSaveOnce
        ret nc
profSaveOnce
        ld b,0
        jp ProfMounted

; ProfBack: the plugin's page 0 at #C000 again, the ROM's call may leave another. Keeps F.
ProfBack
        push af
        xor a
        call plugin.PageIn
        pop af
        ret

ProfCopyToHD1   db "Copy the file to HD1.",0
ProfDevices     db "201",0      ;the card, the hard disks
ProfCardDevices db "2",0
ProfHardDevices db "01",0
ProfDisk        db "HD"
ProfUnit        db "2,"
ProfPartition   db "0:"
profPath        ds 256,0        ;(ValFolder's; the ROM's most is 250, the folder's 127)
