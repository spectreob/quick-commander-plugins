; SPDX-License-Identifier: MIT (see LICENSE)
;
; 4-bit BMP viewer for ATM2 and Baseconf, a QC plugin for files of the extension BMP (MENU.INI): an uncompressed
; picture of 16 colours on the EGA screen of 320x200 (a larger one its middle), its palette the nearest of the 64
; colours; the "approximately equal" sign when a colour the picture has is more than Off from its nearest in a
; channel. Needs native TR-DOS for the video port (FnTrdosOut). The EGA screen is in pages 3 and 7, QC's: the plugin
; keeps them in its pages 4 and 5 while it shows the picture. The picture's part is common/bmp.asm.
;
; Build: just build in the plugins' folder, or sjasmplus viewbma/viewbma.asm (writes the file VIEWBMA).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module bma

Window          equ #C000       ;the file's first 16K
StackRoom       equ 64
PaletteOn       equ #BF77       ;the video port with A14 = 0: #FF writes the palette's colour on screen now (the
PaletteOff      equ #FF77       ;border's), its bits inverted: D0 blue, D1 red, D4 green; D5, D6, D7 their low bits
PaletteEntry    equ #FF
ModeEga         equ #A0         ;EGA 320x200 (FnTrdosOut's values: bit 3 QC's turbo)
ModeZx          equ #A3
Keep3           equ 4           ;the plugin's pages for QC's pages 3 and 7
Keep7           equ 5
Qc3             equ #FF         ;QC's pages for keepMap
Qc7             equ #FE
Off             equ 28          ;a channel's distance from its level shown with the sign
Field           equ 40          ;a line's bytes in each of the 4 fields: pixels 8n..8n+1 at page 3 #C000, 8n+2..8n+3
                                ;at page 7 #C000, 8n+4..8n+5 at page 3 #E000, 8n+6..8n+7 at page 7 #E000

headerFlags     equ plugin.FlagCovers|plugin.FlagTurbo
        org plugin.At
        pluginHeader Size,plugin.KindView,headerFlags,plugin.MachineAtmVideo|plugin.MachineDirectPaging,0
Start
        assert Start == plugin.Entry
        jp BmpStart

; Prepare: NC with the video port and pages for QC's two.
Prepare
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        bit 0,l
        assert plugin.MachineAtmVideo == 1
        scf
        ret z
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp Keep7+1
        ret

; Show puts the picture on the screen, shows it, then its palette.
Show
        ld hl,BmpPalette
        ld de,values
colour                          ;each of blue, green, red to the nearest of 0, 85, 170, 255; far's entry 1 when off
        push de
        ld de,levels
        ld bc,0                 ;C the port's bits, B 1 when off
channel
        ld a,(hl)
        inc hl
        cp 43
        jr c,level
        inc e
        cp 128
        jr c,level
        inc e
        cp 213
        jr c,level
        inc e
level
        push hl
        ld h,a
        ld a,e
        and 3
        or low steps
        ld l,a
        ld a,h
        ld h,high steps
        sub (hl)
        jr nc,levelUp
        neg
levelUp
        cp Off+1
        jr c,levelNear
        ld b,1
levelNear
        pop hl
        ld a,(de)
        or c
        ld c,a
        ld a,e
        or 3
        inc a
        ld e,a
        cp low (levels+12)
        jr nz,channel
        inc hl
        ld a,c
        cpl
        pop de
        ld (de),a
        ld a,e
        add a,16
        ld e,a
        ld a,b
        ld (de),a               ;far's
        ld a,e
        sub 15
        ld e,a
        cp low (values+16)
        jr nz,colour
        ld hl,Table             ;a file's byte (left pixel in bits 7-4) to EGA's: left in bits 6, 2-0, right 7, 5-3
table
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 7
        ld c,a
        ld a,l
        and #80
        rrca
        or c
        ld c,a
        ld a,l
        and 7
        rlca
        rlca
        rlca
        or c
        ld c,a
        ld a,l
        and 8
        rlca
        rlca
        rlca
        rlca
        or c
        ld (hl),a
        ld d,high far           ;FarByte: 1 if either pixel's colour is off
        ld a,l
        and 15
        add a,low far
        ld e,a
        ld a,(de)
        ld c,a
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,low far
        ld e,a
        ld a,(de)
        or c
        inc h
        ld (hl),a
        dec h
        inc l
        jr nz,table
        ld a,(BmpApprox)        ;the sign if not yet: the lines put look for a colour off
        or a
        jr nz,noMarks
        ld hl,far
        ld a,(BmpColours)       ;the file's colours alone
        ld b,a
        xor a
anyOff
        or (hl)
        inc hl
        djnz anyOff
        ld (marking),a
noMarks
        xor a
        call keep
        call BmpLines
        ld a,(late)             ;found on the sign's lines: all again with it
        or a
        jr z,shown
        call BmpPlace
        call BmpLines
shown
        ei
        halt
        ld a,plugin.FnScreenSecond
        call plugin.Call
        ld e,ModeEga
        call paletteOn
        ld e,ModeEga
        jp paletteOff

Hide
        ei
        halt
        ld a,plugin.FnScreenMain
        call plugin.Call
        ld hl,values            ;the Spectrum's colours: 0 or 170, bright 0 or 255
        ld c,0
spectrum
        ld a,c
        and 3
        ld b,a
        ld a,c
        and 4
        add a,a
        add a,a
        or b
        ld b,a
        bit 3,c
        jr z,dim
        ld a,c
        rrca
        rrca
        rrca
        and #E0
        or b
        ld b,a
