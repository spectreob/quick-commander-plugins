; SPDX-License-Identifier: MIT (see LICENSE)
;
; A 4-bit BMP with no compression on an extended screen, the part the builds share (bma: ATM2 and Baseconf's EGA, bms:
; TS-Conf's 16 colours, bmg: GMX's 640x200 in the Spectrum's colours). The file is read whole into the plugin's pages
; (its byte N in page N/16384), then put on a screen of ScreenWidth x ScreenHeight pixels line by line: Line holds a
; screen line's bytes as the file has them (two pixels a byte, the left one in the high bits), colour 0 in the margins,
; and the build's LineOut puts it on the screen. A smaller picture stands in the middle; of a larger one the middle
; shows, with the "approximately equal" sign (approx.asm's) in the bottom right corner, in the palette's brightest
; colour on its darkest; the sign too where the build sets BmpApprox before BmpLines (the colours approximate). The
; build gives Prepare (the machine's check and the screen's size, CF not this machine), Show (the lines through
; BmpLines, then the mode), Hide, LineOut (A the line), Line (256 bytes from an address #xx00) and Window. L switches
; the slideshow; Enter, 0 and the slideshow go to the next file, another key back to QC.

LineSize        equ 160         ;a screen line's bytes at most (320 pixels)

BmpStart
        call bmpCheck
        jr c,bmpNotMine
        call Prepare
        jr c,bmpNotMine
        ld hl,(bmpLength)       ;the rest of the file to pages 1..3
        ld bc,-#4000
        add hl,bc
        jr nc,bmpRead
        ld b,h
        ld c,l
        ld a,b
        or c
        jr z,bmpRead
        ld hl,#4000/256
        ld d,1
        ld a,plugin.FnRead
        call plugin.Call
        jr c,bmpError
bmpRead
        call BmpPlace
        call bmpTones
        call Show
        call slideshow.Start
bmpWait
        ei
        halt
        call slideshow.RawKey
        jr z,bmpNoKey
        cp "l"
        jr nz,bmpLeave
        call slideshow.Toggle
        jr bmpWait
bmpNoKey
        call slideshow.Expired
        jr nc,bmpWait
        ld a,13
bmpLeave
        push af
        call Hide
        pop af
        jp slideshow.ExitKey
bmpError
        ld a,plugin.ReasonError ;QC's text for the read's error
        jp plugin.Exit
bmpNotMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

bmpBad
        scf
        ret
; bmpCheck: NC for a picture of this kind at Window (IX the file's block), its values kept and the palette's colours
; (BmpColours: biClrUsed, 0 for 16) copied to BmpPalette. Spoils AF, BC, DE, HL.
bmpCheck
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,bmpBad            ;64K and more: larger than these screens' pictures
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (bmpLength),hl
        ld de,-bmpHeader
        add hl,de
        jr nc,bmpBad            ;shorter than the headers
        ld hl,bmpFixed
bmpFixedByte
        ld e,(hl)
        inc hl
        ld d,high Window
        ld a,(de)
        cp (hl)
        jr nz,bmpBad
        inc hl
        ld a,l
        cp low bmpFixedEnd
        jr nz,bmpFixedByte
        ld a,(Window+14)        ;the picture's header's size: the palette after it
        cp bmpHeader-14
        jr c,bmpBad
        ld hl,(Window+18)
        ld (BmpWidth),hl
        ld a,h
        or l
        jr z,bmpBad
        ld de,7
        add hl,de
        jr c,bmpBad
        ld a,l                  ;a row's bytes: the pixels' rounded up to 4
        and #F8
        ld l,a
        srl h
        rr l
        ld (bmpStride),hl
        ex de,hl
        ld bc,(Window+22)
        ld (BmpHeight),bc
        ld a,b
        or c
        jr z,bmpBad
        call bmpMultiply        ;the rows' bytes
        jr c,bmpBad
        ld de,(Window+10)       ;where the rows start
        ld (bmpData),de
        add hl,de
        jr c,bmpBad
        ex de,hl
        ld hl,(bmpLength)
        sbc hl,de               ;(CF 0: ADD's)
        ret c                   ;the rows past the file's end
        ld a,(Window+46)        ;biClrUsed (its high bytes 0: bmpFixed's)
        or a
        jr nz,bmpColoursSet
        ld a,16
bmpColoursSet
        cp 16+1
        ccf
        ret c
        ld (BmpColours),a
        add a,a
        add a,a
        ld c,a
        ld b,0
        ld a,(Window+14)        ;the palette after the picture's header
        add a,14
        ld l,a
        ld h,b
        push hl
        add hl,bc               ;the palette's end
        ex de,hl
        ld hl,(bmpLength)
        sbc hl,de               ;(CF 0: ADD's)
        pop hl
        ret c                   ;shorter than the headers and the palette
        ld h,high Window
        ld de,BmpPalette
        ldir                    ;(NC)
        ret

; bmpMultiply: HL = BC * DE, CF past 65535. Spoils AF, BC.
bmpMultiply
        ld hl,0
bmpAdd
        ld a,b
        or c
        ret z
        add hl,de
        ret c
        dec bc
        jr bmpAdd

bmpHeader       equ 14+40       ;the file's header and the shortest picture's header
bmpFixed                        ;the bytes of fixed values, offset and value: "BM", the high words of the rows' start,
        db 0,"B", 1,"M"         ;the header's size, the width and the height (a negative height, rows top down, not
        db 12,0, 13,0, 15,0     ;taken), 4 bits a pixel, no compression, the colours' count's high bytes
        db 16,0, 17,0, 20,0, 21,0, 24,0, 25,0
        db 28,4, 29,0, 30,0, 31,0, 32,0, 33,0, 47,0, 48,0, 49,0
bmpFixedEnd
        assert bmpFixedEnd-bmpFixed < 256 ;(bmpFixedByte compares L alone: L reaches low bmpFixedEnd at its end only)

; BmpPlace puts the picture on the screen: its middle if larger, in the middle if smaller (an even pixel's start).
; Spoils AF, BC, DE, HL.
BmpPlace
        ld hl,(BmpWidth)
        ld de,(ScreenWidth)
        call bmpFit             ;HL the shown width, A half the room, BC the cut
        srl a
        ld (bmpMargin),a        ;the left margin's bytes
        srl b
        rr c
        srl b
        rr c
        ld (bmpSkip),bc         ;the bytes cut on the left
        inc hl
        srl h
        rr l
        ld a,l
        ld (bmpBytes),a
        ld hl,(BmpHeight)
        ld de,(ScreenHeight)
        call bmpFit
        ld (bmpTop),a
        ld a,l
        ld (bmpRows),a
        srl b
        rr c                    ;the rows cut at the top
        ld hl,(BmpHeight)
        dec hl
        or a
        sbc hl,bc               ;the first shown row's number in the file (its rows go bottom up)
        ld b,h
        ld c,l
        ld de,(bmpStride)
        call bmpMultiply
        ld de,(bmpData)
        add hl,de
        ld de,(bmpSkip)
        add hl,de
        ld (bmpRow),hl
        ret

; bmpFit: HL the picture's size, DE the screen's. Out: HL the shown size, A half the screen's room left, BC the
; picture's size cut; BmpApprox 1 when it is (the sign). Spoils DE, F.
bmpFit
        ld bc,0
        or a
        sbc hl,de
        jr c,bmpSmaller
        ld b,h
        ld c,l
        ld a,h
        or l
        jr z,bmpFits
        ld a,1
        ld (BmpApprox),a
bmpFits
        ex de,hl                ;the screen's size shown
        xor a
        ret
bmpSmaller
        add hl,de               ;the picture's
        ex de,hl
        or a
        sbc hl,de
        srl h
        rr l
        ld a,l
        ex de,hl
        ret

; BmpLines puts the lines 0..ScreenHeight-1 on the screen through LineOut, then pages the window back. Spoils all.
BmpLines
        call bmpClear
        xor a
bmpLine
        ld (bmpY),a
        ld hl,bmpTop
        sub (hl)
        jr c,bmpLineOut         ;above the picture
        ld hl,bmpRows
        cp (hl)
        jr c,bmpPictureLine
        call z,bmpClear         ;below it
        jr bmpLineOut
bmpPictureLine
        ld hl,(bmpRow)
        push hl
        ld de,(bmpStride)
        or a
        sbc hl,de
        ld (bmpRow),hl
        pop hl
        ld a,(bmpMargin)
        ld e,a
        ld d,high Line
        ld a,(bmpBytes)
        ld c,a
        ld b,0
        call bmpFetch
bmpLineOut
        ld a,(BmpApprox)
        or a
        call nz,bmpSign
        ld a,(bmpY)
        call LineOut
        ld a,(bmpY)
        inc a
        ld hl,ScreenHeight
        cp (hl)
        jr nz,bmpLine
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call

bmpClear
        ld hl,Line
        ld de,Line+1
        ld bc,LineSize-1
        ld (hl),b
        ldir
        ret

; bmpFetch: BC (1..LineSize) bytes from the file's offset HL to DE, from the file's pages. Spoils AF, BC, DE, HL.
bmpFetch
        ld a,h
        rlca
        rlca
        and 3
        set 7,h
        set 6,h
bmpFetchPage
        ld (bmpPage),a
        push hl
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        push bc
        xor a                   ;BC: the page's bytes left, 0 - HL
        sub l
        ld c,a
        sbc a,a
        sub h
        ld b,a
        ex (sp),hl
        or a
        sbc hl,bc
        jr c,bmpFetchLast       ;all in this page
        ex (sp),hl
        ldir
        pop bc                  ;the bytes in the next page
        ld a,b
        or c
        ret z
        ld h,high Window
        ld a,(bmpPage)
        inc a
        jr bmpFetchPage
bmpFetchLast
        add hl,bc
        ld b,h
        ld c,l
        pop hl
        ldir
        ret

; bmpSign draws the sign's line into Line's last 4 bytes of the screen's width on its last 8 lines. Spoils AF, BC,
; DE, HL.
bmpSign
        ld a,(ScreenHeight)
        ld b,a
        ld a,(bmpY)
        sub b
        add a,8
        ret nc
        add a,low approxPixels
        ld l,a
        ld h,high approxPixels
        assert high approxPixels == high (approxPixels+7)
        ld c,(hl)
        ld a,(ScreenWidth)      ;the line's bytes 160 or 128: 320's low byte halved, 256's 0, bit 7 set
        rra
        or #80
        sub 4
        ld e,a
        ld d,high Line
        ld b,4
bmpSignByte
        call bmpSignPixel
        rlca
        rlca
        rlca
        rlca
        ld l,a
        call bmpSignPixel
        or l
        ld (de),a
        inc e
        djnz bmpSignByte
        ret
bmpSignPixel                    ;C's top bit's colour in A's low 4 bits
        sla c
        ld a,(bmpBright)
        ret c
        ld a,(bmpDark)
        ret

; bmpTones finds the palette's brightest and darkest colours (of its BmpColours), for the sign. Spoils AF, BC, DE,
; HL.
bmpTones
        ld hl,BmpPalette
        ld bc,#00FF             ;B the brightest's sum, C the darkest's (blue and green a quarter, red a half)
        ld e,0
bmpTone
        ld a,(hl)
        inc hl
        add a,(hl)
        rra
        srl a
        ld d,a
        inc hl
        ld a,(hl)
        srl a
        add a,d
        inc hl
        inc hl
        cp b
        jr c,bmpNotBright
        ld b,a
        ld d,a
        ld a,e
        ld (bmpBright),a
        ld a,d
bmpNotBright
        cp c
        jr nc,bmpNotDark
        ld c,a
        ld a,e
        ld (bmpDark),a
bmpNotDark
        inc e
        ld a,(BmpColours)
        cp e
        jr nz,bmpTone
        ret

        include "slideshow.asm"
        include "approx.asm"

bmpLength       dw 0
BmpWidth        dw 0
BmpHeight       dw 0
bmpStride       dw 0
bmpData         dw 0
bmpSkip         dw 0
bmpRow          dw 0
bmpMargin       db 0
bmpBytes        db 0
bmpTop          db 0
bmpRows         db 0
BmpApprox       db 0            ;1: the sign
bmpY            db 0
bmpPage         db 0
bmpBright       db 0
bmpDark         db 0
BmpColours      db 0            ;the palette's colours, 1..16
BmpPalette      ds 16*4         ;blue, green, red and 0 a colour; past BmpColours not the file's
