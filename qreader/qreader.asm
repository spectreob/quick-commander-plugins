; SPDX-License-Identifier: MIT (see LICENSE)
;
; QReader (Quick Reader), a viewer of texts with no hard layout on the Spectrum's screen, markdown and plain texts: the
; text in proportional fonts (loaded into page 1 with FnLoadAsset), white on black, a line of the file's
; name and place below. An .md comes by Enter, any other text by the plugins' menu (U): a plain text, its lines as
; paragraphs, no markup; a file with a zero in its first 16K is left to the next plugin. Headings (# to ######) in bold
; of 14, 12 and 9 points; paragraphs wrapped by words (a word wider than the line by characters), a paragraph's next
; lines joined; **bold**, *italic* (also with _), `code` in a box, [links](url) underlined (the address not shown);
; lists (-, *, +, 1.) indented by their spaces, quotes (>) with bars, framed code blocks and tables. Tables wrap
; text in up to six columns and draw a rule under the header. \ escapes punctuation. UTF-8 (told by the file's first 16K, as
; the text viewer tells it) shown in cp866 by the viewers' table (« » – — in QC Sans' own glyphs at #DC..#DF, box
; drawing's last codes), else cp866 as it is. The keys are the text viewer's: 6 or any other key a line down, 7 or Q a
; line up (one pixel row per press, up to eight while held), 8, Space or Inv video a page down, 5 or True video
; a page up (184 pixel rows), Symbol Shift+Q and E the start and the end,
; Tab selects a visible local link, Enter and 0 follow it or go to the next file; X or Edit quits;
; C the coding (UTF-8 or cp866, the status line's UTF or DOS), the text laid out again and shown from its start; Caps Shift+V and H the file in the text viewer, as a text and as a dump. The
; mouse (Kempston): a click opens a local link, at the text's left or right edge it turns a page, in its upper or lower half
; it scrolls up or down (repeated while held). The status line's name goes to the next file, its coding changes the coding;
; the right button goes back to QC. The file is read by 16K windows into page 0 (FnRead). A line is laid out from its start; the
; screen's top item is found from a checkpoint kept each 16 items (in page 2, below QC's screen copy) or from the
; screen's items' states. Pixel scrolling fills a band ahead of the visible edge in page 1. Needs three pages
; (QC.OVR's 128K); with fewer, a format launch passes to the next plugin and an explicit launch reports the shortage.
;
; The source in three parts. The core: this file (the keys and the mouse, the checkpoints, the screen's items, the
; status line's text), reader-text.asm (the file by windows, UTF-8, a line into Line) and reader-layout.asm (the items'
; layout, the words, the styles' fonts; what a format gives is told at its head). The format: format-md.asm, a line told
; and its spans marked (markdown; a plain text's line a paragraph as it is), and format-html.asm for web pages. The
; screen: screen-zx.asm (the Spectrum's: the rows' addresses, a glyph drawn, rows cleared and moved, the status line's
; output); a build for another screen takes its own.
;
; just build assembles QREADER and takes its QREAD256.FNT asset from the BDF fonts.
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/utf8-lookup.asm"
        include "link-abi.asm"
        includelua "pack-parser.lua"
        module rd
        ifdef READER_GMX
        define READER_HW_SCROLL
        define READER_NARROW     ;QC Sans Narrow, QREAD640.FNT
        endif
        ifdef READER_TS
        define READER_HW_SCROLL
        define READER_POLL_AFTER_ACTION
        endif
        ifdef READER_ATM
        define READER_POLL_AFTER_ACTION
        define READER_NARROW
        endif

FontPage        equ #C000       ;the fonts in page 1
        ifdef READER_ATM
PagesNeeded     equ 4           ;window, fonts, checkpoints, linear raster
        else
        ifdef READER_TS
PagesNeeded     equ 12          ;window, fonts, checkpoints, linear raster and eight video pages
        else
PagesNeeded     equ 3           ;the window, the fonts and the checkpoints
        endif
        endif
ItemMinHeight   equ 3
GapHeight       equ ItemMinHeight
FenceHeight     equ ItemMinHeight
RuleHeight      equ 7
        ifdef READER_TS
TableHang equ 10
ColumnGap equ 10
ColumnsMost equ 210
ListStep equ 12
QuoteStep equ 5
        else
        ifdef READER_WIDE
TableHang equ 14
ColumnGap equ 18
ColumnsMost equ 450
ListStep equ 12
QuoteStep equ 5
        else
TableHang       equ 10          ;a table's row's next screen rows: their indent (its columns not aligned)
ColumnGap       equ 9           ;an aligned table: its column's widest cell to the next column (space, bar, space)
ColumnsMost     equ 170         ;the columns but the last wider: the table not aligned
ListStep        equ 12          ;a list's level
QuoteStep       equ 5           ;a quote's bar
        endif
        endif
LineMost        equ 1024        ;the nominal input fragment buffer
CheckMost       equ 512         ;checkpoints, each 16 items: in page 2 under QC's screen copy
ChecksPage      equ 2
Checks          equ #C000
ScreenCopy      equ #E500       ;QC's screen's copy in the last page
StateSize       equ 16
StateOff        equ 0           ;a state: the line's offset (24 bits),
StatePos        equ 3           ;the item's place in the line as marked (Line), its style in the top bits,
StateCtx        equ 5           ;the line's context, the format's (format-md.asm: flags, the paragraph's indent, quote;
CtxSize         equ StateSize-StateCtx ;room for a format's lists, their numbers, open blocks and a table's columns)
PositionField   equ 16          ;the place's places in the status row: "100% of 16777215"
StackRoom       equ 128
; Even the shortest items must fit, including the preceding slots and a scroll step.
        assert ItemMinHeight >= 3 && GapHeight >= ItemMinHeight && FenceHeight >= ItemMinHeight
        assert RuleHeight >= ItemMinHeight && TextPitch >= ItemMinHeight && CodePitch >= ItemMinHeight
        assert FontHeading1Height >= ItemMinHeight && FontHeading2Height >= ItemMinHeight && FontHeading3Height >= ItemMinHeight
        ifdef READER_TS
SlotMost        equ 95
        else
        ifdef READER_ATM
SlotMost        equ 79
        else
        ifdef READER_WIDE
SlotMost        equ 82
        else
SlotMost        equ 97
        endif
        endif
        endif
MousePageLeft   equ 40          ;a click left of it a page up, right of MousePageRight a page down
MousePageRight  equ 216
HoldFrames      equ 10          ;frames before the first repeat
RepeatFrames    equ 8           ;page repeats
; Minimum interval between repeated pixel steps.
        ifdef READER_TS
RepeatHeld      equ 2
        else
        ifdef READER_HW_SCROLL
RepeatHeld      equ 2
        else
        ifdef READER_WIDE
RepeatHeld      equ 3           ;BaseConf at 14 MHz; ATM2 at 7 MHz sets 4 (screenSetup)
        else
RepeatHeld      equ 4
        endif
        endif
        endif
opCall          equ #CD
FrameLow        equ #5C78       ;BASIC FRAMES, low byte
        ifdef READER_HW_SCROLL
HoldMost        equ 5
        else
HoldMost        equ 8
        endif                   ;the held step grows up to this limit
LongItems       equ 64          ;a layout past them (a text not laid out yet): in turbo,
LoadingLength   equ 10          ;characters in the loading notice
WaitItems       equ 160         ;past them (about a second without turbo) "Loading..." shown

        macro prepareReader
        ifdef READER_WIDE
        ld a,(block+plugin.BlockEsx)
        cp plugin.InPages
        jp z,notMine            ;a converter's text in the pages: the text viewer's
        call formatZero
        jp c,notMine            ;a zero: no text
        endif
        call formatCheck
        call detectCoding
        ifdef READER_TS
        call findTsVideo
        jp c,checkMemoryLaunch
        endif
        ifdef READER_GMX
        call screenBegin
        endif
        call prepareFonts
        ifndef READER_WIDE
        ld hl,Scratch
        ld de,Scratch+1
        ld bc,ScratchSize-1
        ld (hl),0
        ldir
        endif
        ifdef READER_WIDE
        call clearWideFields
        endif
        ld hl,#FFFF
        ld (slotsTop),hl
        ld a,h
        ld (lineOff+2),a
        ifndef READER_WIDE
        ld (TableMemo+3),a       ;#FF cannot be a format context
        endif
        ld (curStyle),a         ;the first item must select a face
        ld hl,checkCount
        inc (hl)
        ifndef READER_TS
        ifndef READER_ATM
        call makeRows
        endif
        endif
        ld hl,cur               ;the first checkpoint: the text's start (cur's zeros)
        ld de,Checks
        call copyCheck
        endm

        macro readerPointer
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,pointerSet
        ld (MousePlace),hl
pointerSet
        endm

        org plugin.At
        ifdef READER_ATM
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineAtmVideo|plugin.MachineDirectPaging,0,plugin.PagesAtm
        else
        ifdef READER_TS
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineTsVideo|plugin.MachineDirectPaging,0,0
        else
        ifdef READER_WIDE
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineGmxVideo|plugin.MachineDirectPaging,0,0
        else
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
        endif
        endif
        endif
Start
        push ix
        ld a,plugin.ValPages
        call plugin.Get
        ifndef READER_ATM
        ld a,h
        or a
        jr nz,copyLaunchBlock
        endif
        ld a,l
        cp PagesNeeded
copyLaunchBlock
        pop hl
        ld de,block
        ld bc,plugin.BlockSize
        assert $ >= block+plugin.BlockSize
        ldir                    ;the consumed entry bytes hold the file block
        ifndef READER_WIDE
        exa                     ;save the result of the page check during input recognition
        ld a,(block+plugin.BlockEsx)
        cp plugin.InPages
        jp z,notMine            ;a converter's text in the pages: the text viewer's
        call formatZero
        jp c,notMine            ;a zero: no text
        exa
        endif
        jp c,checkMemoryLaunch
block           equ Start
textLength      equ block+plugin.BlockLength
        ifdef READER_WIDE
        jp FormatAt
; FnLoadAsset takes the name from the plugin's first piece, #8000 to #A2FF.
        ifdef READER_NARROW
fontAssetName db "QREAD640FNT"
        else
fontAssetName db "QREAD256FNT"
        endif
        assert $ <= #A300

startScreen
        call drawScreen
        else
        prepareReader
        jr assetNamed
; FnLoadAsset takes the name from the plugin's first piece, #8000 to #A2FF.
        ifdef READER_NARROW
fontAssetName db "QREAD640FNT"
        else
fontAssetName db "QREAD256FNT"
        endif
        assert $ <= #A300

assetNamed
        readerPointer
        call MouseInit
        call screenSetup
        call makePosition
        call showCoding
        ifndef READER_WIDE
        call placeLinkHooks
linkHooksCopied
        endif
        call drawScreen
        endif
keyLoop
        ifndef READER_WIDE
        xor a
        ld (parsedEnabled),a
        endif
        ld hl,keyLoop
        push hl                 ;a key's work returns to the loop
        ifdef READER_POLL_AFTER_ACTION
        call pollAfterAction
        else
        call waitKey
        endif
linkKeySetup
        ld hl,keyTable
keyFind
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        inc d
        dec d
        jr z,keyLineDown
keyAliases
        ld c,(hl)
        inc hl
        inc c
        dec c
        jr z,keyFind
        cp c
        jr nz,keyAliases
        ex de,hl
        jp (hl)
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; Each handler address is followed by its keys and a zero. A zero address ends the table.
keyTable
        dw keyLineUp
        db 11,"q","7",0
        dw keyPageDown
        db "8",9,5," ",0
        dw keyPageUp
        db "5",8,4,0
        dw keyStart
        db #C7,0
        dw keyEnd
        db #C8,0
        dw keyNext
        db 13,"0",0
        ifdef READER_WIDE
        dw screenExit
        else
        dw plugin.End
        endif
        db 7,"x",0
        dw keyCoding
        db "c",0
        dw keyOther
        db "V","h",0
        dw keyTab
        db #0E,0
        dw 0

keyNext
        call keyLinkEnter
        ret c
        ld a,plugin.ReasonNext
        ifdef READER_WIDE
        jp screenExitReason
        else
        jp plugin.Exit
        endif

keyLineDown
        call forgetPages
        call scrollKeyStep
        jp scrollDown
keyPageDown
        ld a,(screenEnd)
        or a
        ret nz
        ifdef READER_WIDE
        ld (bufferDirection),a  ;a slow read in the page move must leave the saved history intact
        endif
        call keepPage
        ld a,TextRows
        call forwardTop
        jp pageDown

forwardTop
        ld ix,TopCursor
        jr forwardCurrent
forwardBandFromTop
        ld ix,BandCursor
forwardCurrent
        ld hl,(topIndex)
        ld c,a
        ld a,(topSkip)
        add a,c
        jr forwardItems
; Advance from item HL's start by A rows, retaining an item whose descenders can still reach the top.
        ifdef READER_WIDE
forwardPosition
        ld ix,BandCursor
        endif
forwardItems
        push af
        push hl
        call positionHeight
        ld c,a
        pop hl
        pop af
        inc c
        dec c
        jr nz,forwardHeight
        xor a
        ret
forwardHeight
        sub c
        jr c,forwardHere
        cp GlyphsBelow
        jr c,forwardHere
        inc hl
        jr forwardItems
forwardHere
        add a,c
        ret

CursorItem      equ 0
CursorHeight    equ 2
CursorNext      equ 3
CursorState     equ CursorNext+StateSize
CursorSize      equ CursorState+StateSize
; Use the last full screen or the rolling cursor for this edge. Advancing to the next item
; can lay it out directly from the preceding item's saved successor.
positionHeight
        call slotNumber
        jr c,positionMeasure
        ifndef READER_WIDE
        jr z,positionMeasure
        endif
        ld h,high SlotHeights
        ld a,(hl)
        ret
positionMeasure
        add hl,de
        ld e,(ix+CursorItem)
        ld d,(ix+CursorItem+1)
        or a
        sbc hl,de
        add hl,de
        ld a,(ix+CursorHeight)
        ret z
        push ix
        push hl
        inc de
        ld a,d
        or e
        jr z,positionSeek       ;an uninitialized cursor has no successor
        sbc hl,de
        add hl,de
        jr nz,positionSeek
        ld (curIndex),hl
        push ix
        pop hl
        ld de,CursorNext
        add hl,de
        ld de,cur
        call copyState
        jr positionLay
positionSeek
        push ix
        call stateOf
        pop ix
positionLay
        ld de,CursorState
        call saveCursor
        xor a
        ld (drawItem),a
        call stepItem
        jr nc,positionMeasured
        xor a
positionMeasured
        pop hl
        pop ix
        ld (ix+CursorItem),l
        ld (ix+CursorItem+1),h
        ld (ix+CursorHeight),a
        ld de,CursorNext
        call saveCursor
        ld a,(ix+CursorHeight)
        ret

saveCursor
        push ix
        pop hl
        add hl,de
        ex de,hl
        ld hl,cur
        jp copyState

keyLineUp
        call forgetPages
        call scrollKeyStep
        jp scrollUp
keyPageUp
        ld hl,pageTrailCount
        ld a,(hl)
        or a
        jr z,pageBackSearch
        dec (hl)
        inc hl
        dec (hl)
        ld a,(hl)
        call pageTrailAt
        ld de,cur
        call copyPagePlace
        ld hl,(curIndex)
        ld a,(trailSkip)
        jr setPosition
pageBackSearch
        ld a,TextRows
        call backFromTop
        jr setPosition

; BC is scratched. A returns the skip from item HL; upRows minus GlyphsBelow is the missing distance if the start was reached.
backFromTop
        ld c,a
        ld a,(topSkip)
        sub c
        ld hl,(topIndex)
        jr c,backwardSearch
        cp GlyphsBelow
        jr nc,backwardNear
        ld c,a
        ld a,h
        or l
        ld a,c
        jr nz,backwardSearch
backwardNear
        ld c,a
        xor a
        ld (upRows),a
        ld a,c
        ret
backwardSearch
        neg
        add a,GlyphsBelow
        jp pageUpFrom

keyStart
        ld hl,0
        jr setTop
keyEnd
        ld a,(screenEnd)
        or a
        ret nz
        call forgetPages
        call layoutEnd
endPosition
        ld hl,(itemCount)
        ld a,TextRows+GlyphsBelow
        call pageUpFrom
        ld (lastIndex),hl
        ld (lastSkip),a
        jr setPosition
setTop
        call forgetPages
setPosition
        ld (topSkip),a
        ld (topIndex),hl
        jp drawScreen

; Page Up restores the position and parser state of the last Page Down.
; Resetting the count discards all entries. The write index can keep rotating.
forgetPages
        xor a
        ld (pageTrailCount),a
        ret

keepPage
        ld hl,(topIndex)
        call stateOf
        ld a,(topSkip)
        ld (trailSkip),a
        ld hl,pageTrailCount
        bit 4,(hl)              ;the ring is full at 16 saved pages
        jr nz,keepPageSlot
        inc (hl)
keepPageSlot
        inc hl
        ld a,(hl)
        inc (hl)
        call pageTrailAt
        ex de,hl
        ld hl,cur
copyPagePlace
        ld a,(mapped)
        push af
        ld a,PageTrailBank
        call mapPage
        call Ldi32+2*(32-StateSize-3)
        jr copyCheckRestore

pageTrailAt
        assert PageTrailMost == 16 && PagePlaceSize == 32 && (PageTrail & #1FF) == 0
        and PageTrailMost-1
        or low (PageTrail/PagePlaceSize)
        ld l,a
        ld h,high (PageTrail/PagePlaceSize)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; keyOther: the file to the plugin of the key A (Caps Shift+V the text viewer, H its dump).
keyOther
        ifdef READER_ATM
        push af
        call parkVideo
        pop af
        endif
        ifdef READER_GMX
        push af
        call screenLeave        ;a drive's call would show the Spectrum's screen by itself
        pop af
        endif
        ld l,a
        ld h,0
        ld a,plugin.ValLaunchKey
        call plugin.Put
        ifdef READER_TS
        jp c,screenExit
        ld a,plugin.ReasonKey
        jp screenExitReason
        else
        jp c,plugin.End
        ld a,plugin.ReasonKey
        jp plugin.Exit
        endif

; keyCoding switches the coding (UTF-8, cp866) and lays the text out again: the screen from its start.
keyCoding
formatKeyCoding
        ld a,(coding)
        xor 1
keyCodingSet
        call setCoding
        call showCoding
        ld hl,1
        ld (checkCount),hl      ;the checkpoints but the text's start dropped
        ld a,h
        dec a
        ld (lineOff+2),a        ;Line read again
        call clearLineMemo
        dec hl
        ld (upCacheTo),hl       ;none kept
        ld (prevNext),hl        ;none laid out ahead
        ld (lastIndex),hl       ;the last page's top not known
        dec hl
        ld (slotsTop),hl
        inc hl
        jp setTop

; upStateAt: HL the state kept for the item A (its low 5 bits) in UpStates, in the checkpoints' page (copyCheck).
upStateAt
        and 31
        ld l,a
        ld h,high (UpStates/16)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ret

; copyCheck copies a state from HL to DE with the checkpoints' page at #C000, the page before back after.
copyCheck
        ld a,(mapped)
        push af
        ld a,ChecksPage
        call mapPage
        call copyState
copyCheckRestore
        pop af
        jp mapPage

; copyState copies a state from HL to DE, HL and DE past it.
copyState
        ld bc,StateSize
        jp Ldi16

        ifdef READER_POLL_AFTER_ACTION
pollAfterAction
        call MousePoll
        jr waitPoll
        endif

; waitKey: A the next key (FnKey's, a mouse's click as the key it stands for), the mouse's pointer shown while waiting.
waitKey
        ifndef READER_WIDE
        ld a,7                  ;../common/wait-page.asm tells why
waitPageIn
        ld bc,plugin.BankIn     ;a CALL where waitPageFind sets it
        endif
        ei
        call MousePoll
        call MousePointer
        ifdef READER_HW_SCROLL
        ; Painting the next band may already have crossed the repeat's IRQ.
        ; Poll the input before waiting for another one.
        ld hl,(heldKey)
        ld a,h
        or l
        jr z,KeyHalt
        ld a,(holdWait)
        cp RepeatHeld
        jr nz,KeyHalt
        ld hl,holdAt
        ld a,(FrameLow)
        sub (hl)
        cp RepeatHeld
        jr nc,wakeKey
        endif
KeyHalt
        halt
wakeKey
        call MousePointer
waitPoll
        ld a,plugin.FnKey
        call plugin.Call
        ld e,a
        ifndef READER_WIDE
        ld hl,heldKey
        or (hl)
        ld hl,MouseHeld
        or (hl)
        jr z,waitKey            ;nothing pressed or held
        ld a,(plugin.PageNow)
waitPageOut
        ld bc,plugin.PageIn     ;a CALL too
        endif
        ld a,(heldKey)
        or a
        jr z,waitNew
        ld c,a
        ld a,e
        or a
        jr z,waitCheckKey
        cp c
        jr nz,waitChanged
waitCheckKey
        ld a,c
        call scrollKeyHeld
        jr nz,waitHeld
        jr waitReleased         ;discard a repeat already queued when the key was released
waitChanged
        push af
        call scrollReleased
        pop af
        jr waitGot
waitNew
        ld a,e
        or a
        jr nz,waitNewKey
        ifdef READER_WIDE
        ld a,(MouseHeld)
        or a
        jr z,waitKey
        endif
        ld a,#FA
        in a,(#DF)
        bit 1,a
        jr z,waitHeld
waitReleased
        call scrollReleased
        jr waitKey
waitNewKey
        push af
        ld a,(MouseHeld)
        or a
        call nz,scrollReleased
        pop af
waitGot
        call startKeyHold
        bit 7,a
        ret z
        cp plugin.KeyMouse+8
        ret nc                  ;Symbol Shift+Q, E
        cp plugin.KeyMouse|plugin.MouseLeft
        ld a,7                  ;the right button: back to QC
        ret c
        ; the left button: the text's left and right edges a page up and down, its upper and lower halves a line; the
        ; status line's name the next file, its coding the coding
        ld hl,(MousePlace)
        ld a,h
        ifdef READER_TS
        call tsMouseY
        endif
        cp TextRows
        jp nc,mouseStatus
        call keyLinkClick
        ifdef READER_WIDE
        jp c,waitKey
        else
        jr c,waitKey
        endif
        ld hl,(MousePlace)
        ld a,l
        cp MousePageLeft
        ld a,8
        jr c,mouseHeldSet
        ld a,l
        cp MousePageRight
        ld a,9
        jr nc,mouseHeldSet
        ld a,h
        ifdef READER_TS
        call tsMouseY
        endif
        cp TextRows/2
        ld a,10
        adc a,0
mouseHeldSet
        ld (MouseHeld),a
        jr startHold

waitHeld
        ld hl,holdAt
        ld a,(FrameLow)
        ld d,a
        sub (hl)
        inc hl
        cp (hl)
        jr nc,waitRepeat
        ifdef READER_ATM
        inc a
        cp (hl)                 ;Z: the last frame
        push af
        endif
        ifdef READER_TS
        call tsPrimePrevious
        endif
        call upAhead            ;an item laid out: back to waitPoll
        ifdef READER_ATM
        pop af
        ; The last frame polled: the copy's IRQ may come before a HALT, which would then wait a frame more.
        jr z,waitHeld
        endif
        jp waitKey
waitRepeat
        ld (hl),RepeatFrames
        dec hl
        ld (hl),d
        ld a,(heldKey)
        or a
        ret nz
        ld a,(MouseHeld)
        ret

; The synthesized arrow codes and their unshifted aliases share the same matrix keys.
startKeyHold
        push af
        call scrollKeyHeld
        pop bc
        ld a,b
        ret z
        ld (heldKey),a
startHold
        ld b,a
        ld a,(FrameLow)
        ld (holdAt),a
        ld a,HoldFrames
        ld (holdWait),a
        ld a,1
        ld (holdStep),a
        ld a,b
        ret

scrollKeyHeld
        ld bc,#FBFE
        ld d,1
        cp "q"
        jr z,scrollKeyPort
        sub "6"
        cp 2
        jr c,scrollKeyNumber
        add a,"6"-10            ;check the synthesized down and up codes, 10 and 11
        cp 2
        jr c,scrollKeyNumber
        xor a
        ret
scrollKeyNumber
        dec a
        and 8
        add a,8                 ;down: bit 4, up: bit 3
        ld d,a
        ld b,#EF
scrollKeyPort
        in a,(c)
        cpl
        and d
        ret

scrollReleased
        xor a
        ld (MouseHeld),a
        ld (heldKey),a
        ld hl,holdStep
        ld (hl),1
        ifdef READER_ATM
        call showPosition
        ld a,(videoOwned)
        or a
        ret nz
        jp screenMain           ;an idle read may have parked the wide display
        else
        jp showPosition
        endif

scrollKeyStep
        ifndef READER_WIDE
        ld a,1
        ld (parsedEnabled),a
        endif
        ld hl,(heldKey)
        ld a,l
        or h
        ld a,1
        ret z
        ld hl,holdStep
        ld a,(hl)
        cp HoldMost
        jr nc,scrollRepeatRate
        sla (hl)                ;double the step
        ifdef READER_HW_SCROLL
        bit 3,(hl)
        jr z,scrollStepReady
        ld (hl),HoldMost
scrollStepReady
        endif
        cp 1
        ret z                   ;the initial press still waits HoldFrames
scrollRepeatRate
        ld hl,holdWait
        ifdef READER_ATM
atmRepeatHeld equ $+1
        endif
        ld (hl),RepeatHeld
        ret

mouseStatus
        ld a,l
        ifdef READER_WIDE
        ; A host dot on a fractional field boundary is still in the preceding column.
        cp (CodingX*256+VideoStride-1)/VideoStride
        else
        cp CodingX
        endif
        ld a,13
        ret c
        ld a,l
        ifdef READER_WIDE
        cp (PositionX*256+VideoStride-1)/VideoStride
        else
        cp CodingX+CodingWidth
        endif
        ld a,"c"
        ret c
        jp waitKey

; stepItem lays the item curIndex out (drawn at itemY if drawItem is set), counts curIndex on and keeps a checkpoint
; each 16 items. A its height. CF: the text's end (itemCount set).
stepItem
        call itemLay
        jr c,stepEnd
        push af
        ld hl,(curIndex)
        inc hl
        ld (curIndex),hl
        ld a,l
        and 15
        jr nz,stepKept
        call itemCheck
        jr nz,stepKept
        ld hl,CheckMost
        sbc hl,de
        jr z,stepKept
        ex de,hl
        inc hl
        ld (checkCount),hl
        dec hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        assert StateSize == 16
        ld de,Checks
        add hl,de
        ex de,hl
        ld hl,cur
        call copyCheck
stepKept
        pop af
        or a
        ret
stepEnd
        ld hl,(curIndex)
        ld (itemCount),hl
        scf
        ret

; itemCheck: DE the checkpoints kept, HL the item HL's checkpoint less DE, the flags of that subtraction. Spoils B.
itemCheck
        ld b,4
itemCheckHalf
        srl h
        rr l
        djnz itemCheckHalf
        ld de,(checkCount)
        or a
        sbc hl,de
        ret

; stateOf: cur the state of the item HL (curIndex HL), from the checkpoint before it. CF: past the end (cur at the
; end, curIndex the items' count).
stateOf
        ld (wanted),hl
        ld de,(curIndex)
        or a
        sbc hl,de
        ret z                   ;cur is its state
        add hl,de
        call slotNumber
        jr c,stateFar
        ld a,l                  ;one of the screen's slots
        call slotState
        ld de,cur
        call copyState
        ld hl,(wanted)
        ld (curIndex),hl
        ret
stateFar
        ld hl,(wanted)          ;kept in the 16 states above (upCacheFrom..upCacheTo)
        ld de,(upCacheFrom)
        or a
        sbc hl,de
        ifdef READER_TS
        jr c,statePrevious
        else
        jr c,stateWalk
        endif
        add hl,de
        ld de,(upCacheTo)
        or a
        sbc hl,de
        jr nc,stateWalk
        add hl,de
        ifdef READER_TS
stateCached
        endif
        ld (curIndex),hl
        ld a,l
        call upStateAt
        ld de,cur
        jp copyCheck
        ifdef READER_TS
; The previous block shares the same 32 slots as the current block.
; Reading a state out of it must keep both blocks live across a step.
statePrevious
        ld bc,16
        add hl,bc
        jr nc,stateWalk
        ld bc,(prevNext)
        ld a,b
        cp d
        jr nz,stateWalk
        ld a,c
        cp e
        jr nz,stateWalk
        ld bc,-16
        add hl,bc
        add hl,de
        jr stateCached
        endif

stateWalk
        ld hl,(wanted)
        ld a,l
        and #F0
        ld l,a
        ld (upCacheFrom),hl     ;the wanted item's 16 kept as they are passed
        ld (upCacheTo),hl
        inc hl
        ld (prevNext),hl        ;none laid out ahead (their places taken maybe)
        ld hl,(wanted)
        call itemCheck
        add hl,de
        jr c,stateCheckSet
        ex de,hl
        dec hl
stateCheckSet
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        push hl                 ;(16 items a checkpoint, StateSize its bytes)
        ld de,Checks
        add hl,de
        ld de,cur
        call copyCheck
        pop hl
        ld (curIndex),hl
        xor a
        ld (drawItem),a
        ld (longSteps),a
        call stateSteps
        ; a long one: back to the normal speed (the place shown anew by the screen drawn)
        push af
        ld a,(longSteps)
        cp LongItems
        jr c,stateKept
stateNormal
        ifndef READER_WIDE
        ld hl,0
        ld a,plugin.ValTurbo
        call plugin.Put
        ld a,3
        call curtainAgain
        endif
stateKept
        pop af
        ret
stateSteps
        ld hl,(curIndex)
        ld de,(wanted)
        or a
        sbc hl,de
        ret nc
        add hl,de
        ld de,(upCacheFrom)
        or a
        sbc hl,de
        add hl,de
        jr c,stateStep
        call keepUpItem
        ret c
        ld hl,(curIndex)
        ld (upCacheTo),hl
        jr stateStepped
stateStep
stateStepMethod equ $+1
        call stepItem
        ret c
stateStepped
        ld a,(longSteps)
        inc a
        jr z,stateSteps         ;long already
        ld (longSteps),a
        cp LongItems
        jr z,stateTurbo
        cp WaitItems
        jr nz,stateSteps
        ld a,#FF
        ld (longSteps),a
        call showWait
        jr stateSteps
stateTurbo
        ifndef READER_WIDE
        call screenTurbo
        ld hl,1
        ld a,plugin.ValTurbo
        call plugin.Put
        endif
        jr stateSteps

; Draw from the first item whose ink can reach the viewport. The top may fall inside the item's descenders.
drawScreen
        call curtainDown
        xor a
        ld (bufferDirection),a
        ld hl,#FFFF
        ld (TopCursor+CursorItem),hl
        ld (BandCursor+CursorItem),hl
        ld hl,(topIndex)
        call stateOf
        ld a,(topSkip)
        neg
        ld (screenY),a
        ld hl,(topIndex)
        call slotNumber
        jr c,drawSlotsReset
        call slotsTrim
        jr drawSlotsKept
drawSlotsReset
        ld hl,(topIndex)
        ld (slotsTop),hl
        xor a
        ld (slotsLast),a
        ifndef READER_WIDE
        ld (pageOld),a
        endif
drawSlotsKept
linkViewport
        xor a
        ld b,TextRows
        call passRows
        ld a,1
        ld (drawItem),a
drawFrom
        ld a,(screenY)
        ld (itemY),a
        call drawOne
        jr c,drawAtEnd
        ld hl,screenY
        add a,(hl)
        ld (hl),a
        ifdef READER_TS
        ; The first kept item can end just above the viewport.
        cp 256-GlyphsBelow+1
        jr nc,drawFrom
        cp TextRows+GlyphsAbove
        else
        add a,ClipBias
        cp TextRows+GlyphsAbove+ClipBias
        endif
        jr c,drawFrom
        ifdef READER_WIDE
drawBeforeEnd
        endif
        ifdef READER_TS
        ; End retains descenders at the bottom, past the last item's advance.
        ld hl,(lastIndex)
        ld a,h
        or l
        jr z,drawNotLast
        ld de,(topIndex)
        or a
        sbc hl,de
        jr nz,drawNotLast
        ld a,(lastSkip)
        ld hl,topSkip
        cp (hl)
        jr z,drawEndKept
drawNotLast
        endif
        xor a
        jr drawDone
drawAtEnd
        ld a,(screenY)
        cp TextRows
        ifdef READER_WIDE
        ; The lookahead can find EOF below the viewport while drawing overhanging glyphs.
        jr z,drawEndKept
        jr nc,drawBeforeEnd
        else
        jr nc,drawEndKept
        endif
        ld hl,(topIndex)
        ld a,(topSkip)
        or h
        or l
        jp nz,pageEnd
drawEndKept
        ld a,1
drawDone
        ld (screenEnd),a
        ifndef READER_WIDE
        xor a
        ld (pageOld),a
        endif
        call passClear
drawShown
        call showPosition
        jp screenMain

; passRows starts drawing rows A through B (exclusive).
passRows
        ld (clearedTo),a
        ld c,a
        ld a,b
        ld (passEnd),a
        ld a,c
        jp setRegion

; passClear clears the pass's rows not cleared yet; clearTo the ones before the row A.
passClear
        ld a,(passEnd)
clearTo
        ifndef READER_TS
        assert TextRows+FontHeading1Height+HeadingRuleRows+GlyphsBelow < 256-ClipBias
        cp 256-ClipBias
        ret nc
        endif
        ld hl,passEnd
        cp (hl)
        jr c,clearToRow
        ld a,(hl)
clearToRow
        ld hl,clearedTo
        sub (hl)
        ret z
        ret c
        ld b,a
        ld a,(hl)
        add a,b
        ld (hl),a
        sub b
        jp clearRows

; Draw the current item at itemY. Keep the state and height when it lies in the sequential slot window.
drawOne
        ld hl,(curIndex)
        ld de,(slotsTop)
        or a
        sbc hl,de
        jr c,drawUncached
        ld a,h
        or a
        jr nz,drawUncached
        ld a,l
        cp SlotMost
        jr nc,drawUncached
        ld hl,slotsLast
        cp (hl)
        jr c,drawKeepSize
        ld (hl),a
drawKeepSize
        push af
        call slotState
        ex de,hl
        ld hl,cur
        call copyState
        call stepItem
        pop hl
        ld l,h
        ld h,high SlotHeights
        jr nc,drawKeepHeight
        ld (hl),0
        jr paintedEnd
drawKeepHeight
        ld (hl),a
; Cache the height by item number.
paintedItem
        ld hl,(curIndex)
        dec l
paintedAddress
        ex af,af'
        call positionRing
        ex af,af'
        ld (hl),a
        ret

drawUncached
        ld hl,(cur)
        push hl
        ld a,(cur+2)
        push af
        call stepItem
        call paintedHeight
        pop de                  ;D is the high file offset byte
        inc l
        pop bc                  ;BC is the low word of the file offset
        ld (hl),c
        inc l
        ld (hl),b
        inc l
        ld (hl),d
        ret

paintedHeight
        jr nc,paintedItem
; An end marker covers any remaining rows.
paintedEnd
        ld hl,(curIndex)
        ld a,#FF
        jr paintedAddress

; HL the index minus slotsTop. Carry outside the slot window, Z at its last slot.
slotNumber
        ld de,(slotsTop)
        or a
        sbc hl,de
        ret c
        ld a,h
        or a
        scf
        ret nz
        ld a,(slotsLast)
        cp l
        ret

; slotState: HL the state kept in the slot A. Spoils DE.
slotState
        call slotBytes
        ld de,SlotStates
        add hl,de
        ret
; slotBytes: HL the bytes of A slots' states.
slotBytes
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        assert StateSize == 16
        ret

        include "reader-scroll.asm"

; From the start of item HL, count A rows upwards including GlyphsBelow for ink above the top.
; Returns the item in HL and the top's row within it in A.

pageUpFrom
        ; Walk the measured slots first. If they run out, search from their start
        ; with just the rows that are still missing.
        ld (upRows),a
        push hl
        call slotNumber
        jr c,upSlotsMiss
        ld b,l
        inc b
        dec b
        jr z,upSlotsMiss
        pop de
        ld h,high SlotHeights
        ld a,(upRows)
upSlotsBack
        dec l
        dec de
        sub (hl)
        jr c,upSlotsStop
        jr z,upSlotsStop
        djnz upSlotsBack
        ld (upRows),a
        ex de,hl
        jr upChunks
upSlotsStop
        ex de,hl
        jp upStop
upSlotsMiss
        pop hl
upChunks
        ld (upFrom),hl

upChunk
        ld hl,(upFrom)
        ld a,h
        or l
        jr nz,upLayChunk
        ld a,(upRows)
        sub GlyphsBelow
        ld a,0
        ret nc                  ;the text's start
        ld a,(upRows)
        neg
        add a,GlyphsBelow
        ret
upLayChunk
        ld (upTo),hl
        dec hl
        ld a,l
        and #F0
        ld l,a
        ld (upFrom),hl
        ld de,(upCacheFrom)
        or a
        sbc hl,de
        jr nz,upLayAhead
        ld hl,(upTo)
        ld de,(upCacheTo)
        or a
        sbc hl,de
        jr c,upWalkCached
        jr z,upWalkCached
        jr upLayFrom
upLayAhead
        ld bc,16
        add hl,bc
        ld a,h
        or l
        jr nz,upLayFrom         ;not the 16 before the kept ones
        ld hl,(prevNext)
        sbc hl,de
        jr nz,upLayFrom         ;not all of them laid out ahead (upAhead)
        ifndef READER_TS
        ld (upCacheTo),de
        ld hl,(upFrom)
        ld (upCacheFrom),hl
        endif
        jr upWalkCached
upLayFrom
        ld hl,(upFrom)
upLayoutMethod equ $+1
        call stateOf
        xor a
        ld (drawItem),a
upCollect
        ld hl,(curIndex)
        ld de,(upTo)
        or a
        sbc hl,de
        jr nc,upWalk
        call keepUpItem
        jr nc,upCollect
        jr upWalk

; Save the item state and its height in parallel, indexed by the item's low nibble.
keepUpItem
        ld a,(curIndex)
        push af
        call upStateAt
        ex de,hl
        ld hl,cur
        call copyCheck
        call stepItem
        pop hl
        ret c
        ld c,a
        ld a,h
        and 31
        or low HeightBuf
        ld l,a
        ld h,high HeightBuf
        ld (hl),c
        ld a,c
        ret

upWalk
        ld hl,(upFrom)
        ld (upCacheFrom),hl
        inc hl
        ld (prevNext),hl        ;none laid out ahead (their places taken maybe)
        ld hl,(curIndex)
        ld (upCacheTo),hl
upWalkCached
        ld hl,(upTo)
upBack
        ld de,(upFrom)
        or a
        sbc hl,de
        add hl,de
        jp z,upChunk            ;these 16 fit: the ones before them
        dec hl
        push hl
        ld a,l
        and 31
        or low HeightBuf
        ld l,a
        ld h,high HeightBuf
        ld a,(upRows)
        sub (hl)
        pop hl
        jr c,upStop
        jr z,upStop
        ld (upRows),a
        jr upBack
upStop
        neg
        add a,GlyphsBelow
        push af
        xor a
        ld (upRows),a
        push hl
        call stateOf
        pop hl
        pop af
        ret

; setCoding: the text read as UTF-8 (A 0) or cp866 (A 1).
setCoding
formatCoding
        ld (coding),a
        ld hl,readUtf8
        or a
        jr z,codingSet
        ld hl,readPut
codingSet
        ld (codingJump),hl
        ret


; showWait shows "Loading..." in the place's field till the place is shown again (a long layout, a window read).
showWait
        ld a,#FF
        ld (shownPercent),a     ;the notice replaces the cached status field
        ifdef READER_ATM
        ld a,(videoOwned)       ;parked: the status buffer lies over the ZX screen, the read's notice is on it
        or a
        ret z
        endif
        ld hl,waitText
        ifdef READER_TS
        call printPosition
        jp tsWriteVisibleStatus
        else
        ifdef READER_GMX
        call printPosition
        jp gmxWriteShownStatus
        else
        ifdef READER_ATM
        call printPosition
        jp presentPosition
        else
        jp printPosition
        endif
        endif
        endif

; The position is the bytes above the screen as a percentage of the bytes outside it.
showPosition
        ld hl,shownPercent
        ld (hl),#FF
; During a scroll, keep the status pixels if the percentage has not changed.
showScrollPosition
        ld hl,(topIndex)
        call stateOf
positionStateReady
        ld hl,(topIndex)
        ld a,(topSkip)
        or h
        or l
        jr z,positionPercent    ;the start takes precedence if the whole file fits
        ld a,(screenEnd)
        or a
        ld a,100
        jr nz,positionPercent
        call positionBottom
        ld hl,(textLength)
        or a
        sbc hl,de
        push hl
        ld a,(textLength+2)
        sbc a,b
        push af                 ;bytes below the screen
        ld hl,(cur)
        ld a,(cur+2)
        ld c,a                  ;C:HL = bytes above the screen
        pop af
        pop de
        ex de,hl
        add hl,de
        adc a,c
        ld b,a
        ex de,hl                ;B:DE = bytes outside the screen
positionScale
        ld a,b
        or a
        jr z,positionScaled
        srl b
        rr d
        rr e
        srl c
        rr h
        rr l
        jr positionScale
positionScaled
        ld a,d
        or e
        ld a,99
        jr z,positionPercent
        push de
        ex de,hl
        ld hl,0
        xor a
        ; Multiply the top offset by 100 in C:HL, as 25 and two doublings.
        ld b,25
positionTimes
        add hl,de
        adc a,0
        djnz positionTimes
        add hl,hl
        rla
        add hl,hl
        rla
        ld c,a
        pop de
        ld b,#FF
positionDivide
        inc b
        or a
        sbc hl,de
        ld a,c
        sbc a,0
        ld c,a
        jr nc,positionDivide
        ld a,99
        cp b
        jr c,positionPercent
        ld a,b
positionPercent
        ld hl,shownPercent
        cp (hl)
        ret z
        ld (hl),a
        ld l,a
        ld h,0
        ld c,h
        ld de,(positionDigits)
        call decimal
        ld a,e
        sub low (positionText-1)
        jr z,positionPrint
        ld b,a
        ld a," "
positionPad
        ld (de),a
        dec de
        djnz positionPad
positionPrint
        ld hl,positionText
printPosition
        ld b,PositionField
        ld de,StatusRow<<8|PositionX
        jp print

; B:DE is the file offset of the item at the screen's bottom pixel.
; The ring holds each painted height and the offsets missing from the layout slots.
; The ring shares the fonts' page, which layout leaves mapped.
positionBottom
        ld hl,(topIndex)
        ld d,h
        ld e,l
        call positionRing
        ld a,(topSkip)
        add a,TextRows-1
positionBottomScan
        sub (hl)
        jr c,positionBottomFound
        inc de
        inc l
        inc l
        inc l
        inc l
        ifdef READER_WIDE
        jr nz,positionBottomScan
        inc h
        jr nz,positionBottomScan
        ld h,high PositionRing
        jr positionBottomScan
        else
        jp m,positionBottomScan
        set 7,l
        inc h
        res 2,h
        jr positionBottomScan
        endif
positionBottomFound
        push hl
        ex de,hl
        call slotNumber
        ld a,l
        pop hl
        inc l
        call nc,slotState
        ld e,(hl)
        inc hl                  ;the three-byte offset in a slot can cross a page
        ld d,(hl)
        inc hl
        ld b,(hl)
        ret

; Each of the first four scroll-buffer rows uses the first 32 bytes of a
; 256-byte block. Its upper 128 bytes hold 32 four-byte item records.
PositionRingPages equ 4
positionRing
        ifdef READER_WIDE
        ld a,l
        add a,a
        add a,a
        ld l,a
        ld h,high PositionRing
        jr nc,positionRingPage
        inc h
positionRingPage
        ret
        else
        ld a,l
        rlca
        rlca
        ld h,a
        and #7C
        or #80
        ld l,a
        ld a,h
        rlca
        and PositionRingPages-1
        or high ScrollBuffer
        ld h,a
        ret
        endif

; showCoding shows the coding in the status row: UTF (UTF-8) or DOS (cp866).
showCoding
formatCodingText
        ld a,(coding)
        ld hl,codingText
        or a
        jr z,codingShown
        ld hl,codingText+3
codingShown
        ld b,3
        ld de,StatusRow<<8|CodingX
        jp print

; Write C:HL's decimal digits from right to left, leaving DE before the first digit.
decimal
        ld a,c
        or h
        jr nz,decimalWide
        ld a,l
        ld l,h
        cp 10
        jr c,decimalPut
        ld c,a                  ;only eight dividend bits to shift
        ld b,8
        xor a
        call Div10Bits
        jr decimalPut
decimalWide
        call Div10
decimalPut
        add a,"0"
        ld (de),a
        dec de
        ld a,c
        or h
        or l
        jr nz,decimal
        ret

        include "../common/div10.asm"
waitText
        ds PositionField-LoadingLength," "
loadingText
        db "Loading..."
        assert $-loadingText == LoadingLength
        assert $-waitText == PositionField
codingText
        db "UTFDOS"

        include "reader-text.asm"
        include "reader-layout.asm"
        ifdef READER_WIDE
        ifdef READER_ATM
        include "screen-atm.asm"
        else
        ifdef READER_TS
        include "screen-ts.asm"
        else
        include "screen-gmx.asm"
        endif
        endif
        else
        include "screen-zx.asm"
        endif
; The format's code. The pages' is in the file past the start-up code: started on a page, it takes markdown's place
; here (pagesFormat).
        include "reader-table.asm"
; seekComment (both parsers): HL past "-->", NC; none in the line: HL at its end, C.
seekComment
        ld a,(hl)
        or a
        scf
        ret z
        inc hl
        cp "-"
        jr nz,seekComment
        cp (hl)
        jr nz,seekComment
        inc hl
        ld a,(hl)
        dec hl
        cp ">"
        jr nz,seekComment
        inc hl
        inc hl
        ret                     ;(NC)
FormatAt
        include "format-md.asm"
        ifndef READER_ATM
        splitLineCode
        endif
        if $ < FormatAt+2782
        ds FormatAt+2782-$            ;slot shared by the two parsers
        endif
FormatEnd

        ifndef READER_WIDE
; curtainAgain lowers the curtain again after the slow call A (screenRead's 2, screenTurbo's 3) lifted it.
curtainAgain
        ld hl,curtain
        cp (hl)
        ret nz
        ld (hl),0
; curtainDown shows the old screen from page 7 while drawScreen draws the new one in the main; screenMain then shows
; it whole. Drawn again before it was shown (drawAtEnd), the curtain stays.
curtainDown
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ld a,l
        cpl
        and plugin.MachineSecondScreen|plugin.MachineDirectPaging
        ret nz
        ld hl,curtain
        or (hl)
        ret nz
        inc (hl)
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,#4000
        ld de,#C000
        ld bc,6912
        call fillScreenBlock
        ld a,(mapped)
        call mapPage
        ld a,plugin.FnScreenSecond
        jp plugin.Call
; screenTurbo, screenRead: the curtain lifted before a slow call (its swap takes page 7's #C000), marked by the call
; to be lowered again after it (curtainAgain).
screenTurbo
        ld a,3
        db #21                  ;ld hl,nn: skips the ld a,2
screenRead
        ld a,2
        ld hl,curtain
        dec (hl)
        jr z,screenLift
        inc (hl)
        ret
screenLift
        ld (hl),a
        ld hl,pageOld
        res 1,(hl)              ;page 7 no longer the old page (pageEnd)
        ld a,(clearedTo)
        or a
        call nz,passClear       ;the rows not drawn yet blank, not the old page's (none drawn: the old page kept)
        jr screenShow
; screenMain shows the main screen at a frame's start (drawDone).
screenMain
        ld hl,curtain
        ld a,(hl)
        or a
        ret z
        ld (hl),0
screenShow
        ei
        halt
        ld a,plugin.FnScreenMain
        jp plugin.Call

        endif

; pageDown: the page from the item HL, its row A, drawn.
pageDown
        ld c,a
        ; at the last page's top or past it (once known): the last page at once, no page printed short first
        ld de,(lastIndex)
        ld a,d
        or e
        jr z,pageReady          ;none known (0: a last page from the text's start needs no Page Down)
        sbc hl,de
        add hl,de
        jr c,pageReady
        ld a,(lastSkip)
        jr nz,pageLastTop
        cp c
        jr nc,pageReady
pageLastTop
        ex de,hl
        ld c,a
pageReady
        ifndef READER_WIDE
        push bc
        push hl
        ld hl,(topIndex)
        call slotNumber
        jr c,pageNoSlots        ;the top outside the slots: no old page kept
        ld hl,(topIndex)
        ld (pageIndex),hl
        ld a,(topSkip)
        ld (pageSkip),a
        ld a,2
        ld (pageOld),a
pageNoSlots
        pop hl
        pop bc
        endif
        ld a,c
        jp setPosition
; pageEnd: the text ends above the screen's end at row E (screenY). After a Page Down drawn behind the curtain, its old
; page still in page 7 (pageOld), the last page is its rows from E on and the new rows above E below them: its top the
; old one E rows down (endPosition's), no layout up, no second print. Else endPosition.
pageEnd
        ifdef READER_WIDE
        jp endPosition
        else
        ld a,(curtain)
        add a,a
        ld hl,pageOld
        and (hl)
        ld (hl),0
        jp z,endPosition
        ld a,(screenY)
        or a
        jp z,endPosition        ;(moveDown takes 1 row at least)
        ld c,a
        ld a,(pageSkip)
        add a,c
        jp c,endPosition
        ld hl,(pageIndex)       ;the old page's top item (pageReady)
        ld ix,TopCursor
        call forwardItems
        ld (lastIndex),hl
        ld (lastSkip),a
        ld (topSkip),a
        ld (topIndex),hl
        ld a,(screenY)
        ld c,ClipBias+TextRows
        add a,ClipBias
        ld b,a
        sub ClipBias
        call moveDown           ;the new rows to the screen's end
        ld a,plugin.FnPage7
        call plugin.Call
        ld a,(screenY)
        ld b,a
        ld a,TextRows
        sub b
        ld b,a
        ld c,a                  ;the old rows from E on to the rows above
pageEndRow
        push bc
        ld a,TextRows
        sub b
        call zxAddress
        ld a,h
        xor #C0^#40
        ld h,a
        push hl
        ld a,c
        sub b
        call zxAddress
        ex de,hl
        pop hl
        call Ldi32
        pop bc
        djnz pageEndRow
        ld a,(mapped)
        call mapPage
        ld a,(passEnd)
        ld (clearedTo),a        ;the pass done (screenLift's passClear)
        ld a,1
        ld (screenEnd),a
        jp drawShown
        endif
        ifdef READER_ATM
SlotsAbove      equ 13
        else
SlotsAbove      equ 16
        endif
        assert SlotsAbove+1+(TextRows+GlyphsAbove+GlyphsBelow+ItemMinHeight-1)/ItemMinHeight < SlotMost

; Leave room to extend the slots while drawing and retain measured items above the viewport.
; HL is the current top's slot number, DE the old slotsTop.
slotsTrim
        ld a,l
        cp SlotMost/2
        ret c
        sub SlotsAbove
        ld l,a
        push hl
        add hl,de
        ld (slotsTop),hl
        pop hl
        ld a,(slotsLast)
        sub l
        ld (slotsLast),a
        inc a
        push af
        ld c,a
        ld a,l
        ld b,0
        ld h,high SlotHeights
        ld d,h
        ld e,b
        ldir
        call slotState
        pop af
        push hl
        call slotBytes
        ld b,h
        ld c,l
        pop hl
        ld de,SlotStates
        ifdef READER_WIDE
        jp copyBytes
        else
        ldir
        ret
        endif

; upAhead lays out an item of the 16 before the kept ones (upCacheFrom's) while a held scroll up waits for its next
; step, into the other half of UpStates and HeightBuf: the walk up into them takes them as kept (upLayChunk), no step
; lays out 16 items from their checkpoint. prevNext the next one to lay out; upCacheFrom when all are.
upAhead
        call scrollingUp
        ret nz
        ld a,(upCacheFrom)
        ld hl,prevNext
        sub (hl)
        ifdef READER_TS
        jp z,tsAdvancePrevious
        else
        ret z                   ;all of them
        endif
        cp 16
        jr c,aheadNext
        ld hl,(upCacheFrom)
        ld de,-16
        add hl,de
        ex de,hl                ;DE: the first of them
        ld hl,(checkCount)
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        sbc hl,de
        ret c
        ret z                   ;their checkpoint not kept (none before the text's start)
        ld (prevNext),de
        ld hl,Checks
        add hl,de               ;(StateSize 16: the first item's number its checkpoint's offset)
        jr aheadLoad
aheadNext
        ld a,(hl)
        call upStateAt
aheadLoad
        ld de,cur
        call copyCheck
        ld hl,(prevNext)
        ld (curIndex),hl
        inc hl
        ld (prevNext),hl
        xor a
        ld (drawItem),a
        call keepUpItem
        ret c
        ld a,(prevNext)
        call upStateAt
        ex de,hl
        ld hl,cur
        call copyCheck          ;the next one's state
        pop hl
        ifdef READER_ATM
        pop hl                  ;waitHeld's flags
        endif
        jp waitPoll             ;the key and the time again, no frame waited

        define QREADER_SIGNS
        include "../common/utf8-signs.asm"
        undefine QREADER_SIGNS
        ifdef READER_WIDE
        define CELL_MOUSE
        else
        define MOUSE_SPLIT_ZX
        endif
        define MOUSE_WORK_FIELDS
        include "../common/view-mouse.asm"
        ifdef READER_WIDE
        ifdef READER_TS
        define MOUSE_PACKED_PIXELS
        endif
        ifdef READER_ATM
        define MOUSE_INTERLEAVED
        define MOUSE_RASTER_READY MouseRasterReady
        endif
        include "../common/view-pointer-wide.asm"
RefreshWideTables
        call makeShifts
        call mapChecks
        ld hl,ReaderPointerAt
        ld de,ShiftRight
        call ReaderDecoderAt
        jp restorePage
mapChecks
        ld l,ChecksPage
        ld a,plugin.FnPage
        jp plugin.Call
        endif
        ifdef READER_WIDE
        undefine CELL_MOUSE
        endif

coding          db 0            ;0 UTF-8, 1 cp866 (DOS)
plainText       db 0            ;the format's: a plain text (lines as paragraphs), not markdown
mapped          db 0            ;the page at #C000: 0 the file's window, 1 the fonts
window          dw 0            ;the first 256-byte block of the file's 16K in page 0
        ifdef READER_NARROW
        include "fonts-gmx.asm"
        else
        include "fonts-256.asm"
        endif

; Use the checkpoint walk to measure whole chunks as it lays them out.
layoutEnd
        ld hl,(lastIndex)
        ld a,h
        or l
        ret nz                 ;the previous End kept its heights
        ld a,low TailStage
        ld (tailWrite),a
        ld hl,(checkCount)
        dec hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld (tailFrom),hl
        ld (tailEnd),hl
        ld hl,stepTail
        ld (stateStepMethod),hl
        ld hl,#FFFF
        call stateOf
        ld hl,stepItem
        ld (stateStepMethod),hl
        ld hl,tailChunk
        ld (upLayoutMethod),hl
        ld a,(coding)
        ld (tailCoding),a
        ret

; End collects one chunk's heights at a time before copying them to the checkpoint bank.
stepTail
        call stepItem
        ret c
tailWrite equ $+1
        ld hl,TailStage
        ld (hl),a
        inc l
        ld (tailWrite),hl
        ret nz
        ld hl,(curIndex)
        ld (tailEnd),hl
        dec hl
        ld a,l
        and #F0
        ifdef READER_WIDE
        or low TailHeights
        ld e,a
        ld d,high TailHeights
        else
        ld e,a
        ld a,h
        rrca
        ld a,(high TailHeights)/2
        rla
        ld d,a
        endif
        ld hl,TailStage
        ld (tailWrite),hl
        jp copyCheck

        macro useTailChunk
; Use an already measured chunk if all the requested heights are still in the ring.
tailChunk
        push hl
        ld a,(coding)
tailCoding equ $+1
        cp 0
        jr nz,tailMiss
        ex de,hl
tailFrom equ $+1
        ld hl,0
        scf
        sbc hl,de
        jr nc,tailMiss          ;DE is before the first cached chunk
tailEnd equ $+1
        ld hl,0
        sbc hl,de               ;the distance less one, using carry from the first check
        jr c,tailMiss
        ld a,h
        ifdef READER_WIDE
        or a
        jr nz,tailMiss
        bit 7,l
        jr nz,tailMiss
        ld a,e
        or low TailHeights
        ld l,a
        ld h,high TailHeights
        else
        cp high TailItems
        jr nc,tailMiss
        ld l,e
        ld a,d
        rrca
        ld a,(high TailHeights)/2
        rla
        ld h,a
        endif
        ld a,e
        and 31
        or low HeightBuf
        ld e,a
        ld d,high HeightBuf
        call copyCheck
        ld hl,#FFFF
        ld (upCacheFrom),hl
        ld (prevNext),hl       ;HeightBuf no longer pairs with the cached states
        pop hl
        pop hl                 ;leave upLayFrom after its ordinary layout
        jp upWalkCached
tailMiss
        pop hl
        jp stateOf
        endm

        useTailChunk
        ifndef READER_WIDE
; Copy a multiple of 32 bytes. The fill entry starts one byte into a 32-byte block.
; Both entries share the loop with the curtain after the startup area has become buffers.
fillScreenBlocks
        call Ldi31
        ret po
fillScreenBlock
        call Ldi32
        jp pe,fillScreenBlock
        ret
        endif

        include "reader-table-measure.asm"
        ifndef READER_WIDE
        WrapDistributeCode
TableDistributionEnd
        endif

; The buffers take this setup code's place after opening the file.
        ifdef READER_TS
LinkBank equ TsRaster+1
        else
LinkBank equ PagesNeeded
        endif
        include "link-input.asm"
startupOnly
        ifdef READER_WIDE
readerSetup
        xor a
        call mapPage
        prepareReader
        readerPointer
        call MouseInit
        call screenSetup
        call makePosition
        call showCoding
        jp startScreen
        endif
        ifdef READER_WIDE
clearWideFields
        ld hl,Scratch
        ld bc,ScratchSize
        xor a
        call fillBytes
        ld hl,widePageFields
        ifdef READER_TS
        ld bc,Advances-widePageFields ;all the fields up to the fonts' advances
        xor a
        jp fillBytes
        else
        call clearFields
        ld hl,wideHoldFields
        call clearFields
        ld hl,wideGlyphFields
        ifdef READER_NARROW
        call clearFields
        ld hl,TableFrameImage
        ld de,TableFrameAt
        ld bc,TableFrameEnd-TableFrameAt
        ldir
        ret
        endif
; The shorter parts take a few bytes of the row and slot tables too, both made later.
clearFields
        ld bc,WidePageFieldsSize
        assert WideHoldFieldsSize <= WidePageFieldsSize && WideGlyphFieldsSize <= WidePageFieldsSize
        xor a
        jp fillBytes
        endif

        wideScreenSetup
        include "../common/file-name.asm"
WideSetupEnd
        assert WideSetupEnd <= widePageFields
        endif

        ifdef READER_NARROW
; The name buffer is still free when clearWideFields copies the row's closing code.
TableFrameImage
        disp TableFrameAt
        tableFrameFinish
TableFrameEnd
        ent
        assert TableFrameEnd <= TailStage
        endif
; Prepare the fixed suffix of the right-aligned position field, leaving the percentage's units address.
makePosition
        ld de,positionText+PositionField-1
        ld hl,(textLength)
        ld a,(textLength+2)
        ld c,a
        call decimal
        ld hl,ofTextEnd-1
        ld bc,ofTextEnd-ofText
        lddr
        ld (positionDigits),de
        ret

ofText
        db "% of "
ofTextEnd

        ifdef READER_NARROW
; The pointer plane is reusable only when every displaced glyph has zero rows.
fontEmptyGlyphs
        push hl
        push bc
        ld a,d
        and #FC
        or 3
        ld h,a
        ld l,e
        ld b,c
fontGlyphRows
        ld a,(hl)
        inc hl
        and #0F
        jr nz,fontGlyphRowsDone
        djnz fontGlyphRows
fontGlyphRowsDone
        pop bc
        pop hl
        ret
        endif

; detectCoding: the text read as UTF-8 unless the first window's bytes are wrong UTF-8 (cp866 then, as it is).
detectCoding
        call firstWindowSize
        ret z
        ld a,b
        add a,#C0
        ld b,a                  ;PageUtf8 takes the end address, zero for a full window
        ld hl,#C000
        call PageUtf8
        ret nc
        ld a,1                  ;cp866 (a page: Windows-1251)
        jp setCoding

; An explicit launch uses a key, or command mode in a host where .qp uses the same launch key as Enter.
checkMemoryLaunch
        ld a,plugin.ValLaunchKey
        call plugin.Get
        jp c,notMine
        ld a,h
        or a
        jp nz,notMine            ;an automatic text launch
        or l
        jr nz,showNoMemory
        ld hl,block
        push hl
        ld a,plugin.ValPanels
        call plugin.Get
        pop hl
        jp c,notMine
        assert plugin.PanelsSize <= plugin.BlockSize
        assert plugin.PanelsMode == 0 && plugin.PanelModeCommand == 2
        bit 1,(hl)
        jp z,notMine
showNoMemory
        ld hl,noMemoryText
        ifdef READER_WIDE
        jp showFontError
        else
        jp windowTextError
        endif
noMemoryText
        db "Not enough memory","."+#80

; Select Markdown, HTML or plain text after the first window has been checked.
formatCheck
        ld hl,(block+plugin.BlockExtension)
        set 5,l
        set 5,h
        ld de,"t"*256+"h"
        or a
        sbc hl,de
        ld a,(block+plugin.BlockExtension+2)
        jr nz,formatText
        or #20
        cp "m"
        jr nz,formatPlain
        jp pagesFormat
formatText
        add hl,de
        ld de,"d"*256+"m"
        or a
        sbc hl,de
        jr nz,formatPlain
        cp " "
        ret z
formatPlain
        ld a,1
        ld (plainText),a
        ret

; CF if the first window contains a zero, as binary files do.
formatZero
        call firstWindowSize
        ret z                   ;an empty file (NC)
        ld hl,#C000
        xor a
        cpir
        ret nz
        scf
        ret

; BC: the file's length up to the first 16K. Z for an empty file, carry clear.
firstWindowSize
        ld a,(textLength+2)
        or a
        jr nz,firstWindowFull
        ld bc,(textLength)
        ld a,b
        cp #40
        jr nc,firstWindowFull
        or c
        ret
firstWindowFull
        ld bc,#4000
        or 1
        ret

; pagesFormat: the pages' format in markdown's place, its hooks in the core.
pagesFormat
        ifdef READER_WIDE
        ld de,FormatAt
        call mapChecks
        ld hl,ReaderPagesAt
        call ReaderDecoderAt
        call restorePage
        else
        ld hl,PagesImage
        ld de,FormatAt
        call unpackPageParser
        endif
        ld a,PageLow
        ld (formatLow),a
        ld hl,pageHooks
        ld a,PageHooks
pagesHook
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld bc,3
        ldir
        dec a
        jr nz,pagesHook
        ret

        include "unpack-parser.asm"
        ReaderUnpacker

; The hooks: each address and the three bytes put there.
        macro pageHook place,target
        dw place
        jp target
        endm
pageHooks
        pageHook formatClassLine,pageClassify
        ifdef READER_WIDE
        pageHook linkLineAction,pageClassify
        else
        pageHook linkHooksImage+linkLineAction-linkHooksAt,pageClassify
        endif
        pageHook formatTableColumns,pageTableColumns
        pageHook formatControl,pageControl
        pageHook formatFull,readEnd     ;a full Line: the rest is the next line's (the 0 in Line's spare bytes)
        pageHook formatSign,pageSign
        pageHook formatSignFound,pageSignFound
        pageHook formatKeyCoding,pageKeyCoding
        pageHook formatCoding,pageCoding
        pageHook formatCodingText,pageCodingText
PageHooks       equ ($-pageHooks)/5
        assert readCr-formatControl >= 3 && readInputCarry-formatFull >= 3 && signSearch-formatSign >= 3

        ifdef READER_NARROW
ReaderAssetSize equ FontHeadingsEnd-FontPage+LinkPayloadSize
        else
ReaderAssetSize equ FontHeadingsEnd-FontPage+LinkPayloadSize+LinkFallbackSize
        endif

; The font page and its advances are loaded once, before Line is used.

prepareFonts
        ld a,plugin.FnLoadAsset
        ld hl,fontAssetName
        ld de,1<<8
        ld bc,ReaderAssetSize
        call plugin.Call
        jr c,fontLoadFailed
        ld de,ReaderAssetSize
        or a
        sbc hl,de
        jr nz,fontBadFile
        call mapFonts
FontAssetLoaded
        call copyLinkBank
FontLayout
        ld hl,CodeLayoutImage
        ifdef READER_WIDE
        ifdef READER_NARROW
        ; The font chunks have scattered destinations. Stage them in the screen slots,
        ; which are still free after the initial parser has been installed.
        ld de,NameText
        call unpackPageParser
        ld hl,NameText
        else
        ld de,FontCodeLayout
        call unpackPageParser
        endif
        endif
        ifndef READER_TS
        ld de,FontCodeLayout
        ld bc,FontTableLayoutEnd-FontCodeLayout
        ldir
        endif
        ifdef READER_NARROW
        ld ix,TableFontChunks
        ld de,FontText
fontTableChunk
        push de
        ld c,(ix)               ;BC was cleared by the previous LDIR
        inc ix
        call fontEmptyGlyphs
        jp nz,fontBadFile
        ldir
        pop de
        ld a,e
        xor #B0
        ld e,a
        jr nz,fontTableChunk
        inc d
        bit 0,d
        jr nz,fontTableChunk
        inc d                   ;past the planes 2 and 3
        inc d
        ld a,d
        cp high FontHeading2+4
        jr nz,fontTableChunk
        else
        ifndef READER_TS
        ld hl,TableExtraImage
        ld de,TableExtraAt
        ld bc,TableExtraEnd-TableExtraAt
        ldir
        endif
        endif
FontPageReady
        ifdef READER_ATM
        ld hl,positionTransferSource
        ld de,presentPosition
        ld bc,SplitLineEnd-presentPosition
        ldir
        endif
        ifndef READER_WIDE
        call installMouse       ;the pointer's shape may now take the font layout image's place
; The font page's metrics in the form drawGlyph takes, the advances in their pages. In the file: the advance with the
; kern in bits 5..7, the shift with the row count below it. In the page: the width less one (the kern in it) with the
; shift below, the row count with the kern in bits 5..6.
        ld hl,FontPage+#200
        ld de,Advances
        ld c,AdvanceCount
makeFace
        push bc
makeGlyph
        ld a,(hl)
        and #1F
        ld (de),a
        ld c,a
        xor (hl)
        ld b,a                  ;the kern in its place
        rlca
        rlca
        rlca
        add a,c
        dec a
        ld c,a                  ;the width less one
        inc h
        ld a,(hl)
        and #0F
        or b
        ld b,a
        ld a,(hl)
        ld (hl),b
        dec h
        and #F0
        or c
        rrca
        rrca
        rrca
        rrca
        ld (hl),a
        inc e
        inc l
        jr nz,makeGlyph
        ld e," "                ;a character below the space (a cell's bar) moves the pen as a space
        ld a,(de)
makeLow
        dec e
        ld (de),a
        jr nz,makeLow
        inc d
        ld a,h
        add a,4
        ld h,a
        pop bc
        dec c
        jr nz,makeFace
        ret
        else
makeAdvances
        ld hl,FontPage+#200
        ld de,Advances
        ld c,4
        call makeAdvanceFaces
        ld h,high FontHeading2+#02
        inc c
makeAdvanceFaces
makeAdvanceFace
        ld a,(hl)
        and #1F
        ld (de),a
        inc e
        inc l
        jr nz,makeAdvanceFace
        inc d
        ld a,h
        add a,4
        ld h,a
        dec c
        jr nz,makeAdvanceFace
        ret
        endif

fontLoadFailed
fontBadFile
        ld hl,fontErrorText
showFontError
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
        ifdef READER_NARROW
fontErrorText db "Can't load QREAD640.FN","T"+#80
        else
fontErrorText db "Can't load QREAD256.FN","T"+#80
        endif
        include "link-load.asm"

        ifdef READER_WIDE
        ifndef READER_ATM
        define UTF8_ASCII_UNROLL 8
        endif
        else
        define UTF8_ASCII_UNROLL 2
        endif
        include "../common/utf8-check.asm"
        ifndef READER_ATM
        undefine UTF8_ASCII_UNROLL
        endif
        ifndef READER_WIDE
        include "screen-init-zx.asm"
        include "../common/file-name.asm"
        endif
StartupEnd
        ifndef READER_WIDE
installMouse
        ld a,plugin.ValScreens  ;0: #7FFD alone does not page here
        call plugin.Get
        ld a,h
        or l
        jr z,waitPageFound
        ld a,plugin.ValPages
        call plugin.Get
        ld a,3                  ;a 128K has no more
        cp l
        jr nc,waitPageFound
        ld a,opCall
        ld (waitPageIn),a
        ld (waitPageOut),a
waitPageFound
        ld hl,MouseDrawImage
        ld de,MouseDrawAt
        ld bc,MouseDrawEnd-MouseDrawAt
        ldir
        ld de,MouseRestoreAt
        ld bc,MouseRestoreEnd-MouseRestoreAt
        ldir
        ld hl,MouseShapeImage
        ld de,TableFrameAt
        ld bc,MouseShapeEnd-TableFrameAt
        ldir
        ret
        assert StartupEnd <= TableMemo+3 ;the reader initializes TableMemo before screenSetup
; The pointer uses gaps around the initialized ZX scanline address tables.
MouseDrawAt     equ RowLow+ClipBias+192
MouseRestoreAt  equ RowHigh+ClipBias+192
MouseShapeImage
        disp TableFrameAt
        MouseZxShape
MouseShapeEnd
        ent
        assert $ <= TableFrameAt || MouseShapeEnd <= MouseShapeImage
        assert MouseShapeEnd <= TailStage
MouseDrawImage
        disp MouseDrawAt
        MouseZxDraw
MouseDrawEnd
        ent
        assert MouseDrawEnd <= RowHigh+ClipBias
        disp MouseRestoreAt
        MouseZxRestore
MouseRestoreEnd
        ent
        assert MouseRestoreEnd <= SlotHeights
        undefine MOUSE_SPLIT_ZX
        endif
        macro packFontLayout
FontLayoutRawEnd
        lua allpass
        local first = sj.get_label("rd.CodeLayoutImage")
        local size = sj.get_label("rd.FontLayoutPacked")
        if sj.pass == 3 then
            pack_reader_parser(first, sj.get_label("rd.FontLayoutRawEnd"))
            sj.parse_line(" assert $ <= rd.CodeLayoutImage+rd.FontLayoutPacked")
            sj.parse_line(" ds rd.CodeLayoutImage+rd.FontLayoutPacked-$")
        else
            sj.parse_line(" org " .. (first + size))
        end
        endlua
        endm
        include "reader-table-cache.asm"
FontCodeLayout  equ FontHeadingsEnd
CodeLayoutImage
        disp FontCodeLayout
        ifdef READER_WIDE
        CodeLayout
        endif
FontCodeLayoutEnd
        include "reader-table-wrap.asm"
        ifdef READER_WIDE
        TableSides
        endif
        ifdef READER_NARROW
        WrapUseCacheCode
        endif
        ifndef READER_WIDE
        WrapWordMaxCode
        WrapCellStyleCode
        endif
FontTableLayoutEnd
        ent
        ifdef READER_NARROW
        assert FontTableLayoutEnd <= PositionRing

        macro TableFontChunk routine,image,start,ending,at,length
image
        disp at
start
        routine
ending
        ent
        assert ending-start <= length
        endm

        ; Zero-row glyphs have no bitmap. Their two pointer planes hold complete routines.
        ; The renderer still gets the original advance and row count from planes 2 and 3.
        ; A face has four such places, filled in this order: #00, #B0, #100 and #1B0 of its planes.
        macro WrapStylesAndWidthsCode
        WrapCellStyleCode
        WrapWidthsDoneCode
        endm
        macro WrapMeasureExtraCode
        WrapWordMaxCode
        WrapRoundedCode
        endm
        macro WrapPackAndShareCode
        WrapPackWidthCode
        WrapShareCapCode
        endm
        macro WrapArraysCode
        db 0                    ;the allocation's arrays and growth flag
        endm
        TableFontChunk WrapRememberCode,WrapRememberImage,WrapRememberStart,WrapRememberEnd,FontText+#00,#21
        TableFontChunk WrapCellStartCode,WrapCellStartImage,WrapCellStartStart,WrapCellStartEnd,FontText+#B0,#29
        TableFontChunk WrapCellGeometryCode,WrapCellGeometryImage,WrapCellGeometryStart,WrapCellGeometryEnd,FontText+#100,#21
        TableFontChunk WrapWidthOfCellCode,WrapWidthOfCellImage,WrapWidthOfCellStart,WrapWidthOfCellEnd,FontText+#1B0,#29
        TableFontChunk MeasureWrappedTableCode,MeasureWrappedTableImage,MeasureWrappedTableStart,MeasureWrappedTableEnd,FontBold+#00,#21
        TableFontChunk WrapAdvanceCode,WrapAdvanceImage,WrapAdvanceStart,WrapAdvanceEnd,FontBold+#B0,#29
        TableFontChunk WrapCountCellsCode,WrapCountCellsImage,WrapCountCellsStart,WrapCountCellsEnd,FontBold+#100,#21
        TableFontChunk WrapMeasureInitCode,WrapMeasureInitImage,WrapMeasureInitStart,WrapMeasureInitEnd,FontBold+#1B0,#29
        TableFontChunk WrapMeasureNextCode,WrapMeasureNextImage,WrapMeasureNextStart,WrapMeasureNextEnd,FontItalic+#00,#21
        TableFontChunk WrapMeasureRowCode,WrapMeasureRowImage,WrapMeasureRowStart,WrapMeasureRowEnd,FontItalic+#B0,#29
        TableFontChunk WrapMeasureWidthCode,WrapMeasureWidthImage,WrapMeasureWidthStart,WrapMeasureWidthEnd,FontItalic+#100,#21
        TableFontChunk WrapMeasureWordCode,WrapMeasureWordImage,WrapMeasureWordStart,WrapMeasureWordEnd,FontItalic+#1B0,#29
        TableFontChunk WrapAllocateCode,WrapAllocateImage,WrapAllocateStart,WrapAllocateEnd,FontCode+#00,#21
        TableFontChunk WrapSumCode,WrapSumImage,WrapSumStart,WrapSumEnd,FontCode+#B0,#29
        TableFontChunk WrapBudgetCode,WrapBudgetImage,WrapBudgetStart,WrapBudgetEnd,FontCode+#100,#21
        TableFontChunk WrapMinimumCode,WrapMinimumImage,WrapMinimumStart,WrapMinimumEnd,FontCode+#1B0,#29
        TableFontChunk WrapContinuesCode,WrapContinuesImage,WrapContinuesStart,WrapContinuesEnd,FontHeading1+#00,#21
        TableFontChunk WrapSaveWidthsCode,WrapSaveWidthsImage,WrapSaveWidthsStart,WrapSaveWidthsEnd,FontHeading1+#B0,#29
        TableFontChunk WrapPackAndShareCode,WrapPackAndShareImage,WrapPackAndShareStart,WrapPackAndShareEnd,FontHeading1+#100,#21
        TableFontChunk WrapCacheMatchCode,WrapCacheMatchImage,WrapCacheMatchStart,WrapCacheMatchEnd,FontHeading1+#1B0,#29
        TableFontChunk WrapArraysCode,WrapArraysImage,WrapArraysStart,WrapArraysEnd,FontHeading2+#00,#21
        TableFontChunk WrapMeasureExtraCode,WrapMeasureExtraImage,WrapMeasureExtraStart,WrapMeasureExtraEnd,FontHeading2+#B0,#29
        TableFontChunk WrapStylesAndWidthsCode,WrapStylesAndWidthsImage,WrapStylesAndWidthsStart,WrapStylesAndWidthsEnd,FontHeading2+#100,#21
        TableFontChunk WrapDistributeCode,WrapDistributeImage,WrapDistributeStart,WrapDistributeEnd,FontHeading2+#1B0,#29

FontLayoutPacked equ 1048
        packFontLayout
        assert CodeLayoutImage+FontLayoutPacked <= NameText
        assert NameText+FontLayoutRawEnd-CodeLayoutImage <= WorkEnd

; The chunks' lengths. TableFontPlace follows the loader's places.
TableFontSource = CodeLayoutImage+FontTableLayoutEnd-FontCodeLayout
TableFontPlace  = FontText
        macro TableFontEntry image,start,ending
        assert image == TableFontSource && start == TableFontPlace
        db ending-start
TableFontSource = TableFontSource+ending-start
TableFontPlace  = TableFontPlace+#B0
        if low TableFontPlace == #60
TableFontPlace  = TableFontPlace-#60
        if (high TableFontPlace & 1) == 0
TableFontPlace  = TableFontPlace+#200
        endif
        endif
        endm
TableFontChunks
        TableFontEntry WrapRememberImage,WrapRememberStart,WrapRememberEnd
        TableFontEntry WrapCellStartImage,WrapCellStartStart,WrapCellStartEnd
        TableFontEntry WrapCellGeometryImage,WrapCellGeometryStart,WrapCellGeometryEnd
        TableFontEntry WrapWidthOfCellImage,WrapWidthOfCellStart,WrapWidthOfCellEnd
        TableFontEntry MeasureWrappedTableImage,MeasureWrappedTableStart,MeasureWrappedTableEnd
        TableFontEntry WrapAdvanceImage,WrapAdvanceStart,WrapAdvanceEnd
        TableFontEntry WrapCountCellsImage,WrapCountCellsStart,WrapCountCellsEnd
        TableFontEntry WrapMeasureInitImage,WrapMeasureInitStart,WrapMeasureInitEnd
        TableFontEntry WrapMeasureNextImage,WrapMeasureNextStart,WrapMeasureNextEnd
        TableFontEntry WrapMeasureRowImage,WrapMeasureRowStart,WrapMeasureRowEnd
        TableFontEntry WrapMeasureWidthImage,WrapMeasureWidthStart,WrapMeasureWidthEnd
        TableFontEntry WrapMeasureWordImage,WrapMeasureWordStart,WrapMeasureWordEnd
        TableFontEntry WrapAllocateImage,WrapAllocateStart,WrapAllocateEnd
        TableFontEntry WrapSumImage,WrapSumStart,WrapSumEnd
        TableFontEntry WrapBudgetImage,WrapBudgetStart,WrapBudgetEnd
        TableFontEntry WrapMinimumImage,WrapMinimumStart,WrapMinimumEnd
        TableFontEntry WrapContinuesImage,WrapContinuesStart,WrapContinuesEnd
        TableFontEntry WrapSaveWidthsImage,WrapSaveWidthsStart,WrapSaveWidthsEnd
        TableFontEntry WrapPackAndShareImage,WrapPackAndShareStart,WrapPackAndShareEnd
        TableFontEntry WrapCacheMatchImage,WrapCacheMatchStart,WrapCacheMatchEnd
        TableFontEntry WrapArraysImage,WrapArraysStart,WrapArraysEnd
        TableFontEntry WrapMeasureExtraImage,WrapMeasureExtraStart,WrapMeasureExtraEnd
        TableFontEntry WrapStylesAndWidthsImage,WrapStylesAndWidthsStart,WrapStylesAndWidthsEnd
        TableFontEntry WrapDistributeImage,WrapDistributeStart,WrapDistributeEnd
        else
        ifndef READER_WIDE
TableExtraAt    equ LineCache+ParsedCount*ParsedStride
        assert FontTableLayoutEnd <= ScrollBuffer
        else
TableExtraAt    equ FontTableLayoutEnd
        endif
TableExtraImage
        disp TableExtraAt
        WrapUseCacheCode
        WrapCacheMatchCode
        WrapCellStartCode
        WrapRememberCode
        WrapCellGeometryCode
        WrapWidthOfCellCode
        WrapAdvanceCode
        MeasureWrappedTableCode
        WrapCountCellsCode
        WrapMeasureInitCode
        WrapMeasureNextCode
        WrapMeasureRowCode
        WrapMeasureWordCode
        WrapMeasureWidthCode
        WrapAllocateCode
        WrapBudgetCode
        WrapSumCode
        WrapMinimumCode
        WrapShareCapCode
        WrapWidthsDoneCode
        ifdef READER_WIDE
        WrapDistributeCode
        WrapCellStyleCode
        WrapRoundedCode
        WrapWordMaxCode
        endif
        WrapSaveWidthsCode
        WrapContinuesCode
        WrapPackWidthCode
        ifndef READER_WIDE
        TableSides
        endif
TableExtraEnd
        ent
        ifdef READER_WIDE
        assert TableExtraEnd <= PositionRing
FontLayoutPacked equ 1068
        assert TableExtraImage-CodeLayoutImage == TableExtraAt-FontCodeLayout
        packFontLayout
        else
        assert TableExtraEnd > TableExtraAt
        endif
        endif
        ifdef READER_ATM
        atmPositionTransfer
        endif
PagesImage
        disp FormatAt
        include "format-html.asm"
PagesEnd
        ent
        assert PagesEnd <= FormatEnd
PagesRawEnd
        lua allpass
        local first = sj.get_label("rd.PagesImage")
        if sj.pass == 3 then
            pack_reader_parser(first, sj.get_label("rd.PagesRawEnd"))
        else
            sj.parse_line(" org " .. first)
        end
        endlua

        ifdef READER_WIDE
ReaderPagesAt    equ #D800      ;the HTML parser is unpacked before the checkpoints are used
; The live decoder and pointer archive are above the layout scratch in the checkpoint bank.
; The host keeps its screen copy in its separate last bank.
ReaderDecoderAt  equ ScreenCopy
ReaderDecoderEnd equ ReaderDecoderAt+#80
ReaderPointerAt  equ ReaderDecoderEnd
ReaderPointerRoom equ #200
        assert $-PagesImage <= ScrollSave-ReaderPagesAt
        assert TailHeights+TailItems <= ReaderDecoderAt
        assert ReaderPointerAt+ReaderPointerRoom <= #10000
ReaderPointerImage = $
        disp ShiftRight
        ifdef READER_TS
        define MOUSE_WIDE_SAVE BuffersEnd
        else
        define MOUSE_WIDE_SAVE StatusBuffer+(VideoRows-StatusRow)*VideoStride
        assert MOUSE_WIDE_SAVE+MouseArrowLines*MouseBytes <= #5AE0
        endif
        MouseWidePointer
        MouseWideData
        GlyphDirectCode
        ifdef READER_GMX
        include "../common/view-pointer-gmx.asm"
        endif
        ifdef READER_TS
        MouseTsRasterCode
        endif
        assert $ <= ShiftRight+2*256
        ent

; Load the startup and parser from the checkpoint bank before its first states are built.
ReaderStartupLoader = $
        disp FormatAt
        ld l,ChecksPage
        ld a,plugin.FnPage
        call plugin.Call
        ld hl,readerPacked
        ld de,ReaderDecoderAt
        call copyReaderPacked
        ld de,ReaderPointerAt
        call copyReaderPacked
        ld de,ReaderPagesAt
        call copyReaderPacked
        ld de,Checks
        call copyReaderPacked
        ld hl,Checks
        ld de,FormatAt
        ld bc,readerSetup
        push bc
        jp ReaderDecoderAt
copyReaderPacked
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ldir
        ret
readerPacked
        ent
ReaderStartupDecoder = $
        disp ReaderDecoderAt
        module boot
        ReaderUnpacker
        endmodule
        assert $ <= ReaderDecoderEnd
        ent
ReaderStartupLoaderEnd = $
        lua allpass
        local first = sj.get_label("rd.FormatAt")
        if sj.pass == 3 then
            pack_reader_startup(first, sj.get_label("rd.PagesImage"),
                sj.get_label("rd.ReaderPointerImage"), sj.get_label("rd.ReaderStartupLoader"),
                sj.get_label("rd.ReaderStartupDecoder"), sj.get_label("rd.ReaderStartupLoaderEnd"),
                sj.get_label("rd.ReaderPagesAt") - sj.get_label("rd.Checks"),
                sj.get_label("rd.ReaderPointerRoom"))
        else
            sj.parse_line(" org " .. first)
        end
        endlua
        endif

; After setup, the buffers take the place of the start-up routines.
        ifdef READER_TS
Line            equ #AD00
        else
        ifdef READER_WIDE
Line            equ #AC00
        else
Line            equ #AA00
        endif
        endif
NameText        equ SlotStates  ;screen item states are still unused when the name is printed
        assert startupOnly <= Line && StartupEnd <= NameText
        assert LineMost >= 256
        assert low Line == 0 && low LineMost == 0 ;readLine counts its places by E's wrap
HeightBuf       equ (Line+LineMost+8+31)&#FFE0 ;the heights of 32 items before the screen, by their low 5 bits
TopCursor       equ HeightBuf+32
BandCursor      equ TopCursor+CursorSize
TableMemo       equ BandCursor+CursorSize
TableWidths     equ TableMemo+StateSize
TableWidthEnd   equ TableWidths+4
positionText    equ TableWidthEnd+1
        assert low positionText+PositionField <= #100
Advances        equ (positionText+PositionField+#FF)&#FF00 ;each font's advances, a page of 256 a font
TableFrameAt    equ positionText+PositionField
        ifdef READER_TS
; End stages heights in startup code that has already run. The table cursors stay live below Advances.
TailStage       equ Line-StateSize
        assert startupOnly <= TailStage
        else
TailStage       equ Advances-StateSize
        assert positionText+PositionField <= TailStage
        endif
        assert low TailStage == 256-StateSize
RowLow          equ Advances+AdvanceCount*256 ;the screen rows' addresses
        ifdef READER_TS
RowHigh         equ RowLow+64
SlotHeights     equ RowLow+256  ;the screen's items' heights and states, the first not shown's state the last
        else
RowHigh         equ RowLow+256
SlotHeights     equ RowHigh+256
        endif
SlotStates      equ SlotHeights+SlotMost
        ifdef READER_TS
Scratch         equ RowLow+128
        else
Scratch         equ SlotStates+SlotMost*StateSize
        endif
; Clear the working fields after setting up the fonts.
        macro workField field,bytes
field          equ workBase+scratchUsed
scratchUsed     = scratchUsed+bytes
        endm
workBase        = Scratch
scratchUsed     = 0

        workField readLeft,3
        workField chunkEnd,2            ;past the window's bytes read (0: its end), a LF there if the file ends before
        workField lineOff,3  ;the line in Line: none yet
        workField lineCtx,CtxSize
        workField lineNext,3
        workField lineOut,CtxSize
        workField wrappedWidth,1
        workField lineBreak,1            ;the line ends in a hard break
        workField lineTable,1            ;a table's line: 1 a row, 2 its header, 3 a row going on in the last column, 4 delimiter
        workField tableTop,1             ;the first physical row of a newly measured table
        workField lineStyle,1
        workField lineLevel,1
        workField lineMark,1
        workField lineCont,1
        workField lineIndent,1
        workField lineQuote,1
        assert lineQuote == lineIndent+1
        workField listOut,1              ;CtxList for the line's paragraph: in a list
        workField lineKind,1
        workField itemSpaces,1
        workField markLength,1
        workField markWidth,1
        workField Mark,MarkMost
        workField rawAt,2            ;the file's bytes past the line in the window, rawLeft of them
        workField rawLeft,2
        workField aheadPrev,1
readSplit       equ aheadPrev   ;while reading: overflow retry, then whether the decoded line was split
        workField lineEnd,2            ;Line's marked string terminator
        workField inStyle,1
        workField boldChar,1
        workField italicChar,1
        workField codeOn,1
        workField prevChar,1
        workField emChar,1
        workField emLeft,1
        workField emNext,1
        workField emWas,1
        workField canOpen,1
        workField canClose,1
        workField codeFrom,2
        workField codeTo,2
        workField codeAfter,2
emAfter         equ codeAfter   ;(no span of code is told while a run of * or _ is)
        workField linkEnd,2
        workField linkSkip,2
        workField linkClose,2
        workField cur,StateSize
        workField curIndex,2
        workField trailSkip,1
        assert trailSkip == cur+StateSize+2
        workField wanted,2
        workField checkCount,2
        workField itemCount,2
columnX         equ lineOut+1   ;the second and last columns, followed by the zero terminator
        workField columnNext,2            ;the row's next bar's column in columnX
        workField columnAt,1            ;a measured row's bars
        ifdef READER_WIDE
        workField columnW,4
        else
        workField columnW,2            ;the widest cells of the first two columns
        endif
        ifdef READER_WIDE
; Leave room for the line parser's lookahead. Each address table has entries
; for the clipped strip, the video page and the separate status strip.
widePageFields  equ Line+LineMost+8
        ifdef READER_TS
wideHoldFields  equ positionText+PositionField
wideGlyphFields equ wideHoldFields+WideHoldFieldsSize
        else
WideRowEntries  equ ClipBias+VideoRows+(VideoRows-StatusRow)
wideHoldFields  equ RowLow+WideRowEntries
wideGlyphFields equ RowHigh+WideRowEntries
        endif
mainFieldsUsed  = scratchUsed
workBase        = widePageFields
scratchUsed     = 0
        endif
        workField topIndex,2
        workField topSkip,1
        workField screenY,1
        workField screenEnd,1
        workField slotsTop,2        ;the item of the slot 0
        workField slotsLast,1            ;the last slot: the first item not shown
        workField passEnd,1
        workField clearedTo,1
        workField upTo,2
        workField upCacheFrom,2
        workField upCacheTo,2
        workField lastIndex,2           ;the last page's top (endPosition), 0 till known
        workField lastSkip,1
        ifndef READER_WIDE
        workField pageOld,1             ;Page Down: bit 1, the old screen is in page 7 (pageEnd)
        workField pageSkip,1            ;the old page's top row in its item
        workField pageIndex,2
        endif
        workField curtain,1             ;1 the second screen shown while a screen is drawn (curtainDown), 2..3 lifted
        workField prevNext,2            ;of the 16 items before upCacheFrom the next to lay out ahead (upAhead)
        workField upFrom,2
        ifdef READER_WIDE
WidePageFieldsSize equ scratchUsed
        assert widePageFields+WidePageFieldsSize <= HeightBuf
workBase        = wideHoldFields
scratchUsed     = 0
        endif
        workField upRows,1
        workField pageTrailCount,1
        workField pageTrailNext,1
        workField heldKey,1
        workField MouseHeld,1            ;a click in the text: its key, repeated while the button is held
        assert MouseHeld == heldKey+1
        workField MouseVisible,1         ;right after MouseHeld (MousePointer)
        workField holdAt,1            ;the frame of the previous held action
        workField holdWait,1            ;frames between starts
        workField holdStep,1
        workField longSteps,1            ;the items of a layout from a checkpoint, up to WaitItems; #FF past them
        workField drawItem,1
        workField itemY,1
        workField itemHeight,1
        workField baseOffset,1
        ifdef READER_WIDE
WideHoldFieldsSize equ scratchUsed
        assert wideHoldFields+WideHoldFieldsSize <= RowHigh
workBase        = wideGlyphFields
scratchUsed     = 0
        endif
        workField baseY,1
        workField baseFont,1
        workField curStyle,1
        ifdef READER_WIDE
        workField penX,2
        else
        workField penX,1
        endif
        workField glyphChar,1
        workField glyphAdvance,1
        workField firstWord,1
        workField placed,1
        workField wordAt,2
        workField wordStyle,1
        ifdef READER_WIDE
WideGlyphFieldsSize equ scratchUsed
        ifdef READER_TS
        assert wideGlyphFields+WideGlyphFieldsSize <= Advances
        else
        assert wideGlyphFields+WideGlyphFieldsSize <= SlotHeights
        endif
workBase        = Scratch
scratchUsed     = mainFieldsUsed
        endif
        workField spaceAdvance,1            ;the current font's space
        workField headingSpace,1         ;whether the last line of a heading takes a rule
        workField framedItem,1           ;this item draws part of a table frame
        workField infoColour,1
        workField shownPercent,1
        workField positionDigits,2
ScratchSizeBeforeWrap equ scratchUsed
        ifdef READER_TS
workBase        = wideGlyphFields+WideGlyphFieldsSize
scratchUsed     = 0
        endif
        workField wrapCacheHit,1
        workField wrapCacheCell,2
        workField wrapCacheMeasure,22
        workField wrapCachePaint,22
        workField wrapCount,1
        workField wrapRowCount,1

        ifdef READER_TS
        assert workBase+scratchUsed <= Advances
ScratchSize     equ ScratchSizeBeforeWrap
        assert RowHigh+StripRows+VideoRows-StatusRow <= Scratch && Scratch+ScratchSize <= SlotHeights
BuffersEnd      equ SlotStates+SlotMost*StateSize
        else
ScratchSize     equ scratchUsed
BuffersEnd      equ Scratch+ScratchSize
        endif
        ifdef READER_ATM
WorkEnd         equ SplitLineEnd
        else
        ifdef READER_TS
WorkEnd         equ BuffersEnd+MouseArrowLines*MouseBytes
        else
WorkEnd         equ BuffersEnd
        endif
        endif
        ; The startup image leaves the plugin's stack free too.
        ifdef READER_WIDE
MemoryEnd       equ plugin.At+plugin.SizeMost
        else
MemoryEnd       equ WorkEnd+StackRoom
        endif
        assert WorkEnd+StackRoom <= MemoryEnd
        assert $+StackRoom <= MemoryEnd
        ifdef READER_WIDE
        assert PagesImage+StackRoom <= MemoryEnd
        endif
        assert Checks+CheckMost*StateSize <= ScreenCopy
UpStates        equ Checks+CheckMost*StateSize ;the states of 32 items before the screen, in the checkpoints' page
        assert UpStates+32*StateSize <= ScreenCopy && low (UpStates/16) == 0 && StateSize == 16
        ifndef READER_WIDE
        assert low ScrollBuffer == 0 && (high ScrollBuffer & 7) == 0 && ScrollRows >= 4
        endif
        assert TextRows+FontHeading1Height+HeadingRuleRows+GlyphsBelow < #FF ;the end marker must cover the remaining rows
        ifdef READER_WIDE
        assert TextRows+HoldMost+GlyphsAbove+GlyphsBelow+2*(FontHeading1Height+HeadingRuleRows) < SlotMost*ItemMinHeight
        else
        assert TextRows+HoldMost+GlyphsAbove+GlyphsBelow+2*(FontHeading1Height+HeadingRuleRows) < 128*ItemMinHeight
        endif
        ifdef READER_WIDE
TailItems       equ 128
TailHeights     equ #E480
        assert ScrollSave+ScrollRows*VideoStride <= TailHeights
        else
TailItems       equ 512
TailHeights     equ #E200
        assert UpStates+32*StateSize <= TailHeights
        endif
        assert TailHeights+TailItems <= ScreenCopy

; Page history shares the idle scroll raster. Line keys discard the history before painting a band.
PageTrailMost   equ 16
PagePlaceSize   equ 32
        ifdef READER_WIDE
PageTrailBank   equ ChecksPage
PageTrail       equ ScrollSave
        ifdef READER_TS
        assert PageTrail+PageTrailMost*PagePlaceSize <= TailHeights
        else
        assert PageTrail+PageTrailMost*PagePlaceSize <= ScrollSave+ScrollRows*VideoStride
        endif
        else
PageTrailBank   equ 1
PageTrail       equ ScrollBuffer+PositionRingPages*256
        assert PageTrail >= ScrollBuffer+PositionRingPages*256
        assert PageTrail+PageTrailMost*PagePlaceSize <= ScrollBuffer+#800
        endif
        endmodule

Size            equ rd.MemoryEnd-plugin.At
        assert Size <= plugin.SizeMost
        ifdef READER_WIDE
        ifdef READER_ATM
        savebin "QREADATM",plugin.At,$-plugin.At
        else
        ifdef READER_TS
        savebin "QREADTS",plugin.At,$-plugin.At
        else
        savebin "QREADGMX",plugin.At,$-plugin.At
        endif
        endif
        else
        savebin "QREADER",plugin.At,$-plugin.At
        endif
