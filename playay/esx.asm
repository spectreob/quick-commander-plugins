; The song is read above the esxDOS system variables, then lowered for the shared layout code.
openSong
        di
        call systemBack
        ld ix,ayHost.Folder
        ld a,"*"
        rst 8
        db #A9
        jr c,readError
        ld ix,ayHost.FileName
        ld a,"*"
        ld b,1
        rst 8
        db #9A
        jr c,readError
        push af
        ld hl,(fileLength)
        ld bc,FileLimit
        ld a,(fileLength+2)
        or a
        jr nz,readSized
        sbc hl,bc
        jr nc,readSized
        add hl,bc
        ld b,h
        ld c,l
readSized
        push bc
        pop hl
        ld (wanted),hl
        pop af
        ld ix,#6000
        call readClosed
        jr c,readError
        ld hl,(wanted)
        sbc hl,bc
        jr nz,readError
        push bc
        call swapVars
        pop bc
        ld hl,#6000
        ld de,Source
        ldir
        ret
wanted  dw 0
readError
        ld hl,readText
        jr readRefused
readText
        db "Can't read the AY file",0

; Read into IX, then close the handle even if the transfer fails.
readClosed
        push af
        rst 8
        db #9D
        pop hl
        push af
        push bc
        ld a,h
        rst 8
        db #9B
        pop bc
        pop hl
        ret c
        push hl
        pop af
        ret

systemBack
        im 1
        ld a,#3F
        ld i,a
        ld hl,ayHost.System
        ld de,#5C00
        ld bc,#100
        ldir
        ld iy,#5C3A
        ret

readRefused
        call showError
        xor a
        jr returnHost
showError
        push hl
        call clearText
        pop hl
        ld de,22*256
        ld b,32
        call printText
errorUp
        call keyScan
        inc a
        jr nz,errorUp
errorWait
        call keyScan
        inc a
        jr z,errorWait
        ret

returnHost
        ld sp,#FFF0
        push af
        call leave
        call systemBack
        ld ix,hostName
        ld a,"$"
        ld b,1
        rst 8
        db #9A
        jr c,returnFailed
        ld ix,ayHost.HostAt
        ld bc,ayHost.HostLength
        call readClosed
        jr c,returnFailed
        ld hl,-ayHost.HostLength
        add hl,bc
        ld a,h
        or l
        jr nz,returnFailed
        ld hl,ayHost.HostAt
        ld bc,ayHost.HostLength/2
        ld de,0
hostSum
        ld a,(hl)
        add a,e
        ld e,a
        inc hl
        ld a,(hl)
        add a,d
        ld d,a
        cpi
        jp pe,hostSum
        or e
        jr nz,returnFailed
        ld hl,(ayHost.Trailer)
        ld de,ayHost.Tag
        or a
        sbc hl,de
        jr nz,returnFailed
        ld hl,(ayHost.Trailer+2)
        pop af
        ld b,a
        ld a,(music)
        jp (hl)
returnFailed
        ld hl,missingHost
        call showError
        jp 0
missingHost
        db "Needs QHOST48.",0
hostName
        db "/SYS/QC/QHOST48.BIN",0

; Use the host's four-dot font in the two text rows.
textScreen
        push de
textColumn
        push bc
        push hl
        ld a,(hl)
        cp " "
        jr c,textUnknown
        cp #B0
        jr c,textGlyph
        cp #E0
        jr c,textUnknown
        sub #30
        jr textGlyph
textUnknown
        ld a,"?"
textGlyph
        sub " "
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        ld bc,ayHost.Font
        add hl,bc
        push de
        ld a,e
        and 7
        ld c,a
        ld a,e
        and #F8
        rrca
        rrca
        rrca
        ld e,a
        ld a,d
        and 7
        rrca
        rrca
        rrca
        or e
        ld e,a
        ld d,#50
        ld b,4
textGlyphPair
        ld a,(hl)
        and #F0
        call textRow
        ld a,(hl)
        rlca
        rlca
        rlca
        rlca
        and #F0
        call textRow
        inc hl
        djnz textGlyphPair
        pop de
        ld a,e
        add a,5
        ld e,a
        pop hl
        pop bc
        inc hl
        djnz textColumn
        pop de
        ret
textRow
        push bc
        ld b,c
        ld c,0
        inc b
        jr textAtBit
textShift
        srl a
        rr c
textAtBit
        djnz textShift
        push hl
        ex de,hl
        or (hl)
        ld (hl),a
        inc l
        ld a,c
        or (hl)
        ld (hl),a
        dec l
        ex de,hl
        inc d
        pop hl
        pop bc
        ret
