; SPDX-License-Identifier: MIT (see LICENSE)
;
; QC's menu of plugins: QC runs it by its name on u and gives it, in place of a file, the list of the INI files' rules
; that match the cursor's file (plugin.List*). The plugins that take the file stand first, Enter's on top, then those
; with a key and those with none; past an empty line the ones that need no file. A row: the rule's text, the plugin's
; name, its key. Enter, 0, a click or the row's own key leaves with that row's plugin for QC to run (ReasonRun); a
; plugin that refuses the file brings QC back here with its row, told on line 23 till a key. Edit goes back.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module menu

StackRoom       equ 64
Screen          equ #4000
Attributes      equ #5800
list            equ #C000
rowsMost        equ 250         ;the plugins shown (RunRow is a byte)
top             equ 2           ;the list's first line
linesShown      equ 21
bandLine        equ 23
lineCells       equ 32
; The columns: the text, the plugin's name, the key.
textX           equ 4
textChars       equ 34
nameX           equ 180
nameChars       equ 8
keyX            equ 233
keyChars        equ 4
charWidth       equ 5
nameCell        equ nameX/8
keyCell         equ keyX/8-1
TextColour      equ #47         ;bright white
NameColour      equ #07
KeyColour       equ #45         ;bright cyan
BandColour      equ #05
ArrowColour     equ #46         ;bright yellow
MessageColour   equ #07
PlateColour     equ #78         ;black on bright white
CursorBits      equ #48         ;the cursor: bright, blue paper
arrowCell       equ 29          ;more rows above or below: two cells of the band
arrowCells      equ 2
plateEnd        equ 4           ;the plate's rounded ends, pixels
titleMost       equ 39          ;the widest plate leaves the arrow's cells alone
        assert (titleMost*charWidth+12+7)/8 <= 2*(arrowCell-lineCells/2)
        assert textX+textChars*charWidth <= nameCell*8 && nameX+nameChars*charWidth <= keyCell*8
        assert keyX+keyChars*charWidth <= 256

; A row's record in rows.
rowName         equ 0           ;its name in the list
rowText         equ 2           ;its text there, 0: none
rowKey          equ 4           ;its key's code, 0: none
rowFirst        equ 5           ;its rule's first key's
rowRank         equ 6           ;its place in the menu
rowMatch        equ 7           ;how its rules take the file: ListEnter, ListKey
rowSize         equ 8
rankOther       equ 6           ;(past Enter's and keyRanks' ones) another key
rankNoKey       equ 7
rankNoFile      equ 8           ;the plugin needs no file

        org plugin.At
        pluginHeader Size,plugin.KindUnset,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld (block),ix
        ld a,plugin.ValControls
        call plugin.Get
        ld a,l
        and plugin.ControlClick
        ld (Click),a
        call readList
        ld a,(count)
        or a
        jr nz,placeRows
        ld hl,nothingText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
placeRows
        call sortRows
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,pointerPlaced
        ld (MousePlace),hl
pointerPlaced
        call MouseInit
        call pointerLine
        xor a                   ;the band, a line of nothing under it
        ld hl,topBand
        call bandDrawn
        ld d,1
        call clearLine
        ld a,(list+plugin.ListRefused)
        ld hl,count
        dec a
        cp (hl)
        jr nc,firstShown        ;(0, none refused, too)
        ld (cursor),a
        call placeTop
        call drawList
        call message
        jr titled
firstShown
        call drawList
        call bottomLine
titled                          ;last: a long name takes QC time to find
        call title
waitFrame
        call WaitPageIn
        call MousePoll
        call MousePointer
waitKey
        halt
        call MousePointer       ;off the screen again
        call pointerMoved
        ld a,plugin.FnKey
        call plugin.Call
        jr z,waitFrame
        call WaitPageOut
        push af
        call Beep
        ld a,(told)
        or a
        call nz,bottomLine
        pop af
        ld hl,waitFrame
        push hl
        cp plugin.KeyMouse
        jr c,keyPressed
        cp plugin.KeyMouse+8
        jp c,clicked
keyPressed
        ld hl,keyTable
keyFind
        ld c,(hl)
        inc c
        dec c
        jr z,rowKeyPressed
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        cp c
        jr nz,keyFind
        ex de,hl
        jp (hl)

