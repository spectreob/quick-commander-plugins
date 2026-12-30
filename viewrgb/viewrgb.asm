; SPDX-License-Identifier: MIT (see LICENSE)
;
; Tricolor pictures, a QC plugin (ViewRGB: the links 18432- (any file of 18432 bytes no other plugin took), RGB, BRG, 3
; and 888, MENU.INI): three screens' pixels, 6144 bytes each as the screen has them, red, green and blue (BRG's
; blue, red and green), a pixel's colour the three bits (all of them bright, none black); shown near enough on a plain
; screen: in each cell its two colours most used are its ink and its paper (bright), a pixel of another colour takes
; the nearer of the two (by its bits differing; a tie the first's); a cell of two colours at most is as it was. The
; "approximately equal" sign in the bottom right corner tells it (../common/approx.asm).
; L switches the slideshow. Enter, 0 and the slideshow advance to the next file. Another key goes back to QC.
;
; Build: just build in the plugins' folder, or sjasmplus viewrgb/viewrgb.asm (writes the file VIEWRGB).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module tri

Window          equ #C000       ;the file's first 16K: the first and the second screens' pixels at once
LayerSize       equ 6144
FileSize        equ 3*LayerSize
BounceSize      equ #300
StackRoom       equ 96          ;our calls, QC's FnRead, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2) ;its length alone (a link of an extension may send another file)
        or a
        jp nz,notMine
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (packedLeft),hl
        ld de,-FileSize
        add hl,de
        ld a,h
        or l
        jr z,lengthTaken
        ld a,(ix+plugin.BlockExtension) ;another length: a packed .888 read by FnRead (not one in the pages)
        cp "8"
        jp nz,notMine
        cp (ix+plugin.BlockExtension+1)
        jp nz,notMine
        cp (ix+plugin.BlockExtension+2)
        jp nz,notMine
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jp z,notMine
        ld a,1
        ld (packed),a
lengthTaken
        ld hl,high Window*256+high (Window+LayerSize) ;red, green
        ld a,high LayerBuffer   ;blue
        ld b,(ix+plugin.BlockExtension)
        ld c,(ix+plugin.BlockExtension+1)
        ld e,(ix+plugin.BlockExtension+2)
        ld d,a
        ld a,b                  ;BRG: blue, red, green
        and #DF
        cp "B"
        jr nz,orderSet
        ld a,c
        and #DF
        cp "R"
        jr nz,orderSet
        ld a,e
        and #DF
        cp "G"
        jr nz,orderSet
        ld hl,high (Window+LayerSize)*256+high LayerBuffer
        ld d,high Window
orderSet
        ld a,h
        ld (redAt),a
        ld a,l
        ld (greenAt),a
        ld a,d
        ld (blueAt),a
        ld a,(packed)
        or a
        jr z,notPacked
        call depack888
        ld a,(readFailed)
        or a
        jp nz,leaveError
        jr thirdKept
notPacked
        ld a,(ix+plugin.BlockEsx) ;the third screen's pixels to LayerBuffer
        cp plugin.InPages
        jr z,thirdPaged
        ld hl,2*LayerSize/256
        ld bc,LayerSize
        ld d,high LayerBuffer
        ld a,plugin.FnRead
        call plugin.Call
        jp c,leaveError
        jr thirdKept
thirdPaged
        ld hl,2*LayerSize       ;its place in the pages
        ld bc,LayerSize
        ld de,LayerBuffer
        call Fetch
        xor a
        call PageIn
thirdKept
        call onesMake
        ld hl,0                 ;the cell: L its place in the third, H the third (0..2)
cellNext
        push hl
        call cell
        pop hl
        inc l
        jr nz,cellNext
        inc h
        ld a,h
        cp 3
        jr c,cellNext
        ld h,#40
        call ApproxSign
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcon
waitIn
        call slideshow.WaitPageIn
waitFrame
        ei
        halt
        call slideshow.RawKey
        jr z,noKey
        call slideshow.WaitPageOut
        cp "l"
        jp nz,slideshow.ExitKey
        call slideshow.Toggle
        call swapIcon
        jr waitIn
noKey
        call slideshow.Expired
        jr nc,waitIn
        ld a,13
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

errorText
        db "Can't read the picture.",0
; depack888 unpacks a .888 (Alone Coder's 8 Color Editor) to the three screens (redAt, greenAt, blueAt): the cells of 8x8
; pixels in the screen's order, each a bit stream's (the bits from a byte's top; the next byte taken when one is due):
; 3 bits N; N 0: the cell's 8 lines as they are, 3 bytes each (red, green, blue) from the bytes past the stream's byte
; in use; N 1: the cell before's colours; N 2..7: N-1 colours of 3 bits (blue, red, green from bit 0; the last read the
; first), then each pixel's colour by its number in their count's code (colourCode). The file comes by FnRead BounceSize bytes
; at a time to Bounce (packedLeft, packedBlock); a read failed sets readFailed. Spoils all.
depack888
        ld hl,0
        ld (packedBlock),hl
        call refill
        ld c,#80                ;the bit buffer: empty (its marker alone)
        exx
        ld hl,0                 ;H' the third's 8 lines and the line, L' the cell
        ld c,1                  ;the line's bytes: E' blue, D' red, C' green (its marker)
        exx
cell888
        ld b,3
        call bits
        or a
        jr z,rawCell
        dec a
        jr z,colours888
        ld (colourCount),a
        ld d,a                  ;the colours, the last read the first (C the bit buffer: D counts)
        add a,low palette-1
paletteFill
        ld (paletteAt),a
        ld b,3
        call bits
paletteAt equ $+1
        ld (palette),a
        ld a,(paletteAt)
        dec a
        dec d
        jr nz,paletteFill
colours888
        ld d,64
pixel888
        call colourCode
        add a,low palette
        ld (colourAt),a
colourAt equ $+1
        ld a,(palette)
        exx
        rra
        rl e                    ;blue
        rra
        rl d                    ;red
        rra
        rl c                    ;green
        call c,lineDone
        exx
        dec d
        jr nz,pixel888
cellDone
        exx
        inc l
        jr z,cellsThird         ;the third's last cell: the next third's first line
        ld a,h
        sub 8
        ld h,a
cellsThird
        ld a,h
        exx
        cp 3*8
        jr c,cell888
        ret
rawCell
        ld d,8
rawLine
        call getByte
        exx
        ld d,a
        exx
        call getByte
        exx
        ld c,a
        exx
        call getByte
        exx
        ld e,a
        call lineDone
        exx
        dec d
        jr nz,rawLine
        jr cellDone
        assert high palette == high (palette+5)

; lineDone writes the line's bytes (E' blue, D' red, C' green; the registers' set in) to the screens at H'L', then the
; next line, C' its marker. Spoils AF.
lineDone
        push hl
        ld a,(blueAt)
        add a,h
        ld h,a
        ld (hl),e
        pop hl
        push hl
        ld a,(redAt)
        add a,h
        ld h,a
        ld (hl),d
        pop hl
        push hl
        ld a,(greenAt)
        add a,h
        ld h,a
        ld (hl),c
        pop hl
        inc h
        ld c,1
        ret

; colourCode: A the pixel's colour number in the code of colourCount colours (1: none; 2: a bit; 3: 0, 10, 11; 4: 2
; bits; 5: 00..10, 110, 111; 6: 00, 01, 100..111). Spoils B, E.
colourCode
        ld a,(colourCount)
        dec a
        ret z
        ld b,1
        dec a
        jr z,bits
        dec a
        jr z,code3
        inc b
        dec a
        jr z,bits
        dec a
        jr z,code5
        call bits               ;6
        cp 2
        ret c
        dec e
        jr bitMore
code5
        call bits
        cp 3
        ret c
        call bitMore
        sub 3
        ret
code3
        call bits
        or a
        ret z
        call bitMore
        dec a
        ret

; bits: A and E the next B bits; bitMore: E's with a bit more past them. Spoils F, B.
bitMore
        ld b,1
        jr bitNext
bits
        ld e,0
bitNext
        sla c
        call z,bitByte
        rl e
        djnz bitNext
        ld a,e
        ret
bitByte                         ;the stream's next byte: its top bit (CF), the rest and the marker in C
        call getByte
        scf
        rla
        ld c,a
        ret

; getByte: A the next byte. Refill at the end of the buffer. Spoils AF, HL.
getByte
        ld a,(hl)
        inc l
        ret nz
        inc h
        push af
        ld a,h
        cp high (Bounce+BounceSize)
        call z,refill
        pop af
        ret

; Refill with the next BounceSize bytes or the remaining bytes at EOF. Out: HL Bounce. Keeps BC, DE and the other set.
refill
        push bc
        push de
        exx
        push bc
        push de
        push hl
        exx
        ld hl,(packedLeft)
        ld a,h
        or l
        jr z,refilled
        ld bc,BounceSize
        ld a,h
        cp high BounceSize
        jr nc,refillBlock
        ld c,l
        ld b,h
refillBlock
        or a
        sbc hl,bc
        ld (packedLeft),hl
        ld hl,(packedBlock)
        ld d,high Bounce
        ld a,plugin.FnRead
        call plugin.Call
        ld (packedBlock),hl
        jr nc,refilled
        ld a,1
        ld (readFailed),a
refilled
        exx
        pop hl
        pop de
        pop bc
        exx
        pop de
        pop bc
        ld hl,Bounce
        ret

packed          db 0            ;a packed .888
readFailed      db 0
packedLeft      dw 0            ;the file's bytes not read yet
packedBlock     dw 0            ;the next block number
colourCount     db 0            ;a cell's colours (1..6)
palette         ds 6            ;their colours, the first's number 0
redAt           db 0            ;the screens' pixels' high bytes: red's, green's, blue's
greenAt         db 0
blueAt          db 0

; cell shows the cell L of the third H: its lines' masks of each colour (masksMake) and the colours counted, the two
; most (most), its lines' pixels to them and its attribute. Spoils all but IY.
cell
        ld a,h
        add a,a
        add a,a
        add a,a
        ld (third),a            ;H*8: the third's pixels' high byte past a screen's
        ld a,l
        ld (place),a
        ld a,h
        add a,high #5800
        ld (attrAt+1),a
        ld a,l
        ld (attrAt),a
        ld hl,counts
        ld b,8
countsClear
        ld (hl),0
        inc hl
        djnz countsClear
        ld hl,cellMasks
        ld (maskAt),hl
        xor a
cellLine
        ld (lineK),a
        call masksMake
        ld a,(lineK)
        inc a
        cp 8
        jr c,cellLine
        ld hl,counts
        call most
        ld (first),a
        ld e,a
        ld d,0
        ld hl,counts
        add hl,de
        ld (hl),0               ;(its count gone for the second)
        ld hl,counts
        call most
        ld e,a
        ld d,0
        ld hl,counts
        add hl,de
        ld c,a
        ld a,(hl)
        or a
        ld a,c
        jr nz,secondSet
        ld a,(first)            ;one colour alone: both the first
secondSet
        ld (second),a
        ld a,(first)            ;near: bit c set for a colour c nearer the first (its bits differing; a tie the first's)
        ld e,a
        ld a,(second)
        ld d,a
        ld hl,near
        ld c,0
nearNext
        ld a,c
        xor e
        call bits3
        ld b,a
        ld a,c
        xor d
        call bits3
        cp b                    ;CF: the second nearer
        ccf
        rr (hl)
        inc c
        bit 3,c
        jr z,nearNext
        ld hl,cellMasks         ;the lines: the masks of the near colours set
        xor a
remapLine
        ld (lineK),a
        ld a,(near)
        ld c,a
        ld b,8
        ld d,0
remapMask
        rr c
        jr nc,remapSkip
        ld a,d
        or (hl)
        ld d,a
remapSkip
        inc hl
        djnz remapMask
        ld a,(third)
        ld e,a
        ld a,(lineK)
        add a,e
        add a,high #4000
        ld b,a
        ld a,(place)
        ld c,a
        ld a,d
        ld (bc),a
        ld a,(lineK)
        inc a
        cp 8
        jr c,remapLine
        ld a,(second)           ;the attribute: ink the first, paper the second, bright
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,(first)
        or b
        or #40
attrAt equ $+1
        ld (0),a
        ret

; masksMake: the line lineK's 8 masks (the pixels of colour c: bit 0 blue, 1 red, 2 green) to maskAt on, each
; colour's pixels counted. Spoils AF, BC, DE, HL, IX.
masksMake
        ld a,(place)
        ld e,a
        ld a,(third)
        ld b,a
        ld a,(lineK)
        add a,b
        ld b,a                  ;the line's high byte past a screen's
        ld a,(redAt)
        add a,b
        ld d,a
        ld a,(de)
        ld (red),a
        ld a,(greenAt)
        add a,b
        ld d,a
        ld a,(de)
        ld (green),a
        ld a,(blueAt)
        add a,b
        ld d,a
        ld a,(de)
        ld (blue),a
        ld a,(red)              ;red and green's four: D neither, E red, H green, L both
        ld b,a
        cpl
        ld h,a
        ld a,(green)
        ld c,a
        cpl
        ld l,a
        and h
        ld d,a
        ld a,l
        and b
        ld e,a
        ld a,c
        and h
        ld h,a
        ld a,c
        and b
        ld l,a
        ld a,(blue)             ;B blue, C not
        ld b,a
        cpl
        ld c,a
        push hl
        ld hl,(maskAt)
        ld a,d
        and c
        ld (hl),a
        inc hl
        ld a,d
        and b
        ld (hl),a
        inc hl
        ld a,e
        and c
        ld (hl),a
        inc hl
        ld a,e
        and b
        ld (hl),a
        inc hl
        pop de                  ;D green, E both
        ld a,d
        and c
        ld (hl),a
        inc hl
        ld a,d
        and b
        ld (hl),a
        inc hl
        ld a,e
        and c
        ld (hl),a
        inc hl
        ld a,e
        and b
        ld (hl),a
        inc hl
        ld (maskAt),hl
        ld de,-8                ;the counts: each mask's pixels
        add hl,de
        ld ix,counts
        ld b,high Ones
        ld c,(hl)
        ld a,(bc)
        add a,(ix+0)
        ld (ix+0),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+1)
        ld (ix+1),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+2)
        ld (ix+2),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+3)
        ld (ix+3),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+4)
        ld (ix+4),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+5)
        ld (ix+5),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+6)
        ld (ix+6),a
        inc hl
        ld c,(hl)
        ld a,(bc)
        add a,(ix+7)
        ld (ix+7),a
        ret

