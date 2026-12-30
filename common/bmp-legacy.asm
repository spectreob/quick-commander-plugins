; SPDX-License-Identifier: MIT (see LICENSE)
;
; BmpLegacyStart: a 4-bit picture that fits the screen goes to BmpStart (bmp.asm); a file without some of its rows gets
; a message.
BmpLegacyStart
        ld hl,0
        ld (bmpData),hl
        call bmpCheck
        jp nc,BmpStart
        ld hl,(bmpData)         ;set only after the fixed header and the row sizes have passed
        ld a,h
        or l
        jp z,bmpNotMine
        ld bc,(BmpHeight)
        ld de,(bmpStride)
        call bmpMultiply
        ld de,(bmpData)
        add hl,de
        jr c,legacyDamaged
        ld de,(bmpLength)
        or a
        sbc hl,de
        jp c,bmpNotMine
        jp z,bmpNotMine
legacyDamaged
        ld hl,legacyText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
legacyText      db "The picture is damaged.",0
