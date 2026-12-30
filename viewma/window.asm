; SPDX-License-Identifier: MIT (see LICENSE)
;
; MG1 alternates whole frames. The sides use ordinary 8x8 attributes. A 224 T-state line
; copies the next line's centre while the current line is being drawn.

Mg1CodeSize     equ 192*ExactLineSize+3

mg1Show
        call gigaPixels
        ld hl,Stash+2*3072
        ld de,#5800
        call mg1Sides
        ld hl,Frame0
        ld de,#5808
        ld bc,16
        ldir
        ld a,plugin.FnPage7
        call plugin.Call
        ld hl,Stash+2*3072+384
        ld de,#D800
        call mg1Sides
        ld hl,Frame1
        ld de,#D808
        ld bc,16
        ldir
        call page0
        call mg1Make
        ld hl,Mg1Table
        ld (hl),high Mg1Handler
        ld de,Mg1Table+1
        ld bc,256
        ldir
        ld a,#C9
        ld (Mg1Handler),a
        call slideshow.Start
        call slideshow.Once
        call nz,swapIcons
        picture_speed plugin.TurboExact
mg1On
        ld a,high Mg1Table
        ld i,a
        im 2
mg1FrameNext
        ld a,(mg1Phase)
        xor 1
        ld (mg1Phase),a
        jr z,mg1Main
        ld a,plugin.FnScreenSecond
        call plugin.Call
        ld a,plugin.FnPage7
        call plugin.Call
        ld a,(border1)
        jr mg1Border
mg1Main
        ld a,plugin.FnScreenMain
        call plugin.Call
        call page0
        ld a,(border0)
mg1Border
        out (#FE),a
        ei
        halt
        call Mg1Frame
        call slideshow.RawKey
        jr z,mg1NoKey
        push af
        call ExactOff
        call page0
        pop af
        cp "l"
        jp nz,leaveKey
        call toggleShow
        call swapIcons
        jr mg1On
mg1NoKey
        call slideshow.Expired
        jr nc,mg1FrameNext
        call ExactOff
        call page0
        ld a,13
        jp leaveKey

; 24 rows of 8 attributes per side, skipping the centre.
mg1Sides
        ld a,24
mg1SideRow
        push af
        ld bc,8
        ldir
        ld a,e
        add a,16
        ld e,a
        ld c,8
        ldir
        pop af
        dec a
        jr nz,mg1SideRow
        ret

; The code starts with pointers for the main screen. Each frame alternates the source
; between the two 3072-byte attribute arrays and the destination between #5800 and #D800.
mg1Make
        ld de,GigaCode
        ld hl,Frame0+16
        ld b,192
mg1MakeLine
        push bc
        push hl
        push de
        ld hl,ExactLineCode
        ld bc,ExactLineSize
        ldir
        pop ix
        pop hl
        ld (ix+1),l
        ld (ix+2),h
        push hl
        ld a,h
        sub high Frame0
        add a,a
        bit 7,l
        jr z,mg1EvenRow
        inc a
mg1EvenRow
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,ScreenAttrs+24
        add hl,bc
        ld (ix+14),l
        ld (ix+15),h
        pop hl
        ld bc,16
        add hl,bc
        ld a,h
        cp high Frame1
        jr c,mg1NextLine
        ld hl,Frame0
mg1NextLine
        pop bc
        djnz mg1MakeLine
        ex de,hl
        ld (hl),#C3
        inc hl
        ld (hl),low gigaEnd
        inc hl
        ld (hl),high gigaEnd
        ret

mg1Phase        db 0
mg1Delta        db high Frame1-high Frame0
mg1PatchT       equ 82*192-5
mg1FixedT       equ 20+10+10+4+10+10+4+13+4+7+mg1PatchT+4+8+13+10-5+10
mg1WaitT        equ ExactPaperT-16+8*4-gigaEntryT-mg1FixedT
mg1Rounds       equ mg1WaitT/26
mg1Nops         equ (mg1WaitT%26+2)/4
        assert mg1Rounds > 0
Mg1Frame
        ld (gigaSP),sp
        ld hl,GigaCode+2
        ld de,ExactLineSize
        exx
        ld hl,GigaCode+15
        ld de,ExactLineSize
        exx
        ld a,(mg1Delta)
        ld c,a
        ld b,192
mg1Patch
        ld a,c
        add a,(hl)
        ld (hl),a
        add hl,de
        exx
        ld a,(hl)
        xor #80
        ld (hl),a
        add hl,de
        exx
        djnz mg1Patch
        ld a,c
        neg
        ld (mg1Delta),a
        ld bc,mg1Rounds
mg1Delay
        dec bc
        ld a,b
        or c
        jr nz,mg1Delay
        ds mg1Nops
        jp GigaCode

        include "../common/pentagon-window-line.asm"
