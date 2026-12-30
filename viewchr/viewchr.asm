; SPDX-License-Identifier: MIT (see LICENSE)
;
; CHR$ viewer, a QC plugin for macroscreens (.ch$): a picture of W x H character cells, up to 255 each way, larger than
; the screen. The file: "chr$", W, H, the kind (9: a cell's 8 lines of pixels and its attribute; 18: a gigascreen's,
; the first screen's 9 bytes, then the second's), then the cells row by row. The screen shows 32 x 24 cells of it at
; most (a smaller picture in the middle); the cursor keys (5, 6, 7, 8) and Q, A, O, P scroll it a cell at a time.
; A gigascreen's second screen goes to page 7, the two shown in turn, one each frame. On a single screen, Space switches
; between the images. The cells are read from the
; plugin's pages when the file fits them (FnRead once, page 0 its first 16K), else a row at a time (FnRead into the
; plugin's memory). L switches the slideshow. Enter, 0 and the slideshow advance to the next file. Another key goes
; back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewchr/viewchr.asm (writes the file CH$).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module chr

Window          equ #C000       ;the file's first 16K (the plugin's page 0)
HeaderSize      equ 7           ;"chr$", W, H, the kind
KindStandard    equ 9
KindGiga        equ 18
ViewWidth       equ 32
ViewHeight      equ 24
StackRoom       equ 96          ;our calls, QC's FnRead, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;64K and more: not a macroscreen's
        or a
        jp nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (fileLength),hl
        ld de,-HeaderSize
        add hl,de
        jr nc,incomplete
        ld hl,Window
        ld de,signature
        ld b,4
signatureByte
        ld a,(de)
        xor (hl)
        and #DF                 ;letters' case alike ("$" is #24: #04 equal by this too)
        jp nz,notMine
        inc hl
        inc de
        djnz signatureByte
        ld a,(Window+3)
        cp "$"
        jp nz,notMine
        ld a,(hl)               ;W
        or a
        jp z,notMine
        ld (width),a
        inc hl
        ld a,(hl)               ;H
        or a
        jp z,notMine
        ld (height),a
        inc hl
        ld a,(hl)
        cp KindStandard
        jr z,kindKnown
        cp KindGiga
        jp nz,notMine
kindKnown
        ld (cellSize),a
        sub KindStandard
        ld (skip),a             ;0, or 9: the second screen's cell past each
        ld (dual),a
        jr z,dimensions
        call SingleSpectrum
        jr c,dimensions
        jr nz,dimensions
        ld (dual),a             ;zero: the alternate cell appears on the main screen
        inc a
        ld (single),a
dimensions
        ld a,(height)           ;the file's cells within its length
        ld e,a
        ld a,(width)
        call multiply           ;HL = W * H
        call cellsBytes
        jr c,incomplete
        ld de,HeaderSize
        add hl,de
        jr c,incomplete
        ex de,hl
        ld hl,(fileLength)
        or a
        sbc hl,de
        jr nc,complete
incomplete
        ld hl,incompleteText
        jp tellError
complete
        call place
        jp c,leaveError
        ld a,(width)            ;the view: 32 x 24 cells at most, a smaller picture in the middle
        cp ViewWidth+1
        jr c,widthSet
        ld a,ViewWidth
widthSet
        ld (viewWidth),a
        neg
        add a,ViewWidth
        srl a
        ld (viewLeft),a
        ld a,(height)
        cp ViewHeight+1
        jr c,heightSet
        ld a,ViewHeight
heightSet
        ld (viewHeight),a
        neg
        add a,ViewHeight
        srl a
        ld (viewTop),a
        ld hl,#4000             ;the screens blank
        call clear
        ld a,(dual)
        or a
        jr z,clearedAll
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,#C000
        call clear
clearedAll
        call draw
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcons
        ld e,0                  ;the screen shown
waitIn
        call slideshow.WaitPageIn
frame
        ei
        halt
        ld a,(dual)
        or a
        jr z,shown              ;one screen
        ld a,e
        xor 1
        ld e,a
        add a,plugin.FnScreenMain ;FnScreenSecond for 1 (Call keeps DE)
        call plugin.Call
shown
        push de
        call scrollKey
        pop de
        jr nz,waitIn             ;a scroll key held (taken or past the edge)
        call slideshow.RawKey
        jr z,noKey
        call slideshow.WaitPageOut
        cp " "
        jr z,switchSingle
        cp "l"
        jr nz,leaveKey
        push de
        call slideshow.Toggle
        call swapIcons
        pop de
        jr waitIn
