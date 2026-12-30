; SPDX-License-Identifier: MIT (see LICENSE)
;
; Name a new file, then open its draft. On a collision
; ask for confirmation before reissuing the same create request with replacement.
        module savefile

        ifndef SAVE_FILE_ADDRESS
; A: create flags. Return the target panel kind in A, or ErrNotAllowed.
Target
        push af
        ld hl,Panels
        ld a,plugin.ValPanels
        call plugin.Get
        pop de
        ret c
        ld a,d
        and plugin.CreateHere
        ld a,(Panels+plugin.PanelsCan)
        jr nz,active
        bit 7,a
        jr nz,active
        and plugin.PanelOtherCanWrite
        ld a,(Panels+plugin.PanelsOtherMedium)
        jr capable
active
        and plugin.PanelCanWrite
        ld a,(Panels+plugin.PanelsMedium)
capable
        ret nz
        ld a,plugin.ErrNotAllowed
        scf
        ret
        endif

; HL: create record. DE: zero-terminated prompt. Return FnCreate's result. The editor asks for its place itself, past
; the name: a slow call, not to be made over its screen.
Open
        ld (record),hl
        ifndef SAVE_FILE_ADDRESS
        push de
        ld a,(hl)
        call Target
        pop de
        ret c
        ld a,#FF
        jr inputName
; Like Open with the target already known in A. The converters keep
; the canonical short spelling of their FAT output.
OpenAt
        ld (record),hl
inputName
        ld (targetKind),a
        endif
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
        call editWithTarget
        ret c
        ld hl,(nameAt)
        ld de,(record)
        inc de
        ld bc,8
        ldir
        inc hl
        ld c,3
        ldir
        ifdef SAVE_FILE_ADDRESS
        call ed.CreateNamed
        else
        ld a,(targetKind)
        cp plugin.PanelFolder
        call z,FatName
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
        call editWithTarget
        ret c
        ld a,(replace)
        and #DF
        cp "Y"
        ld a,plugin.ErrCancelled
        scf
        ret nz
        ld hl,(record)
        ifdef SAVE_FILE_ADDRESS
        ld (hl),plugin.CreateHere|plugin.CreateReplace ;not CreateSized: another file is not written in place
        jp ed.CreateFile
        else
        set 1,(hl)
        ld a,plugin.FnCreate
        jp plugin.Call
        endif