; bits3: A = the bits set of A's low 3. Spoils F.
bits3
        push hl
        and 7
        ld hl,bitsOf
        add a,l
        ld l,a
        jr nc,bitsAt
        inc h
bitsAt
        ld a,(hl)
        pop hl
        ret
bitsOf
        db 0,1,1,2,1,2,2,3

; most: A = the colour (0..7) of the most count at HL's 8 (the first of equal ones). Spoils F, BC, DE, HL.
most
        ld bc,8*256             ;B the colours, C the most
        ld de,0                 ;E its colour, D the colour looked at
mostNext
        ld a,(hl)
        inc hl
        cp c
        jr c,mostLess
        jr z,mostLess
        ld c,a
        ld e,d
mostLess
        inc d
        djnz mostNext
        ld a,e
        ret

; onesMake: Ones, a byte's bits set. Spoils AF, BC, HL.
onesMake
        ld hl,Ones
onesNext
        ld c,l
        ld b,8
        xor a
onesBit
        rl c
        adc a,0
        djnz onesBit
        ld (hl),a
        inc l
        jr nz,onesNext
        ret

swapIcon
        ld de,slidecell.Main
        ld hl,originalCell
        jp slidecell.Swap

third           db 0
place           db 0
red             db 0
green           db 0
blue            db 0
first           db 0
second          db 0
counts          ds 8
near            db 0            ;bit c: colour c nearer the first
lineK           db 0
maskAt          dw 0
cellMasks       ds 64           ;the cell's lines' masks, 8 a line

        include "../common/slideshow.asm"
        include "../common/approx.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
originalCell
        slideGlyph
        endmodule
CodeEnd
        module tri
        align 256
Ones                            ;build the popcount table after the input has been read
Bounce                          ;packed input, or move.asm's 256 bytes between pages
        ds BounceSize
LayerBuffer                     ;the third screen's pixels
        ds LayerSize
        endmodule
DataEnd
Size            equ DataEnd-plugin.At+tri.StackRoom
        assert Size <= #A300-plugin.At ;one chunk: QC's screen kept

        savebin "VIEWRGB",plugin.At,CodeEnd-plugin.At