switchSingle
        ld a,(single)
        or a
        jr z,leaveSpace
        ld a,(phase)
        xor KindStandard
        ld (phase),a
        call draw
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
tellError
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

signature
        db "chr$"
errorText
        db "Can't read the picture.",0
incompleteText
        db "Incomplete file.",0

; place: the file in the plugin's pages when they hold it (inPages 1; its first 16K in page 0 already, the rest read
; into pages 1..; a file in the pages there already), else inPages 0: its rows read a time each. CF: QC's error.
place
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr z,placed
        ld hl,(fileLength)      ;its pages: (length-1)/16K+1
        dec hl
        ld a,h
        rlca
        rlca
        and 3
        inc a
        ld (filePages),a
        ld e,a
        ld a,plugin.ValPages
        call plugin.Get
        jr c,rowsRead           ;(an earlier QC's: page 0 alone)
        ld a,h
        or a
        jr nz,pagesRead
        ld a,(filePages)
        dec a
        cp l
        jr nc,rowsRead          ;fewer pages than its
pagesRead
        ld d,1                  ;its 16K k into page k (k = 1..), page 0 its first 16K
pageNext
        ld a,(filePages)
        cp d
        jr z,placed
        ld a,d                  ;block 64k: HL
        rrca
        rrca
        ld h,a
        ld l,0                  ;(D * 16384 as the byte: H = D*64)
        push hl
        ld bc,(fileLength)      ;the bytes left from there, 16K at most
        ld a,c
        sub l
        ld c,a
        ld a,b
        sbc a,h
        ld b,a
        ld a,b
        cp #40
        jr c,pageBytes
        ld bc,#4000
pageBytes
        pop hl
        ld l,h                  ;the block: the byte's high byte
        ld h,0
        push de
        ld a,plugin.FnRead
        call plugin.Call
        pop de
        ret c
        inc d
        jr pageNext
placed
        ld a,1
        ld (inPages),a
        or a
        ret
rowsRead
        xor a
        ld (inPages),a
        ret

; cellsBytes: HL cells' bytes (cellSize each). CF past 64K. Spoils AF, DE.
cellsBytes
        ld d,h
        ld e,l
        add hl,hl
        ret c
        add hl,hl
        ret c
        add hl,hl
        ret c
        add hl,de               ;x 9
        ret c
        ld a,(skip)
        or a
        ret z
        add hl,hl               ;x 18
        ret

; multiply: HL = A x E. Spoils AF, B, D.
multiply
        ld hl,0
        ld d,0
        ld b,8
multiplyBit
        add hl,hl
        rlca
        jr nc,multiplyNext
        add hl,de
multiplyNext
        djnz multiplyBit
        ret

; clear: the screen at HL (#4000, or page 7's at #C000) blank: pixels and attributes 0. Spoils AF, BC, DE, HL.
clear
        ld d,h
        ld e,1
        ld (hl),0
        ld bc,6911
        ldir
        ret

; draw: the view, rows top.. of the picture from column left on, to the screens (the second's in page 7). With the
; slideshow's icon on, it is put away first and back after. Spoils AF, BC, DE, HL.
draw
        call slideshow.Once
        call nz,swapIcons
        xor a
drawRow
        ld (row),a
        ld hl,viewHeight
        cp (hl)
        jr nc,drawn
        ld hl,top
        add a,(hl)
        ld e,a
        ld a,(width)
        call multiply           ;the row's first cell
        ld a,(left)
        ld e,a
        ld d,0
        add hl,de
        call cellsBytes
        ld de,HeaderSize
        add hl,de               ;its place in the file
        call fetchRow           ;HL its cells' bytes
        ld a,(phase)
        ld e,a
        ld d,0
        add hl,de
        push hl
        ld a,#40
        call cells
        pop hl
        ld a,(dual)
        or a
        jr z,drawNext
        push hl
        ld a,plugin.FnPage7
        call plugin.Call
        pop hl
        ld de,KindStandard
        add hl,de               ;the second screen's
        ld a,#C0
        call cells
drawNext
        ld a,(row)
        inc a
        jr drawRow
drawn
        call slideshow.Once
        ret z
        jp swapIcons

; fetchRow: the view's row of cells from the file's byte HL on (viewWidth cells): in the pages, copied to Row; else
; read (FnRead into Row from HL's block). Out: HL the first cell's bytes. Spoils AF, BC, DE.
fetchRow
        push hl
        ld a,(viewWidth)
        ld l,a
        ld h,0
        call cellsBytes
        ld b,h
        ld c,l                  ;the bytes
        pop hl
        ld a,(inPages)
        or a
        jr z,rowRead
        ld de,Row
        call Fetch
        ld hl,Row
        ret
rowRead
        push hl
        ld a,c                  ;from the block's start
        add a,l
        ld c,a
        jr nc,rowCount
        inc b
rowCount
        ld l,h
        ld h,0
        ld d,high Row
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        ld h,high Row           ;its low byte: the place within the first block
        ret

; cells: the row's viewWidth cells from HL (cellSize apart) to the screen at A's high byte (#40, page 7's #C0), at the
; view's line viewTop+row from column viewLeft on. Spoils AF, BC, DE, HL.
cells
        ld (base),a
        ld a,(viewTop)
        ld c,a
        ld a,(row)
        add a,c
        ld (line),a
        and #18
        ld c,a
        ld a,(base)
        or c
        ld d,a                  ;the cell's first line: base + the third
        ld a,(line)
        and 7
        rrca
        rrca
        rrca
        ld c,a
        ld a,(viewLeft)
        or c
        ld e,a                  ;+ the row in it, the column
        ld a,(viewWidth)
        ld b,a
cellNext
        push bc
        push de
        ld b,8
cellLine
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz cellLine
        ld a,(line)             ;its attribute: base + #1800 + line*32 + column
        rrca
        rrca
        rrca
        and 3
        ld c,a
        ld a,(base)
        or #18
        or c
        ld d,a
        ld a,(hl)
        ld (de),a
        inc hl
        pop de
        inc e
        ld a,(skip)             ;past the other screen's cell
        ld c,a
        ld b,0
        add hl,bc
        pop bc
        djnz cellNext
        ret

; scrollKey: a scroll key down (5 or O left, 8 or P right, 7 or Q up, 6 or A down): the view moved a cell when it can
; and drawn again; NZ while one is down. Spoils AF, BC, DE, HL.
scrollKey
        ld a,#F7                ;1..5
        in a,(slideshow.Keyboard)
        bit 4,a
        jr z,toLeft
        ld a,#DF                ;P, O, I, U, Y
        in a,(slideshow.Keyboard)
        bit 1,a
        jr z,toLeft
        bit 0,a
        jr z,toRight
        ld a,#EF                ;0, 9, 8, 7, 6
        in a,(slideshow.Keyboard)
        bit 2,a
        jr z,toRight
        bit 3,a
        jr z,toUp
        bit 4,a
        jr z,toDown
        ld a,#FB                ;Q..T
        in a,(slideshow.Keyboard)
        rra
        jr nc,toUp
        ld a,#FD                ;A..G
        in a,(slideshow.Keyboard)
        rra
        jr nc,toDown
        xor a
        ret
toLeft
        ld hl,left
        ld a,(hl)
        or a
        jr z,scrolled
        dec (hl)
        jr redraw
toRight
        ld hl,left
        ld a,(viewWidth)
        ld c,a
        ld a,(width)
        jr toEnd
toUp
        ld hl,top
        ld a,(hl)
        or a
        jr z,scrolled
        dec (hl)
        jr redraw
toDown
        ld hl,top
        ld a,(viewHeight)
        ld c,a
        ld a,(height)
toEnd
        sub c                   ;the last first cell
        cp (hl)
        jr z,scrolled
        inc (hl)
redraw
        call slideshow.WaitPageOut
        call draw
scrolled
        or 1                    ;NZ: a key down
        ret

swapIcons
        ld de,slidecell.Main
        ld hl,originalMain
        call slidecell.Swap
        ld a,(dual)
        or a
        ret z
        ld a,plugin.FnPage7
        call plugin.Call
        ld de,slidecell.Second
        ld hl,originalSecond
        jp slidecell.Swap

        define SLIDESHOW_SPACE 1
        include "../common/slideshow.asm"
        include "../common/single-screen.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
originalMain
        slideGlyph
originalSecond
        slideGlyph
width           db 0
height          db 0
cellSize        db 0
skip            db 0
dual            db 0
single          db 0
phase           db 0
fileLength      dw 0
filePages       db 0
inPages         db 0
viewWidth       db 0
viewHeight      db 0
viewLeft        db 0
viewTop         db 0
top             db 0
left            db 0
row             db 0
line            db 0
base            db 0
Image
        align 256
Bounce                          ;move.asm's 256 bytes between pages
        ds 256
Row                             ;a row of cells: 32 x 18 bytes, past a read block's start (255 at most)
        ds 4*256
Size            equ $-plugin.At+StackRoom
        assert Size <= #A300-plugin.At ;one chunk: QC's screen kept
        assert ViewWidth*KindGiga+255 <= 4*256

        savebin "VIEWCHR",plugin.At,Image-plugin.At
        endmodule