keyTable
        db 11                   ;up (Caps Shift+7)
        dw up
        db "7"
        dw up
        db 10                   ;down (Caps Shift+6)
        dw down
        db "6"
        dw down
        db 8                    ;left (Caps Shift+5)
        dw first
        db "5"
        dw first
        db 9                    ;right (Caps Shift+8)
        dw last
        db "8"
        dw last
        db 4                    ;Caps Shift+3
        dw pageUp
        db 5                    ;Caps Shift+4
        dw pageDown
        db 13
        dw enter
        db "0"
        dw enter
        db 7                    ;Edit, Break
        dw plugin.End
        db 0

; rowKeyPressed: the row whose key is A runs; no such row: nothing.
rowKeyPressed
        ld c,a
        ld b,0
rowKeyNext
        ld a,(count)
        cp b
        ret z
        ld a,b
        call rowOf
        ld a,(ix+rowKey)
        call plainKey
        cp c
        jr z,rowKeyFound
        inc b
        jr rowKeyNext
rowKeyFound
        ld d,(ix+rowKey)
        ld a,b
        jr run
enter
        ld a,(cursor)
        call rowOf
        ld d,0
        bit 0,(ix+rowMatch)
        jr nz,run
        ld d,(ix+rowKey)
        inc d
        dec d
        jr nz,run
        ld d,(ix+rowFirst)
; run leaves for QC to run the plugin of row A (IX its record), told the key D.
run
        inc a
        ld e,a
        ld l,(ix+rowName)
        ld h,(ix+rowName+1)
        xor a
        ld b,(ix+rowMatch)
        ld ix,(block)
        ld (ix+plugin.RunKey),d
        ld (ix+plugin.RunRow),e
        cp b                    ;CF: a rule of its takes the file
        ccf
        rla
        ld (ix+plugin.RunNoFile),a
        ld de,(block)
        ld bc,nameChars
        ldir
        assert plugin.BlockName == 0
        ld a,plugin.ReasonRun
        jp plugin.Exit

; clicked: the mouse's buttons A. The right one goes back; the left one runs the row under the pointer or takes an
; arrow of the bands.
clicked
        rrca
        jp c,plugin.End
        assert plugin.MouseRight == 1 && plugin.MouseLeft == 2
        rrca
        ret nc
        ld a,(pointerAt)
        call lineRow
        jr nc,clickedRow
        ld hl,(MousePlace)
        ld a,l
        sub arrowCell*8
        cp arrowCells*8
        ret nc
        ld a,(pointerAt)
        cp bandLine
        jr z,arrowDown
        or a
        ret nz
        ld a,(topRow)
        or a
        ret z
        jr pageUp
arrowDown
        call moreBelow
        ret c
        jr pageDown
clickedRow
        call moveTo
        jr enter

; pointerMoved: the pointer on another line than it was: the cursor on the row there.
pointerMoved
        ld a,(pointerAt)
        ld c,a
        call pointerLine
        cp c
        ret z
        call lineRow
        ret c
        jp moveTo
; pointerLine: A, pointerAt = the screen line the pointer is on. Spoils HL.
pointerLine
        ld a,(MousePlace+1)
        rrca
        rrca
        rrca
        and #1F
        ld (pointerAt),a
        ret
; lineRow: A = the row on screen line A, CF: none there. Spoils HL.
lineRow
        sub top
        ret c
        cp linesShown
        ccf
        ret c
        ld hl,topRow
        add a,(hl)              ;the menu's line
; rowAtLine: A = the row on the menu's line A, CF: none (the empty line, past the last). Spoils HL.
rowAtLine
        ld hl,gapLine
        cp (hl)
        jr c,rowPlace
        scf
        ret z
        dec a
rowPlace
        ld hl,count
        cp (hl)
        ccf
        ret

up
        ld a,(cursor)
        sub 1
        ret c
        jr moveTo
down
        ld a,(cursor)
        inc a
        ld hl,count
        cp (hl)
        ret nc
        jr moveTo
first
        xor a
        jr moveTo
last
        ld a,(count)
        dec a
        jr moveTo
pageUp
        ld a,(topRow)
        sub linesShown
        jr nc,pageUpTop
        xor a
pageUpTop
        ld (topRow),a
        ld a,(cursor)
        sub linesShown
        jr nc,pageMoved
        xor a
        jr pageMoved
