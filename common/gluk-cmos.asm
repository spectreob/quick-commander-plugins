; SPDX-License-Identifier: MIT (see LICENSE)
;
; ClockReadGluk reads the Gluk CMOS's register L, A the unlocked port value (ValMachine's): the clock's (clock.asm)
; and the ATM text screen's font check (atm-text.asm). On the wide screens (the viewers' WIDE_VIEW, the editors'
; WIDE_EDIT) Baseconf's unlock value keeps its paging bit. Out: A the register. Keeps DE, HL.
        ifdef WIDE_VIEW
        define GLUK_BASECONF
        endif
        ifdef WIDE_EDIT
        define GLUK_BASECONF
        endif
ClockReadGluk
        ifdef GLUK_BASECONF
        bit 2,a                 ;Baseconf's clock unlock value also keeps its paging bit
        jr z,clockGluk
        call BaseConfLatch      ;use the live latch so reading CMOS keeps the turbo bit (baseconf-latch.asm: the
        set 7,a                 ;including plugin places it)
clockGluk
        endif
        ld bc,#EFF7
        out (c),a
        ld b,#DF
        out (c),l
        ld b,#BF
        in c,(c)
        push bc
        ld bc,#EFF7
        xor #80
        out (c),a
        pop bc
        ld a,c
        ret
