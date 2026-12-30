; SPDX-License-Identifier: MIT (see LICENSE)
;
; SpecSCII is a stream of Spectrum glyphs and PRINT control codes for one screen.
; Return a SCR in the first page so the screen viewer supplies the controls.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module sci

File            equ #C000
Font            equ #3D00
PixelSize       equ 6144
AttributeSize   equ 768
ScreenSize      equ PixelSize+AttributeSize

        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0,0
Start
        ld a,(ix+plugin.BlockLength+2)
        or a
        jp nz,notMine
        ld hl,(ix+plugin.BlockLength)
        ld a,h
        or l
        jp z,notMine
        ld de,#4001
        sbc hl,de
        jp nc,notMine
        ld hl,Render
        ld de,Render+1
        ld (hl),0
        ld bc,PixelSize-1
        ldir
        inc hl
        inc de
        ld (hl),7
        ld bc,AttributeSize-1
        ldir
        ld hl,File
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
next
        call byte
        jp c,done
        cp 32
        jp nc,glyph
        cp 13
        jp z,newline
        cp 8
        jp z,backspace
        cp 10
        jp z,next
        sub #10
        cp 8
        jp nc,notMine
        ld (command),a
        call byte
        jp c,notMine
        ld e,a
        ld a,(command)
        cp 4
        jr c,colour
        cp 6
        jr c,effect
        call byte
        jp c,notMine
        ld d,a
        ld a,(command)
        cp 6
        jr z,position
        ld a,e
        and 31
        ld de,(cursor)
        cp e
        jr nc,tabSet
        ld e,a
        ld a,d
        cp 24
        jr nc,tabCursor
        inc d
        jr tabCursor
tabSet
        ld e,a
tabCursor
        ld (cursor),de
        jp next
position
        ld a,e
        cp 24
        jp nc,notMine
        ld a,d
        cp 32
        jp nc,notMine
        ld d,e
        ld e,a
        ld (cursor),de
        jp next
effect
        ld d,1
        cp 4
        jr z,effectBit
        sla d
effectBit
        ld a,e
        cp 2
        jp nc,notMine
        neg
        ld e,a
        ld a,(effects)
        xor e
        and d
        ld e,a
        ld a,(effects)
        xor e
        ld (effects),a
        jp next

colour
        push hl
        push bc
        call setColour
        pop bc
        pop hl
        jp c,notMine
        jp next
newline
        ld de,(cursor)
        ld e,0
        inc d
        ld a,d
        cp 25
        jp nc,next
        ld (cursor),de
        jp next
backspace
        ld de,(cursor)
        ld a,e
        or a
        jr nz,backOne
        ld a,d
        or a
        jp z,next
        dec d
        ld e,32
backOne
        dec e
        ld (cursor),de
        jp next
glyph
        cp #90
        jp nc,notMine
        push hl
        push bc
        call drawGlyph
        pop bc
        pop hl
        jp next
done
        ld hl,Render
        ld de,File
        ld bc,ScreenSize
        ldir
        ld (ix+plugin.BlockExtension),"S"
        ld (ix+plugin.BlockExtension+1),"C"
        ld (ix+plugin.BlockExtension+2),"R"
        ld (ix+plugin.BlockLength),low ScreenSize
        ld (ix+plugin.BlockLength+1),high ScreenSize
        ld (ix+plugin.BlockLength+2),0
        ld a,plugin.ReasonAs
        jp plugin.Exit
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

byte
        ld a,b
        or c
        scf
        ret z
        ld a,(hl)
        inc hl
        dec bc
        or a
        ret

; The four colour commands affect individual parts of each destination attribute.
; A 8 keeps the screen's previous value. INK or PAPER 9 chooses black or white.
setColour
        ld l,a
        ld h,0
        ld bc,attributeBits
        add hl,bc
        ld d,(hl)
        ld a,e
        cp 8
        jr z,transparent
        jr c,colourNumber
        cp 9
        jr nz,badColour
        ld a,(command)
        cp 2
        jr nc,badColour
        bit 0,a
        ld a,(attribute)
        jr z,oppositePaper
        rlca
        rlca
        rlca
oppositePaper
        and #20
        ld a,7
        jr z,colourNumber
        xor a
colourNumber
        ld e,a
        ld a,(command)
        cp 1
        ld a,e
        jr c,insertColour
        jr z,paper
        cp 2
        jr nc,badColour
        rrca
        ld e,a
        ld a,(command)
        cp 3
        ld a,e
        jr nz,insertColour
        rrca
        jr insertColour
paper
        rlca
        rlca
        rlca
insertColour
        ld e,a
        ld a,(attribute)
        xor e
        and d
        ld e,a
        ld a,(attribute)
        xor e
        ld (attribute),a
        ld a,d
        cpl
        ld hl,transparentBits
        and (hl)
        ld (hl),a
        ret
transparent
        ld hl,transparentBits
        ld a,(hl)
        or d
        ld (hl),a
        ret
badColour
        scf
        ret

; ASCII uses the ROM. The sixteen block glyphs are four bits of ink quadrants.
drawGlyph
        ld e,a
        ld hl,(cursor)
        ld a,h
        cp 24
        ret nc
        and 7
        rrca
        rrca
        rrca
        or l
        ld c,a
        ld a,h
        and #18
        add a,high Render
        ld b,a
        push bc
        ld a,e
        ld de,Font
        sub 32
        cp 96
        jr c,glyphAt
        sub 96
        ld de,blocks
glyphAt
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        pop de
        ld a,(effects)
        ld c,a
        ld b,8
raster
        ld a,(hl)
        bit 0,c
        jr z,normalGlyph
        cpl
normalGlyph
        bit 1,c
        jr z,writeGlyph
        ex de,hl
        xor (hl)
        ex de,hl
writeGlyph
        ld (de),a
        inc hl
        inc d
        djnz raster
        ld hl,(cursor)
        ld e,l
        ld l,h
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,0
        add hl,de
        ld de,Render+PixelSize
        add hl,de
        ld a,(transparentBits)
        ld c,a
        ld a,(attribute)
        ld b,a
        xor (hl)
        and c
        xor b
        ld (hl),a
        ld hl,(cursor)
        inc l
        bit 5,l
        jr z,advance
        ld l,0
        inc h
advance
        ld (cursor),hl
        ret

cursor          dw 0
command         db 0
attribute       db 7
transparentBits db 0
effects         db 0
attributeBits   db #07,#38,#80,#40

blocks
        dup 16,k
        ds 4,((k&1)*#0F)|((k&2)*#78)
        ds 4,((k&4)*#0F/4)|((k&8)*#F0/8)
        edup
ImageEnd
        align 256
Render          ds ScreenSize
Size            equ $+64-plugin.At
        savebin "VIEWSCI",plugin.At,ImageEnd-plugin.At
        endmodule
