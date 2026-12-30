; SPDX-License-Identifier: MIT (see LICENSE)
;
; Ted, a QC plugin editing a text file, the minimal one: the text in the file's 16K window (16383 bytes at
; most), the arrows move the cursor, a key types its character in place, Enter starts a new line with the file's own
; line end (CR, LF or CR LF: its first one's; CR in a file of none), Delete takes the character before the cursor (a
; line end as one), Caps Lock (Caps Shift+2) the capitals; True video and Inv video (Caps Shift+3, 4) a page up and
; down, Symbol Shift+Q and E the text's start and end, as the text viewer's; Symbol Shift+Y, U, F, G, S, D and A type
; the signs drawn on these keys, [ ] { } | \ ~. Extend (both shifts), then: S saves as another name, offering the
; edited file's name; D deletes the cursor's line; F finds a text, G goes to a line (a field in the keys' line asks for
; them); C switches the coding shown and typed, DOS (cp866) or UTF-8 (told at the start as the text viewer tells it;
; the bytes kept), R Cyrillic (ЙЦУКЕН) or Latin; H opens help. Graph saves under the open file's name. In
; UTF-8 the cursor, Delete and the columns go by characters, shown by the viewer's table. Edit or Break goes back to
; QC, asking to save changed text. The text's lines are on the screen's rows (a line past the columns moved sideways
; with the cursor), below them a line with the file's name, the cursor's line and column, and a line with the keys.
; Its key in the panels is E (MENU.INI: Ted|E*; F4 on a PC keyboard), on any file; on a folder or ".." a new text, a
; nameless file of no bytes (its status line "New file", its name asked at saving); Enter stays the viewers'.
;
; One source, a screen each: the Spectrum's (screen-zx.asm: QC's font, 22 rows of 51 characters; Ted), the ATM Turbo
; 2+ and BaseConf text screen (screen-atm.asm, 80x25; TedATM, tedatm/tedatm.asm), GMX's 640x200 (screen-gmx.asm;
; TedGMX, tedgmx/tedgmx.asm) and TS-Conf's text mode (screen-ts.asm; TedTS, tedts/tedts.asm), as the text viewer's
; QView, QViewATM, QViewGMX, QViewTS.
;
; Build: just build in the plugins' folder, or sjasmplus ted/ted.asm (writes the file TED).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/utf8-lookup.asm"
        module ed

Text            equ #C000       ;the text: the file's 16K window (page 0)
TextMost        equ #3FFF       ;its bytes at most (its end within the page)
        ifdef WIDE_EDIT
Rows            equ 23          ;80x25: the text's lines 0..22, the status line 23, the keys 24
Columns         equ 80
        else
Rows            equ 22          ;the text's lines on the screen, 0..21
Columns         equ 51          ;QC's font's characters a line (plugin.FnPrint)
        endif
StatusLine      equ Rows
KeysLine        equ Rows+1
CR              equ #0D
LF              equ #0A
KeyCapsLock     equ 6
KeyEdit         equ 7
KeyLeft         equ 8
KeyRight        equ 9
KeyDown         equ 10
KeyUp           equ 11
KeyDelete       equ 12
KeyEnter        equ 13
KeyExtend       equ 14
KeyGraph        equ 15
KeyPageUp       equ 4           ;True video (Caps Shift+3), as the text viewer's
KeyPageDown     equ 5           ;Inv video (Caps Shift+4)
KeyHome         equ #C7         ;Symbol Shift+Q
KeyEnd          equ #C8         ;Symbol Shift+E
KState          equ #5C00       ;the ROM's two key slots of 4 bytes (sysvars.KSTATE), #FF a free one
StackRoom       equ 96          ;our calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        ifdef ATM_EDIT
        pluginHeader Size,plugin.KindEdit,plugin.FlagCovers,plugin.MachineAtmVideo|plugin.MachineDirectPaging,0,plugin.PagesAtm
        else
        ifdef GMX_EDIT
        pluginHeader Size,plugin.KindEdit,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineGmxVideo|plugin.MachineDirectPaging,0,0
        else
        ifdef TS_EDIT
        pluginHeader Size,plugin.KindEdit,plugin.FlagCovers,plugin.MachineTsVideo|plugin.MachineDirectPaging,0,0
        else
        pluginHeader Size,plugin.KindEdit,plugin.FlagCovers,0,0,0
        endif
        endif
        endif
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,tooLong
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,TextMost+1
        or a
        sbc hl,de
        jp nc,tooLong
        add hl,de
        ld de,Text
        add hl,de
        ld (textEnd),hl
        call endingFind
        call codingFind
        ld a,plugin.ValFileStart
        call plugin.Get
        jr nc,sourceStartSet
        ld hl,#8000
sourceStartSet
        ld (sourceStart),hl
        push ix
        pop hl
        ld de,sourceName
        ld bc,11
        ldir
        ld a,(ix+0)             ;a nameless file (E on a folder: a new one)
        cp " "
        jr z,nameNew
        call FileName           ;the name for the status line (NameText, B)
        jr nameGot
nameNew
        ld hl,newText
        ld de,NameText
        ld bc,newTextSize
        ldir
        ld b,newTextSize
nameGot
        ld a,b
        cp nameMost
        jr c,nameShort
        ld a,nameMost
nameShort
        ld (nameLength),a
        call screenPrepare
        jr c,notMine            ;this screen not on this machine
        ifndef WIDE_EDIT
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,mouseStart
        ld (MousePlace),hl
mouseStart
        call MouseInit
        endif
        call showScreen
        call drawAll
        call statusShow
        call cursorFlip
