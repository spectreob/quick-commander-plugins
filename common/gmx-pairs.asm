; SPDX-License-Identifier: MIT (see LICENSE)
;
; GMX output: a BGR line, two Spectrum colours per four picture pixels and an 8x4 screen pattern.
; DrawLine takes DE, the picture row; Ready makes the colour tables.
; The viewer supplies the picture geometry, WorkPage, FastMove and the memory layout.

; Ready: the tables; a copy of them for MemoryIn
Ready
        ld hl,Weights
        ld d,6
        ld e,3
        call weightTable        ;(v+3)/6
        ld de,2*256
        call weightTable
        ld de,3*256+1
        call weightTable
        ld de,4*256
        call weightTable
        assert Quarters == Weights+3*256 && PairLevels == Quarters+256
        ld c,1                  ;the levels 0..7 of blue in bits 2-0, of green in bits 5-3, of red in bits 7-6 and 0
        call levelTable
        ld c,8
        call levelTable
        ld c,64
        call levelTable
        ld a,PageLine
        call WorkPage
        ld hl,WorkChanged
        ld de,Window+WorkChanged
        ld bc,WorkSize-WorkChanged
        jp FastMove
weightTable                     ;the page H: (L+E)/D. Out: H the next page
        ld c,0
weightNext
        ld (hl),c
        inc e
        ld a,e
        cp d
        jr nz,weightSame
        ld e,0
        inc c
weightSame
        inc l
        jr nz,weightNext
        inc h
        ret
levelTable                      ;the page H: C for each intensity: (L+19)*7/255, 7 at most. Out: H the next page
        ld b,7
        ld de,19*7              ;E over the intensity's 255ths, D the intensity's part
levelNext
        ld (hl),d
        inc l
        jr z,levelsDone
        ld a,e
        add a,7
        ld e,a
        jr c,levelUp
        cp 255
        jr c,levelNext
