; SPDX-License-Identifier: MIT (see LICENSE)
;
; Mouse button order and the three screen color modes.
        module picture

Pixels          equ 6144
AttributeBytes  equ 768
WhiteOnBlack    equ #07
BlackOnWhite    equ #38

; Return the button mask in A for a caller with an inline poll.
FindMouse
        ld a,plugin.ValControls
        call plugin.Get
        jr c,noMouse
        bit 0,l
        jr z,noMouse
        ld a,plugin.MouseLeft
        bit 1,l
        jr z,leftKnown
        rrca
leftKnown
        ld (leftButton),a
        ld a,plugin.MouseRight|plugin.MouseLeft|plugin.MouseThird
        jr maskKnown
noMouse
        xor a
maskKnown
        ld (mouseMask),a
        ret

; NZ for a new click. A has the buttons, or 0 while a click is held.
MouseKey
        pictureMouse mouseMask
        ld hl,held
        ld b,(hl)
        ld (hl),a
        inc b
        dec b
        jr nz,noClick
        or a
        ret
noClick
        xor a
        ret

; Let QC consume a click that will close the viewer.
EndClick
        ld a,plugin.FnKey
        call plugin.Call
        ld a,plugin.ReasonEnd
        jp plugin.Exit

Left
leftButton equ $+1
        cp plugin.MouseLeft
        ret

NextColour
        ld hl,colour
        inc (hl)
        ld a,(hl)
        cp 3
        ret c
        ld (hl),0
        ret

; HL: original attributes. DE: first attribute of the screen.
Apply
        ld bc,AttributeBytes
        ld a,(colour)
        or a
        jr z,copy
        dec a
        ld a,BlackOnWhite
        jr z,fill
        ld a,WhiteOnBlack
fill
        ld (de),a
        ld h,d
        ld l,e
        inc de
        dec bc
copy
        ldir
        ret

held    db #FF                  ;ignore the click that opened the viewer
colour  db 0

        endmodule
