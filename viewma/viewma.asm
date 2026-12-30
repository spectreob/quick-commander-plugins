; SPDX-License-Identifier: MIT (see LICENSE)
;
; MultiArtist's and Stellar pictures, a QC plugin (ViewMA: the links MG1, MG2, MG4, MG8 and STL, MENU.INI): gigascreens
; of two screens, each with its own attributes for less than a cell's 8 lines, shown near enough on plain screens (as
; the multicolour viewer ViewMC: ../common/multicolour.asm), the two in turn, one each frame, as the gigascreen
; viewer's. MultiArtist's (.mg1, .mg2, .mg4, .mg8): a header of 256 bytes ("MGH", the version 1, the mode N 1, 2, 4 or
; 8, the two screens' borders), the two screens' pixels (6144 each, as the screen has them), then their attributes, one
; for each 8 pixels of N lines (6144/N bytes each); N = 1 has them in the 16 middle columns alone, the 8 at each side a
; cell's 8 lines, 384 bytes more each screen past both. N = 8 is a plain gigascreen: shown as it is. Stellar (.stl,
; 3072 bytes): 64 x 48 dots of 4 x 4 pixels, an attribute for each 8 x 4 pixels (the pixels #0F: paper, then ink), by
; fours: the first screen's two, then the second's. A file laid in the plugin's pages (an unpacker's data) is QC's.
; The near enough screens have the "approximately equal" sign in the bottom right corner (../common/approx.asm).
; On a Pentagon N = 1 is exact in its central 16 columns. N = 2, 4 and Stellar's are exact the whole width (gigaMake):
; the first screen's pixels on the main screen, the second's on page 7's, the two shown in turn every two lines,
; the hidden one's next two lines'
; attributes written meanwhile (#7FFD's values ValScreens'), the next frame the other one first.
; On a single screen, Space switches between the approximate pictures. L switches the slideshow. Enter, 0 and
; the slideshow advance to the next file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewma/viewma.asm (writes the file VIEWMA).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/picture-speed.inc"
        module mgh

ScreenAttrs     equ #5800
Pixels          equ #C000       ;a screen's pixels (the plugin's page 0: the screen's #4000 at #C000)
Attrs           equ #D800       ;its lines' attributes, 32 a line
Window          equ #C000       ;the file's first 16K at the start
HeaderSize      equ 256
ScreenPixels    equ 6144
StellarSize     equ 3072
AttrsAt         equ HeaderSize+2*ScreenPixels ;MultiArtist's attributes in the file
AttrsInWindow   equ #4000-AttrsAt ;the window's part of them
StackRoom       equ 96          ;our calls, QC's FnRead, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jp z,notMine            ;(its parts read from the file: FnRead)
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (fileLength),hl
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "S"
        jr nz,multiArtist
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "T"
        jr nz,multiArtist
        ld a,(ix+plugin.BlockExtension+2)
        and #DF
        cp "L"
        jr nz,multiArtist
        ld de,-StellarSize      ;Stellar's
        add hl,de
        ld a,h
        or l
        jp nz,notMine
        xor a
        ld (mode),a             ;0: Stellar's
        jr screensMade
multiArtist
        ld hl,Window
        ld de,signature
        ld b,4
signatureByte
        ld a,(de)
        cp (hl)
        jp nz,notMine
        inc hl
        inc de
        djnz signatureByte
        ld a,(hl)               ;the mode
        ld (mode),a
        ld hl,6144
        ld de,0
        cp 1
        jr z,mode1
        ld hl,3072
        cp 2
        jr z,modeSet
        ld hl,1536
        cp 4
        jr z,modeSet
        ld hl,768
        cp 8
        jp nz,notMine
        jr modeSet
mode1
        ld hl,3072              ;the middle's, then the sides' 384 a screen
        ld de,768
modeSet
        ld (attrLength),hl
        add hl,hl               ;the length: the header, the pixels, both screens' attributes (and sides)
        add hl,de
        ld de,HeaderSize+2*ScreenPixels
        add hl,de
        ex de,hl
        ld hl,(fileLength)
        or a
        sbc hl,de
        jp c,notMine
        ld a,(Window+5)
        and 7
        ld (border0),a
        ld a,(Window+6)
        and 7
        ld (border1),a
screensMade
        call stash
        jp c,leaveError
        call SingleSpectrum
        jr c,dualScreen
        jr nz,dualScreen
        ld a,1
        ld (single),a
        call MulticolourTables
        call drawSingle
        jr ready
dualScreen
        call gigaPrepare
        jp nc,gigaShow
        call MulticolourTables
        ld a,1                  ;render the second screen first, using its pixels still in the window
        call screen
        jp c,leaveError
        ld a,(mode)
        or a
        call nz,readFirst       ;FnRead can use page 7 before we copy the second screen there
        jp c,leaveError
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,#4000
        ld de,#C000
        ld bc,6912
        ldir
        xor a
        call screen
        jp c,leaveError
ready
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcons
        ld e,0                  ;the screen shown
waitIn
        call slideshow.WaitPageIn
frame
        ei
        halt
        ld a,(single)
        or a
        jr nz,frameKey
        ld a,e
        xor 1
        ld e,a
        ld hl,border0
        ld c,a
        ld b,0
        add hl,bc
        ld a,(hl)
        out (#FE),a
        ld a,e
        add a,plugin.FnScreenMain ;FnScreenSecond for 1 (Call keeps DE)
        call plugin.Call
frameKey
        call slideshow.RawKey
        jr z,noKey
        call slideshow.WaitPageOut
        cp " "
        jr z,switchSingle
        cp "l"
        jr nz,leaveKey
        push de
        call toggleShow
        call swapIcons
        pop de
        jr waitIn
switchSingle
        ld a,(single)
        or a
        jr z,leaveSpace
        call slideshow.Once
        call nz,swapIcons
        ld a,(phase)
        xor 1
        ld (phase),a
        call drawSingle
        call slideshow.Once
        call nz,swapIcons
        jr waitIn
leaveSpace
        ld a," "
        jr leaveKey
noKey
        call slideshow.Expired
        jr nc,waitIn
        ld a,13                 ;same as Enter
leaveKey
        push af
        ld a,plugin.FnScreenMain
        call plugin.Call        ;the main screen back
        pop af
        jp slideshow.ExitKey
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
leaveError
        ld hl,errorText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

signature
        db "MGH",1
errorText
        db "Can't read the picture.",0
mode            db 0            ;MultiArtist's N, 0 Stellar's
attrLength      dw 0            ;a MultiArtist screen's attributes (its middle's for N = 1)
fileLength      dw 0
border0         db 0            ;the borders of the screens (MultiArtist's)
border1         db 0
single          db 0
phase           db 0
screenNumber    db 0

; stash puts the attributes (N = 1: the sides past both screens' middles) at Stash in the file's order, the window's
; part copied, the rest read; Stellar's file whole. CF: QC's error. Spoils all but IY.
stash
        ld a,(mode)
        or a
        jr nz,stashMultiArtist
        ld hl,Window
        ld de,Stash
        ld bc,StellarSize
        ldir
        ret                     ;(CF 0: OR's)
stashMultiArtist
        ld hl,(attrLength)
        add hl,hl
        cp 1
        jr nz,stashLength
        ld bc,768
        add hl,bc
stashLength
        ld bc,AttrsInWindow
        or a
        sbc hl,bc
        jr nc,stashRest
        add hl,bc               ;all in the window
        ld b,h
        ld c,l
        ld hl,0
stashRest
        push hl                 ;the rest's length
        ld hl,Window+AttrsAt
        ld de,Stash
        ldir
        pop bc
        ld a,b
        or c
        ret z                   ;(CF 0: OR's)
        ld hl,#4000/256         ;the block past the window
        ld d,high (Stash+AttrsInWindow)
        ld a,plugin.FnRead
        jp plugin.Call

drawSingle
        ld a,(mode)
        or a
        jr z,singleBorder       ;Stellar's pixels are generated, not read
        ld hl,HeaderSize/256
        ld a,(phase)
        or a
        jr z,singleRead
        ld l,(HeaderSize+ScreenPixels)/256
singleRead
        call readPixels
        jp c,leaveError
singleBorder
        ld a,(phase)
        ld c,a
        ld b,0
        ld hl,border0
        add hl,bc
        ld a,(hl)
        out (#FE),a
        ld a,c
        jp screen

readFirst
        ld hl,HeaderSize/256    ;the first screen's pixels: block 1 into page 0
readPixels
        ld bc,ScreenPixels
        ld d,0
        ld a,plugin.FnRead
        jp plugin.Call

; screen shows screen A (0 the first, 1 the second) at #4000: its pixels at Pixels, its lines' attributes at Attrs
; (page 0), then the multicolour's way (N = 8: as it is). The window has the original file for the second screen
; and the reread pixels for the first. Spoils all but IY.
screen
        ld (screenNumber),a
        ld l,0
        ld a,plugin.FnPage
        call plugin.Call
        ld a,(mode)
        or a
        jp z,stellar
        ld a,(screenNumber)
        or a
        jr z,firstAttrs
        ld a,(single)
        or a
        jr nz,secondAttrs       ;its pixels were read directly into the window
        ld hl,Window+HeaderSize+ScreenPixels ;the second's: down to Pixels
        ld de,Pixels
        ld bc,ScreenPixels
        ldir
secondAttrs
        ld hl,(attrLength)      ;its attributes past the first's
        ld de,Stash
        add hl,de
        jr attrsFrom
firstAttrs
        ld hl,Stash
attrsFrom
        ld (attrs),hl
        ld a,(mode)
        cp 8
        jp z,plain
        cp 1
        jr z,mode1Lines
        ld de,Attrs             ;N = 2, 4: each row of attributes for N lines
        ld hl,(attrs)
        ld c,0                  ;the line
linesNext
        push bc
        push hl
        ld bc,32
        ldir
        pop hl
        pop bc
        inc c
        ld a,(mode)
        dec a
        and c
        jr nz,lineSame          ;within its N lines
        ld a,l
        add a,32
        ld l,a
        jr nc,lineSame
        inc h
lineSame
        ld a,c
        cp 192
        jr c,linesNext
        jr shown
mode1Lines                      ;the middle's 16 a line; the sides' 8 each from the row's 16 (past both middles, the
        ld hl,Stash+2*3072      ;screen's 384 past the first's)
        ld a,(screenNumber)
        or a
        jr z,sidesSet
        ld hl,Stash+2*3072+384
sidesSet
        ld (sides),hl
        ld hl,(attrs)
        ld de,Attrs
        ld c,0                  ;the line
line1Next
        push bc
        push hl
        ld a,c                  ;the row's sides: sides + (line/8)*16
        and #F8
        ld l,a
        ld h,0
        add hl,hl
        ld bc,(sides)
        add hl,bc
        ld bc,8
        ldir                    ;the left 8
        ex (sp),hl              ;HL the middle's
        ld bc,16
        ldir
        ex (sp),hl              ;HL the right 8
        ld bc,8
        ldir
        pop hl
        pop bc
        inc c
        ld a,c
        cp 192
        jr c,line1Next
        jr shown
stellar
        ld hl,Pixels            ;the pixels: paper, then ink
        ld (hl),#0F
        ld de,Pixels+1
        ld bc,ScreenPixels-1
        ldir
        ld a,(screenNumber)     ;the attributes: line y's, row y/4: by fours, the screen's two
        add a,a
        ld e,a
        ld d,0
        ld hl,Stash
        add hl,de
        ld de,Attrs
        ld c,0                  ;the line
stellarLine
        push hl
        ld b,16
stellarPair
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        inc hl
        inc hl
        djnz stellarPair
        pop hl
        inc c
        ld a,c
        and 3
        jr nz,stellarSame
        ld a,l                  ;the next row: 64 bytes on
        add a,64
        ld l,a
        jr nc,stellarSame
        inc h
stellarSame
        ld a,c
        cp 192
        jr c,stellarLine
shown
        call Multicolour
        ld h,#40
        call ApproxSign
        or a
        ret
plain                           ;N = 8: the pixels and the rows' attributes as they are
        ld hl,Pixels
        ld de,#4000
        ld bc,ScreenPixels
        ldir
        ld hl,(attrs)
        ld bc,768
        ldir
        or a
        ret

sides           dw 0
attrs           dw 0            ;the screen's attributes at Stash

; Keeping the slideshow setting can swap QC back into the shadow screen's bank.
; Preserve that screen in working page 0, below the exact modes' interrupt table.
toggleShow
        ld a,(single)
        or a
        jp nz,slideshow.Toggle
        ld a,plugin.FnScreenMain
        call plugin.Call
        xor a
        call copyShadow
        call slideshow.Toggle
        ld a,1
copyShadow                      ;A = 0 saves the shadow screen; 1 restores it. Leaves page 0 in.
        ld (shadowRestore),a
        ld hl,Window
shadowBlock
shadowRestore equ $+1
        ld a,0
        or a
        jr nz,shadowFromWork
        call shadowPage
        call shadowRead
        call shadowWork
        jr shadowWrite
shadowFromWork
        call shadowWork
        call shadowRead
        call shadowPage
shadowWrite
        ex de,hl
        ld hl,ShadowBuffer
        ld bc,ShadowBlockSize
        ldir
        ex de,hl
        ld a,h
        cp high (Window+ScreenBytes)
        jr c,shadowBlock
        jp page0
shadowRead
        push hl
        ld de,ShadowBuffer
        ld bc,ShadowBlockSize
        ldir
        pop hl
        ret
shadowPage
        ld a,plugin.FnPage7
        jp plugin.Call

shadowWork
        push hl
        call page0
        pop hl
        ret

ScreenBytes     equ ScreenPixels+768
ShadowBlockSize equ 64
        assert Window+ScreenBytes <= ExactTable
        assert ScreenBytes % #100 == 0 && #100 % ShadowBlockSize == 0

swapIcons
        ld de,slidecell.Main
        ld hl,originalMain
        call slidecell.Swap
        ld a,(single)
        or a
        ret nz
        ld a,plugin.FnPage7
        call plugin.Call
        ld de,slidecell.Second
        ld hl,originalSecond
        call slidecell.Swap
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call


; gigaPrepare tells whether the picture can use the Pentagon raster, with #7FFD values from QC (ValScreens,
; gigaValues: D the main screen's, E the second's), a Pentagon's frame (measured with page 0's #F000-#F1FF put back).
; Out: NC exact. Spoils all but IY.
gigaPrepare
        ld a,(mode)
        cp 8
        scf
        ret z
        ld a,plugin.ValScreens
        call plugin.Get
        ret c
        ld a,h
        or a
        scf
        ret z
        ld h,l
        ld l,a
        ld (gigaValues),hl
        ld hl,ExactTable
        ld de,SaveArea
        ld bc,SaveSize
        ldir
        picture_speed plugin.TurboExact
        call ExactMeasure
        push af
        call ExactOff
        ld hl,SaveArea
        ld de,ExactTable
        ld bc,SaveSize
        ldir
        picture_speed plugin.TurboStartup
        pop af
        ei
        ret

; gigaShow shows the picture exact (gigaPrepare's): the frames' rows of attributes (gigaRows), the screens' pixels, the
; frame code (gigaMake), then a frame each interrupt (IM 2, ExactTableSet's) till a key.
gigaShow
        ld a,(mode)
        dec a
        jp z,mg1Show
        call gigaRows
        call gigaPixels
        call ExactTableSet
        call gigaMake
        ld hl,Frame0
        ld (gigaBuf),hl
        call slideshow.Start
        call slideshow.Once
        call nz,gigaIcons
        picture_speed plugin.TurboExact
gigaOn
        call ExactIm2
gigaFrameNext
        ei
        halt
        call GigaFrame
        call page0              ;QC's paging back: page 0 (the table), the main screen
        ld hl,(gigaValues)      ;the next frame: the other screen first, the other rows
        ld a,h
        ld h,l
        ld l,a
        ld (gigaValues),hl
        ld hl,(gigaBuf)
        ld de,Frame1
        ld a,h
        cp high Frame0
        jr z,gigaBufSet
        ld de,Frame0
gigaBufSet
        ld (gigaBuf),de
        ld a,(border0)          ;the borders in turn
        ld hl,border1
        ld e,(hl)
        ld (hl),a
        ld a,e
        ld (border0),a
        out (#FE),a
        call slideshow.RawKey
        jr z,gigaNoKey
        push af
        call ExactOff
        pop af
        cp "l"
        jp nz,leaveKey
        call toggleShow
        call gigaIcons
        jr gigaOn
gigaNoKey
        call slideshow.Expired
        jr nc,gigaFrameNext
        call ExactOff
        ld a,13
        jp leaveKey

; gigaIcons swaps the icon's cell (swapIcons) and its colours in the frames' rows of line 23 (strips 92-95, column
; 30): the frame code writes them. Spoils all but IY.
gigaIcons
        call swapIcons
        ld hl,Frame0+92*32+30
        ld de,iconColours
        call gigaIcon
        ld hl,Frame1+92*32+30
gigaIcon
        ld b,4
gigaIconStrip
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc de
        ld a,l
        add a,32
        ld l,a
        jr nc,gigaIconNext
        inc h
gigaIconNext
        djnz gigaIconStrip
        ret

; gigaRows makes each frame's rows of attributes, a row of 32 for each two lines (a strip) in the order the frame code
; writes them: Frame0's strip k the first screen's for an even k, the second's for an odd one; Frame1's the other
; screen's. N = 2 in place at Stash (the first's 96 rows, then the second's: the odd ones swapped); N = 4 and Stellar's
; from the window (a row for two strips). Spoils all but IY.
gigaRows
        ld a,(mode)
        cp 2
        jr z,gigaSwapOdd
        ld de,Frame0
        ld hl,Window+AttrsAt
        or a
        jr nz,gigaPair
        ld hl,Window            ;Stellar's
gigaPair                        ;Frame0's strips 2r, 2r+1: the first's row r, the second's
        ld b,48
gigaPairNext
        push bc
        ld a,(mode)
        or a
        jr z,gigaStellar
        push hl
        ld bc,32
        ldir
        ld bc,1536-32           ;the second's row
        add hl,bc
        ld bc,32
        ldir
        pop hl
        ld bc,32
        add hl,bc
        jr gigaPaired
gigaStellar                     ;the file's row of 64: by fours, the first's two, the second's two
        push hl
        call stellarRow
        pop hl
        push hl
        inc hl
        inc hl
        call stellarRow
        pop hl
        ld bc,64
        add hl,bc
gigaPaired
        pop bc
        djnz gigaPairNext
        ld hl,Frame0            ;Frame1: Frame0's pairs swapped
        ld de,Frame1
        ld b,48
gigaSwapPair
        push bc
        push hl
        ld bc,32
        add hl,bc
        ldir
        pop hl
        ld bc,32
        ldir
        ld c,32
        add hl,bc
        pop bc
        djnz gigaSwapPair
        ret
gigaSwapOdd
        ld hl,Frame0+32
        ld de,Frame1+32
        ld c,48
gigaSwapRow
        ld b,32
gigaSwapByte
        ld a,(hl)
        ex af,af'
        ld a,(de)
        ld (hl),a
        ex af,af'
        ld (de),a
        inc hl
        inc de
        djnz gigaSwapByte
        push bc
        ld bc,32
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        pop bc
        dec c
        jr nz,gigaSwapRow
        ret
        assert Stash == Frame0 && Frame1 == Frame0+3072

; stellarRow: a Stellar screen's row of 32 attributes from its pairs at HL, each 4 bytes on, to DE. Spoils AF, B, HL.
stellarRow
        ld b,16
stellarRowPair
        ld a,(hl)
        ld (de),a
        inc hl
        inc de
        ld a,(hl)
        ld (de),a
        inc de
        inc hl
        inc hl
        inc hl
        djnz stellarRowPair
        ret

; gigaPixels puts the first screen's pixels on the main screen, the second's on page 7's (MultiArtist's from the window;
; Stellar's paper and ink, #0F). Out: page 0 in. Spoils all but IY.
gigaPixels
        ld a,(mode)
        or a
        jr z,gigaStellarPixels
        ld hl,Window+HeaderSize+ScreenPixels
        ld de,#4000
        ld bc,ScreenPixels
        ldir
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,#4000
        ld de,#C000
        ld bc,ScreenPixels
        ldir
        call page0
        ld hl,Window+HeaderSize
        ld de,#4000
        ld bc,ScreenPixels
        ldir
        ret
gigaStellarPixels
        ld h,#40
        call gigaFill
        ld a,plugin.FnPage7
        call plugin.Call
        ld h,#C0
        call gigaFill
page0
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call
gigaFill
        ld l,0
        ld (hl),#0F
        ld d,h
        ld e,1
        ld bc,ScreenPixels-1
        ldir
        ret

; gigaMake builds the frame code at GigaCode: for each row of the screen a loop of two strips' (four lines') code run
; twice, a strip's: 16 POP HL, LD (nn),HL, the hidden screen's row at #C000 (416 T-states), then OUT (C),D (or E) to
; show it, 448 T-states a strip; the last row's loop ends with JP gigaEnd. Spoils all but IY.
gigaMake
        ld de,GigaCode
        ld bc,ScreenAttrs+#8000
        ld a,24
gigaMakeRow
        push af
        push de                 ;the row's loop
        call gigaWrites
        ld hl,gigaMiddle
        push bc
        ld bc,gigaMiddleSize
        ldir
        pop bc
        call gigaWrites
        ld hl,gigaTail
        push bc
        ld bc,gigaTailSize
        ldir
        pop bc
        pop hl
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        ld hl,32
        add hl,bc
        ld b,h
        ld c,l
        pop af
        dec a
        jr nz,gigaMakeRow
        ex de,hl
        ld (hl),#C3             ;JP gigaEnd
        inc hl
        ld (hl),low gigaEnd
        inc hl
        ld (hl),high gigaEnd
        ret

; gigaWrites: 16 POP HL, LD (nn),HL for the row at BC to DE. Spoils AF, HL.
gigaWrites
        push bc
        ld a,16
gigaWrite
        ex de,hl
        ld (hl),#E1             ;POP HL
        inc hl
        ld (hl),#22             ;LD (nn),HL
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ex de,hl
        inc bc
        inc bc
        dec a
        jr nz,gigaWrite
        pop bc
        ret

gigaMiddle                      ;a loop's first strip's end: 448 T-states with its writes
        out (c),d
        nop
        nop
        nop
        nop
        nop
gigaMiddleSize  equ $-gigaMiddle
gigaTail                        ;the second's: RRCA's carry 1 the first time, 0 the second
        out (c),e
        rrca
        inc hl
        db #DA                  ;JP C,the row's loop
gigaTailSize    equ $-gigaTail
gigaRowSize     equ 2*16*4+gigaMiddleSize+gigaTailSize+2
GigaCodeSize    equ 24*gigaRowSize+3

; GigaFrame, called right after the frame's HALT (IM 2), shows the frame: E's screen first (its page at #C000), its
; first strip's row written, then the code (the first OUT at gigaOutT). Leaves page 7 or 5 at #C000. Spoils all but
; IX, IY.
gigaEntryT      equ 48          ;IM 2 19, RET 10, CALL GigaFrame 17, HALT ~2
gigaFixedT      equ 72+17+416+10-5 ;the delay's sides, the first strip's writes, its OUT's write, the last JR's 7
gigaOutT        equ ExactPaperT-48 ;the middle of the 96 T-states between two lines' paper
gigaRounds      equ (gigaOutT-gigaEntryT-gigaFixedT+13)/26
GigaFrame
        ld (gigaSP),sp
gigaBuf equ $+1
        ld sp,0
gigaValues equ $+1
        ld de,0
        ld bc,#7FFD
        out (c),e
        ld hl,gigaRounds
gigaDelay                       ;26 T-states a round
        dec hl
        ld a,h
        or l
        jr nz,gigaDelay
        ld a,%01010101          ;RRCA's carry 1, then 0 for each row's loop
        jp GigaCode
gigaEnd
        ld b,36                 ;past the last strip's paper before QC's paging comes back
gigaEndWait
        djnz gigaEndWait
gigaSP equ $+1
        ld sp,0
        ret

        include "window.asm"

iconColours                     ;the slideshow icon's (slideGlyph's) for the frames' 8 strips
        ds 8,#45

        define SLIDESHOW_LOCAL_FRAMES   ;IM 2 in the exact frames: no FRAMES
        include "../common/multicolour.asm"
        define SLIDESHOW_SPACE 1
        include "../common/slideshow.asm"
        include "../common/single-screen.asm"
        include "../common/approx.asm"
        include "../common/pentagon-frame.asm"
originalMain
        slideGlyph
originalSecond
        slideGlyph
        endmodule
CodeEnd
        module mgh
ShadowBuffer    equ $
        defs ShadowBlockSize    ;scratch, past the file's code
        align 256
Stash                           ;the attributes in the file's order (stash), 6912 at most; exact: the frames' rows
Frame0
        ds 3072
Frame1
        ds 3072
GigaCode                        ;exact: the frame code
        ds GigaCodeSize
        org Stash+#1B00         ;the near way's tables past the stash
Inks
        ds 256
Papers
        ds 256
Ones
        ds 256
Counts
        ds 16
        assert Inks+256 == Papers && Papers+256 == Ones && low Counts == 0
        org Stash+#1C00
SaveArea                        ;page 0's #F000-#F1FF while the frame is measured
SaveSize        equ #200
        assert Stash+6912 <= Inks && SaveArea+SaveSize <= GigaCode+GigaCodeSize
        assert low (Stash+AttrsInWindow) == 0
        org GigaCode+Mg1CodeSize
        align 256
Mg1Table        ds #200
Mg1Handler      equ Mg1Table+#100+high (Mg1Table+#100)
        assert GigaCodeSize <= Mg1CodeSize
        endmodule
DataEnd
Size            equ DataEnd-plugin.At+mgh.StackRoom

        savebin "VIEWMA",plugin.At,CodeEnd-plugin.At
