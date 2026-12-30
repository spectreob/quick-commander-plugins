; SPDX-License-Identifier: MIT (see LICENSE)
;
; QC's help: the keys of a panel and what each does, a page at a time. QC runs it by its name on h and F1. The page
; of QC's active panel first (ValPanels; the list of drives has its own), Space the next (the file menu, the SD card,
; the tape, the list of drives, with a PC keyboard its keys: ValControls); the cursor keys, 6 7 8 9, q a o p, Home and
; End move the cursor over the items, what its item does under them, its words wrapped; the items QC can't do now grey
; (PanelsCan), why on line 22 (no esxDOS; else not on the Z-Controller's card). Another key or a click closes the
; help. It covers the whole screen, its look the panels': bands on lines 0 and 23, the title on a plate.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module hl

StackRoom       equ 64
profHook        equ #0568
profHookCall    equ #94
Screen          equ #4000
Attributes      equ #5800
top             equ 1           ;the items' first line
bottom          equ 21          ;the descriptions' last line
noteLine        equ 22          ;the inside's last: why some items are grey
bandLine        equ 23
left            equ 8           ;the columns' x
right           equ 128
itemCells       equ 15          ;an item's cells: its key's 5, its name's 10
keyCells        equ 5
keyChars        equ 9           ;its key's characters (45 pixels), then its name's 15
fieldChars      equ 24
descX           equ 8           ;what the cursor's item does: its lines' x, their characters
descChars       equ 48
plateCell       equ 11          ;line 0's plate: cells 11..21, the title from its 7th pixel
plateLast       equ 21
titleLength     equ 15
KeyColour       equ #46         ;bright yellow
TextColour      equ #47         ;bright white
GreyColour      equ #07         ;not now
BandColour      equ #05
PlateColour     equ #78         ;black on bright white
CursorBit       equ #08         ;the cursor: blue paper
        assert left%8 == 0 && right == left+itemCells*8 && fieldChars*5 == itemCells*8 && keyChars*5 == keyCells*9

        org plugin.At
        pluginHeader Size,plugin.KindUnset,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld hl,panels
        ld a,plugin.ValPanels
        call plugin.Get
        call profAbilities
        ld a,plugin.ValPages
        call plugin.Get
        jr c,bankedHelp
        dec l
        jr nz,bankedHelp
        ld a,plugin.ValScreens
        call plugin.Get
        jr c,probeScreen
        ld a,h
        or l
        jr nz,bankedHelp
probeScreen
        ld a,plugin.FnPage7    ;a paged host can have just one file page too
        call plugin.Call
        jr c,smallHelp
        ld hl,0
        ld a,plugin.FnPage
        call plugin.Call
bankedHelp
        ld de,pages
        jr helpPages
smallHelp
        ld hl,panels+plugin.PanelsCan
        res 6,(hl)
        ld a,(panels+plugin.PanelsOtherLetter)
        or a
        jr z,smallHelpPages
        set 6,(hl)
smallHelpPages
        ld de,pages48
helpPages
        ld (pageTable),de
        ld a,plugin.ValControls
        call plugin.Get
        ld a,l
        and plugin.ControlClick
        ld (Click),a
        ld a,l
        and plugin.ControlPcKeyboard
        ld (pcKeyboard),a
        call frame
        ld a,(panels+plugin.PanelsMode)
        cp plugin.PanelModeDrives
        ld a,drivesPage
        jr z,pageSet
        ld a,(panels+plugin.PanelsMedium)
        or a
        jr z,pageSet            ;a drive's: the file menu's
        assert drivePage == 0
        cp plugin.PanelTape
        ld a,tapePage
        jr z,pageSet
        ld a,cardPage           ;a folder's, an image's: the SD card's
pageSet
        ld (page),a
        call pageDraw
        xor a
        ld (cursor),a
cursorShown
        call cursorFlip
        call describe
waitIn
        call WaitPageIn
waitKey
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr z,waitKey
        call WaitPageOut
        push af
        call Beep
        pop af
        ld hl,keyTable
keyFind
        ld c,(hl)
        inc c
        dec c
        ret z                   ;none of the help's: the help closed (End)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        cp c
        jr nz,keyFind
        ex de,hl
        jp (hl)

up
        ld a,(cursor)
        dec a
        jr moveTo
down
        ld a,(cursor)
        inc a
        jr moveTo
toLeft                          ;the left column's line; from the left one nothing
        ld a,(rows)
        ld b,a
        ld a,(cursor)
        sub b
        jr moveTo
toRight                         ;the right column's line, the last item past the last; from the right one nothing
        ld a,(rows)
        ld b,a
        ld a,(cursor)
        cp b
        jr nc,waitIn
        add a,b
        ld b,a
        ld a,(count)
        dec a
        cp b
        jr c,moveTo
        ld a,b
        jr moveTo
home
        xor a
        jr moveTo
end
        ld a,(count)
        dec a
; moveTo puts the cursor on item A and shows what it does; past the first or the last one nothing.
moveTo
        ld hl,count
        cp (hl)
        jr nc,waitIn
        push af
        call cursorFlip
        pop af
        ld (cursor),a
        jr cursorShown
; nextPage: Space: the next page, the PC keys' with a PC keyboard alone, then the first again.
nextPage
        ld a,(page)
        inc a
        cp pcPage
        jp c,pageSet
        jr nz,firstPage
        ld a,(pcKeyboard)
        or a
        ld a,pcPage
        jp nz,pageSet
firstPage
        xor a
        jp pageSet

keyTable
        db 11                   ;up (Caps shift+7)
        dw up
        db "q"
        dw up
        db "7"
        dw up
        db 10                   ;down (Caps shift+6)
        dw down
        db "a"
        dw down
        db "6"
        dw down
        db 8                    ;left (Caps shift+5)
        dw toLeft
        db "o"
        dw toLeft
        db "5"
        dw toLeft
        db 9                    ;right (Caps shift+8)
        dw toRight
        db "p"
        dw toRight
        db "8"
        dw toRight
        db #C7                  ;Home (Symbol shift+Q)
        dw home
        db #C8                  ;End (Symbol shift+E)
        dw end
        db " "
        dw nextPage
        db 0

; frame draws the help's frame over the panels: line 0's bands and plate, line 23's band; the inside's sides (cells 0
; and 31) cleared, its colours white.
frame
        ld c,0
frameTop                        ;line 0, pixel line C
        ld b,c
        ld a,0
        call RowAt
        ld a,c
        push hl
        ld hl,topBand
        call ByteOf
        pop hl
        ld e,l
        ld b,32
frameTopCell
        ld (hl),a
        inc l
        djnz frameTopCell
        ld l,e
        ld a,l
        add a,plateCell-1
        ld l,a
        ld a,(hl)
        and #FE                 ;the band a pixel short of the plate
        ld (hl),a
        inc l
        ld a,c
        push hl
        ld hl,plateLeft
        call ByteOf
        pop hl
        ld (hl),a
        ld b,plateLast-plateCell-1
framePlate
        inc l
        ld (hl),0
        djnz framePlate
        inc l
        ld a,c
        push hl
        ld hl,plateRight
        call ByteOf
        pop hl
        ld (hl),a
        inc l
        ld a,(hl)
        and #7F
        ld (hl),a
        inc c
        ld a,c
        cp 8
        jr c,frameTop
        ld hl,Attributes
        ld b,32
        ld c,BandColour
        call Fill
        ld hl,Attributes+plateCell
        ld b,plateLast-plateCell+1
        ld c,PlateColour
        call Fill
        ld c,0
frameBottom                     ;the inside's sides
        ld b,c
        ld a,top                ;the inside's lines: their cells 0 and 31
frameSides
        push af
        call RowAt
        ld (hl),0
        ld a,l
        or 31
        ld l,a
        ld (hl),0
        pop af
        inc a
        cp noteLine+1
        jr c,frameSides
        inc c
        ld a,c
        cp 8
        jr c,frameBottom
        ld hl,Attributes+top*32
        ld de,Attributes+top*32+1
        ld bc,(noteLine+1-top)*32-1
        ld (hl),TextColour
        ldir
; bottomBandDrawn draws line 23's band whole.
bottomBandDrawn
        ld c,0
bottomBandRow
        ld b,c
        ld a,bandLine
        call RowAt
        ld a,c
        push hl
        ld hl,bottomBand
        call ByteOf
        pop hl
        ld b,32
        push bc
        ld c,a
        call Fill
        pop bc
        inc c
        ld a,c
        cp 8
        jr c,bottomBandRow
        ld hl,Attributes+bandLine*32
        ld b,32
        ld c,BandColour
        jp Fill

; pageDraw: the page (page): its title on the plate, its items in two columns (rows lines), grey those QC can't do
; now, a band under them; count, rows, items (its items' places).
pageDraw
        ld a,(page)
        add a,a
        ld l,a
        ld h,0
pageTable equ $+1
        ld de,pages
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a                  ;the page: its title
        ld de,plateCell*8+7
        ld b,titleLength
        call Print
        ld a,(hl)
        ld (count),a
        inc a
        rra
        ld (rows),a
        inc hl
        ld (items),hl
        xor a
        ld (greyShown),a
        ld c,0                  ;the left column's item
pageLine
        ld a,(rows)
        cp c
        jr z,pageBand
        push bc
        ld a,c
        add a,top
        ld d,a
        ld e,left
        ld a,c
        call field
        pop bc
        push bc
        ld a,c
        add a,top
        ld d,a
        ld e,right
        ld a,(rows)
        add a,c
        call field
        pop bc
        inc c
        jr pageLine
pageBand                        ;under the items: a band over cells 1..30
        call greyNote
        ld a,(rows)
        add a,top
        ld d,a
        ld c,0
pageBandRow
        ld b,c
        ld a,d
        call RowAt
        inc l
        ld a,c
        push hl
        ld hl,bottomBand
        call ByteOf
        pop hl
        ld b,30
        push bc
        ld c,a
        call Fill
        pop bc
        inc c
        ld a,c
        cp 8
        jr c,pageBandRow
        ld e,8
        call AttrAt
        ld b,30
        ld c,BandColour
        jp Fill

; profAbilities: the tape and the images a Scorpion's or a GMX's ProfROM mounts itself, with no esxDOS: T is there, and
; in a folder QC and the kit's plugins mount and run them. ProfROM's BASIC 48 has RST 8, DB #94 in LD-BYTES.
profAbilities
        ld a,(profHook)
        cp profHookCall
        ret nz
        ld hl,panels+plugin.PanelsCan
        bit 4,(hl)
        assert plugin.PanelCanTapePanel == 1<<4
        ret nz                  ;esxDOS's
        set 4,(hl)
        bit 1,(hl)
        assert plugin.PanelCanTape == 1<<1
        ret z
        ld a,(hl)
        or plugin.PanelCanMount|plugin.PanelCanRun
        ld (hl),a
        ret

; greyNote: line 22: grey, why some items are grey (greyShown): no esxDOS (no tape's panel), else not on the
; Z-Controller's card (esxDOS's abilities not there); at its end, white, Space's next page. Padded to descChars.
greyNote
        ld hl,lineBuffer
        ld b,descChars
greyBlank
        ld (hl)," "
        inc hl
        djnz greyBlank
        ld hl,spaceHint
        ld de,lineBuffer+descChars-hintLength
        ld bc,hintLength
        ldir
        ld a,(greyShown)
        or a
        jr z,greyTold
        ld hl,greyNoTarget
        bit 6,a
        jr nz,greyCopy
        ld hl,greyNoEsx
        ld a,(panels+plugin.PanelsCan)
        and plugin.PanelCanTapePanel
        jr z,greyCopy
        ld hl,greyNotZc
greyCopy
        ld de,lineBuffer
        ld bc,noteLength
        ldir
greyTold
        ld de,noteLine*256+descX
        ld hl,lineBuffer
        ld b,descChars
        call Print
        call AttrAt
        ld bc,(hintCell-1)*256+GreyColour
        call Fill
        ld bc,(31-hintCell)*256+TextColour
        jp Fill

; field: item A of the page (none past count: blank) at line D, x E: its key and its name padded to fieldChars, its
; cells' colours (grey: the abilities it needs not there now).
field
        push de
        ld hl,fieldBuffer
        ld b,fieldChars
fieldBlank
        ld (hl)," "
        inc hl
        djnz fieldBlank
        ld hl,count
        cp (hl)
        ld bc,TextColour*256+TextColour
        jr nc,fieldShown
        call itemOf
        ld a,(panels+plugin.PanelsCan)
        cpl
        and (hl)                ;those it needs QC can't do now
        inc hl
        ld de,fieldBuffer
        call copyText           ;its key
        ld de,fieldBuffer+keyChars
        call copyText           ;its name
        or a
        ld bc,TextColour*256+KeyColour
        jr z,fieldShown
        ld (greyShown),a
        ld bc,GreyColour*256+GreyColour
fieldShown
        pop de
        push bc
        ld hl,fieldBuffer
        ld b,fieldChars
        call Print
        call AttrAt
        pop bc
        push bc
        ld b,keyCells
        call Fill
        pop bc
        ld c,b
        ld b,itemCells-keyCells
        jp Fill

; describe: the cursor's item's text under the band, its words wrapped at descChars (a word longer cut), its lines
; padded, those past it blank, white.
describe
        ld a,(cursor)
        call itemOf
        inc hl                  ;past its needs
        call skipText           ;its key
        call skipText           ;its name
        ld a,(rows)
        add a,top+1
describeLine
        ld (describeAt),a
        cp bottom+1
        ret nc
        call lineOf             ;B its characters from DE, HL the next line's
        push hl
        ld hl,lineBuffer
        ld c,descChars
        inc b
        dec b
        jr nz,describeCopy
        call clearDescription
        jr describeColour
describeCopy
        ld a,(de)
        ld (hl),a
        inc de
        inc hl
        dec c
        djnz describeCopy
describePad
        inc c
        dec c
        jr z,describePrint
        ld b,c
describeSpace
        ld (hl)," "
        inc hl
        djnz describeSpace
describePrint
        ld a,(describeAt)
        ld d,a
        ld e,descX
        ld hl,lineBuffer
        ld b,descChars
        call Print
describeColour
        call AttrAt
        ld b,30
        ld c,TextColour
        call Fill
        pop hl
        ld a,(describeAt)
        inc a
        jr describeLine

clearDescription
        ld a,(describeAt)
        ld d,a
        ld e,descX
        ld c,0
        assert descX == 8 && descChars*5 == 30*8
descriptionRow
        ld b,c
        ld a,d
        call RowAt
        inc l
        ld b,30
        push bc
        ld c,0
        call Fill
        pop bc
        inc c
        ld a,c
        cp 8
        jr c,descriptionRow
        ret

; lineOf: the next line of the text at HL, descChars characters at most, cut at a space (a word longer cut where it
; reaches the end). Out: B its characters, DE its start, HL the next line's (past the space; at the text's 0).
lineOf
        push hl
        ld bc,0                 ;B the characters, C the last space's place (0 none)
lineScan
        ld a,(hl)
        or a
        jr z,lineWhole
        cp " "
        jr nz,lineChar
        ld c,b
lineChar
        inc hl
        inc b
        ld a,b
        cp descChars
        jr c,lineScan
        ld a,(hl)
        or a
        jr z,lineWhole
        cp " "
        jr z,lineSpace
        ld a,c
        or a
        jr z,lineWhole          ;no space: cut there
        ld b,c
        pop hl
        push hl
        ld e,c
        ld d,0
        add hl,de               ;the space
lineSpace
        inc hl
lineWhole
        pop de
        ret

; cursorFlip shows the cursor on its item, or takes it off: the item's cells' paper blue or back.
cursorFlip
        ld a,(cursor)
        ld e,left
        ld hl,rows
        cp (hl)
        jr c,cursorPlace
        sub (hl)
        ld e,right
cursorPlace
        add a,top
        ld d,a
        call AttrAt
        ld b,itemCells
cursorCell
        ld a,(hl)
        xor CursorBit
        ld (hl),a
        inc l
        djnz cursorCell
        ret

; itemOf: HL = item A's record (items: the page's places). Spoils DE.
itemOf
        ld l,a
        ld h,0
        add hl,hl
        ld de,(items)
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ret
; copyText copies the text at HL to DE, to its 0 (HL past it). Keeps A. skipText: HL past the text's 0.
copyText
        push af
