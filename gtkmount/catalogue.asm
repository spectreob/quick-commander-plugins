; Convert the SCL headers to track zero, leaving the prefetched payload in place.
archiveCatalogue
        ld hl,window
        ld bc,trackSize
        call clearBytes
        ld hl,sclHeads
        ld de,window
        ld bc,trackSectors
        ld a,(sclFiles)
makeEntry
        push af
        push bc
        ld bc,sclEntrySize
        ldir
        pop bc
        push hl
        push de
        call sectorTrack
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        dec hl
        dec hl
        ld a,(hl)
        inc hl
        inc hl
        inc hl
        ex de,hl
        pop hl
        add a,c
        ld c,a
        jr nc,entryCounted
        inc b
entryCounted
        pop af
        dec a
        jr nz,makeEntry
        call sectorTrack
        ld (window+infoFree),de
        ld hl,diskSectors
        or a
        sbc hl,bc
        ret c
        ld (usedSectors),bc
        ld (window+infoLeft),hl
        ld a,#16
        ld (window+infoType),a
        ld a,(sclFiles)
        ld (window+infoCount),a
        ld a,#10
        ld (window+infoId),a
        ld hl,window+infoSector+#EA
        ld b,9
        call spaces
        ld hl,window+infoName
        ld b,8
        push hl
        call spaces
        pop de
        ld hl,mountInput+plugin.MountName
infoLabel
        ld a,(hl)
        cp "."
        ret z
        ld (de),a
        inc hl
        inc de
        jr infoLabel
sectorTrack
        ld a,c
        and trackSectors-1
        ld e,a
        ld a,c
        and #F0
        or b
        rrca
        rrca
        rrca
        rrca
        ld d,a
        ret
spaces
        ld (hl)," "
        inc hl
        djnz spaces
        ret

bootEntry
        ld a,(mountInput+plugin.MountAction)
        cp plugin.MountBoot
        ret nz
        ld hl,window
        ld b,dirEntries
bootNext
        ld a,(hl)
        or a
        jr z,showDrive
        push hl
        push bc
        ld de,bootName
        ld b,9
bootSame
        ld a,(de)
        cp (hl)
        jr nz,bootOther
        inc hl
        inc de
        djnz bootSame
bootOther
        pop bc
        pop hl
        jr z,bootFound
        ld de,entrySize
        add hl,de
        djnz bootNext
showDrive
        ld a,plugin.MountShowDrive
        ld (mountResult),a
        ret
bootFound
        ld a,plugin.MountBoot
        ld (mountResult),a
        ld de,mountResult+plugin.MountEntry
        ld bc,entrySize
        ldir
        ret
