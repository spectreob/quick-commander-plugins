; SPDX-License-Identifier: MIT (see LICENSE)
;
; The EGA screen of ATM2 and BaseConf on and off, with its 16 colours. The video mode and the screen change while all
; the 16 are black: neither QC's panels nor the picture is seen in the other's colours. A colour is written with the
; border in it, so PaletteStep of them are written at the start of a frame, before its first line is on the screen.
;
; Called with the interrupts on or off, QC's memory in place; all come back with the interrupts on and the border black.
; Spoil AF, BC, DE, HL.
VideoPalette    equ #BF77       ;the video port with the palette open, and closed
VideoPort       equ #FF77
ModeEga         equ #A0
ModeZx          equ #A3
PaletteStep     equ 4

; EgaOn: the EGA screen shown, its colours the 16 at HL, 2 bits each of green, red, blue
EgaOn
        push hl
        ld e,ModeZx
        call paletteBlack
        ld a,plugin.FnScreenSecond
        call plugin.Call
        pop hl
; EgaColours: the colours alone, the EGA screen being shown
EgaColours
        ld de,paletteBytes
        push de
        ld c,16
colourNext
        ld a,(hl)
        inc hl
        push hl
        push de
        ld b,0
        ld hl,paletteBits
        ld e,3
colourChannel
        ld d,a
        and 3
        add a,l
        ld l,a
        ld a,(hl)
        or b
        ld b,a
        ld a,l
        or 3
        inc a
        ld l,a
        ld a,d
        rrca
        rrca
        dec e
        jr nz,colourChannel
        ld a,b
        cpl
        pop de
        pop hl
        ld (de),a
        inc de
        dec c
        jr nz,colourNext
        pop hl
        ld e,ModeEga
        jr paletteOut

; EgaOff: the Spectrum's screen with its colours
EgaOff
        ld e,ModeEga
        call paletteBlack
        ld a,plugin.FnScreenMain
        call plugin.Call
        ld hl,zxBytes
        ld e,ModeZx
        jr paletteOut

; paletteBlack: the 16 colours black, the video mode E as it is
paletteBlack
        ld hl,paletteBytes
        ld b,16
blackNext
        ld (hl),#FF
        inc hl
        djnz blackNext
        ld hl,paletteBytes
; paletteOut: the video mode E, the 16 colours those of the port's bytes at HL
paletteOut
        push de
        push hl
        ld bc,VideoPalette
        call videoOut
        pop hl
        ld c,0
paletteFrame
        ei
        halt
palettePut
        push hl
        push bc
        ld e,(hl)
        ld a,c
        ld bc,#00FE
        bit 3,a
        jr z,paletteBorder
        ld c,#F6                ;A3 = 0: the border's bright bit
paletteBorder
        and 7
        out (c),a
        ld b,e
        ld c,#FF
        call videoOut
        xor a
        out (#FE),a
        pop bc
        pop hl
        inc hl
        inc c
        ld a,c
        and PaletteStep-1
        jr nz,palettePut
        bit 4,c
        jr z,paletteFrame
        pop de
        ld bc,VideoPort
videoOut
        ld d,0
        ld a,plugin.FnTrdosOut
        jp plugin.Call

        align 4                 ;a channel's 4 bytes end where bits 0 and 1 are set
paletteBits     db 0,#20,#01,#21, 0,#80,#10,#90, 0,#40,#02,#42  ;by the level: blue, green, red
        assert high paletteBits == high (paletteBits+12)
zxBytes         db #FF,#FE,#FD,#FC,#EF,#EE,#ED,#EC      ;the Spectrum's: 0 or 170, bright 0 or 255
                db #FF,#DE,#BD,#9C,#6F,#4E,#2D,#0C
paletteBytes    ds 16