pageDown
        call lastTop
        ld b,a
        ld a,(topRow)
        add a,linesShown
        jr c,pageDownLast
        cp b
        jr c,pageDownTop
pageDownLast
        ld a,b
pageDownTop
        ld (topRow),a
        ld hl,count
        ld a,(cursor)
        add a,linesShown
        jr c,pageLastRow
        cp (hl)
        jr c,pageMoved
pageLastRow
        ld a,(hl)
        dec a
pageMoved
        ld (cursor),a
        call placeTop
        jp drawList

; moveTo puts the cursor on row A. Another part of the list is drawn whole.
moveTo
        ld hl,cursor
        cp (hl)
        ret z
        ld c,(hl)
        ld (hl),a
        push bc
        ld a,(topRow)
        ld b,a
        call placeTop
        cp b
        pop bc
        jp nz,drawList
        ld a,c
        call rowLine
        call rowColour
        ld a,(cursor)
        call rowLine
        jp rowColour

; placeTop scrolls the list just enough for the cursor's row to show: A, topRow the menu's line on the list's first
; one. Keeps BC. Spoils DE, HL.
placeTop
        ld a,(cursor)
        call lineOf
        ld hl,topRow
        cp (hl)
        jr c,topSet
        sub linesShown-1
        jr c,topKept
        cp (hl)
        jr nc,topSet
topKept
        ld a,(hl)
topSet
        ld (hl),a
        ret
; lineOf: A = the menu's line of row A. Keeps BC, DE. Spoils HL.
lineOf
        ld hl,gapLine
        cp (hl)
        ret c
        inc a
        ret
; rowLine: D = the screen line of row A. Keeps AF. Spoils HL.
rowLine
        push af
        call lineOf
        ld hl,topRow
        sub (hl)
        add a,top
        ld d,a
        pop af
        ret
; lastTop: A = the menu's line the list's last part begins with. Spoils HL.
lastTop
        ld a,(count)
        ld hl,gapLine
        cp (hl)
        jr c,lastTopLines
        inc a                   ;the empty line
lastTopLines
        sub linesShown
        ret nc
        xor a
        ret
; moreBelow: NC if the list goes on under the screen's last line. Spoils A, B, HL.
moreBelow
        call lastTop
        ld b,a
        ld a,(topRow)
        cp b
        ccf
        ret

; rowOf: IX = row A's record. Keeps A, BC. Spoils DE, HL.
rowOf
        ld hl,order
        ld e,a
        ld d,0
        add hl,de
        ld l,(hl)
recordOf                        ;IX = record L's
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        assert rowSize == 8
        ld de,rows
        add hl,de
        push hl
        pop ix
        ret

