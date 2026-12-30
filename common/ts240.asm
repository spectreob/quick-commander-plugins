; SPDX-License-Identifier: MIT (see LICENSE)
;
; TS-Conf 320x200 output: a BGR line, 240 palette colours and a 4x4 pattern.
; DrawLine takes DE, the picture row; Ready makes the channel tables.
; PictureLine, PictureWide, PictureLeft, PictureTop, PictureOn, PicturePlace and FastMove are supplied by the viewer.

; Ready: by each byte its level's part of the colour's number: pages for blue, green, red
Ready
        ld hl,Levels
        ld bc,(Blues-1)*256+1
        call channelLevels
        ld bc,(Greens-1)*256+Blues
        call channelLevels
        ld bc,(Reds-1)*256+Greens*Blues
channelLevels                   ;the page H: C for each of B levels over 0. Out: H the next page
        ld de,0                 ;E the part, D what is over it
levelNext
        ld (hl),e
        inc l
        jr z,levelsDone
        ld a,d
        add a,b
        ld d,a
        jr c,levelUp
        cp 255
        jr c,levelNext
levelUp
        inc d                   ;less 255
        ld a,e
        add a,c
        ld e,a
        jr levelNext
levelsDone
        inc h
        ret

; DrawLine: the picture's line DE is at PictureLine: to the screen
DrawLine
        ld a,d
        or e
        push de
        call z,firstLine
        pop de
        ld a,(PictureTop)
        add a,e
        ld d,a                  ;the screen's line
        rlca
        rlca
        rlca
        and 7
        add a,Plane
        ld bc,Page3
        out (c),a
        ld a,d
        and 31
        add a,a
        add a,high Window
        ld hl,(PictureLeft)
        add a,h
        ld h,a
        push hl
        ld a,e                  ;the pattern's row
        and 3
        add a,a
        add a,a
        ld l,a
        add a,a
        add a,l
        ld l,a
        ld h,0
        ld de,thresholds
        add hl,de
        macro channelThreshold place
        ld a,(hl)
        inc hl
        ld (place+1),a
        endm
        channelThreshold blue0
        channelThreshold green0
        channelThreshold red0
        channelThreshold blue1
        channelThreshold green1
        channelThreshold red1
        channelThreshold blue2
        channelThreshold green2
        channelThreshold red2
        channelThreshold blue3
        channelThreshold green3
        channelThreshold red3
        ld hl,(PictureWide)     ;the groups of 4: the last one's pixels past the picture are black (PicturePlace)
        inc hl
        inc hl
        inc hl
        srl h
        rr l
        srl h
        rr l
        ld a,l
        exx
        pop hl
        exx
        ld hl,PictureLine
        ld d,high Levels
        ld b,a

        macro channelPart       ;A = the byte's level's part of the number
        jr nc,.in
        ld a,#FF
.in
        ld e,a
        ld a,(de)
        endm
        macro pixelOut blue,green,red
        ld a,(hl)
        inc hl
blue
        add a,0
        channelPart
        ld c,a
        inc d
        ld a,(hl)
        inc hl
green
        add a,0
        channelPart
        add a,c
        ld c,a
        inc d
        ld a,(hl)
        inc hl
red
        add a,0
        channelPart
        add a,c
        dec d
        dec d
        exx
        ld (hl),a
        inc hl
        exx
        endm
groupOut
        pixelOut blue0,green0,red0
        pixelOut blue1,green1,red1
        pixelOut blue2,green2,red2
        pixelOut blue3,green3,red3
        dec b
        jp nz,groupOut
Finish
        ret

; firstLine: the palette, the black screen, shown
firstLine
        call PicturePlace
        ld a,Plane
        ld bc,Page3
        out (c),a
        ld b,high FMaps
        ld a,#10|(Window>>12)
        out (c),a
        ld hl,Window            ;the palette's colours: a word each, red bits 14-10, green 9-5, blue 4-0
        ld c,0
redNext
        ld b,0
greenNext
        ld e,0
blueNext
        push de
        ld d,0
        ld ix,blueLevels
        add ix,de
        ld a,(ix+0)
        ld e,b
        ld ix,greenLevels
        add ix,de
        ld e,(ix+0)             ;3 bits of green to the low byte, 2 to the high one
        rrc e
        rrc e
        rrc e
        ld d,a
        ld a,e
        and #E0
        or d
        ld (hl),a
        inc hl
        ld a,e
        and 3
        ld (hl),a
        ld e,c
        ld d,0
        ld ix,redLevels
        add ix,de
        ld a,(ix+0)
        add a,a
        add a,a
        or (hl)
        ld (hl),a
        inc hl
        pop de
        inc e
        ld a,e
        cp Blues
        jr nz,blueNext
        inc b
        ld a,b
        cp Greens
        jr nz,greenNext
        inc c
        ld a,c
        cp Reds
        jr nz,redNext
        ld bc,FMaps
        xor a
        out (c),a
        ld a,Plane
clearPlane
        push af
        ld bc,Page3
        out (c),a
        ld hl,Window
        ld de,Window+1
        ld bc,#3FFF
        ld (hl),0
        call FastMove
        pop af
        inc a
        cp Plane+PlanePages
        jr nz,clearPlane
        ld a,1
        ld (PictureOn),a
; ScreenOn: the picture's screen; ScreenOff: the Spectrum's
ScreenOn
        ld bc,GXOffset          ;the offsets 0
        xor a
        out (c),a
        inc b
        out (c),a
        inc b
        out (c),a
        inc b
        out (c),a
        ld b,high VPage
        ld a,Plane
        out (c),a
        dec b
        assert high VPage == high VConfig+1
        ld a,ScreenMode
        out (c),a
        ret

ScreenOff
        ld bc,VConfig
        xor a
        out (c),a
        inc b
        ld a,5
        out (c),a
        ret

        macro levelRow steps    ;the palette's levels
.at=0
        dup steps
        db (.at*Brightest*2+steps-1)/(2*(steps-1))
.at=.at+1
        edup
        endm
blueLevels      levelRow Blues
greenLevels     levelRow Greens
redLevels       levelRow Reds

; By the pattern's row and column what is added to blue, green and red: a part of the step between two levels
        macro thresholdOf place
        db ((place)*2+1)*255/(32*(Blues-1)),((place)*2+1)*255/(32*(Greens-1)),((place)*2+1)*255/(32*(Reds-1))
        endm
        macro thresholdRow a,b,c,d
        thresholdOf a
        thresholdOf b
        thresholdOf c
        thresholdOf d
        endm
thresholds
        thresholdRow 0,8,2,10
        thresholdRow 12,4,14,6
        thresholdRow 3,11,1,9
        thresholdRow 15,7,13,5
