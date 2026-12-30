; SPDX-License-Identifier: MIT (see LICENSE)
;
; BMP viewer for the Scorpion with GMX: 4, 8 and 24 bits, read in parts and shrunk to 320x200 (stream.asm), in the
; colour pairs and the pattern of the PNG viewer. A 4-bit picture that fits the screen is shown here: an uncompressed
; picture of 16 colours on the GMX screen of 640x200 with an attribute a byte, a picture's pixel two of the screen's,
; so 320x200 fill it. No palette: each colour goes to the nearest of the Spectrum's 15, or,
; far from them all, to a half-and-half mix of two of one brightness when that is nearer (the pixel's two screen pixels
; one of each, swapped on odd lines: a checkerboard); the 4 pixels of a byte take the two most frequent of one
; brightness (black either's) or a mix's two, the rest the nearer of the two. Always with the "approximately equal"
; sign. The picture's part is common/bmp.asm.
;
; Build: just build in the plugins' folder, or sjasmplus viewbmg/viewbmg.asm (writes the file VIEWBMG).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bmg

Window          equ #C000       ;the file's first 16K
StackRoom       equ 192
GmxMode         equ #7EFD       ;bit 3 the GMX graphics, bit 7 turbo, bits 6-4 the Flash bank
GmxScrollLow    equ #7AFD
GmxScrollHigh   equ #7CFD
GmxShown        equ #88         ;the graphics and turbo
Pitch           equ 80          ;a line's bytes on each plane
Normal          equ 192         ;a Spectrum colour's channel level without BRIGHT
Far             equ 16          ;the nearest colour's distance from which a mix is tried

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers|plugin.FlagTurbo,plugin.MachineGmxVideo|plugin.MachineDirectPaging,0,6
Start
        assert Start == plugin.Entry
        ld a,(Window+28)
        cp 4
        jp nz,stream.PictureView
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,stream.PictureView
        ld hl,(Window+18)
        ld de,320+1
        or a
        sbc hl,de
        jp nc,stream.PictureView
        ld hl,(Window+22)
        ld de,200+1
        or a
        sbc hl,de
        jp nc,stream.PictureView
        jp BmpLegacyStart

; Prepare: NC with the GMX screen.
Prepare
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        bit 2,l
        assert plugin.MachineGmxVideo == 4
        scf
        ret z
        ld a,h                  ;the Spectrum's mode
        and #F0
        ld (mode),a
        ret                     ;(NC: AND's)

; Show puts the picture on the screen and shows it.
Show
        ld bc,GmxMode           ;turbo while the picture is put
        ld a,(mode)
        or #80
        out (c),a
        call distances
        call nearest
        call sides
        call pairs
        ld a,1
        ld (BmpApprox),a        ;never the file's colours exactly
        ld hl,CacheU            ;no slot matches yet: slot L holds L xor 1 and 0, whose slot is L xor 1
cacheClear
        ld a,l
        xor 1
        ld (hl),a
        inc h
        ld (hl),0
        dec h
        inc l
        jr nz,cacheClear
        call BmpLines
        ld bc,GmxScrollLow
        xor a
        out (c),a
        ld b,high GmxScrollHigh
        out (c),a
        ld b,high GmxMode
        ld a,(mode)
        or GmxShown
        out (c),a
        ret

Hide
        ld bc,GmxMode
        ld a,(mode)
        out (c),a
        ret

; distances: Line's byte 16*f+k the distance of the file's colour f from the Spectrum's colour k (bit 0 blue, 1 red,
; 2 green, 3 BRIGHT), the channels' differences a quarter each. Spoils all.
distances
        ld hl,BmpPalette
        ld de,Line
distanceColour
        ld c,0                  ;k
distanceCode
        push hl
        xor a
        ld (sum),a
        ld b,1                  ;blue
        call channel
        inc hl
        ld b,4                  ;green
        call channel
        inc hl
        ld b,2                  ;red
        call channel
        ld a,(sum)
        ld (de),a
        inc e
        pop hl
        inc c
        bit 4,c
        jr z,distanceCode
        inc hl
        inc hl
        inc hl
        inc hl
        ld a,e
        or a
        jr nz,distanceColour
        ret
channel                         ;|(HL) - k's level for channel bit B| a quarter, to sum
        call level
channelSum                      ;|(HL) - A| a quarter, to sum
        push bc
        ld b,a
        ld a,(hl)
        sub b
        jr nc,channelUp
        neg
channelUp
        srl a
        srl a
        ld b,a
        ld a,(sum)
        add a,b
        ld (sum),a
        pop bc
        ret
level                           ;A the level of the Spectrum's colour C for channel bit B. Spoils F.
        ld a,c
        and b
        ret z
        ld a,c
        and 8
        ld a,Normal
        ret z
        ld a,255
        ret
mixChannel                      ;|(HL) - the level of D's and E's half-and-half for channel bit B| a quarter, to sum
        push de
        ld c,d
        call level
        ld d,a
        ld c,e
        call level
        add a,d
        rra
        pop de
        jr channelSum

; mixes: (best) the distance of the file's colour at HL (its blue) from the nearest Spectrum colour less 1: of the
; half-and-half mixes of two colours of one brightness (black either's) a nearer one gives (codes) its colours, the
; brighter in bits 7-4 (a black of BRIGHT 8). Spoils AF, BC, DE.
mixes
        ld e,1
mixHigh
        ld d,0
mixLow
        ld a,d
        or a
        jr z,mixTry
        cp 8
        jr z,mixNext
        xor e
        and 8
        jr nz,mixNext
mixTry
        push hl
        xor a
        ld (sum),a
        ld b,1                  ;blue
        call mixChannel
        inc hl
        ld b,4                  ;green
        call mixChannel
        inc hl
        ld b,2                  ;red
        call mixChannel
        pop hl
        ld a,(sum)
        ld c,a
        ld a,(best)
        cp c
        jr c,mixNext            ;of equal mixes the last: a colour and black before two colours
        ld a,c
        ld (best),a
        ld a,d
        or a
        jr nz,mixCodes
        ld a,e
        and 8
mixCodes
        ld c,a
        ld a,e
        rlca
        rlca
        rlca
        rlca
        or c
        ld (codes),a
        ld a,1
        ld (mixed),a
mixNext
        inc d
        ld a,d
        cp e
        jr c,mixLow
        inc e
        bit 4,e
        jr z,mixHigh
        ret

; nearest: Hi and Lo give a byte's left and right colours' Spectrum colours (the nearest in both halves, black 0, or a
; mix's two), HiSide and LoSide their pages in Side. Spoils all.
nearest
        ld hl,Line
        ld de,colours
nearestColour
        ld bc,#FF00             ;B the least distance, C its colour
nearestCode
        ld a,l
        and 15
        cp 8                    ;black again
        jr z,nearestNext
        ld a,(hl)
        cp b
        jr nc,nearestNext
        ld b,a
        ld a,l
        and 15
        ld c,a
nearestNext
        inc l
        ld a,l
        and 15
        jr nz,nearestCode
        ld a,c
        rlca
        rlca
        rlca
        rlca
        or c
        ld (codes),a
        ld a,b
        cp Far
        jr c,nearestKeep
        dec a                   ;a mix nearer than the nearest
        ld (best),a
        push hl
        push de
        ld a,l                  ;the file's colour's blue: BmpPalette + 4 * f, L = 16 * (f + 1)
        sub 16
        rrca
        rrca
        add a,low BmpPalette
        ld l,a
        adc a,high BmpPalette
        sub l
        ld h,a
        call mixes
        pop de
        pop hl
nearestKeep
        ld a,(codes)
        ld (de),a
        inc de
        ld a,l
        or a
        jr nz,nearestColour
        ld hl,Hi                ;u: Hi colours(u/16), Lo colours(u&15), HiSide Side+u/16, LoSide Side+u&15
nearestByte
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 15
        ld e,a
        ld d,0
        ld b,a
        ld ix,colours
        add ix,de
        ld a,(ix)
        ld (hl),a               ;Hi
        inc h
        ld a,l
        and 15
        ld c,a
        ld e,a
        ld ix,colours
        add ix,de
        ld a,(ix)
        ld (hl),a               ;Lo
        inc h
        ld a,b
        add a,high Side
        ld (hl),a               ;HiSide
        inc h
        ld a,c
        add a,high Side
        ld (hl),a               ;LoSide
        dec h
        dec h
        dec h
        inc l
        jr nz,nearestByte
        ret
        assert Lo == Hi+256 && HiSide == Lo+256 && LoSide == HiSide+256

; sides: Side's page f, byte L = paper + 16 * ink (Spectrum colours): #FF if the file's colour f is nearer to the
; ink, else 0. Spoils all.
sides
        ld de,Side
        ld h,high Line
        ld c,0                  ;the distances' row: 16 * f
sidesInk
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and 15
        or c
        ld l,a
        ld b,(hl)               ;to the ink
        ld l,c
sidesPaper
        ld a,b
        cp (hl)                 ;CF: nearer to the ink
        sbc a,a
        ld (de),a
        inc l
        inc e
        ld a,e
        and 15
        jr nz,sidesPaper
        ld a,e
        or a
        jr nz,sidesInk
        inc d
        ld a,c
        add a,16
        ld c,a
        jr nz,sidesInk
        ld hl,colours           ;a mix's two colours as ink and paper: one screen pixel each
        ld d,high Side
sidesMix
        ld a,(hl)
        ld e,a
        rlca
        rlca
        rlca
        rlca
        cp e
        jr z,sidesPure
        ld c,a
        ld a,#AA
        ld (de),a
        ld e,c
        ld (de),a
sidesPure
        inc hl
        inc d
        ld a,d
        cp high Side+16
        jr nz,sidesMix
        ret

; pairs: for byte L = paper / 16 + ink (the colours in bits 7-4), Shown's the colours shown (Side's byte), Shown+256's
; the attribute: BRIGHT the paper's, a black paper's the ink's. Spoils AF, BC, DE, HL.
pairs
        ld hl,Shown
pairsByte
        ld a,l
        and 15
        ld c,a                  ;the paper
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 15
        ld b,a                  ;the ink
        ld a,c
        or a
        jr nz,pairsBright
        ld a,b
pairsBright
        and 8
        ld d,a
        or c
        ld c,a
        ld a,b
        and 7
        or d
        ld b,a
        rlca
        rlca
        rlca
        rlca
        or c
        ld (hl),a
        inc h
        ld a,b
        and 7
        ld e,a
        ld a,c
        rlca
        rlca
        rlca                    ;BRIGHT to bit 6, the paper to bits 5-3
        or e
        ld (hl),a
        dec h
        inc l
        jr nz,pairsByte
        ret

; LineOut puts Line's 80 groups of 4 pixels on the screen's line A, a byte of the pixel plane and its attribute
; each. A group met lately comes from the cache. Spoils all but IY.
LineOut
        ld (lineY),a
        ld de,Line
group
        ld a,(de)
        ld b,a                  ;u: the left two pixels
        inc e
        ld a,(de)
        ld c,a                  ;v: the right two
        inc e
        rlca
        xor b
        ld l,a                  ;the cache's slot
        ld h,high CacheU
        ld a,(hl)
        cp b
        jr nz,miss
        inc h
        ld a,(hl)
        cp c
        jr nz,miss
        inc h
        ld b,(hl)
        inc h
        ld c,(hl)
put
        ld a,e
        rrca
        ld l,a                  ;the group's number + 1
        ld h,high Pixels
        ld (hl),b
        inc h
        ld (hl),c
        ld a,e
        cp LineSize
        jr c,group
        ld a,(lineY)
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld de,Window
        add hl,de
        ex de,hl                ;the line's address: y * 80
        push de
        ld a,3
        call plane
        ld hl,Pixels+1
        ld bc,Pitch
        ld a,(lineY)
        rra
        jr nc,evenLine
        ld a,(mixed)
        or a
        jr z,evenLine
        ld ixl,c
swapPixels                      ;an odd line: a pixel's two screen pixels swapped (a mix's checkerboard)
        ld a,(hl)
        ld c,a
        rrca
        xor c
        and #55
        ld b,a
        add a,a
        or b
        xor c
        ld (de),a
        inc hl
        inc de
        dec ixl
        jr nz,swapPixels
        jr attributesOut
evenLine
        ldir
attributesOut
        pop de
        ld a,7
        call plane
        ld hl,Attributes+1
        ld bc,Pitch
        ldir
        ret
        assert LineSize == Pitch*2

; plane: the GMX screen's plane at #C000, A 3 the pixels (bank #39), 7 the attributes (bank #79). Spoils A, BC.
plane
        ld bc,#DFFD
        out (c),a
        ld a,#10
        ld b,#1F
        out (c),a
        inc a
        ld b,#7F
        out (c),a
        ret

; try: a colour R (its bits 7-4) of the paper's brightness or black, not the paper's, is the ink.
        macro try r
        ld a,r
        and #F0
        cp h
        jr z,1F
        ld l,a
        or a
        jr z,ink
        xor h
        jp p,ink
1
        endm

; other: a colour R (its bits 7-4) not the paper's is the ink.
        macro other r
        ld a,r
        and #F0
        cp h
        ld l,a
        jr nz,ink
        endm

miss                            ;B u, C v, E past them, L the slot
        push hl
        ld a,e
        ld ixh,a
        ld h,high Hi
        ld l,b
        ld d,(hl)               ;the 4 pixels' colours D, E, B, C (bits 7-4, BRIGHT bit 7, black 0)
        ld l,c
        ld a,(hl)
        inc h
        ld l,b
        ld e,(hl)
        ld l,c
        ld c,(hl)
        ld b,a
        ld a,d                  ;the paper: the first of the most frequent
        cp e
        jr z,paper
        cp b
        jr z,paper
        cp c
        jr z,paper
        ld a,e
        cp b
        jr z,paper
        cp c
        jr z,paper
        ld a,b
        cp c
        jr z,paper
        ld a,d
paper
        ld h,a
        rlca
        rlca
        rlca
        rlca
        cp h
        jr z,paperPure
        and #F0                 ;a mix: its two
        ld l,a
        ld a,h
        and #F0
        ld h,a
        jr ink
paperPure
        and #F0
        ld h,a
        jr z,anyInk
        try d                   ;the ink: the first other of the paper's brightness or black, else the first other
        try e
        try b
        try c
anyInk
        other d
        other e
        other b
        other c
        ld l,h                  ;one colour
ink
        ld a,h                  ;the colours shown and the attribute
        rrca
        rrca
        rrca
        rrca
        or l
        ld l,a
        ld h,high Shown
        ld e,(hl)               ;Side's byte
        inc h
        ld a,(hl)
        ld ixl,a
        ld a,ixh
        ld l,a
        ld h,high Line
        dec l
        ld d,(hl)               ;v
        dec l
        ld b,(hl)               ;u
        ld l,b
        ld h,high HiSide
        ld h,(hl)
        ld l,e
        ld a,(hl)
        and #C0
        ld c,a
        ld l,b
        ld h,high LoSide
        ld h,(hl)
        ld l,e
        ld a,(hl)
        and #30
        or c
        ld c,a
        ld l,d
        ld h,high HiSide
        ld h,(hl)
        ld l,e
        ld a,(hl)
        and #0C
        or c
        ld c,a
        ld l,d
        ld h,high LoSide
        ld h,(hl)
        ld l,e
        ld a,(hl)
        and #03
        or c
        ld c,a                  ;the pixels, the ink's 1
        pop hl
        ld (hl),b
        inc h
        ld (hl),d
        inc h
        ld (hl),c
        inc h
        ld a,ixl
        ld (hl),a
        ld b,c
        ld c,a
        ld d,high Line
        ld a,ixh
        ld e,a
        jp put

        include "../common/bmp.asm"
        include "../common/bmp-legacy.asm"
ScreenWidth     dw 320
ScreenHeight    dw 200
mode            db 0
lineY           db 0
sum             db 0
best            db 0
codes           db 0
mixed           db 0            ;1: a colour is a mix
colours         ds 16           ;the file's colours' Spectrum colours: the nearest in both halves, or a mix's two
        include "stream.asm"
Image
Line            equ (Image+255)&#FF00
Pixels          equ Line+256    ;a line's pixels and attributes, a group's at its number + 1
Attributes      equ Pixels+256
Hi              equ Attributes+256
Lo              equ Hi+256
HiSide          equ Lo+256
LoSide          equ HiSide+256
CacheU          equ LoSide+256  ;the cache's slots: u, v, the pixels, the attribute
CacheV          equ CacheU+256
CachePixels     equ CacheV+256
CacheAttributes equ CachePixels+256
Shown           equ CacheAttributes+256 ;and the attributes
Side            equ Shown+512   ;16 pages
Size            equ Side+16*256+StackRoom-plugin.At

        assert Size <= plugin.SizeMost
        savebin "VIEWBMG",plugin.At,Image-plugin.At
        endmodule