; readList takes the list's rows into rows: count of them, a name once. A key goes to QC's own command, then to the first
; rule that has it, as in the panel, so a rule with one taken shows its next key.
readList
        ld hl,taken
        ld de,taken+1
        ld bc,256-1
        ld (hl),0
        ldir
        ld a,(list+plugin.ListLong)
        or a
        assert plugin.ListFolder == 0
        ld hl,qcFolderKeys      ;(a folder's Caps Shift+R goes to a plugin)
        jr z,qcKey
        dec hl
        inc a
        assert plugin.ListDrive == #FF && qcImageKeys == qcFolderKeys-1
        jr nz,qcKey
        ld hl,qcDriveKeys
qcKey
        ld a,(hl)
        inc hl
        or a
        jr z,readRows
        push hl
        ld hl,taken
        call takeOnce
        pop hl
        jr qcKey
readRows
        ld hl,list+plugin.ListRows
readRow
        ld a,(hl)
        inc a
        ret z
        assert plugin.ListEnd == #FF
        ld a,(count)
        cp rowsMost
        ret nc
        push hl
        ld l,a
        call recordOf
        pop hl
        ld a,(hl)
        cp plugin.ListText+1
        jr nc,firstKept
        xor a
firstKept
        ld (ix+rowFirst),a
        xor a
        ld (ix+rowKey),a
        ld (ix+rowText),a
        ld (ix+rowText+1),a
readKey
        ld a,(hl)
        inc hl
        or a
        jr z,readName
        cp plugin.ListText
        jr z,readText
        cp "u"                  ;(the menu itself)
        jr z,readKey
        cp "h"                  ;(the help's)
        jr z,readKey
        push hl
        ld c,a
        call plainKey
        ld hl,taken
        call takeOnce
        pop hl
        jr nz,readKey
        ld a,(ix+rowKey)
        or a
        jr nz,readKey
        ld (ix+rowKey),c
        jr readKey
readText
        ld (ix+rowText),l
        ld (ix+rowText+1),h
textSkip
        ld a,(hl)
        inc hl
        or a
        jr nz,textSkip
readName
        ld (ix+rowName),l
        ld (ix+rowName+1),h
        ld bc,nameChars
        add hl,bc
        ld a,(hl)               ;how the rule matches
        inc hl
        push hl
        ld c,a
        and plugin.ListEnter|plugin.ListKey
        ld (ix+rowMatch),a
        bit 2,c
        assert plugin.ListNoInput == 4
        jr nz,readApplication
        bit 0,c
        assert plugin.ListEnter == 1
        jr z,readKeyRank
        ld hl,taken             ;(no key has the code 0)
        xor a
        call takeOnce
        ld a,0
        jr z,readRank
readKeyRank
        call keyRank
        jr readRank
readApplication
        ld a,(ix+rowFirst)
        or a
        jr nz,readBelow
        ld (ix+rowFirst),"u"    ;(QC gives no code for a U that takes no file)
readBelow
        ld a,rankNoFile
readRank
        ld (ix+rowRank),a
        call sameName
        jr z,readAgain
        ld hl,count
        inc (hl)
readAgain
        pop hl
        jp readRow

; The keys QC keeps for itself, a 0 their end: an image's or a tape's, a folder's, a drive's. Symbol Shift's by the
; ROM's codes.
symbolS         equ #C3
symbolG         equ #CB
symbolQ         equ #C7
symbolE         equ #C8
        macro everywhereKeys
        db "cydrmnfFstglLxX+->!@#$0123456789",symbolS,symbolG,symbolQ,symbolE,0
        endm
qcImageKeys
        db "R"
qcFolderKeys
        db "ABCDENT"
        everywhereKeys
qcDriveKeys
        db "R"
        everywhereKeys

; takeOnce: Z if A was not in the table at HL, and is now. Spoils DE, HL.
takeOnce
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        ld (hl),1
        or a
        ret
; plainKey: the key A as pressed: the disk images' runner has Symbol Shift+R.
plainKey
        cp "J"
        ret nz
        ld a,"<"
        ret

; keyRank: A = the rank by the record's key. Spoils B, HL.
keyRank
        ld a,(ix+rowKey)
        call plainKey
        or a
        jr z,keyNone
        ld hl,keyRanks
        ld b,1
keyRankNext
        cp (hl)
        jr z,keyRanked
        inc hl
        inc b
        inc (hl)
        dec (hl)
        jr nz,keyRankNext
keyRanked
        ld a,b
        ret
keyNone
        ld a,rankNoKey
        ret

; sameName looks for the new record's (IX) name among the ones before it. Z: found, and that record has the best of
; the two: the first one's text and key (Enter's first rule's own), the lower rank. Spoils all but IX.
sameName
        ld a,(count)
        or a
        ld hl,rows
        jr z,nameNew
        ld b,a
nameNext
        push bc
        push hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        assert rowName == 0
        ld l,(ix+rowName)
        ld h,(ix+rowName+1)
        ld b,nameChars
nameChar
        ld a,(de)
        xor (hl)
        and #DF                 ;either case
        jr nz,nameOther
        inc de
        inc hl
        djnz nameChar
        pop hl
        pop bc
        ld de,rowKey
        add hl,de
        ld a,(ix+rowKey)
        or a
        jr z,nameKey
        inc (hl)
        dec (hl)
        jr z,nameKeyTaken
        inc (ix+rowRank)
        dec (ix+rowRank)
        jr nz,nameKey           ;(Enter's first rule: its key)
nameKeyTaken
        ld (hl),a
nameKey
        inc hl
        inc hl
        ld a,(ix+rowRank)
        cp (hl)
        jr nc,nameRank
        ld (hl),a
nameRank
        inc hl
        ld a,(ix+rowMatch)
        or (hl)
        ld (hl),a
        assert rowRank == rowKey+2 && rowMatch == rowRank+1
        xor a
        ret
nameOther
        pop hl
        ld bc,rowSize
        add hl,bc
        pop bc
        djnz nameNext
nameNew
        or 1
        ret

; sortRows: order the records' numbers by their ranks, those of a rank in the list's order; gapLine the empty line
; between the file's plugins and the others, #FF: none.
sortRows
        ld de,order
        ld c,0                  ;the rank
sortRank
        ld ix,rows+rowRank
        ld b,0                  ;the record
sortRow
        ld a,(ix)
        cp c
        jr nz,sortNext
        ld a,b
        ld (de),a
        inc de
sortNext
        push bc
        ld bc,rowSize
        add ix,bc
        pop bc
        inc b
        ld a,(count)
        cp b
        jr nz,sortRow
        inc c
        ld a,c
        cp rankNoFile
        jr c,sortRank
        jr nz,sorted
        ld hl,order             ;the file's rows are in place
        ex de,hl
        or a
        sbc hl,de
        ld a,l
        add hl,de
        ex de,hl
        ld (fileRows),a
        jr sortRank
sorted
        ld a,(fileRows)
        ld hl,count
        cp (hl)
        jr z,sortNoGap
        or a
        jr nz,sortGap
sortNoGap
        ld a,#FF
sortGap
        ld (gapLine),a
        ret

; title draws the plate on the top band with the file's name in its middle: the long one if it has one, cut to
; titleMost; a folder or no file under the cursor: the menu's own title.
title
        ld a,(fileRows)
        or a
        ld de,NameText
        ld hl,menuTitle
        ld bc,menuTitleLength
        jr z,titleOwn
        ld ix,(block)
        ld a,(list+plugin.ListLong)
        or a
        jr z,titleLong
        call ShortName
        jr titleKnown
titleLong
        call FileName
titleKnown
        ld hl,NameText-1
        ld c,b
        ld b,0
        add hl,bc
        ld a,(hl)
        cp "."                  ;a short name with no extension
        jr nz,titleWhole
        dec c
titleWhole
        ld a,c
        cp titleMost+1
        jr c,titleFits
        ld a,plugin.CharNameCut
        ld (NameText+titleMost-1),a
        ld c,titleMost
        jr titleFits
titleOwn
        push bc
        ldir
        pop bc
titleFits
        ld a,c
        push af                 ;its characters
        add a,a
        add a,a
        add a,c
        ld c,a                  ;its width
        add a,12+7
        rra
        rra
        rra
        and #1F
        ld b,a                  ;the plate's cells
        ld a,lineCells
        sub b
        srl a
        ld e,a                  ;its first cell
        push bc
        push de
        ld d,0
plateRow
        push bc
        ld b,d
        xor a
        call RowAt
        ld l,e                  ;line 0: its rows begin at 0
        pop bc
        push bc
        push hl
        ld a,d
        ld hl,plateLeft
        call ByteOf
        pop hl
        ld (hl),a
        dec b
        dec b
plateCell
        inc l
        ld (hl),0
        djnz plateCell
        inc l
        push hl
        ld a,d
        ld hl,plateRight
        call ByteOf
        pop hl
        ld (hl),a
        pop bc
        inc d
        ld a,d
        cp 8
        jr c,plateRow
        pop de
        pop bc
        ld h,high Attributes
        ld l,e
        push bc
        ld c,PlateColour
        call Fill
        pop bc
        ; x = the plate's + (its cells*8-the title's width)/2
        ld a,b
        add a,a
        add a,a
        add a,a
        sub c
        srl a
        ld c,a
        ld a,e
        add a,a
        add a,a
        add a,a
        add a,c
        ld e,a
        ld d,0
        ld hl,NameText
        pop bc
        jp Print

; bottomLine draws the band of line 23, a message off it. bandDrawn draws the band at HL on line A.
bottomLine
        xor a
        ld (told),a
        ld a,bandLine
        ld hl,bottomBand
        call bandDrawn
        jp arrows
bandDrawn
        ld c,a
        ld b,0
bandRow
        push bc
        push hl
        ld a,c
        call RowAt
        pop de
        ld a,(de)
        inc de
        push de
        ld c,a
        ld b,lineCells
        call Fill
        pop hl
        pop bc
        inc b
        ld a,b
        cp 8
        jr c,bandRow
        ld d,c
        ld e,0
        call AttrAt
        ld bc,lineCells*256+BandColour
        jp Fill

; arrows: at the bands' right ends an arrow while there are rows above or below. Over a message the lower one waits.
arrows
        ld a,(topRow)
        or a
        ld de,arrowUp
        jr nz,arrowTop
        ld de,topEnd
arrowTop
        ld c,0
        call arrowDrawn
        ld a,(told)
        or a
        ret nz
        call moreBelow
        ld de,arrowDownShape
        jr nc,arrowBottom
        ld de,bottomEnd
arrowBottom
        ld c,bandLine
; arrowDrawn: the shape at DE (its colour, then 8 pairs of bytes) at the end of line C. Spoils AF, BC, DE, HL.
arrowDrawn
        ld a,(de)
        inc de
        push de
        push af
        ld d,c
        ld e,arrowCell*8
        call AttrAt
        pop af
        ld (hl),a
        inc l
        ld (hl),a
        pop de
        ld b,0
arrowRow
        ld a,c
        call RowAt
        ld a,l
        add a,arrowCell
        ld l,a
        ld a,(de)
        inc de
        ld (hl),a
        inc l
        ld a,(de)
        inc de
        ld (hl),a
        inc b
        ld a,b
        cp 8
        jr c,arrowRow
        ret

; drawList draws the list's part from topRow on, and the arrows.
drawList
        ld d,top
drawLine
        push de
        ld a,d
        call lineRow
        jr nc,drawRow
        call clearLine
        jr drawNext
drawRow
        call rowShown
drawNext
        pop de
        inc d
        ld a,d
        cp top+linesShown
        jr c,drawLine
        jr arrows

clearLine                       ;screen line D: its pixels, its colours an empty line's. Spoils AF, BC, E, HL
        ld bc,8*256
clearRow
        push bc
        dec b
        ld a,d
        call RowAt
        ld b,lineCells/4
clearCells
        dup 4
        ld (hl),c
        inc l
        edup
        djnz clearCells
        pop bc
        djnz clearRow
        ld e,b
        call AttrAt
        ld bc,lineCells*256+TextColour
        jp Fill

; rowShown draws row A on screen line D.
rowShown
        push af
        call clearLine
        pop af
        push af
        push de
        call rowOf
        ld hl,buffer
        push hl
        ld b,textChars+nameChars+keyChars
        ld c," "
        call Fill
        pop de
        ld l,(ix+rowText)
        ld h,(ix+rowText+1)
        ld a,h
        or a
        ld b,textChars
        call nz,copyText
        ld l,(ix+rowName)
        ld h,(ix+rowName+1)
        ld de,buffer+textChars
        ld b,nameChars
        call copyText
        ld a,(ix+rowKey)
        ld hl,buffer+textChars+nameChars+keyChars-1
        call keyName
        pop de
        ld hl,buffer
        ld bc,textChars*256+textX
        call field
        ld hl,buffer+textChars
        ld bc,nameChars*256+nameX
        call field
        ld hl,buffer+textChars+nameChars
        ld bc,keyChars*256+keyX
        call field
        pop af
; rowColour: the colours of row A on screen line D, the cursor's blue. Spoils AF, BC, E, HL.
rowColour
        ld hl,cursor
        sub (hl)
        jr z,rowCursor
        ld a,CursorBits
rowCursor
        xor CursorBits
        ld e,0
        push af
        call AttrAt
        pop af
        ld e,a
        ld bc,nameCell*256+TextColour
        call colourCells
        ld bc,(keyCell-nameCell)*256+NameColour
        call colourCells
        ld bc,(lineCells-keyCell)*256+KeyColour
colourCells
        ld a,c
        or e
        ld c,a
        jp Fill
field                           ;B characters from HL at line D, x C, the spaces at their end left out. Keeps D
        ld e,c
        push de
        push hl
        ld e,b
        ld d,0
        add hl,de
fieldTrim
        dec hl
        ld a,(hl)
        cp " "
        jr nz,fieldEnds
        djnz fieldTrim
fieldEnds
        pop hl
        pop de
        inc b
        dec b
        ret z
        push de
        call Print
        pop de
        ret
copyText                        ;B characters at most from HL to DE, to a 0; a control code a space
        ld a,(hl)
        inc hl
        or a
        ret z
        cp " "
        jr nc,copyChar
        ld a," "
copyChar
        ld (de),a
        inc de
        djnz copyText
        ret

; keyName writes the name of the key A, its last character at HL: "V", "CS+V", "SS+V"; no key: nothing.
keyName
        call plainKey
        or a
        ret z
        ld c,a
        cp "a"
        jr c,keyDigit
        cp "z"+1
        jr nc,keySymbol
        and #DF
        ld (hl),a
        ret
keyDigit
        cp "0"
        jr c,keySymbol
        cp "9"+1
        jr nc,keyCaps
        ld (hl),a
        ret
keyCaps
        cp "A"
        jr c,keySymbol
        cp "Z"+1
        jr nc,keySymbol
        ld b,"C"
        jr keyShifted
keySymbol                       ;its place in the keyboard's table
        ex de,hl
        ld hl,symbolCodes
        ld bc,symbolCount
        cpir
        ex de,hl
        ret nz
        ld a,symbolCount-1
        sub c
        ld b,"S"
        cp 26
        jr c,keySymbolLetter
        add a,"0"-26
        cp "9"+1
        jr c,keyShifted
        sub 10
        ld b,"C"
        jr keyShifted
keySymbolLetter
        add a,"A"
keyShifted
        ld (hl),a
        dec hl
        ld (hl),"+"
        dec hl
        ld (hl),"S"
        dec hl
        ld (hl),b
        ret

; message tells on line 23 that the plugin of the cursor's row did not take the file.
message
        ld d,bandLine
        call clearLine
        ld a,(cursor)
        call rowOf
        ld a,(ix+rowRank)
        cp rankNoFile
        ld hl,cannotOpen
        ld b,cannotOpenLength
        jr nz,messageText
        ld hl,cannotRun
        ld b,cannotRunLength
messageText
        ld de,bandLine*256+textX
        call Print
        ld e,0
        call AttrAt
        ld bc,lineCells*256+MessageColour
        call Fill
        ld a,1
        ld (told),a
        ret

        include "../common/cells.asm"
        include "../common/click.asm"
        include "../common/file-name.asm"
        include "../common/view-mouse.asm"
        include "../common/wait-page.asm"

keyRanks        db "<v/Ve",0    ;the files' runner, the viewers, the editor before the other keys
        assert $-keyRanks == rankOther
; Symbol Shift with A..Z, 0..9, then Caps Shift with 0..9.
symbolCodes     db #E2,"*?",#CD,#C8,#CC,#CB,"^",#AC,"-+=.,;",34,#C7,"<",#C3,">",#C5,"/",#C9,#60,#C6,":"
        db "_!@#$%&'()"
        db 12,7,6,4,5,8,10,11,9,15
symbolCount     equ $-symbolCodes
        assert symbolCount == 26+10+10

topBand         db 0,0,#FF,#AA,#55,0,0,0        ;the panels' bands
bottomBand      db 0,0,0,#AA,#55,#FF,0,0
plateLeft       db #E0,#D0,#A0,#40,#A0,#40,#D0,#E0 ;the plate's rounded ends
plateRight      db #07,#0B,#05,#02,#05,#02,#0B,#07
arrowUp         db ArrowColour
        dw 0,#0001,#8003,#C007,#E00F,0,0,0
arrowDownShape  db ArrowColour
        dw 0,0,#E00F,#C007,#8003,#0001,0,0
topEnd          db BandColour
        dw 0,0,#FFFF,#AAAA,#5555,0,0,0
bottomEnd       db BandColour
        dw 0,0,0,#AAAA,#5555,#FFFF,0,0

menuTitle       db "Menu"
menuTitleLength equ $-menuTitle
cannotOpen      db "Plugin can't open this file."
cannotOpenLength equ $-cannotOpen
cannotRun       db "Plugin can't run."
cannotRunLength equ $-cannotRun
nothingText     db "No matching plugins.",0

count           db 0            ;the menu's rows
cursor          db 0
topRow          db 0            ;the menu's line on the list's first one
gapLine         db 0            ;the empty line, #FF: none
fileRows        db 0
pointerAt       db 0            ;the line the mouse's pointer is on
told            db 0            ;1: a message on line 23
Click           db 0
block           dw 0
ImageEnd
buffer          equ ImageEnd
order           equ buffer+textChars+nameChars+keyChars
rows            equ order+rowsMost
taken           equ rows+(rowsMost+1)*rowSize
NameText        equ (taken+256+255)&#FF00
MemoryEnd       equ NameText+256
        endmodule

Size    equ menu.MemoryEnd+menu.StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        savebin "MENU",plugin.At,menu.ImageEnd-plugin.At