dim
        ld a,b
        cpl
        ld (hl),a
        inc hl
        inc c
        bit 4,c
        jr z,spectrum
        ld e,ModeZx
        call paletteOn
        ld e,ModeZx
        call paletteOff
        ld a,1
; keep: A 0 QC's pages 3 and 7 to the plugin's, else back. Spoils all.
keep
        ld hl,halves
        ld b,4
keepHalf
        push bc
        push af
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        or a
        jr z,keepWay
        ld a,b
        ld b,c
        ld c,a
keepWay
        push bc
        push de
        ld l,b
        call keepMap
        pop hl
        ld l,0
        push hl
        ld de,Bounce
        ld bc,#2000
        ldir
        pop de
        pop bc
        ld l,c
        call keepMap
        ld hl,Bounce
        ld bc,#2000
        ldir
        pop hl
        pop af
        pop bc
        djnz keepHalf
        ret
halves
        db Qc3,Keep3,#C0, Qc3,Keep3,#E0, Qc7,Keep7,#C0, Qc7,Keep7,#E0

; keepMap pages at #C000 QC's page 3 (L Qc3), page 7 (Qc7) or the plugin's page L. Keeps DE, HL with page 3.
keepMap
        ld a,l
        inc a
        jr z,page3
        inc a
        ld a,plugin.FnPage7
        jr z,keepCall
        ld a,plugin.FnPage
keepCall
        jp plugin.Call
page3
        push de
        push hl
        ld a,3                  ;the extended ports at their base, the screen shown kept
        call plugin.BankIn
        pop hl
        pop de
        ret
        assert Qc3 == #FF && Qc7 == #FE

; paletteOn: the mode E with the palette open, its 16 colours from values, 4 a frame. Spoils all.
paletteOn
        ld bc,PaletteOn
        call videoOut
        ld hl,values
        ld e,0
entry
        ld a,e
        and 3
        jr nz,sameFrame
        ei
        halt
sameFrame
        ld a,e
        ld bc,#00FE
        bit 3,a
        jr z,border
        ld c,#F6                ;A3 = 0: the border's bright bit
border
        and 7
        out (c),a
        ld b,(hl)
        ld c,PaletteEntry
        push de
        push hl
        ld e,b
        call videoOut
        pop hl
        pop de
        inc hl
        inc e
        bit 4,e
        jr z,entry
        xor a
        out (#FE),a
        ret
paletteOff
        ld bc,PaletteOff
videoOut
        ld d,0
        ld a,plugin.FnTrdosOut
        jp plugin.Call

; LineOut puts Line on the screen's line A; while marking, a colour off found gives the sign. Spoils AF, BC, DE,
; HL.
LineOut
        ld (lineY),a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,de
        ld (offset),hl          ;the line's Field bytes
        ld l,Qc3
        call keepMap
        ld e,0
        ld a,#C0
        call field
        ld e,2
        ld a,#E0
        call field
        ld l,Qc7
        call keepMap
        ld e,1
        ld a,#C0
        call field
        ld e,3
        ld a,#E0
field                           ;from Line's byte E every fourth through Table to the field at A's high byte
        ld hl,(offset)
        add a,h
        ld h,a
        ld d,high Line
        ld b,high Table
        ld a,(marking)
        or a
        jr nz,fieldMark
fieldByte
        ld a,(de)
        ld c,a
        ld a,(bc)
        ld (hl),a
fieldNext
        inc hl
        ld a,e
        add a,4
        ld e,a
        cp LineSize
        jr c,fieldByte
        ret
fieldMark                       ;and FarByte's
        ld a,(de)
        ld c,a
        ld a,(bc)
        ld (hl),a
        inc b
        ld a,(bc)
        dec b
        or a
        jr nz,fieldOff
        inc hl
        ld a,e
        add a,4
        ld e,a
        cp LineSize
        jr c,fieldMark
        ret
fieldOff                        ;the sign from the next line; from the sign's lines, all again
        xor a
        ld (marking),a
        inc a
        ld (BmpApprox),a
        ld a,(ScreenHeight)
        sub 8
        ld c,a
        ld a,(lineY)
        cp c
        jr c,fieldNext
        ld a,1
        ld (late),a
        jr fieldNext
        assert Field*4 == LineSize && LineSize+3 < 256 && FarByte == Table+256

        include "../common/bmp.asm"
ScreenWidth     dw 320
ScreenHeight    dw 200
offset          dw 0
marking         db 0            ;1: the lines put look for a colour off
late            db 0            ;1: found on the sign's lines
lineY           db 0
        align 4
        if ($ & #FF) > 256-48   ;levels..far in one page
        align 256
        endif
levels                          ;each channel's bits by its level 0..3: blue, green, red
        db 0,#20,#01,#21, 0,#80,#10,#90, 0,#40,#02,#42
steps           db 0,85,170,255 ;the levels' values
values          ds 16           ;the palette's 16 colours, the port's bytes
far             ds 16           ;1: the colour off
        assert high levels == high (far+15)
Image
Line            equ (Image+255)&#FF00
Table           equ Line+256
FarByte         equ Table+256   ;a file's byte: 1 if either pixel's colour is off
Bounce          equ FarByte+256 ;8K
Size            equ Bounce+#2000+StackRoom-plugin.At

        savebin "VIEWBMA",plugin.At,Image-plugin.At
        endmodule
