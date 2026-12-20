; SPDX-License-Identifier: MIT (see LICENSE)
;
; The ATM Turbo 2+ and Baseconf text screen (80x25), the text viewer's (QViewATM) and the editor's (TedATM): its codes
; in page 7 at #C000, the even columns' at AtmEven, the odd ones' at AtmOdd, a line 64 bytes on; their attributes in
; page 3, each plane the other's (an odd column's a byte on). Both planes' lines lie in QC's memory: AtmExchange swaps
; them with the plugin's AtmParked (the includer's, with AtmLines and AtmBackPage, the page put back at #C000).
AtmModeZX       equ #A3
AtmModeText     equ #A6
AtmEven         equ #C1C0
AtmOdd          equ #E1C0
AtmLane         equ 41
        assert AtmLane == 32+9
AtmShadow       equ #D800
AtmShadowSize   equ #300

AtmAttrPage
        push bc
        push de
        push hl
        ld a,3                  ;the hardware's attribute bank, borrowed only until AtmBackPage; the screen shown kept
        call plugin.BankIn
        pop hl
        pop de
        pop bc
        ret
AtmCharPage
        ld a,plugin.FnPage7
        jp plugin.Call

AtmExchange
        ld de,AtmParked
        call AtmCharPage
        call atmPlanes
        ld hl,AtmShadow
        ld b,0
        call atmSwap
        ld b,0
        call atmSwap
        ld b,0
        call atmSwap
        assert AtmShadowSize == 3*256
        call AtmAttrPage
        call atmPlanes
        jp AtmBackPage

atmPlanes
        ld hl,AtmEven
        call atmArea
        ld hl,AtmOdd
atmArea
        ld b,AtmLines
atmSwapLane
        push bc
        push hl
        ld b,AtmLane
        call atmSwap
        pop hl
        ld bc,64
        add hl,bc
        pop bc
        djnz atmSwapLane
        ret
atmSwap
        ld c,(hl)
        ld a,(de)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz atmSwap
        ret


AtmVideoMode
        ld bc,#FF77
        ld d,0
        ld a,plugin.FnTrdosOut
        jp plugin.Call

; AtmCell: HL = the address of the code of line D's column E (0..79) in page 7 at #C000 (the attribute's in page 3
; for the column before an odd one: widePaintRow). Spoils AF, BC.
AtmCell
        ld l,d
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ;the line * 64
        ld bc,#C000+#01C0
        add hl,bc
        ld a,e
        srl a                   ;CF: an odd column
        jr nc,atmEvenCell
        set 5,h                 ;#21C0
atmEvenCell
        add a,l                 ;(a lane's 40 within its 64 bytes)
        ld l,a
        ret

; Convert cp866 to the character ROM's order. ERS with its cp866 font patches this entry to RET.
; The conversion follows Alone Coder's viewer in ACNews #80.
AtmCode
        cp #80
        ret c
        cp #F0
        jr nc,atmCodeLess40
        cp #E0
        jr nc,atmSmallHigh      ;р..я
        cp #B0
        jr nc,atmCodeLess30
        cp #A0
        jr nc,atmSmall          ;а..п
        sub #80                 ;А..Я
        jr atmLetter
atmSmallHigh
        sub #E0-#B0             ;as from #B0: р..я are the capitals' second half
atmSmall
        sub #A0
        call atmLetter
        add a,#20
        ret
atmCodeLess40
        sub #10
atmCodeLess30
        sub #30
        ret
atmLetter                       ;A = the capital's number (0..31)
        push hl
        ld hl,atmLetters
        add a,l
        ld l,a
        jr nc,atmLetterAt
        inc h
atmLetterAt
        ld a,(hl)
        pop hl
        ret
; atmLetters: the capitals А..Я of cp866 in the character ROM (KOI's order, from #C0)
atmLetters
        db #C1,#C2,#D7,#C7,#C4,#C5,#D6,#DA,#C9,#CA,#CB,#CC,#CD,#CE,#CF,#D0
        db #D2,#D3,#D4,#D5,#C6,#C8,#C3,#DE,#DB,#DD,#DF,#D9,#D8,#DC,#C0,#D1

; AtmAttribute: A = the text mode's attribute of the Spectrum's A (the ink bits 0-2, the paper 3-5, the bright 6, the
; flash 7): the ink 0-2 and its bright 6, the paper 3-5 and its bright 7: both bright, no flash.
AtmAttribute
        and #7F
        cp #40
        ret c
        or #80
        ret

; AtmFontCheck: on Baseconf with ERS's cp866 font (the Gluk CMOS's bit 3 of #ED) the codes as they are (AtmCode a RET);
; with no CMOS the character ROM's order. Needs ClockReadGluk (common/clock.asm). Out: NC. Spoils AF, BC, DE, HL.
AtmFontCheck
        ld a,plugin.ValMachine
        call plugin.Get
        ld a,l
        cp 2
        jr nz,atmFontReady
        ld a,h                  ;Gluk's unlock value returned by ValMachine
        and #FC
        ld l,#ED
        call ClockReadGluk
        cp #FF
        jr z,atmFontReady       ;no CMOS: use the ATM character ROM's order
        bit 3,a
        jr z,atmFontReady
        ld a,#C9
        ld (AtmCode),a
atmFontReady
        or a
        ret