copyChar
        ld a,(hl)
        inc hl
        or a
        jr z,copied
        ld (de),a
        inc de
        jr copyChar
copied
        pop af
        ret
skipText
        ld a,(hl)
        inc hl
        or a
        jr nz,skipText
        ret
        include "../common/cells.asm"
        include "../common/click.asm"
        include "../common/wait-page.asm"

topBand         db 0,0,#FF,#AA,#55,0,0,0        ;the panels' top band
bottomBand      db 0,0,0,#AA,#55,#FF,0,0        ;their bottom band
plateLeft       db #E0,#D0,#A0,#40,#A0,#40,#D0,#E0 ;the plate's rounded ends
plateRight      db #07,#0B,#05,#02,#05,#02,#0B,#07
helpTarget      equ plugin.PanelOtherCanWrite ;on the 48K pages, Copy's target is chosen
        assert helpTarget == 1<<6
greyNoTarget    db "Grey: no target"
greyNoEsx       db "Grey: no esxDOS"
greyNotZc       db "Grey: not on ZC"
noteLength      equ 15
spaceHint       db "Space: next page"
hintLength      equ $-spaceHint
hintCell        equ (descX+(descChars-hintLength)*5)/8 ;its first cell, white
        assert (descX+(descChars-hintLength)*5)%8 == 0

pages           dw fileHelp,cardHelp,tapeFileHelp,drivesHelp,pcHelp
pages48         dw fileHelp48,cardHelp48,tapeFileHelp48,drivesHelp,pcHelp
drivePage       equ 0
cardPage        equ 1
tapePage        equ 2
drivesPage      equ 3
pcPage          equ 4

        include "items.asm"

panels          ds plugin.PanelsSize
Click           db 0
pcKeyboard      db 0
page            db 0
cursor          db 0
count           db 0
rows            db 0
items           dw 0
describeAt      db 0
greyShown       db 0
fieldBuffer     ds fieldChars
lineBuffer      ds descChars
ImageEnd
        endmodule

Size    equ hl.ImageEnd+hl.StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        savebin "HELP",plugin.At,hl.ImageEnd-plugin.At
