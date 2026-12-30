; SPDX-License-Identifier: MIT (see LICENSE)
;
; PlayPT3, a QC plugin playing ProTracker 3 and Vortex Tracker II modules (.pt3, .vt2; TurboSound's pairs and Alone
; Coder's PT 3.7 TS on one or two AYs) and ProTracker 2 modules (.pt2): the links PT3, PT2 and VT2 send the files here
; (MENU.INI); a Vortex Tracker text module (.vt2 starting with "[M") opens in QC's text viewer (ReasonText). Bulba's
; PTSPlay (player.asm) plays them, the view (../common/) shows them. The module is the file's start, at #C000; a file
; shorter than a module's header and a position is QC's too, and one cut short (its positions' patterns past its end:
; patternsIn), a module past the window (16K: a single module, a pair's first) the plugin's error "Module over 16K".
;
; Build: just build in the plugins' folder, or sjasmplus playpt3/playpt3.asm (writes the file PLAYPT3).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module sysvars
ERR_NR          equ #5C3A       ;IY's (PTSPlay gives it back: the ROM's interrupt, QC's functions need it)
        endmodule

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read; #FF, #FE: the first, the second AY (TurboSound)
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module pts
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "V"
        jr nz,notVt2
        ld hl,(#C000)           ;Vortex Tracker text modules start with [Module]
        ld de,"M"*256+"["       ;only check the signature for a .vt2 extension: a PT2 can start with the same bytes
        or a
        sbc hl,de
        ld a,plugin.ReasonText  ;open QC's text viewer
        jp z,plugin.Exit
        jr pt3Kind
notVt2
        ld a,(ix+plugin.BlockExtension+2)
        cp "2"                  ;PT2 (its link's)
        ld a,2
        jr z,kindSet
pt3Kind
        xor a
kindSet
        ld (Kind),a
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr z,lengthTaken
        ld hl,#FFFF             ;past 64K
lengthTaken
        ld de,pt3Least
        ld a,(Kind)
        or a
        jr z,leastTaken
        ld de,pt2Least
leastTaken
        sbc hl,de               ;(CF 0: OR's)
        add hl,de
        ld a,plugin.ReasonNotMine
        jp c,plugin.Exit        ;shorter than a module's header and a position
        ld a,(Kind)
        or a
        jr z,pt3Pair
        ld de,#4001             ;PT2: in the window
        sbc hl,de
        jr nc,tooBig
        call patternsIn
        jr nc,notMine
        jp View
pt3Pair
        ld de,signPt3
        call PairTail
        jr nz,alone
        ld (SecondModule),hl    ;Vortex Tracker's TurboSound pair: both modules play on two AYs, else the first one
        call patternsIn
        jr nc,notMine
        ld a,"1"
        ld (TurboMark),a
        call TwoAys
        jp nz,View
        ld a,%010000            ;two modules
        ld (Kind),a
        ld a,"2"
        ld (TurboMark),a
        jp View
alone
        ld hl,(FirstSize)       ;the module played past the window: not played (its bytes past #FFFF the ROM's)
        ld de,#4001
        or a
        sbc hl,de
        jr nc,tooBig
        call patternsIn
        jr nc,notMine
        call aloneTurbo
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
tooBig
        ld hl,bigText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
pt3Least        equ #CA         ;the header (the positions from +#C9) and a position
pt2Least        equ #84         ;the header (the positions from +#83) and a position
bigText
        db "Module over 16","K"+#80

signPt3
        db "PT3!"

; patternsIn: CF if the module's positions end (#FF) in the file and each one's pattern has its entry in the patterns'
; table and its three channels' rows there, as the player takes them (PT3: the entry at twice the position's byte, the
; rows' words from the module's start; PT2: at 6 times it, the words less its first sample's word). QC loads the file
; alone: past it the window holds what was there, and the rows of a cut module's patterns would be decoded from that
; with the interrupts off, seconds a quark. The first module's alone (a TurboSound pair's second: its pages'), 256
; positions at most. Spoils AF, BC, DE, HL.
patternsIn
        call StructureLimitSet
        ld hl,ModulePositionList
        ld de,0
        ld bc,(DefaultModule+pt3Patterns)
        ld a,(Kind)
        and 2
        jr z,positionsFrom
        ld hl,pt2Positions
        ld de,(DefaultModule+pt2Samples)
        ld bc,(DefaultModule+pt2Patterns)
positionsFrom
        ld (rowsBase),de
        ld (patternsTable),bc
        xor a
        ld (positionsLeft),a    ;256
positionNext
        call StructureOffsetIn  ;the position in the file
        ret nc
        push hl
        ld de,DefaultModule
        add hl,de
        ld a,(hl)
        inc a
        jr z,positionsEnd       ;#FF: all of them in
        dec a
        ld c,a
        ld a,(Kind)
        and 2
        ld a,c
        jr z,entryAt
        add a,a
        add a,c                 ;PT2: 3 times the pattern (in a byte, as the player's)
entryAt
        ld l,a
        ld h,0
        add hl,hl               ;the entry's offset in the table
patternsTable equ $+1
        ld de,0
        add hl,de
        jr c,positionOut
        push hl
        ld de,5
        add hl,de
        call StructureOffsetIn  ;the entry's 3 words in the file
        pop hl
        jr nc,positionOut
        ld b,3
rowsCheck
        push hl
        ld de,DefaultModule
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl                ;the channel's rows' word
rowsBase equ $+1
        ld de,0
        or a
        sbc hl,de               ;their offset in the module (below it: past #FFFF, out)
        call StructureOffsetIn
        pop hl
        jr nc,positionOut
        inc hl
        inc hl
        djnz rowsCheck
        pop hl
        inc hl
        ld a,(positionsLeft)
        dec a
        ld (positionsLeft),a
        jr nz,positionNext
        or a                    ;no #FF in 256
        ret
positionsEnd
        pop hl
        scf
        ret
positionOut
        pop hl
        or a
        ret
positionsLeft
        db 0
pt2Samples      equ 3           ;a PT2 module's first sample's word

; aloneTurbo enables Alone Coder's TurboSound for PT3 versions 7–9 with a mode byte other than a space. Both parts
; supply tempo commands. TurboMark tells the player how many AYs to drive: "2" if TwoAys answers, otherwise "1".
aloneTurbo
        ld hl,#C000
        ld a,(hl)
        cp "P"
        ret nz                  ;not "ProTracker 3.x"
        ld a,(#C000+13)
        cp "7"
        ret c
        cp "9"+1
        ret nc
        ld a,(#C000+98)
        cp " "
        ret z
        ld a,%100000            ;Alone Coder's format
        ld (Kind),a
        call TwoAys
        ld a,"1"
        jr nz,setTurboMark
        inc a                   ;"2"
setTurboMark
        ld (TurboMark),a
        ret

; ShowFormat (the view's): line 22 the format ("PT2   : ", "VT II : " by Vortex Tracker's header, "PT3.x : " with the
; version of "ProTracker 3.x", "PT3   : " a module without its text) and the name, line 23 "Author: " and the author
; (PT3's); the position bar's places, PositionListAt and positionCountAt: a PT3 module's positions at +#65, their list
; at +#C9; a PT2 one's at +1, its list at +#83, its name at +#65 (30 characters).
ShowFormat
        ld hl,#C000
        ld de,formatPt2
        ld a,(Kind)
        and 2                   ;PT2
        jr nz,printFormat
        ld a,(hl)
        ld de,formatVortex
        cp "V"
        jr z,printFormat
        ld de,formatPt3
        cp "P"
        jr nz,printFormat
        ld a,(#C000+13)         ;the version
        ld (formatVersion),a
        ld de,formatPt3Version
printFormat
        ex de,hl
        ld de,22*256
        ld b,8
        call Print
        ld a,(Kind)
        and 2
        jr z,showPt3
        ld hl,#C000+#65
        ld de,22*256+8*CharWidth
        ld b,30
        call Print
        ld hl,#C000+1
        ld de,#C000+#83
        jr positionsSet
showPt3
        ld hl,#C000+#1E         ;after "ProTracker 3.x compilation of ": the name
        ld de,22*256+8*CharWidth
        ld b,32
        call Print
        ld hl,textAuthor
        ld de,23*256
        ld b,8
        call Print
        ld hl,#C000+#1E+32+4    ;after " by ": the author
        ld de,23*256+8*CharWidth
        ld b,32
        call Print
        ld hl,#C000+ModulePositions
        ld de,#C000+ModulePositionList
positionsSet
        ld (PositionCountAt),hl
        ld (PositionListAt),de
        ret

formatPt3Version
        db "PT3."
formatVersion
        db "x : "
formatPt2
        db "PT2   : "
formatVortex
        db "VT II : "
formatPt3
        db "PT3   : "
textAuthor
        db "Author: "
        include "../common/structure.asm"
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        define PairFirstOnOnePage
        include "../common/turbo.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the variables past it in its memory alone
        module pts
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90, PTSPlay's variables
        endmodule               ;from +#100 (player.asm's vars, to varsEnd)
        assert low pts.Bars == 0

        module pts
Bounce          equ (varsEnd+255)&#FF00 ;the pair's tail (up to two blocks), or moves between pages
        endmodule

Size            equ pts.Bounce+512+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYPT3",plugin.At,CodeEnd-plugin.At
