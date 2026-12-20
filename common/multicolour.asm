; SPDX-License-Identifier: MIT (see LICENSE)
;
; A multicolour picture on a plain screen, near enough: the pixels as the screen has them at Pixels (#C000, the plugin's
; page 0), an attribute for each 8 pixels of each line at Attrs (32 a line, 192 lines). Each cell's two colours most
; used are its ink and paper; a pixel of another colour takes the nearer of the two (by the bits of blue, red, green
; and brightness differing; a tie the first's); black is one colour, bright or not. The screen at #4000 gets the
; pixels and ScreenAttrs the attributes. The plugin's module gives Pixels, Attrs, ScreenAttrs and the tables Inks,
; Papers, Ones (256 bytes each, one after another, 256-aligned) and Counts (16 bytes, its low byte 0). A cell of one
; attribute in its 8 lines is shown as it is (the flash off). The files of
; common/ have no module of their own: a plugin includes them in its module.

; MulticolourTables makes the tables and the counts none (once a run). Spoils AF, BC, DE, HL.
MulticolourTables
        jp tables

; Multicolour shows the picture: each cell of each third, but the 16 columns from MulticolourSkip (32: none), shown
; otherwise. Spoils all but IY.
Multicolour
        ld hl,0                 ;the cell: L its place in the third, H the third (0..2)
cellNext
        push hl
        ld a,l
        and 31
MulticolourSkip equ $+1
        sub 32
        cp 16
        call nc,cell
        pop hl
        inc l
        jr nz,cellNext
        inc h
        ld a,h
        cp 3
        jr c,cellNext
        ret

; cell shows the cell L of the third H (the screen's order): one attribute in its 8 lines, its pixels and it as they
; are; else its colours counted, a run of lines with one attribute at a time (count), the two most (topTwo), its 8
; lines' pixels to them (remap: each line's ink and paper the nearer of the two) and its attribute. Spoils all but IY.
cell
        ld a,l
        ld (attrPlace),a        ;its attribute: #5800 + H*256 + L
        ld a,h
        add a,high ScreenAttrs
        ld (attrPlace+1),a
        ld a,h                  ;its pixels' first line: #C000 + H*#800 + L
        add a,a
        add a,a
        add a,a
        ld d,a
        add a,high Pixels
        ld e,l
        ld b,a
        ld a,l                  ;its lines' attributes: #D800 + (H*8 + L/32)*256 + L mod 32, 32 apart
        rlca
        rlca
        rlca
        and 7
        add a,d
        add a,high Attrs
        ld h,a
        ld a,l
        and 31
        ld l,a
        ld d,b
        push hl
        push de
        ld a,(hl)
        ld c,a
        ld b,7
sameNext
        ld a,l
        add a,32
        ld l,a
        ld a,(hl)
        cp c
        jr nz,cellMixed
        djnz sameNext
        pop de
        pop hl
        ld b,8
sameLine
        ld a,(de)
        res 7,d
        ld (de),a
        set 7,d
        inc d
        djnz sameLine
        ld a,c
        and #7F
        jr attrPut
cellMixed
        pop de
        pop hl
        push hl
        push de
        call count
        call topTwo
        pop de
        pop hl
        call remap
        ld a,(first)            ;the attribute: ink the first, paper the second, bright the first's (black's: the
        ld e,a                  ;second's)
        and 7
        ld a,e
        jr nz,brightOf
        ld a,(second)
brightOf
        and 8
        add a,a
        add a,a
        add a,a                 ;bit 6
        ld d,a
        ld a,(second)
        and 7
        add a,a
        add a,a
        add a,a
        or d
        ld d,a
        ld a,e
        and 7
        or d
attrPut
attrPlace equ $+1
        ld (0),a
        ret

; count adds the cell's lines (their attributes at HL, 32 apart, pixels at DE, 256 apart) to Counts: a run's ink
; its set pixels, its paper the others. The alternate registers: B the run's set pixels, C its attribute, E the
; line count where it began, H Ones'. Spoils AF, BC, DE, HL and the alternate BC, DE, HL.
count
        ld b,8
        ld a,(hl)
        ld c,a
        exx
        ld c,a
        ld b,0
        ld e,8
        ld h,high Ones
        exx
countLine
        ld a,(hl)
        cp c
        call nz,countRun
        ld a,(de)
        exx
        ld l,a
        ld a,b
        add a,(hl)
        ld b,a
        exx
        inc d
        ld a,l
        add a,32
        ld l,a
        djnz countLine
; countAdd adds the run before line count B to Counts. Keeps BC, DE, HL.
countAdd
        ld a,b
        exx
        sub e
        neg                     ;its lines
        add a,a
        add a,a
        add a,a
        sub b
        ld d,a                  ;its paper's pixels
        ld h,high Inks
        ld l,c
        ld l,(hl)
        ld h,high Counts
        ld a,(hl)
        add a,b
        ld (hl),a
        ld h,high Papers
        ld l,c
        ld l,(hl)
        ld h,high Counts
        ld a,(hl)
        add a,d
        ld (hl),a
        ld h,high Ones
        exx
        ret
; countRun ends the run, a new one of attribute A from line count B. Keeps DE, HL.
countRun
        push af
        call countAdd
        pop af
        ld c,a
        exx
        ld c,a
        ld b,0
        exx
        ld a,b
        exx
        ld e,a
        exx
        ret

; topTwo sets first, the colour of the most count (the first of equal ones), and second, the most of the others' (the
; first's if none), the counts none again. Spoils AF, BC, DE, HL.
topTwo
        ld hl,Counts
        ld de,0                 ;D the most, E its colour
        ld bc,16*256            ;B the colours, C the second's count
topNext
        ld a,(hl)
        or a
        jr nz,topSome
topOn
        inc l
        djnz topNext
        ld a,e
        ld (first),a
        ld (firstNear),a
        inc c
        dec c
        jr nz,topSecond
        ld (second),a
topSecond
        ld a,(second)
        ld (secondNear),a
        ret
topSome
        ld (hl),0
        cp d
        jr z,topOther
        jr c,topOther
        ld c,d                  ;the most so far: the former the second
        ld d,a
        ld a,e
        ld (second),a
        ld e,l
        jr topOn
topOther
        cp c
        jr z,topOn
        jr c,topOn
        ld c,a
        ld a,l
        ld (second),a
        jr topOn

; remap puts the cell's lines (their attributes at HL, pixels at DE) on the screen (#4000 on: Pixels' bit 7 off), a
; line's ink's pixels and its paper's set if their colours are nearer the first (nearFirst). The alternate D and E:
; the run's masks (remapRun). Spoils AF, BC, DE, HL and the alternate BC, DE, HL.
remap
        ld b,8
        ld a,(hl)
        call remapRun
