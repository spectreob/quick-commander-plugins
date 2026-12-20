; SPDX-License-Identifier: MIT (see LICENSE)
;
; Name a new file through QC's editor, then open its draft. On a collision
; ask for confirmation before reissuing the same create request with replacement.
        module savefile

; A: create flags. Return the target panel kind in A, or ErrNotAllowed.
Target
        push af
        ld hl,panels
        ld a,plugin.ValPanels
        call plugin.Get
        pop de
        ret c
        ld a,d
        and plugin.CreateHere
        ld a,(panels+plugin.PanelsCan)
        jr nz,active
        bit 7,a
        jr nz,active
        and plugin.PanelOtherCanWrite
        ld a,(panels+plugin.PanelsOtherMedium)
        jr capable
active
        and plugin.PanelCanWrite
        ld a,(panels+plugin.PanelsMedium)
capable
        ret nz
        ld a,plugin.ErrNotAllowed
        scf
        ret

; HL: create record. DE: zero-terminated prompt. Return FnCreate's result.
Open
        ld (record),hl
        push de
        ld a,(hl)
        call Target
        pop de
        ret c
        ifndef SAVE_FILE_ADDRESS
        ld a,#FF
        endif
        jr inputName
; Like Open with the target already known in A. The converters keep
; the canonical short spelling of their FAT output.
OpenAt
        ld (record),hl
inputName
        ld (targetKind),a
        ex de,hl
        ld de,field
        ld c,0
promptByte
        ld a,(hl)
        inc hl
        or a
        jr z,copyName
        ld (de),a
        inc de
        inc c
        jr promptByte
copyName
        ld a,c
        ld (fieldLength),a
        ld (nameAt),de
        ld hl,(record)
        inc hl
        ld bc,8
        ldir
        ld a,#F3                ;the narrow dot separating the eight and three fields
        ld (de),a
        inc de
        ld c,3
        ldir
        ld a,(fieldLength)
        ld c,a
        ld b,12
        ld hl,field
        ld e,8
        call EditField
        ret c
        ld hl,(nameAt)
        ld de,(record)
        inc de
        ld bc,8
        ldir
        inc hl
        ld c,3
        ldir
        ld a,(targetKind)
        ifdef SAVE_FILE_ADDRESS
        call ed.SaveName
        else
        cp plugin.PanelFolder
        call z,fatName
        endif
        ifdef SAVE_FILE_ADDRESS
        call ed.CreateFile
        else
        ld hl,(record)
        ld a,plugin.FnCreate
        call plugin.Call
        endif
        ret nc
        cp plugin.ErrExists
        scf
        ret nz
        ld hl,replace
        ld (hl),"N"
        ld hl,confirmation
        ld bc,2*256+replace-confirmation
        ld e,#FF
        call EditField
        ret c
        ld a,(replace)
        and #DF
        cp "Y"
        ld a,plugin.ErrCancelled
        scf
        ret nz
        ld hl,(record)
        set 1,(hl)
        ld a,plugin.FnCreate
        jp plugin.Call

; Finish QC's modal input before the answer's key can repeat into the plugin.
EditField
        ld a,plugin.FnInput
        call plugin.Call
        push af
waitRelease
        ld bc,#FEFE
keyRow
        in a,(c)
        and #1F
        cp #1F
        jr nz,waitRelease
        rlc b
        jr c,keyRow
        ld a,plugin.FnKey       ;consume any repeat queued before the release
        call plugin.Call
        pop af
        ret

fatName
        ld hl,(record)
        ld bc,9
        add hl,bc
        ld b,8
        push hl
        call namePart
        pop hl
        inc hl
        inc hl
        inc hl
        ld b,3
namePart
        dec hl
        ld a,(hl)
        cp " "
        jr nz,foldLetter
        djnz namePart
        ret
foldLetter
        ld a,(hl)
        cp "a"
        jr c,upper
        cp "z"+1
        jr nc,upper
        sub "a"-"A"
upper
        push hl
        push bc
        ld hl,illegal
        ld bc,illegalEnd-illegal
        cpir
        pop bc
        pop hl
        jr z,substitute
        cp " "+1
        jr c,substitute
        cp #7F
        jr c,valid
substitute
        ld a,"_"
valid
        ld (hl),a
        dec hl
        djnz foldLetter
        ret

StopHint
        ld hl,stop
        ld b,stopEnd-stop
        ld de,23*256+125
        ld a,plugin.FnPrint
        jp plugin.Call

stop    db "A, Break: stop"
stopEnd
record      dw 0
nameAt      dw 0
fieldLength db 0
targetKind  db 0
illegal     db '"*+,./:;<=>?[\\]|'
illegalEnd
confirmation db "Replace? "
replace      db "N "
field       ds 27
panels      ds plugin.PanelsSize

        endmodule
