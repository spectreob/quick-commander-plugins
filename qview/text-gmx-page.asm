; SPDX-License-Identifier: MIT (see LICENSE)

        include "../common/gmx-planes.asm"

; Draw the next page in the other screen. Keep the existing information row there
; so the generic percent, length and clock updates can overwrite just their fields.
gmxPageStart
        ld de,infoRow*256
        call gmxCell
        push hl
        ld a,3
        call gmxPageInfo
        call gmxOtherPage
        pop hl
        ld a,7
        call gmxPageInfo
        jp gmxBackPage

gmxPageInfo
        push af
        push hl
        call GmxPlane
        ld de,gmxCopyCode
        ld bc,gmxPitch
        ldir
        pop de
        pop af
        call gmxOtherPage
        call GmxPlane
        ld hl,gmxCopyCode
        ld bc,gmxPitch
        ldir
        ret

gmxOtherPage
        push af
        ld a,(GmxVideoPort)
        xor 2
        ld (GmxVideoPort),a
        pop af
        ret

gmxFlip
        ld a,(GmxVideoPort)
        and 2
        add a,a
        add a,a
        ld (gmxShown),a
        ld hl,GmxVideoPort
        res 3,(hl)
        or (hl)
        ld (hl),a
        and 8
gmxSelect
        or a
        ld a,plugin.FnScreenMain
        jr z,gmxSelectScreen
        inc a
        assert plugin.FnScreenSecond == plugin.FnScreenMain+1
gmxSelectScreen
        jp plugin.Call