; The editor shows the field in its own row, whatever its screen: a question of its own, the field HL (C bytes of the
; question, then B of the text; E a column to step over, #FF none). CF: ErrCancelled.
        ifdef SAVE_FILE_ADDRESS
editWithTarget
EditField
        call localInput
        jr fieldDone
        else
editWithTarget
        push bc
        push de
        push hl
        call localEditorAvailable
        jr c,hostInput
chooseEditor
        ld a,(Panels+plugin.PanelsLetter)
        sub "A"
        cp 4
        jr nc,hostInput         ;a mounted disk drive has a letter from A through D
        ld a,(Panels+plugin.PanelsCan)
        and plugin.PanelCanCard
        jr nz,hostInput
        pop hl
        pop de
        pop bc
        call localInput
        jr fieldDone
hostInput
        pop hl
        pop de
        pop bc
        ld a,plugin.FnInput
        call plugin.Call
        endif
fieldDone
        push af
        call WaitRelease
        pop af
        ret
; Release the matrix keys and consume a queued key or a pressed mouse button.
WaitRelease
        ld bc,#FEFE
keyRow
        in a,(c)
        and #1F
        cp #1F
        jr nz,WaitRelease
        rlc b
        jr c,keyRow
        ld a,plugin.FnKey       ;consume any repeat queued before the release
        jp plugin.Call

        ifndef SAVE_FILE_ADDRESS
localEditorAvailable
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        bit 3,l
        assert plugin.MachineDirectPaging == 1<<3
        ret nz
        scf
        ret
        endif

; Diskette-only QC may lack the overlay behind FnInput. Draw the same field
; on the standard screen and leave disk verification to FnCreate.
localInput
        ld a,e
        ld (fieldSkip),a
        ifdef SAVE_FILE_ADDRESS
        ld (ed.QuestionAt),hl
        ld a,c
        ld (ed.QuestionSize),a
        ld a,b
        ld (FieldWidth),a
        ld b,0
        add hl,bc
        ld (fieldAt),hl
        else
        push bc
        push hl
        ld hl,#50E0             ;line 23 pixels
        ld b,8
clearRow
        push bc
        push hl
        ld b,32
        xor a
clearPixels
        ld (hl),a
        inc l
        djnz clearPixels
        pop hl
        inc h
        pop bc
        djnz clearRow
        ld hl,#5AE0             ;line 23 attributes
        ld b,32
rowInk
        ld (hl),7
        inc l
        djnz rowInk
        pop hl
        pop bc
        push bc
        ld b,c
        ld de,23*256
        ld a,b
        or a
        jr z,promptDone
        ld a,plugin.FnPrint
        call plugin.Call
promptDone
        pop bc
        ld (fieldAt),hl
        ld a,b
        ld (FieldWidth),a
        ld a,c
        call pixelColumn
        ld (fieldX),a
        endif
        xor a
        jr fieldAtColumn

fieldHome
        xor a
        jr fieldAtColumn
fieldEnd
        ld a,(FieldWidth)
        dec a
        jr fieldAtColumn
fieldTab
        ld a,(fieldSkip)
        inc a
        jp z,fieldWait
        ld hl,FieldColumn
        cp (hl)
        jr nz,fieldAtColumn
        jp fieldHome
fieldLeft
        ld a,(FieldColumn)
        or a
        jp z,fieldWait
        dec a
        ld hl,fieldSkip
        cp (hl)
        jr nz,fieldAtColumn
        dec a
        jr fieldAtColumn
fieldRight
        ld a,(FieldColumn)
        ld hl,fieldSkip
        inc a
        cp (hl)
        jr nz,rightBound
        inc a
rightBound
        ld hl,FieldWidth
        cp (hl)
        jr nc,fieldDraw
fieldAtColumn
        ld (FieldColumn),a
fieldDraw
        ifndef SAVE_FILE_ADDRESS
        ld hl,(fieldAt)
        ld a,(FieldWidth)
        ld b,a
        ld a,(fieldX)
        ld e,a
        ld d,23
        ld a,plugin.FnPrint
        call plugin.Call
        endif
        ld a,1
        ld (fieldVisible),a
        ld (fieldBlink),a
        call fieldChar
        ld a,"_"
        cp (hl)
        jr nz,paintCursor
        ld a," "
paintCursor
        call drawCursor
fieldWait
        call WaitPageIn
        ei
fieldWaitKey
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr nz,fieldKey
        ld hl,fieldBlink
        dec (hl)
        jp nz,fieldWait
        ld (hl),8
        ld hl,fieldVisible
        ld a,(hl)
        xor 1
        ld (hl),a
        call fieldChar
        ld a,(hl)
        jr z,paintCursor
        ld a,"_"
        cp (hl)
        jr nz,paintCursor
        ld a," "
        jr paintCursor

fieldKey
        call WaitPageOut
        cp 13                   ;Enter
        jr z,fieldAccept
        cp plugin.KeyMouse|plugin.MouseRight
        jr c,fieldKeyboard
        cp plugin.KeyMouse|plugin.MouseRight|plugin.MouseLeft|plugin.MouseThird|8
        jr nc,fieldKeyboard
        rrca
        jr c,fieldCancel
        rrca
        jr c,fieldAccept
        jp fieldWait
fieldKeyboard
        cp 6                    ;Caps Lock
        jr z,fieldCaps
        cp 14                   ;Extend
        jr z,fieldCyrillic
        cp 8
        jp z,fieldLeft
        cp 9
        jp z,fieldRight
        cp 15                   ;Graphics
        jp z,fieldTab
        cp #C7                  ;Symbol Shift+Q
        jp z,fieldHome
        cp #C8                  ;Symbol Shift+E
        jp z,fieldEnd
        cp 12                   ;Delete
        jr z,fieldDelete
        cp " "
        jr c,fieldCancel
        call fieldLetter
        jp c,fieldWait
        push af
        call fieldChar
        pop af
        ld (hl),a
        jp fieldRight
fieldAccept
        call restoreCursor
        xor a
        ret
fieldCancel
        call restoreCursor
        ld a,plugin.ErrCancelled
        scf
        ret
fieldCaps
        ld hl,caseFlip
        ld a,(hl)
        xor #20
        ld (hl),a
        jp fieldWait
fieldCyrillic
        ld hl,cyrillic
        ld a,(hl)
        xor 1
        ld (hl),a
        jp fieldWait
fieldDelete
        call fieldChar
        ld a,(FieldColumn)
        or a
        jp z,fieldWait
        inc a
        ld de,FieldWidth
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,fieldDeleteBack
        ld a,(hl)
        cp " "
        jr nz,fieldSpace
fieldDeleteBack
        ld a,(FieldColumn)
        dec a
        dec hl
        ld de,fieldSkip
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,fieldBack
        dec a
        dec hl
fieldBack
        ld (FieldColumn),a
fieldSpace
        ld (hl)," "
        jp fieldDraw

; Translate the printable keys and the extra symbols on Spectrum keyboards.
fieldLetter
        cp "z"+1
        jr c,fieldAscii
        ld hl,symbolKeys
        ld bc,5
        cpir
        scf
        ret nz
        ld a,c
        add a,"["
fieldAscii
        ld d,a
        or #20
        sub "a"
        cp 26
        jr nc,fieldSign
        ld e,a
        ld a,(caseFlip)
        xor d
        ld d,a
        ld a,(cyrillic)
        or a
        ld a,d
        ret z
        ld hl,russianLetters
        ld d,0
        add hl,de
        cp "a"
        ld a,(hl)
        jr nc,fieldSmallRussian
        or a
        ret
fieldSign
        ld a,(cyrillic)
        or a
        ld a,d
        ret z
        ld hl,russianSigns
        ld bc,8
        cpir
        jr z,fieldRussianSign
        or a
        ret
fieldRussianSign
        ld hl,russianSigned+7
        or a
        sbc hl,bc
        ld a,(caseFlip)
        or a
        ld a,(hl)
        ret nz
        cp #80
        jr nc,fieldSmallRussian
        or a
        ret
fieldSmallRussian
        add a,#20
        cp #B0
        jr c,fieldLetterDone
        add a,#30
fieldLetterDone
        or a
        ret

fieldChar
        ld hl,(fieldAt)
        ld a,(FieldColumn)
        ld e,a
        ld d,0
        add hl,de
        ret
restoreCursor
        call fieldChar
        ld a,(hl)
drawCursor
        ifdef SAVE_FILE_ADDRESS
        jp ed.QuestionShow
        else
        ld (cursorInk),a
        ld a,(FieldColumn)
        call pixelColumn
        ld e,a
        ld a,(fieldX)
        add a,e
        ld e,a
        ld d,23
        ld hl,cursorInk
        ld b,1
        ld a,plugin.FnPrint
        jp plugin.Call
pixelColumn
        ld e,a
        add a,a
        add a,a
        add a,e
        ret
        endif

symbolKeys     db #CD,#CB,#CC,#E2,#C3
russianLetters db #94,#88,#91,#82,#93,#80,#8F,#90,#98,#8E,#8B,#84,#9C
               db #92,#99,#87,#89,#8A,#9B,#85,#83,#8C,#96,#97,#8D,#9F
russianSigns   db "[];',./?"
russianSigned  db #95,#9A,#86,#9D,#81,#9E,".,"
fieldAt        dw 0
fieldSkip      db 0
FieldWidth     db 0
        ifndef SAVE_FILE_ADDRESS
fieldX         db 0
        endif
FieldColumn    db 0
fieldBlink     db 0
fieldVisible   db 0
        ifndef SAVE_FILE_ADDRESS
cursorInk      db 0
        endif
caseFlip       db 0
cyrillic       db 0

FatName
        ld hl,(record)
FatNameAt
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
        ifndef SAVE_FILE_ADDRESS
targetKind  db 0
        endif
illegal     db '"*+,./:;<=>?[\\]|'
illegalEnd
confirmation db "Replace? "
replace      db "N "
field       ds 27
Panels      ds plugin.PanelsSize

        include "../common/wait-page.asm"
        endmodule