remapLine
        ld a,(hl)
        cp c
        call nz,remapRun
        ld a,(de)
        exx
        and d
        xor e
        exx
        res 7,d
        ld (de),a
        set 7,d
        inc d
        ld a,l
        add a,32
        ld l,a
        djnz remapLine
        ret
; remapRun: C = A, the run's attribute; the alternate E its paper's mask (#FF: the first's), D the ink's and the
; paper's differing. Keeps B, DE, HL.
remapRun
        ld c,a
        exx
        ld l,a
        ld h,high Inks
        ld a,(hl)
        call nearFirst
        ld d,a
        inc h
        ld a,(hl)
        call nearFirst
        ld e,a
        xor d
        ld d,a
        exx
        ret

; nearFirst: A = #FF if colour A is the first or the nearer to it than to the second (by bits differing: Ones, a tie
; the first's), else 0. Keeps DE, HL; spoils F, BC.
nearFirst
        ld b,a
firstNear equ $+1
        xor 0
        ld c,a
        ld a,b
secondNear equ $+1
        xor 0
        ld b,high Ones
        push hl
        ld h,b
        ld l,a
        ld a,(bc)               ;the first's distance
        ld c,a
        ld a,(hl)               ;the second's
        pop hl
        cp c                    ;CF: the second nearer
        sbc a,a
        cpl
        ret

; tables makes inks and papers (an attribute's colours: inkOf, its paper's as its ink's) and ones (a byte's bits set).
; Spoils AF, BC, DE, HL.
tables
        ld hl,Counts
        ld b,16
countsClear
        ld (hl),0
        inc hl
        djnz countsClear
        ld hl,Inks
tableNext
        ld a,l
        call inkOf
        ld (hl),a
        inc h
        ld a,l                  ;its paper as an ink: bits 3-5 to 0-2, bright kept
        rrca
        rrca
        rrca
        and 7
        ld b,a
        ld a,l
        and #40
        or b
        call inkOf
        ld (hl),a
        inc h
        ld c,l                  ;ones
        ld b,8
        xor a
tableBit
        rl c
        adc a,0
        djnz tableBit
        ld (hl),a
        dec h
        dec h
        inc l
        jr nz,tableNext
        ret

; inkOf: A = the ink's colour of attribute A (0..15: bright in bit 3; black 0, either bright). Spoils F.
inkOf
        push de
        ld e,a
        and 7
        jr z,inkBlack
        ld d,a
        ld a,e
        and #40
        rrca
        rrca
        rrca
        or d
inkBlack
        pop de
        ret

first
        db 0
second
        db 0