levelUp
        inc e                   ;less 255
        inc b
        dec b
        jr z,levelNext
        dec b
        ld a,d
        add a,c
        adc a,0                 ;(red's fourth intensity: bit 0)
        ld d,a
        jr levelNext
levelsDone
        inc h
        ret

; DrawLine: the picture's line DE is at PictureLine, its page in: to the screen
DrawLine
        ld a,d
        or e
        push de
        call z,firstLine
        pop de
        ld a,e
        and 3
        add a,a
        add a,a
        add a,a
        ld (thresholdRow),a
        ld a,(PictureTop)
        add a,e
        ld l,a
        ld h,0
        add hl,hl               ;*80
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld a,(leftByte)
        ld e,a
        ld d,high Window
        add hl,de
        push hl
        ld hl,(PictureWide)     ;the groups of 4: the last one's pixels past the picture are black (PicturePlace)
        inc hl
        inc hl
        inc hl
        srl h
        rr l
        srl h
        rr l
        ld a,l
        ld (lineBytes),a
        ld iyl,a
        exx
        ld de,Pixels
        exx
        ld a,PageLine
        call WorkPage
        ld hl,PictureLine
        jr groupOut

        macro groupSum          ;the 4 pixels' quarters: B blue's, C green's, IXL red's
        ld e,(hl)
        inc hl
        ld a,(de)
        ld b,a
        ld e,(hl)
        inc hl
        ld a,(de)
        ld c,a
        ld e,(hl)
        inc hl
        ld a,(de)
        ld ixl,a
        dup 3
        ld e,(hl)
        inc hl
        ld a,(de)
        add a,b
        ld b,a
        ld e,(hl)
        inc hl
        ld a,(de)
        add a,c
        ld c,a
        ld e,(hl)
        inc hl
        ld a,(de)
        add a,ixl
        ld ixl,a
        edup
        endm
groupPlain                      ;one colour, the attribute's paper
        exx
        ld c,0
groupDone                       ;C' the pixels
        ld a,c
        ld (de),a
        inc e
        exx
        dec iyl
        jp z,lineReady
groupOut
        push hl
        ld d,high Quarters
        groupSum
        or c                    ;(A red's)
        or b
        jr nz,groupLit
        pop de                  ;black: HL is past it
        exx
        ld c,a
        inc d
        ld (de),a
        dec d
        jr groupDone
groupLit
        inc d
        assert PairLevels == Quarters+256
        ld e,b
        ld a,(de)
        ld b,a
        inc d
        ld e,c
        ld a,(de)
        or b
        ld b,a
        inc d
        ld e,ixl
        ld a,(de)
        ld c,a
        and #C0
        or b
        ld e,a
        ld a,c
        and 1
        add a,high pairs
        ld d,a
        ld a,(de)               ;the attribute
        exx
        inc d
        ld (de),a
        dec d
        exx
        ld e,a
        rlca
        rlca
        and 1
        add a,high thresholds
        ld c,a
        ld d,high ways
        ld a,(de)
        or a
        jr z,groupOne
        ld b,a
thresholdRow equ $+1
        or 0
        exx
        ld l,a
        exx
        ld a,c
        exx
        ld h,a
        exx
        ld a,b
        rrca
        rrca
        rrca
        rrca
        or low wayStarts
        ld l,a
        ld h,high wayStarts
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        jp (hl)
groupOne
        pop de
        jp groupPlain

; For each set of channels in which the two colours differ (bit 0 blue, 1 red, 2 green): the 4 pixels' light in them
; against the thresholds. A screen pixel is the darker colour's, the ink's, if there is less.
        macro wayChannel set,bit,page
        if (set)&(bit)
        ld e,(hl)
        inc hl
        ld d,page
        ld a,(de)
        if first == 0
        add a,b
        endif
first=0
rest=rest&~(bit)
        if rest != 0
        ld b,a
        endif
        else
        inc hl
        endif
        endm
        macro wayOf set
        pop hl
        dup 4
first=1
rest=set
        wayChannel set,1,high Weights
        wayChannel set,4,high Weights+1
        wayChannel set,2,high Weights+2
        exx
        cp (hl)
        rl c
        inc l
        cp (hl)
        rl c
        inc l
        exx
        edup
        exx
        jp groupDone
        endm
way1
        wayOf 1
way2
        wayOf 2
way3
        wayOf 3
way4
        wayOf 4
way5
        wayOf 5
way6
        wayOf 6
way7
        wayOf 7

lineReady                       ;the line's bytes to the screen's planes
        ld a,PixelPlane
        call BoardPage
        pop de
        push de
        ld hl,Pixels
        call lineOut
        ld a,ColourPlane
        call BoardPage
        pop de
        ld hl,Attributes
lineOut
        ld bc,(lineBytes)
        ldir
Finish
        ret

; firstLine: the black screen, shown
firstLine
        call PicturePlace
        ld a,(PictureLeft+1)        ;(PictureLeft is under 512: a byte of the screen has 4 pixels)
        rra
        ld a,(PictureLeft)
        rra
        rra
        and #7F
        ld (leftByte),a
        ld a,PixelPlane
        call blackPlane
        ld a,ColourPlane
        call blackPlane
        ld a,1
        ld (PictureOn),a
; ScreenOn: the picture's screen; ScreenOff: the Spectrum's
ScreenOn
        ld bc,GmxScrollLow
        xor a
        out (c),a
        ld b,high GmxScrollHigh
        out (c),a
        ld a,(Mode)
        or GmxShown
modeOut
        ld bc,GmxMode
        out (c),a
        ret
ScreenOff
        ld a,(Mode)
        jr modeOut
blackPlane
        call BoardPage
        ld hl,Window
        ld de,Window+1
        ld bc,Pitch*ScreenHigh-1
        ld (hl),0
        jp FastMove

Mode            db 0            ;#7EFD for the Spectrum's screen
leftByte        db 0
lineBytes       dw 0

        align 256
pairs
        include "../viewpng/pairs.asm"     ;2 pages: by the levels of red, green and blue the attribute: the ink the darker colour
        assert $ == pairs+512
; By the colours' brightness (the page), the channels in which they differ (32 bytes each), the line's 2 bits (8) and
; the screen's pixel in its byte: the least light for the lighter colour, in 255ths of all the light with BRIGHT
        macro thresholdOf intensity,parts,place,half
        db ((place)*4+(half)*2+1)*(intensity)*(parts)/(64*6)+1
        endm
        macro thresholdLine intensity,parts,a,b,c,d
        thresholdOf intensity,parts,a,0
        thresholdOf intensity,parts,b,0
        thresholdOf intensity,parts,c,0
        thresholdOf intensity,parts,d,0
        thresholdOf intensity,parts,a,1
        thresholdOf intensity,parts,b,1
        thresholdOf intensity,parts,c,1
        thresholdOf intensity,parts,d,1
        endm
        macro thresholdSet intensity,parts
        thresholdLine intensity,parts,0,8,2,10
        thresholdLine intensity,parts,12,4,14,6
        thresholdLine intensity,parts,3,11,1,9
        thresholdLine intensity,parts,15,7,13,5
        endm
        macro thresholdPage intensity
        ds 32
        thresholdSet intensity,1
        thresholdSet intensity,2
        thresholdSet intensity,3
        thresholdSet intensity,3
        thresholdSet intensity,4
        thresholdSet intensity,5
        thresholdSet intensity,6
        endm
thresholds
        thresholdPage 192
        thresholdPage 255
        assert $ == thresholds+512
ways                            ;by the attribute: 32 times the channels in which ink and paper differ
.at=0
        dup 128
        db 32*(((.at>>3)^.at)&7)
.at=.at+1
        edup
wayStarts
        dw 0,way1,way2,way3,way4,way5,way6,way7
Physical        ds PagesNeeded  ;the work pages' numbers on the board