edit
        call savefile.WaitPageIn
        ei
        xor a                   ;no key down: the ROM's key slots freed, a quick press again a new key (QC's REPDEL
        in a,(#FE)              ;16 and REPPER 1 repeat a slot never freed each frame)
        cpl
        and #1F
        jr nz,editWait
        dec a
        ld (KState),a
        ld (KState+4),a
editWait                        ;the editor's wait for a key (its frame)
        halt
        ifndef WIDE_EDIT
        call MousePoll           ;keep the pointer's position for the save question
        endif
        ld a,plugin.FnKey
        call plugin.Call
        jr z,edit
        call savefile.WaitPageOut
        push af
        call cursorFlip         ;off: the drawing below may print over its cell
        ld a,(told)
        or a
        call nz,keysShow        ;a message on line 23 till this key
        pop af
        call keyDo
        call viewKeep
        call cursorFlip
        jr edit
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
tooLong
        ld hl,tooLongText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
tooLongText
        db "Too long to edit: 16383 bytes at mos","t"+#80

; keyDo handles editing, navigation and commands.
keyDo
        cp KeyEdit
        jp z,leave
        cp KeyGraph
        jp z,save
        cp KeyExtend
        jp z,extend
        cp KeyCapsLock
        jr z,capsSwitch
        cp KeyLeft
        jp z,left
        cp KeyRight
        jp z,right
        cp KeyUp
        jp z,up
        cp KeyDown
        jp z,down
        cp KeyDelete
        jp z,delete
        cp KeyEnter
        jp z,enter
        cp KeyPageUp
        jp z,pageUp
        cp KeyPageDown
        jp z,pageDown
        cp KeyHome
        jp z,home
        cp KeyEnd
        jp z,end
        cp " "
        ret c                   ;another control key
        ld hl,russian
        bit 0,(hl)
        call nz,russianOf
        jr c,typeRussian
        cp #80
        jr nc,signOf
        cp "a"
        jp c,type
        cp "z"+1
        jp nc,type
        ld hl,caps
        bit 0,(hl)
        jp z,type
        and #DF                 ;Caps Lock: a capital
        jp type
typeRussian                     ;A the letter, NZ a capital's key
        call z,capsCapital
        jp type
capsCapital                     ;Caps Lock: a capital
        ld hl,caps
        bit 0,(hl)
        ret z
        jp capital
capsSwitch                      ;(the plugin's own: QC's system variables not written)
        ld hl,caps
        ld a,(hl)
        xor 1
        ld (hl),a
        ret
signOf                          ;a letter's token with Symbol Shift: the sign drawn on its key; another one, a click: none
        ld hl,signTokens
        ld bc,signTokensSize
        cpir
        ret nz
        ld c,signTokensSize-1
        add hl,bc
        ld a,(hl)
        jp type
signTokens                      ;Symbol Shift+Y, U, F, G, S, D, A
        db #C6,#C5,#CC,#CB,#C3,#CD,#E2
signTokensSize  equ $-signTokens
        db "[]{}|",#5C,"~"
        assert $-signTokens == 2*signTokensSize

; The moves: the cursor a character on or back (a line end as one), a line up or down at the column wanted (want: the
; column of the last move sideways or edit).
left
        ld hl,(cursor)
        call atStart
        ret z
        dec hl
        ld a,(hl)
        cp LF
        jr z,leftLf
        cp CR
        jr z,cursorSide
        ld a,(coding)
        or a
        jr z,cursorSide
        inc hl                  ;UTF-8: its character's lead byte
        call charBefore
        jr cursorSide
leftLf
        call atStart
        jr z,cursorSide
        dec hl
        ld a,(hl)
        cp CR
        jr z,cursorSide
        inc hl
cursorSide
        ld (cursor),hl
wantSet
        call column
        ld (want),hl
        ret
right
        ld hl,(cursor)
        call before
        ret nc
        ld a,(hl)
        call isEnd
        jr z,rightEnd
        call charPast
        jr cursorSide
rightEnd
        call endPast
        jr cursorSide
up
        ld hl,(cursor)
        call lineStart
        call atStart
        ret z                   ;the first line
        call lineBefore
        jr columnTake
down
        ld hl,(cursor)
        call lineEnd
        call before
        ret nc                  ;the last line
        call endPast
columnTake                      ;the line at HL: the cursor at its column want (at its end if shorter)
        ld a,(coding)
        or a
        jr nz,columnWalk
        push hl
        call lineEnd
        pop de
        push hl
        or a
        sbc hl,de               ;the line's length
        ld bc,(want)
        sbc hl,bc
        pop hl
        jr c,columnSet          ;shorter: its end
        ex de,hl
        add hl,bc
columnSet
        ld (cursor),hl
        ret
columnWalk                      ;UTF-8: want characters on
        ld bc,(want)
columnStep
        ld a,b
        or c
        jr z,columnSet
        call before
        jr nc,columnSet
        ld a,(hl)
        call isEnd
        jr z,columnSet
        call charPast
        dec bc
        jr columnStep

; The pages, as the text viewer's: the cursor and the top a screen's lines up or down at the column wanted, the top
; no lower than the last screen's (the last line on the bottom row); Home the text's start, End its end (its line on
; the bottom row if it was off the screen).
pageDown
        ld hl,(cursor)
        call lineStart
        ld b,Rows
        call linesDown
        ld a,c
        or a
        ret z                   ;the last line
        push hl
        add a,Rows-1            ;the lines under the top, a page and a screen at most
        ld b,a
        ld hl,(top)
        push hl
        call linesDown
        pop hl
        ld a,c
        sub Rows-1
        jr c,pageCursor
        jr z,pageCursor         ;the last screen shown
        ld b,a
        call linesDown
        ld (top),hl
        ld hl,(topLine)
        ld b,0
        add hl,bc
pageTop
        ld (topLine),hl
        call drawAllAsk
pageCursor
        pop hl
        jp columnTake
pageUp
        ld hl,(cursor)
        call lineStart
        ld b,Rows
        call linesUp
        push hl
        ld hl,(top)
        ld b,Rows
        call linesUp
        ld a,c
        or a
        jr z,pageCursor
        ld (top),hl
        ld hl,(topLine)
        ld b,0
        sbc hl,bc               ;(CF 0: linesUp's INC)
        jr pageTop
home
        ld hl,Text
        xor a
        jr cursorTo
end
        ld hl,(textEnd)
        ld a,Rows-1

; cursorTo puts the cursor at HL, the column wanted its; its line off the screen, the view moves to show it on row A
; (the text's first line at most at the top, the last screen's top at least). Spoils AF, BC, DE, HL.
cursorTo
        ld (cursor),hl
        push af
        call lineStart
        ex de,hl
        ld hl,(top)
        or a
        sbc hl,de
        jr z,cursorShown        ;the top line's
        jr nc,cursorMoved       ;above it
        call rowOf
        cp Rows
        jr c,cursorShown
cursorMoved
        pop bc
        ld hl,(cursor)
        call lineStart
        call linesUp
        push hl                 ;the top no lower than the last screen's
        ld b,Rows-1
        call linesDown
        pop hl
        ld a,Rows-1
        sub c
        ld b,a
        call linesUp
        ld (top),hl
        call lineNumber
        ld (topLine),de
        call drawAllAsk
        jp wantSet
cursorShown
        pop af
        jp wantSet

; linesDown: HL (a line's start) B lines on at most (the last line's start at most), C the lines moved. linesUp so
; back (the text's start at most). Spoil AF, B, DE.
linesDown
        ld c,0
        inc b
linesDownNext
        dec b
        ret z
        push hl
        call lineEnd
        call before
        pop de
        jr nc,linesDownLast
        call endPast
        inc c
        jr linesDownNext
linesDownLast
        ex de,hl
        ret
linesUp
        ld c,0
        inc b
linesUpNext
        dec b
        ret z
        call atStart
        ret z
        call lineBefore
        inc c
        jr linesUpNext

; lineNumber: DE the number (from 0) of the line starting at HL. Keeps HL. Spoils AF, BC.
lineNumber
        push hl
        ex de,hl
        ld hl,Text
        ld bc,0
lineCount
        or a
        sbc hl,de
        add hl,de
        jr nc,lineCounted
        call lineEnd
        call endPast
        inc bc
        jr lineCount
lineCounted
        ld d,b
        ld e,c
        pop hl
        ret

; deleteTop: Delete joined the top row's line to the one before it, the view's top line now.
deleteTop
        ld hl,(topLine)
        dec hl
        ld (topLine),hl
        ld hl,(cursor)
        call lineStart
        ld (top),hl
        xor a
        jr drawFromSet

; The edits: type A (cp866; in UTF-8 a Cyrillic letter its two bytes), Enter's line end, Delete's character before
; the cursor.
type
        ld hl,typed
        ld (hl),a
        ld bc,1
        cp #80
        jr c,insert
        ld e,a
        ld a,(coding)
        or a
        ld a,e
        jr z,insert
        call utf8Of
        inc c
        jr insert
enter
        ld hl,ending
        ld bc,(endingLength)
        ld b,0
        call insert
        ret c
        ld a,(cursorRow)        ;the lines from the cursor's old one drawn again
        jr drawFromSet
delete
        ld hl,(cursor)
        call atStart
        ret z
        dec hl
        ld bc,1
        ld a,(hl)
        cp LF
        jr nz,deleteChar
        call atStart
        jr z,deleteSet
        dec hl
        ld a,(hl)
        cp CR
        jr z,deleteTwo
        inc hl
        jr deleteSet
deleteTwo
        inc c
        jr deleteSet
deleteChar                      ;UTF-8: its character's bytes
        cp CR
        jr z,deleteSet
        ld a,(coding)
        or a
        jr z,deleteSet
        inc hl
        push hl
        call charBefore
        pop de
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
deleteSet                       ;HL the first byte taken, BC their count (1, 2)
        ld a,(hl)
        call isEnd
        push af
        call cut
        pop af
        ld a,(cursorRow)
        jr nz,drawRowSet        ;within the line: its row alone
        or a
        jp z,deleteTop
        dec a                   ;a line end taken: the lines from the one before on
drawFromSet
        ld (drawFrom),a
        ret
drawRowSet
        ld (drawRow),a
        ret

; insert puts BC bytes from HL at the cursor, the cursor past them; CF if the text has no room for them (nothing
; done). A typed character's row drawn again (drawRow).
insert
        push hl
        ld hl,(textEnd)
        ld de,Text
        or a
        sbc hl,de
        add hl,bc
        ld de,TextMost+1
        sbc hl,de
        pop hl
        ccf
        ret c                   ;full
        push hl
        push bc
        ld hl,(textEnd)         ;the cursor's bytes on moved up by BC
        ld de,(cursor)
        or a
        sbc hl,de
        jr z,insertRoom
        push hl
        ld hl,(textEnd)
        dec hl
        push hl
        add hl,bc
        ex de,hl
        pop hl
        pop bc
        lddr
insertRoom
        pop bc
        ld hl,(textEnd)
        add hl,bc
        ld (textEnd),hl
        pop hl
        ld de,(cursor)
        ldir
        ld (cursor),de
        call changed
        call wantSet
        ld a,(cursorRow)
        ld (drawRow),a
        or a
        ret
changed
        ld hl,0
        ld (found),hl
        ld a,1
        ld (modified),a
        ret

; lineDelete (Ext D, as nano's ^K): the cursor's line taken with its line end, the cursor at the start of the line
; in its place; the last line, with no line end, left empty.
lineDelete
        ld hl,(cursor)
        call lineStart
        push hl
        call lineEnd
        call before
        call c,endPast
        pop de
        or a
        sbc hl,de
        ret z                   ;an empty last line: nothing
        ld b,h
        ld c,l
        ex de,hl
        call cut
        ld a,(cursorRow)
        jp drawFromSet

; cut takes BC bytes from HL out of the text, the cursor at HL. Spoils AF, BC, DE, HL.
cut
        ld (cursor),hl
        add hl,bc               ;from past them on to the text's end moved down
        push bc
        push hl
        ex de,hl
        ld hl,(textEnd)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld de,(cursor)
        jr z,cutMoved
        ldir
cutMoved
        pop bc
        ld hl,(textEnd)
        or a
        sbc hl,bc
        ld (textEnd),hl
        call changed
        jp wantSet

; find asks QC for a text (its field empty; empty again, the last text) and puts the cursor on its next place from the
; cursor on (past the cursor if it stands on the last one found), Latin letters in either case; the line in the
; screen's middle if it was off the screen. "Not found." on line 23 if none.
find
        ld hl,findText          ;the last text kept, the field emptied
        ld de,FindLast
        ld bc,findMost
        ldir
        ld hl,findText
        ld b,findMost
        call fieldClear
        ld hl,findPrompt
        ld bc,findMost*256+findPromptSize
        call ask
        jr c,findLast
        call findTrim
        jr nz,findTrimmed
findLast                        ;cancelled or empty: the last text again
        push af
        ld hl,FindLast
        ld de,findText
        ld bc,findMost
        ldir
        pop af
        ret c
        call findTrim
        ret z
findTrimmed
        call findCompile
        call findSame
        jr z,findKeySet
        ld hl,0
        ld (found),hl
findKeySet
        ld hl,(findPattern)
        ld a,(hl)         ;its first character, a letter in capitals (the bytes' bit 5 off for it)
        call nameCapital
        ld (findKey),a
        ld c,#FF
        cp "A"
        jr c,findMaskSet
        cp "Z"+1
        jr nc,findMaskSet
        ld c,#DF
findMaskSet
        ld a,c
        ld (findMask),a
        ld hl,(cursor)
        ld de,(found)
        or a
        sbc hl,de
        add hl,de
        jr nz,findFrom
        call charPast
findFrom
        ex de,hl                ;BC the places it may start at
        ld hl,(textEnd)
        ld a,(findLength)
        ld c,a
        ld b,0
        or a
        sbc hl,bc
        sbc hl,de
        jr c,findNone
        inc hl
        ld b,h
        ld c,l
        ex de,hl
findScan
        ld a,(hl)
findMask equ $+1
        and 0
findKey equ $+1
        cp 0
        jr z,findTry
findOn
        cpi
        jp pe,findScan
findNone
        ld hl,notFoundText
        jp message
findTry
        push bc
        push hl
        ld de,(findPattern)
        ld a,(findLength)
        ld b,a
findByte
        ld a,(de)
        call nameCapital
        ld c,a
        ld a,(hl)
        call nameCapital
        cp c
        jr nz,findMiss
        inc hl
        inc de
        djnz findByte
        pop hl
        pop bc
        ld (found),hl
cursorMiddle
        ld a,Rows/2
        jp cursorTo
findMiss
        pop hl
        pop bc
        jr findOn

; A different query includes the cursor again. Compare the two padded fields in either Latin case.
findSame
        ld hl,findText
        ld de,FindLast
        ld b,findMost
findSameByte
        ld a,(de)
        call nameCapital
        ld c,a
        ld a,(hl)
        call nameCapital
        cp c
        ret nz
        inc hl
        inc de
        djnz findSameByte
        ret

; goLine asks for a line's number and puts the cursor at the line's start: 0 the first line, a number past the
; text's lines its last one.
goLine
        ld hl,goText            ;the field emptied: left empty, the cursor kept
        ld b,goMost
        call fieldClear
        ld hl,goPrompt
        ld bc,goMost*256+goPromptSize
        call ask
        ret c
        ld hl,goText
        ld a,(hl)
        cp " "
        ret z
        ld de,0
goDigit
        ld a,(hl)
        sub "0"
        cp 10
        jr nc,goParsed
        ld c,a
        ld a,d
        cp 7                    ;1792 and a digit more: past the text's 16384 lines at most
        jr nc,goPast
        push hl
        ld h,d
        ld l,e
        add hl,hl
        add hl,hl
        add hl,de
        add hl,hl               ;x10
        ld e,c
        ld d,0
        add hl,de
        ex de,hl
        pop hl
        inc hl
        jr goDigit
goPast
        ld de,#FFFF
goParsed
        ld a,d
        or e
        jr nz,goFrom
        inc de
goFrom
        ld hl,Text
goNext
        dec de
        ld a,d
        or e
        jr z,cursorMiddle
        call lineEnd
        call before
        jr nc,goLast
        call endPast
        jr goNext
goLast
        call lineStart
        jr cursorMiddle

; The field holds cp866. In UTF-8 compile its Cyrillic letters into the text's encoding.
findCompile
        ld a,b
        ld (findLength),a
        ld hl,findText
        ld (findPattern),hl
        ld a,(coding)
        or a
        ret z
        ld de,FindEncoded
        ld (findPattern),de
        ld c,0
findCompileByte
        ld a,(hl)
        inc hl
        cp #80
        jr c,findCopyByte
        push hl
        ex de,hl
        call utf8Of
        inc hl
        inc hl
        ex de,hl
        pop hl
        inc c
        jr findCompileNext
findCopyByte
        ld (de),a
        inc de
findCompileNext
        inc c
        djnz findCompileByte
        ld a,c
        ld (findLength),a
        ret

; findTrim: Z the field (findText) empty; else NZ, B its length, its spaces at the end not counted.
findTrim
        ld hl,findText+findMost
        ld b,findMost
findTrimByte
        dec hl
        ld a,(hl)
        cp " "
        ret nz
        djnz findTrimByte
        ret

; fieldClear fills B bytes at HL with spaces.
fieldClear
        ld (hl)," "
        inc hl
        djnz fieldClear
        ret

; ask edits the field at HL (C bytes of the question, B of the text) in the keys' row. Out: CF cancelled.
ask
        ld e,#FF
        call savefile.EditField
        push af
        call keysShow
        pop af
        ret

; QuestionShow (the field's, common/save-file.asm) shows the question and its text in the keys' row, A in the place of
; the character at the field's column. Spoils AF, BC, DE, HL.
QuestionShow
        push af
        ld hl,lineText
        ld b,Columns
        call fieldClear
        ld a,(QuestionSize)
        ld hl,savefile.FieldWidth
        add a,(hl)
        ld b,a
        ld hl,(QuestionAt)
        ld de,lineText
questionChar
        ld a,(hl)
        ifdef WIDE_EDIT
        cp #F3                  ;QC's font's narrow dot between a name and its type
        jr nz,questionCharPut
        ld a,"."
questionCharPut
        endif
        ld (de),a
        inc hl
        inc de
        djnz questionChar
        ld a,(savefile.FieldColumn)
        ld hl,QuestionSize
        add a,(hl)
        ld e,a
        ld d,0
        ld hl,lineText
        push hl
        add hl,de
        ex de,hl
        pop hl
        pop af
        ld (de),a
        ld d,KeysLine
        jp rowPrint
QuestionAt                      ;the question, its text past it
        dw 0
QuestionSize
        db 0

; SavingShow tells of the writing in the keys' line. QC's calls for it take the Spectrum's screen from the 80x25 ones,
; which gets the editor's look first.
SavingShow
        ld a,(saving)
        or a
        ret nz
        ld hl,savingText
        call message
        ld (saving),a           ;(1)
        ifdef WIDE_EDIT
        ld a,zxBar
        call zxLook
        ld hl,lineText
        ld de,StatusLine*256
        ld b,51
        ld a,plugin.FnPrint
        call plugin.Call
        call screenCover
        endif
saveScreenOff
        ret

; savingEnd: past SavingShow page 0 at #C000 (a slow call may leave another) and the editor's screen and border (QC's
; key click blackens it). Keeps HL.
savingEnd
        push hl
        ld hl,saving
        ld a,(hl)
        ld (hl),0
        or a
        jr z,savingKept
        ld hl,0
        ld a,plugin.FnPage
        call plugin.Call
        ifdef WIDE_EDIT
        call screenOn
        ld a,zxPlain            ;the text of the writing not to be seen at the editor's end
        call zxLook
        else
        call screenColours
        endif
        ld a,1
        out (#FE),a
        ifndef GMX_EDIT         ;(its planes are kept)
        call drawAllAsk
        endif
savingKept
        pop hl
        ret
        ifdef WIDE_EDIT
zxPlain         equ 9           ;blue on blue
zxBar           equ #30         ;black on yellow
; zxLook: the Spectrum's screen blue, its line 23 in the colours A.
zxLook
        ld hl,#5800
        ld de,#5801
        ld bc,23*32
        ld (hl),zxPlain
        ldir
        ld (hl),a
        ld c,32-1
        ldir
        ret
        endif

; viewKeep keeps the cursor on the screen: its line among the rows (top, topLine), its column among the columns
; (shift); a change of either draws all again. Then the rows asked for (drawFrom, drawRow), the cursor's row and
; place (cursorRow, cursorColumn) and the status line.
viewKeep
        call joinedCursor
        ld hl,(cursor)
        call lineStart
        ex de,hl                ;DE its line's start
        ld hl,(top)
        or a
        sbc hl,de
        jr c,viewDown           ;below the top line
        jr z,viewTop
        ld hl,(cursor)          ;above it: the top its line, the lines between counted off
        call lineStart
        ld bc,0
viewCount
        push hl
        ld de,(top)
        or a
        sbc hl,de
        pop hl
        jr nc,viewCounted
        call lineEnd
        call endPast
        inc bc
        jr viewCount
viewCounted
        ld hl,(topLine)
        or a
        sbc hl,bc
        ld (topLine),hl
        ld hl,(cursor)
        call lineStart
        ld (top),hl
        dec bc
        ld a,b
        or c
        ld a,-1
        call z,viewStep         ;a line up: the rows shifted down
        call nz,drawAllAsk
viewTop
        xor a                   ;the cursor's row: the top one
        jr viewRows
viewDown
        call rowOf
        cp Rows
        jr c,viewRows
        sub Rows-1
        ld b,a                  ;the top that many lines down
        ld c,a
        ld hl,(top)
viewTopDown
        call lineEnd
        call endPast
        push hl
        ld hl,(topLine)
        inc hl
        ld (topLine),hl
        pop hl
        djnz viewTopDown
        ld (top),hl
        dec c
        ld a,1
        call z,viewStep         ;a line down: the rows shifted up
        call nz,drawAllAsk
        ld a,Rows-1             ;the cursor's row: the bottom one
        jr viewRows
viewStep                        ;the top a line on (A 1) or back (-1): the rows shifted, the one uncovered drawn
        ld hl,(drawFrom)
        ld bc,Rows*257          ;drawFrom and drawRow are both clean
        or a
        sbc hl,bc
        jr nz,drawAllAsk
        ld (step),a
        ret
viewRows                        ;A the cursor's row
        ld (cursorRow),a
        call column             ;the shift: the cursor's column among the screen's
        ld de,(shift)
        or a
        sbc hl,de
        jr c,shiftLeft
        ld de,Columns
        sbc hl,de
        jr c,shiftKept
        call column             ;past the right edge: the cursor at shiftRight (drawn again 13 columns on)
        ld de,shiftRight
        or a
        sbc hl,de
        jr shiftSet
shiftLeft                       ;past the left edge: the cursor at shiftBack (or the line's start)
        call column
        ld de,shiftBack
        or a
        sbc hl,de
        jr nc,shiftSet
        ld hl,0
shiftSet
        ld (shift),hl
        call drawAllAsk
shiftKept
        call column
        ld de,(shift)
        or a
        sbc hl,de
        ld a,l
        ld (cursorColumn),a
        ld a,(step)
        or a
        call nz,shiftRows       ;(the screen's: it sets drawRow, the row uncovered, and clears step)
        ld a,(drawFrom)
        cp Rows
        call c,drawRows
        ld a,Rows
        ld (drawFrom),a
        ld a,(drawRow)
        cp Rows
        call c,drawOne
        ld a,Rows
        ld (drawRow),a
        jp statusShow
drawAllAsk
        xor a
        ld (step),a
        ld (drawFrom),a
        ret
shiftRight      equ Columns*3/4 ;(38 of 51, 60 of 80)
shiftBack       equ Columns/4   ;(12 of 51, 20 of 80)
drawAll
        xor a
        jr drawRows

; rowOf: A the cursor's row from the top line (its lines counted, 255 at most). Spoils F, BC, DE, HL.
rowOf
        ld hl,(cursor)
        call lineStart
        ex de,hl
        ld hl,(top)
        ld b,0
rowNext
        or a
        sbc hl,de
        add hl,de
        jr nc,rowFound
        call lineEnd
        call endPast
        inc b
        jr nz,rowNext
        dec b
rowFound
        ld a,b
        ret

; drawOne draws row A alone; drawRows rows A..Rows-1: each its line from the shift on, spaces past it (past the text
; all spaces). Spoils AF, BC, DE, HL.
drawOne
        ld c,a
        inc a
        ld hl,(cursorRow)
        inc l
        cp l
        jr nz,drawSpan
        ld (drawEnd),a          ;the cursor's row (as a rule): its line, no walk from the top
        ld hl,(cursor)
        call lineStart
        ld a,c
        jr drawLine
drawRows
        ld c,a
        ld a,Rows
drawSpan
        ld (drawEnd),a
        ld hl,(top)
        ld b,c
        inc b
        jr drawSkipNext
drawSkip
        call lineEnd
        call before
        jr nc,drawPast
        call endPast
drawSkipNext
        djnz drawSkip
        ld a,c
drawLine                        ;HL its line's start, A its row
        push af
        push hl
        call lineFill
        pop hl
        pop af
        push af
        push hl
        ld d,a
        ld hl,lineText
        call rowPrint
        pop hl
        pop af
        inc a
        ld c,a
        ld a,(drawEnd)
        cp c
        ret z
        call lineEnd
        call before
        jr nc,drawPastRow
        call endPast
        ld a,c
        jr drawLine
drawPast                        ;the rows from C on past the text's end
        ld a,c
        jr drawBlank
drawPastRow
        ld a,c
drawBlank
        ld hl,(textEnd)         ;a line of none: spaces alone
        push af
        call lineFill
        pop af
drawBlankRow
        push af
        ld d,a
        ld hl,lineText
        call rowPrint
        pop af
        inc a
        ld c,a
        ld a,(drawEnd)
        cp c
        ld a,c
        jr nz,drawBlankRow
        ret

; lineFill puts the line from HL (its start) into lineText: its characters from the shift on (charOf's), a control one
; a space, spaces past its end. Spoils AF, BC, DE, HL.
lineFill
        ld de,(shift)           ;past the shift, not past the line's end
lineShift
        ld a,d
        or e
        jr z,lineShifted
        call before
        jr nc,lineShifted
        ld a,(hl)
        call isEnd
        jr z,lineShifted
        call charPast
        dec de
        jr lineShift
lineShifted
        ld de,lineText
        ld b,Columns
lineChar
        call before
        jr nc,lineSpaces
        ld a,(hl)
        call isEnd
        jr z,lineSpaces
        call charOf
        cp " "
        jr nc,lineCharPut
        ld a," "
lineCharPut
        ifndef WIDE_EDIT
        call zxGlyph
        endif
        ld (de),a
        inc de
        djnz lineChar
        ret
lineSpaces
        ld a," "
lineSpace
        ld (de),a
        inc de
        djnz lineSpace
        ret

; statusShow prints the status line: the file's name, the cursor's line and column (from 1), * for a changed text,
; CAPS for Caps Lock, the coding (DOS, UTF) and the letters typed (LAT, RUS).
statusShow
        ld hl,lineText
        ld de,lineText+1
        ld bc,Columns-1
        ld (hl)," "
        ldir
        ld hl,NameText
        ld de,lineText
        ld a,(nameLength)
        ld c,a
        ld b,0
        ldir
        ld a,"L"
        ld (lineText+lineAt-1),a
        ld a,"C"
        ld (lineText+columnAt-1),a
        ld hl,(topLine)
        ld a,(cursorRow)
        ld e,a
        ld d,0
        add hl,de
        inc hl
        ld de,lineText+lineAt
        call number
        call column
        inc hl
        ld de,lineText+columnAt
        call number
        ld a,(modified)
        or a
        jr z,statusCaps
        ld a,"*"
        ld (lineText+changedAt),a
statusCaps
        ld a,(caps)
        or a
        jr z,statusCoding
        ld hl,capsText
        ld de,lineText+capsAt
        ld bc,4
        ldir
statusCoding
        ld a,(coding)
        ld hl,codingNames
        ld de,lineText+codingAt
        call statusWord
        ld a,(russian)
        ld hl,russianNames
        ld de,lineText+russianAt
        call statusWord
        ld hl,lineText
        ld d,StatusLine
        jp rowPrint
statusWord                      ;the 3 letters at HL (A 0) or past them (A 1) put at DE
        or a
        jr z,statusWordPut
        inc hl
        inc hl
        inc hl
statusWordPut
        ld bc,3
        ldir
        ret
        ifdef WIDE_EDIT
nameMost        equ 30          ;the name's characters on the status line
lineAt          equ 32          ;the line's 5 digits ("L" before them)
        else
nameMost        equ 21
lineAt          equ 23
        endif
columnAt        equ lineAt+7    ;the column's 5 digits ("C" before them)
changedAt       equ lineAt+13
capsAt          equ lineAt+15
codingAt        equ lineAt+20
russianAt       equ lineAt+24
        assert russianAt+3 <= Columns
capsText
        db "CAPS"
codingNames
        db "DOSUTF"
russianNames
        db "LATCYR"

; number puts HL's 5 digits at DE, the leading zeros spaces. Spoils AF, BC, DE, HL.
number
        push de
        ld bc,10000
        call digit
        ld bc,1000
        call digit
        ld bc,100
        call digit
        ld bc,10
        call digit
        ld a,l
        add a,"0"
        ld (de),a
        pop hl
        ld b,4                  ;the leading zeros spaces
numberSpaces
        ld a,(hl)
        cp "0"
        ret nz
        ld (hl)," "
        inc hl
        djnz numberSpaces
        ret
digit
        ld a,"0"-1
digitCount
        inc a
        or a
        sbc hl,bc
        jr nc,digitCount
        add hl,bc
        ld (de),a
        inc de
        ret

; Print the shortcuts and mark the keys' cells.
keysShow
        xor a
        ld (told),a
        ld hl,keysText
        ld d,KeysLine
        call rowPrint
        ifdef WIDE_EDIT
        ld hl,(cursorRow)
        push hl
        ld a,KeysLine
        ld (cursorRow),a
        ld hl,keyCells
keyCell
        ld a,(hl)
        or a
        jr z,cellsDone
        ld b,a
        inc hl
        ld a,(hl)
        inc hl
        ld (cursorColumn),a
        push hl
cellNext
        push bc
        call cursorFlip
        pop bc
        ld hl,cursorColumn
        inc (hl)
        djnz cellNext
        pop hl
        jr keyCell
cellsDone
        pop hl
        ld (cursorRow),hl
        ret
keyCells
        db saveEnd-saveCell,saveCell-keysText
        db findEnd-findCell,findCell-keysText
        db helpEnd-helpCell,helpCell-keysText
        db exitEnd-exitCell,exitCell-keysText
        db capsEnd-capsCell,capsCell-keysText,0
        else
        ld hl,Attributes+KeysLine*32
        ld de,keyCells
keyCell
        ld a,(de)
        inc de
        or a
        ret z
        ld b,a
        ld a,(de)
        inc de
        ld l,a                  ;attribute row 23 begins at column #E0 in its page
cellNext
        ld (hl),#68             ;black on bright cyan
        inc l
        djnz cellNext
        jr keyCell
keyCells
        macro attrCells first,last
        db ((last-keysText)*CharWidth+7)/8-(first-keysText)*CharWidth/8
        db low (Attributes+KeysLine*32)+(first-keysText)*CharWidth/8
        endm
        attrCells saveCell,saveEnd
        attrCells findCell,findEnd
        attrCells helpCell,helpEnd
        attrCells exitCell,exitEnd
        db 0
        endif
keysText
saveCell db "Ext S"
        ifdef WIDE_EDIT
saveEnd db "  Save as  "
        else
saveEnd db "  Save  "
        endif
findCell db "Ext F"
findEnd db "  Find  "
helpCell db "Ext H"
helpEnd db "  Help  "
        ifdef WIDE_EDIT
exitCell db "Edit/Break"
        else
exitCell db "Edit"
        endif
exitEnd db "  Exit"
        ifdef WIDE_EDIT
        db "    "
capsCell db "CS 2"
capsEnd db "  Caps"
        endif
        ds Columns-($-keysText)," "

; extend: Ext's menu, its key a new one (commandKey): Ext again leaves it; Symbol Shift on gives the letter's token
; ("S" NOT, "H" ^), so the letter is read from the keyboard's rows, either shift held.
extend
        ld hl,extendText
        call message
        call commandKey
        cp KeyExtend
        jp z,keysShow
        push af
        call letterHeld
        pop de
        jr nz,extendLetter
        ld a,d
        or #20
extendLetter
        push af
        call keysShow
        pop af
        cp "s"
        jp z,saveAs
        cp "d"
        jp z,lineDelete
        cp "f"
        jp z,find
        cp "g"
        jp z,goLine
        cp "c"
        jr z,codingSwitch
        cp "r"
        jr z,russianSwitch
        cp "h"
        ret nz
        ld hl,helpText
        ld d,0
helpLine
        push de
        call rowText
        pop de
        inc d
        ld a,(hl)
        or a
        jr nz,helpLine
helpBlank
        ld hl,blankText
        push de
        call rowText
        pop de
        inc d
        ld a,d
        cp KeysLine
        jr c,helpBlank
        ld hl,helpBack
        call message
        call commandKey         ;any key back, as QC's help
        call keysShow
        jp drawAllAsk

; codingSwitch (Ext C): the text shown and typed in the other coding, its bytes kept; the cursor at its character's
; lead byte.
codingSwitch
        ld hl,coding
        ld a,(hl)
        xor 1
        ld (hl),a
        ld hl,(cursor)
        call before
        jr nc,codingCursor
        ld a,(hl)
        call isEnd
        jr z,codingCursor
        inc hl
        call charBefore
codingCursor
        ld (cursor),hl
        ld hl,0
        ld (found),hl
        call wantSet
        jp drawAllAsk
; russianSwitch (Ext R): Cyrillic typed or Latin.
russianSwitch
        ld hl,russian
        ld a,(hl)
        xor 1
        ld (hl),a
        ret

; commandKey waits for a key pressed after the one that brought it (Ext, a letter) is let go: none but a shift
; down, not both shifts (Ext). No wait for all the keys let go (a shift stuck, as an emulator may leave it, would hang
; it); the ROM's key slots freed then, so the next press is a new key, not the old one's repeat. Out: A its code.
commandKey
        ld a,1
        ld (commandHeld),a
commandIdle
        ld a,#FE                ;Caps Shift's row: Z..V
        in a,(#FE)
        ld d,a
        or #E1
        ld e,a
        ld a,#7F                ;Symbol Shift's: Space, M, N, B
        in a,(#FE)
        ld c,a
        or #E2
        and e
        ld e,a
        ld a,#81                ;the other rows
        in a,(#FE)
        or #E0
        and e
        inc a
        jr nz,commandHalt       ;a key down
        ld a,c
        rra
        or d
        rra
        jr nc,commandHalt       ;both shifts down: Ext
        xor a
        ld (commandHeld),a
        dec a
        ld (KState),a
        ld (KState+4),a
commandHalt
        call savefile.WaitPageIn
        ei
commandWait
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr z,commandIdle
        ld e,a
        ld a,(commandHeld)
        or a
        jr nz,commandIdle       ;the key held since: its repeat
        ld a,e
        call savefile.WaitPageOut
        ret

; letterHeld: the key down on the keyboard's rows, the shifts, Enter and Space not counted. Out: A its character (a
; letter in lower case), NZ; none, Z. Spoils BC, DE, HL.
letterHeld
        ld hl,rowKeys
        ld bc,#FEFE
letterRow
        in e,(c)
        ld d,5
letterBit
        rr e
        jr c,letterNext
        ld a,(hl)
        or a
        ret nz
letterNext
        inc hl
        dec d
        jr nz,letterBit
        rlc b
        jr c,letterRow
        xor a
        ret
rowKeys db 0,"zxcvasdfgqwert1234509876poiuy",0,"lkjh",0,0,"mnb"

        ifdef WIDE_EDIT
extendText db "Ext: S save as, D delete line, F find, G go to line, C coding, R cyr/lat, H hel","p"+#80
        else
extendText db "Ext: S save,D line,F find,G go,C code,R cyr,H hel","p"+#80
        endif
helpText
        db "Editor hel","p"+#80
        db " "+#80
        db "Ext: Caps Shift + Symbol Shift, then a lette","r"+#80
        db "Graph (CS+9): sav","e"+#80
        db "Ext S: save a","s"+#80
        db "Ext D: delete the cursor's lin","e"+#80
        db "Ext F: find (again, Enter: the next one",")"+#80
        db "Ext G: go to a lin","e"+#80
        db "Ext C: the coding, DOS (cp866) or UTF-","8"+#80
        db "Ext R: Cyrillic (CYR) or Latin (LAT",")"+#80
        db "Ext H: this hel","p"+#80
        db "CS+3, CS+4: a page up, dow","n"+#80
        db "SS+Q, SS+E: the text's start, en","d"+#80
        db "Caps Shift+2: Caps Loc","k"+#80
        db "SS+Y, U, F, G, S, D, A: [ ] { } | ",#5C," ","~"+#80
        db "Edit or Break: exi","t"+#80
        db 0
blankText db " "+#80
helpBack db "Any key: bac","k"+#80

; save writes the text and tells what came of it in the keys' line.
save
        call write
saveTold
        call savingEnd
        jp message
saveAs
        call writeAs
        jr saveTold

; write writes the text through QC's drafter in the active panel's place, writeAs under a name asked for. Out: HL the
; message, modified 0 if saved.
write
        ld a,(sourceName)
        cp " "
        jr z,writeAs
        ld a,plugin.CreateHere|plugin.CreateReplace
        jr saveMode
writeAs
        ld a,plugin.CreateHere
saveMode
        ld (record),a
        ld a,plugin.ValPages
        call plugin.Get
        jr c,saveNoPages
        ld a,l
        cp 2
        jr nc,savePages
        ld a,(record)
        and plugin.CreateReplace
        call nz,SavingShow      ;(the name to be asked for: past it)
        call placeGet
        jr nc,savePages
        cp plugin.ErrNotAllowed
        ld hl,readOnlyText      ;the place takes no writing (a drive's on 48K), not memory
        ret z
saveNoPages
        ld hl,noPagesText
        ret
savePages
        ld hl,sourceName        ;the file's name and extension for the question
        ld de,record+1
        ld bc,11
        ldir
        ld a,(record)
        and plugin.CreateReplace
        jr z,saveAsk
        call sourceForWrite
        call CreateFile
        jr saveOpened
saveAsk
        ld hl,record
        ld de,savePrompt
        call savefile.Open
saveOpened
        jr c,saveFailed
        call textSize
        jr z,saveClose
        ld de,0                 ;from page 0, appended
        ld a,plugin.FnWrite
        call plugin.Call
        jr nc,saveClose
        push af
        ld e,1                  ;the draft given up
        ld a,plugin.FnClose
        call plugin.Call
        pop af
        jr saveFailed
saveClose
        ld e,0
        ld a,plugin.FnClose
        call plugin.Call
        jr c,saveFailed
        call ownName
        jr z,saveDone
        ld hl,record+1          ;another: the file edited from now on
        ld de,sourceName
        ld bc,11+2
        ldir
        ld ix,sourceName
        call ShortName
        ld a,b
        ld (nameLength),a
        assert nameMost >= 12
saveDone
        xor a
        ld (modified),a
        ld hl,savedText
        ret
; ownName: Z if the record is the file's own name (sourceForWrite's flags). Spoils A.
ownName
        ld a,(record)
        and plugin.CreateReplace|plugin.CreateSized
        cp plugin.CreateReplace|plugin.CreateSized
        ret
saveFailed
        cp plugin.ErrParameter
        jr nz,saveReason
        call ownName
        ld a,plugin.ErrNotAllowed
        jr z,saveReason         ;the file's own name, short for a long one, does not name it
        ld a,plugin.ErrCancelled
saveReason
        cp plugin.ErrDraft
        ret z
        cp plugin.ErrCancelled
        ld hl,cancelledText
        ret z
        cp plugin.ErrFull
        ld hl,diskFullText
        ret z
        cp plugin.ErrNotAllowed ;FnCreate's or placeGet's: the place takes no writing
        ld hl,readOnlyText
        ret z
        ld hl,failedText
        ret
; message prints the text at HL (bit 7 its last character's) on line 23 till the next key (keysShow then).
message
        ld d,KeysLine
        call rowText
        ld a,1
        ld (told),a
        ret
; Print a terminated text padded to the screen width, returning HL past its last character.
rowText
        push de
        ld de,lineText
        ld b,Columns
messageChar
        ld a,(hl)
        and #7F
        ld (de),a
        inc de
        dec b
        bit 7,(hl)
        inc hl
        jr z,messageChar
        ld a," "
        inc b                   ;(none if the text fills the line)
        jr messageSpaceNext
messageSpace
        ld (de),a
        inc de
messageSpaceNext
        djnz messageSpace
        pop de
        push hl
        ld hl,lineText
        call rowPrint
        pop hl
        ret
newText
        db "New file"
newTextSize     equ $-newText
noPagesText
        db "Not saved: too little memory","."+#80
savingText
        db "Saving..","."+#80
savedText
        db "Saved","."+#80
cancelledText
        db "Not saved","."+#80
diskFullText
        db "Not saved: disk full","."+#80
readOnlyText
        db "Not saved: read only","."+#80
failedText
        db "Not saved: the disk failed","."+#80

; leave goes back to QC; a changed text asked to be saved first: y saves (failed or cancelled, the editing goes on),
; n leaves it, another key goes on editing.
leave
        ld a,(modified)
        or a
        jr z,leaveNow
        ld hl,askText
        call message
        call savefile.WaitRelease
        ld a,plugin.FnKey       ;a queued key may have taken priority over the mouse button
        call plugin.Call
        ifndef WIDE_EDIT
        push ix
        endif
leaveWait
        call savefile.WaitPageIn
        ei
        ifndef WIDE_EDIT
        call MousePointer
        endif
askWait                         ;the question's wait for its answer
        halt
        ifndef WIDE_EDIT
        call MousePointer       ;restore the question before taking an answer
        call MousePoll
        endif
        ld a,plugin.FnKey
        call plugin.Call
        jr z,leaveWait
        call savefile.WaitPageOut
        ifndef WIDE_EDIT
        pop ix
        cp plugin.KeyMouse|plugin.MouseLeft
        call z,leaveClick
        endif
        or #20
        cp "n"
        jr z,leaveNow
        cp "y"
        jp nz,keysShow
        call write
        ld a,(modified)
        or a
        jp nz,saveTold
leaveNow
        call screenOff
        xor a
        out (#FE),a
leaveScreenOff
        ld a,plugin.ReasonEnd
        jp plugin.Exit
askText
        db "Save the changes? "
askYes
        db "Y/"
askNo
        db "N"+#80

        ifndef WIDE_EDIT
; Translate a left click on an answer into its key. A click elsewhere resumes editing.
leaveClick
        ld hl,(MousePlace)
        ld a,h
        cp KeysLine*8
        jr c,leaveMiss
        ld a,l
        sub (askYes-askText)*CharWidth
        cp CharWidth
        ld a,"y"
        ret c
        ld a,l
        sub (askNo-askText)*CharWidth
        cp CharWidth
        ld a,"n"
        ret c
leaveMiss
        xor a
        ret
        endif

; The border follows the text's blue paper, at the end QC's black.
showScreen
        call screenOn
        ld a,1
        out (#FE),a
        jp keysShow

; The text's places. atStart: Z if HL is the text's start; before: CF if HL is before its end (a byte there);
; isEnd: Z if A is a line end's byte (CR, LF). Keep all but F.
atStart
        ld a,l
        or a
        ret nz
        ld a,h
        cp high Text
        ret
before
        push de
        ld de,(textEnd)
        or a
        sbc hl,de
        add hl,de
        pop de
        ret
isEnd
        cp CR
        ret z
        cp LF
        ret

; An edit can join a CR and LF or UTF-8 bytes that were separate. If the cursor now falls inside that character,
; move it past the character. A top line now starting on the LF of a CR LF starts after it.
joinedCursor
        ld hl,(top)
        call lfInPair
        jr nz,joinedCursorAt
        inc hl
        ld (top),hl
        call drawAllAsk
joinedCursorAt
        ld hl,(cursor)
        call lfInPair
        jr z,joinedLF
        call before
        ret nc
        ld a,(hl)
        and #C0
        cp #80
        ret nz
        ld a,(coding)
        or a
        ret z
        push hl
        inc hl
        call charBefore
        pop de
        or a
        sbc hl,de
        add hl,de
        ret nc
        call charPast
        jr joinedMove
joinedLF
        inc hl
joinedMove
        ld (cursor),hl
        call wantSet
        jp drawAllAsk

; Z if HL points at the LF of a CR LF pair. Keeps HL.
lfInPair
        call before
        jr nc,lfOutside
        ld a,(hl)
        cp LF
        ret nz
        call atStart
        jr z,lfOutside
        dec hl
        ld a,(hl)
        inc hl
        cp CR
        ret
lfOutside
        or 1
        ret

; lineStart: HL its line's start (past the line end before it, or the text's start). Spoils AF.
lineStart
        call atStart
        ret z
        dec hl
        ld a,(hl)
        call isEnd
        jr nz,lineStart
        inc hl
        ret
; lineEnd: HL at its line's end (its first CR or LF, or the text's end). Spoils AF.
lineEnd
        push bc
        push de
        ex de,hl
        ld hl,(textEnd)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        jr z,lineEndFound
        jr c,lineEndFound
lineEndRead
        ld a,(hl)
        cp CR+1                 ;(a printable one: one test)
        jr c,lineEndTest
lineEndNext
        cpi
        jp pe,lineEndRead
        jr lineEndFound
lineEndTest
        cp CR
        jr z,lineEndFound
        cp LF
        jr nz,lineEndNext
lineEndFound
        pop de
        pop bc
        ret
; endPast: HL past the line end at HL (CR LF as one). Spoils AF.
endPast
        ld a,(hl)
        inc hl
        cp CR
        ret nz
        call before
        ret nc
        ld a,(hl)
        cp LF
        ret nz
        inc hl
        ret
; lineBefore: HL the start of the line before the one starting at HL (not the text's start). Spoils AF.
lineBefore
        dec hl                  ;its line end: CR, LF or CR LF
        ld a,(hl)
        cp LF
        jr nz,lineStart
        call atStart
        jr z,lineStart
        dec hl
        ld a,(hl)
        cp CR
        jr z,lineStart
        inc hl
        jr lineStart
; column: HL the cursor's column, from 0 (in UTF-8 the characters before it). Spoils AF, DE.
column
        ld hl,(cursor)
        ld a,(coding)
        or a
        jr nz,columnChars
        push hl
        call lineStart
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ret
columnChars
        push bc
        ex de,hl
        ld h,d
        ld l,e
        call lineStart
        ld bc,0
columnChar
        or a
        sbc hl,de
        add hl,de
        jr nc,columnCounted
        call charPast
        inc bc
        jr columnChar
columnCounted
        ld h,b
        ld l,c
        pop bc
        ret

; The characters: in DOS (cp866) a byte each; in UTF-8 a lead byte and the continuation bytes (#80..#BF) it calls for
; (one to three, fewer at a byte of another kind or the text's end), another byte alone.
; charPast: HL past the character at HL (not at the text's end). Spoils AF.
charPast
        ld a,(coding)
        or a
        ld a,(hl)
        inc hl
        ret z
        cp #C0
        ret c                   ;ASCII, a continuation byte alone
        cp #F8
        ret nc
        push bc
        ld b,1
        cp #E0
        jr c,charGoesOn
        inc b
        cp #F0
        jr c,charGoesOn
        inc b
charGoesOn
        call before
        jr nc,charPastDone
        ld a,(hl)
        xor #80
        cp #40
        jr nc,charPastDone
        inc hl
        djnz charGoesOn
charPastDone
        pop bc
        ret

; charBefore: HL the start of the character before HL (HL past a character of its line, not at the line's start).
; Spoils AF, BC, DE.
charBefore
        ex de,hl
        ld h,d
        ld l,e
        call lineStart
charBeforeNext
        ld b,h
        ld c,l
        call charPast
        or a
        sbc hl,de
        add hl,de
        jr c,charBeforeNext
        ld h,b
        ld l,c
        ret

; charOf: A the character shown for the one at HL, HL past it. DOS: its byte. UTF-8: its code point's cp866 character
; (the text viewer's table, common/utf8-signs.asm), a hidden one (a BOM, a soft hyphen) "·" (#FA), "…" ".", one cp866
; lacks or a wrong sequence "?". Keeps BC, DE.
charOf
        ld a,(coding)
        or a
        ld a,(hl)
        inc hl
        ret z
        cp #80
        ret c
        dec hl
        push bc
        push de
        ld d,h
        ld e,l
        call charPast
        push hl
        or a
        sbc hl,de               ;its bytes
        ld a,l
        ex de,hl
        ld c,(hl)               ;the lead byte
        inc hl
        ld b,(hl)               ;the first continuation byte
        inc hl
        ld e,(hl)               ;the second
        dec a
        jp z,charUnknown
        dec a
        jr z,charTwo
        dec a
        jp nz,charUnknown       ;four bytes: past cp866's characters
        ld a,c
        and #F0
        cp #E0
        jp nz,charUnknown       ;a four bytes' lead cut short
        ld a,b                  ;1110zzzz 10yyyyyy 10xxxxxx: C zzzzyyyy, B yyxxxxxx
        and #3F
        rrca
        rrca
        and #0F
        ld d,a
        ld a,c
        rlca
        rlca
        rlca
        rlca
        and #F0
        or d
        ld c,a
        ld a,b
        rrca
        rrca
        and #C0
        ld b,a
        ld a,e
        and #3F
        or b
        ld b,a
        jr charPoint
charTwo
        ld a,c
        cp #C2
        jr c,charUnknown        ;an overlong one
        cp #E0
        jr nc,charUnknown       ;a longer one's lead cut short
        rrca                    ;110yyyyy 10xxxxxx: C yyy, B yyxxxxxx
        rrca
        ld c,a
        and #C0
        ld d,a
        ld a,b
        and #3F
        or d
        ld b,a
        ld a,c
        and 7
        ld c,a
charPoint
        ld a,c
        cp 4
        jr nz,charSign
        ld a,b                  ;U+0410..U+043F: А..п, U+0440..U+044F: р..я
        sub #10
        cp #30
        jr nc,charNotBasic
        add a,#80
        jr charDone
charNotBasic
        sub #30
        cp #10
        jr nc,charSign
        add a,#E0
        jr charDone
charSign
        signLookup charSigned,charUnknown
charSigned
        or a
        jr z,charHidden
        dec a
        jr z,charDots
        inc a
        jr charDone
charHidden
        ld a,#FA
        jr charDone
charDots
        ld a,"."
        jr charDone
charUnknown
        ld a,"?"
charDone
        pop hl
        pop de
        pop bc
        ret

; utf8Of puts the UTF-8 of the cp866 letter A (А..я, Ё, ё) at HL, two bytes. Keeps BC, HL.
utf8Of
        ld d,#D0
        cp #F0
        jr c,utf8Letter
        ld e,#81                ;Ё
        jr z,utf8Put
        inc d
        ld e,#91                ;ё
        jr utf8Put
utf8Letter
        ld e,a
        cp #E0
        jr c,utf8Basic
        inc d                   ;р..я: D1 80..8F
        sub #60
        ld e,a
        jr utf8Put
utf8Basic
        add a,#10               ;А..п: D0 90..BF
        ld e,a
utf8Put
        ld (hl),d
        inc hl
        ld (hl),e
        dec hl
        ret

; russianOf: CF if the key A has a Cyrillic letter (ЙЦУКЕН over the Latin keys, as a PC's Russian layout; on the
; Spectrum's keys х, ъ at Symbol Shift+Y, U, whose tokens are AND and OR), A the letter (cp866), NZ a capital's key;
; the layout's "." and "," at "/" and "?", ";" and ":" at "$" and "&" (a PC's Shift+4 and 6). NC: none, A kept.
; Spoils HL, BC.
russianOf
        ld hl,russianKeys
        ld bc,russianKeysSize
        cpir
        jr z,russianLower
        ld hl,russianCapitals
        ld c,russianKeysSize
        cpir
        jr z,russianUpper
        or a
        ret
russianUpper
        call russianLetter
        call capital
        or a                    ;NZ (a letter)
        scf
        ret
russianLower
        call russianLetter
        cp a
        scf
        ret
russianLetter                   ;A the letter of the key C keys from the end
        ld hl,russianLetters+russianKeysSize-1
        ld b,0
        or a
        sbc hl,bc
        ld a,(hl)
        ret
russianKeys
        db "qwertyuiop[]asdfghjkl;'zxcvbnm,.`",#C6,#C5,"/?$&"
russianKeysSize equ $-russianKeys
russianCapitals                 ;(0: the signs have no capitals)
        db "QWERTYUIOP{}ASDFGHJKL:",'"',"ZXCVBNM<>~",#C6,#C5,0,0,0,0
        assert $-russianCapitals == russianKeysSize
russianLetters                  ;cp866: й ц у к е н г ш щ з х ъ ф ы в а п р о л д ж э я ч с м и т ь б ю ё х ъ . , ; :
        db #A9,#E6,#E3,#AA,#A5,#AD,#A3,#E8,#E9,#A7,#E5,#EA
        db #E4,#EB,#A2,#A0,#AF,#E0,#AE,#AB,#A4,#A6,#ED
        db #EF,#E7,#E1,#AC,#A8,#E2,#EC,#A1,#EE,#F1,#E5,#EA,".,;:"
        assert $-russianLetters == russianKeysSize

; capital: A's capital (cp866: а..п, р..я, ё); another character kept. Keeps all but AF.
capital
        cp #A0
        ret c
        cp #B0
        jr c,capitalBasic
        cp #E0
        ret c
        cp #F0
        jr c,capitalLate
        cp #F1
        ret nz
        dec a                   ;ё: Ё
        ret
capitalBasic
        sub #20
        ret
capitalLate
        sub #50
        ret

; codingFind: UTF-8 if the text's first 8-bit byte starts 16 right UTF-8 sequences (or all to the text's end), as
; the text viewer tells (common/utf8-check.asm); else, and with no 8-bit byte, DOS (cp866).
codingFind
        ld hl,Text
codingByte
        call before
        ret nc
        bit 7,(hl)
        inc hl
        jr z,codingByte
        dec hl
        ld bc,(textEnd)
        call PageUtf8
        ret c
        ld a,1
        ld (coding),a
        ret

; endingFind takes the file's line end, its first one's: CR, LF or CR LF; CR if it has none.
endingFind
        ld hl,Text
endingByte
        call before
        jr nc,endingCr
        ld a,(hl)
        inc hl
        cp LF
        jr z,endingLf
        cp CR
        jr nz,endingByte
        call before
        jr nc,endingCr
        ld a,(hl)
        cp LF
        jr nz,endingCr
        ld a,2
        ld (endingLength),a
        ret
endingLf
        ld a,LF
        ld (ending),a
        ret
endingCr
        ret

        include "../common/file-name.asm"
        include "../common/utf8-check.asm"
        include "../common/utf8-signs.asm"
        ifdef ATM_EDIT
        include "screen-atm.asm"
        else
        ifdef GMX_EDIT
        include "screen-gmx.asm"
        else
        ifdef TS_EDIT
        include "screen-ts.asm"
        else
        include "screen-zx.asm"
        include "../common/view-mouse.asm"
        endif
        endif
        endif

textEnd                         ;past the text's last byte
        dw 0
cursor                          ;the cursor's place in the text
        dw Text
want                            ;the column up and down keep
        dw 0
top                             ;the top row's line's start
        dw Text
topLine                         ;its line's number from 0
        dw 0
shift                           ;the columns past the screen's left edge
        dw 0
cursorRow
        db 0
cursorColumn                    ;its column on the screen
        db 0
drawFrom                        ;the rows from it on to draw (Rows: none)
        db Rows
drawRow                         ;a row to draw (Rows: none)
        db Rows
drawEnd
        db 0
step                            ;the rows to shift before drawing: 1 up, -1 down, 0 none (viewStep's)
        db 0
modified
        db 0
told                            ;line 23 a message (keysShow at the next key)
        db 0
typed                           ;a typed character's bytes (UTF-8: two)
        db 0,0
ending                          ;the line end, endingLength bytes
        db CR,LF
endingLength
        db 1
nameLength
        db 0
caps                            ;Caps Lock (1: on)
        db 0
coding                          ;the text's coding: 0 DOS (cp866), 1 UTF-8
        db 0
russian                         ;the letters typed: 0 Latin, 1 Cyrillic
        db 0
saving                          ;1: SavingShow's screen, to be put back by savingEnd
        db 0
record
        db 0
        ds 11
        dw #8000
; A is the destination panel kind. Preserve the source's name and address when the name field still selects it.
SaveName
        ld c,a
        ld hl,sourceName
        ld de,record+1
        ld b,11
nameByte
        ld a,c
        cp plugin.PanelFolder
        ld a,(de)
        jr nz,nameExact
        call nameCapital
        push bc
        ld b,a
        ld a,(hl)
        call nameCapital
        cp b
        pop bc
        jr nameCompared
nameExact
        cp (hl)
nameCompared
        jr nz,newAddress
        inc hl
        inc de
        djnz nameByte
        ld hl,sourceName
        ld de,record+1
        ld bc,11
        ldir
sourceForWrite
        ld a,plugin.CreateHere|plugin.CreateReplace|plugin.CreateSized
        ld (record),a
        ld hl,(sourceStart)
        jr saveAddressSet
newAddress
        ld a,c
        cp plugin.PanelFolder
        jr nz,newOnDrive
        call savefile.FatName   ;a new file of a folder: its 8.3 spelling, as the converters'
        jr newStart
newOnDrive
        ld hl,record            ;QC's cursor goes to the new file
        set 2,(hl)
        assert plugin.CreateSized == 1<<2
        ld hl,(record+10)       ;a drive's keeps the extension's last two characters as the start address, if any
        ld a,h
        or l
        jp m,newStart
        cp " "
        jr nz,saveAddressSet
newStart
        ld hl,#8000
saveAddressSet
        ld (record+12),hl
        ret
nameCapital
        cp "a"
        ret c
        cp "z"+1
        ret nc
        and #DF
        ret
; placeGet: the active panel's place in savefile.Panels, its kind in A. CF: ErrNotAllowed if it takes no writing.
placeGet
        ld hl,savefile.Panels
        ld a,plugin.ValPanels
        call plugin.Get
        ret c
        ld a,(savefile.Panels+plugin.PanelsCan)
        and plugin.PanelCanWrite
        ld a,(savefile.Panels+plugin.PanelsMedium)
        ret nz
        ld a,plugin.ErrNotAllowed
        scf
        ret
; Open the named file with the final byte length in BC, CreateNamed under a name just typed. The editor's screen is back
; for the question of a taken name.
CreateNamed
        call SavingShow
        call placeGet
        ret c
        call SaveName
CreateFile
        call SavingShow
        call textSize
        ld hl,record
        ld a,plugin.FnCreate
        call plugin.Call
        ret nc
        cp plugin.ErrExists
        scf
        ret nz
        call savingEnd
        ifdef WIDE_EDIT
        call viewKeep
        endif
        ld a,plugin.ErrExists
        scf
        ret
textSize
        ld hl,(textEnd)
        ld de,Text
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ld a,b
        or c
        ret
sourceName ds 11                ;the edited file's name and extension (a space first: none yet)
sourceStart dw 0                ;its start address, past them as in the record
savePrompt db "Save file: ",0
findMost        equ 40
findPrompt db "Find: "
findPromptSize  equ $-findPrompt
findText ds findMost," "
findLength db 0
findPattern dw findText
commandHeld db 0
found dw 0
goMost          equ 5
goPrompt db "Go to line: "
goPromptSize    equ $-goPrompt
goText ds goMost," "
notFoundText db "Not found","."+#80
lineText
        ds Columns

        endmodule
        define SAVE_FILE_ADDRESS
        include "../common/save-file.asm"
        module ed
Image
NameText        equ Image       ;the file's name (FileName's 256 bytes), past the image
        ifdef ATM_EDIT
AtmParked       equ NameText+256  ;(past #A300: QC swaps the editor in two chunks, the panels drawn again after it)
FindLast        equ AtmParked+atmParkedSize ;the last text found (findMost bytes)
        else
FindLast        equ NameText+256
        endif
FindEncoded     equ FindLast+findMost
ImageEnd        equ FindEncoded+2*findMost
        endmodule
Size            equ ed.ImageEnd+ed.StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        ifndef WIDE_EDIT
        savebin "TED",plugin.At,ed.Image-plugin.At
        endif
