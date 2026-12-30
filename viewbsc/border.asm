; SPDX-License-Identifier: MIT (see LICENSE)
;
; The border generator.
;
; A .bsc file is a screen (6912 bytes) followed by a picture of the border (4224 bytes). The whole picture is 384x304
; pixels: 64 lines above the paper, 192 beside it, 48 under it, 64 pixels left and right of it. The border is drawn
; in cells of 8 pixels, two cells a byte (bits 0-2 the left cell, bits 3-5 the right one): 24 bytes a line above and
; under the paper, 4 bytes left and 4 bytes right of it beside the paper. The format (introspec and diver4d, 2013)
; keeps to strokes of 3 cells at least, so OUT (C),r (12 T-states) has time for each colour change on a Pentagon and
; on the Spectrums alike.
;
; makeBorder turns the picture into straight-line code for one frame: OUT (C),r for each colour change at the moment
; the beam reaches its cell, the colours loaded into A, B, D, E, H and L ahead of time in the waits between the OUTs.
; Yellow lives in C itself (C = #FE, its low bits are yellow), so OUT (C),C needs no register. Lines that repeat are
; drawn by a loop over one line's code.
;
; The timing depends on the machine, so we measure the length of the frame first (measureFrame). We know the frames
; of the 48K, the 128K (the +2A/+3 told apart by its ROM), the Pentagon and the Scorpion. On anything else (a turbo, an
; unknown clone) the border is filled with one colour.
;
; The code is built in the file's window at #C000, over the pixels that are on the screen by then, and later moved to
; runCode (show.asm), over the generator itself: page 2 is not contended on any machine.

borderAttributes equ Window+#2C80 ;the .bsc's attributes and border picture are moved up to the window's end
borderCells     equ borderAttributes+AttributesSize
        assert borderCells+4224 == #10000
borderCode      equ Window      ;the frame's code is built here
borderCodeLimit equ borderCode+colourRegs-runCode-#180 ;no new change past this high byte: the change and the end of
                                ;the frame still fit under the variables once the code is moved to runCode
        assert borderCodeLimit+#180 <= borderAttributes && borderCodeLimit-borderCode >= #1800
borderTable     equ Table       ;IM 2 table while the border is drawn: 257 bytes of high borderHandler
borderHandler   equ (high borderTable+1)*#101 ;RET, or JP while we count a frame
romI            equ #3F         ;I as the ROM has it

; The generator's variables, under the IM 2 table. The moved code may cover them: they are not needed then.
colourRegs      equ borderTable-#100 ;for each colour 0..7, the register holding it (0..5: A, B, D, E, H, L; 6: C,
                                ;yellow), #FF none
regColours      equ colourRegs+8 ;for each register but C, its colour (#FF none)
regStamps       equ regColours+6 ;for each register, the quad it was last used at (0 never)
changes         equ regStamps+14 ;the next ringSize colour changes, a ring with its head at e0At; each entry is
changeSize      equ 9           ;the earliest and the latest quad for its OUT (words), its colour (#FF none left),
                                ;the quad of its line's cell 0 and its line number
keptColours     equ changes+ringSize*changeSize ;the colours of the ring's slots, twice in a row, read from keptAt
        assert low colourRegs == 0 && high colourRegs == high (keptColours+2*ringSize-1)
; The machine's timing, copied from timings by measureFrame. It lies past the table, where the moved code doesn't
; reach: alignInt reads it while the border is drawn.
timing          equ borderTable+#101
lineQuads       equ timing      ;quads in a line
firstLine       equ timing+1    ;the first line we draw
startQuad       equ timing+2    ;the code's quad after its prologue
startRets       equ timing+4    ;RET Cs in the prologue
alignQuad       equ timing+5    ;where the ULA sync read goes (0 none, or done)
alignRets       equ timing+7    ;RET Cs after it
oddInPaper      equ timing+8    ;1: the ULA port is contended while the paper is drawn (48K, 128K, not the +2A/+3)
limitQuad       equ timing+9    ;no OUT after this quad
endRets         equ timing+11   ;RET Cs before the frame code's RET
intRounds       equ timing+12   ;alignInt's delay
intCount        equ timing+14   ;and how many of its INC Ls an interrupt lets through when it comes in phase
loadQuads       equ timing+15   ;quads of a colour load: LD r,n and RET C = 3; on the Scorpion LD r,n alone = 2
sledQuads       equ timing+16   ;the shortest CALL into sled
padOp           equ timing+17   ;a pad in a loop: RET C, NOP on the Scorpion
retOp           equ timing+18   ;the byte after sledEnd: RET, RET C on the Scorpion
sledBase        equ timing+19   ;sledEnd+sledQuads: CALL sledBase-q takes q quads
timingSize      equ 21
        assert timing+timingSize <= borderHandler
; makeCode's state. nowQuad is the time the code has reached, atQuad the time of the OUT being made, codeAt the code's
; end; inexact is non-zero once a change was late, dropped or didn't fit (viewbsc.asm shows a sign then). The trial*
; words describe the line tried as a loop body (lineBoundary), run* the lines that are alike, shiftLines the loop's
; count and loopBody the start of its body.
nowQuad         equ keptColours+2*ringSize
atQuad          equ nowQuad+2
keptAt          equ nowQuad+4
codeAt          equ nowQuad+6
inexact         equ nowQuad+8
trialCode       equ nowQuad+10
trialQuad       equ nowQuad+12
trialEnd        equ nowQuad+14
trialWait       equ nowQuad+16
trialAt         equ nowQuad+18
trialOut        equ nowQuad+20
runStart        equ nowQuad+22
runEnd          equ nowQuad+24
runBytes        equ nowQuad+26
shiftLines      equ nowQuad+27
loopBody        equ nowQuad+28
        assert loopBody+2 <= borderTable
ringSize        equ 6           ;how many changes ahead we keep colours for (3 was too few for busy pictures)

; Time is counted in quads, 4 T-states: every instruction of the frame code takes whole quads. Quad 0 is the start
; of the OUT for line 0, cell 0, biased by quadBias so that the code's start, which comes earlier, is still positive.
; The frame code starts codeT0 T-states into the frame (borderLoop's poll and CALL after the interrupt), codeStart
; after its prologue. With the Scorpion's even M1 (an odd instruction takes a T-state more) it starts at codeT0Even,
; the prologue taking 27 T-states.
quadBias        equ 4096
mousePollT      equ 49          ;raw port, mask, shifts and merge with the keyboard
mousePollEven   equ 52
codeT0          equ 177+mousePollT
codeStart       equ codeT0+25   ;OR A, LD C,n, LD IX,nn
codeT0Even      equ 185+mousePollEven
countLimit      equ 6144        ;measureFrame gives up after this many rounds, about 2.4 frames
preloadBytes    equ #300        ;the frame's first colours are looked for in the first 32 lines at most
lateQuads       equ 2           ;a change may come this late, else it is dropped
loopQuads       equ 5           ;a loop's own cost per round: LD LX,n, RET C, NOP before it, DEC LX, JR NZ, RET C
loopLineBytes   equ 110         ;the longest line code we turn into a loop: JR must reach back over it
intFixed        equ 115         ;alignInt's T-states from an interrupt to its INC Ls, the delay aside
intFixedEven    equ 122         ;the same with the even M1

; borderTiming assembles a machine's timing entry: frameT T-states a frame, lineT a line, the first paper pixel at
; paperT. An OUT starts lead T-states before its cell: 10 on the Pentagon (the colour changes at the end of the I/O
; cycle), 8 in the ULA's 4-T-state cells on the Spectrums. firstY is the first line we draw: on the Spectrums the
; first 16 lines are in the vertical retrace. alignCell is where in the first paper line the code reads the screen to
; fall in step with the ULA (0 none, on the Pentagon and the Scorpion), alignRets the RET Cs after that read; oddPaper
; is 1 where the ULA port is contended in paper lines. evenM1 is the Scorpion's: an instruction of odd T-states takes
; one more.
;
; The frame code ends 3 T-states (mod 4) after it started, so the HALT phase alignInt sets up for the first frame
; holds for all of them. alignInt's probe runs frameT-intFixed-5-4m T-states after an interrupt (m = 0..5).
        macro borderTiming frameT,lineT,paperT,lead,firstY,alignCell,alignRets,oddPaper,evenM1
tz = paperT-32-lead-64*lineT    ;the T-state of the OUT for line 0, cell 0
        if evenM1
tk = ((tz-codeT0Even-27)&3)/2   ;the prologue's RET Cs (6 T-states each) put the code on the cells' quads
        else
tk = (tz-codeStart)&3           ;the prologue's RET Cs (5 T-states each)
        endif
        db lineT/4,firstY
        if evenM1
        dw (codeT0Even+27+6*tk-tz)/4+quadBias
        else
        dw (codeStart+5*tk-tz)/4+quadBias
        endif
        db tk
        if alignCell
        dw 64*lineT/4+alignCell+quadBias
        else
        dw 0
        endif
        db alignRets,oddPaper
        if evenM1
tk = ((codeT0Even-mousePollEven+3-tz)&3)/2    ;RET Cs at the end, to finish 3 T-states (mod 4) after the start
        else
tk = (codeT0-mousePollT+3-tz)&3
        endif
        dw (frameT-40-tz)/4+quadBias-3
        db tk
        if evenM1
        assert (frameT-intFixedEven-22)%4 == 0
        dw (frameT-intFixedEven-22)/24
        db (frameT-intFixedEven-22)%24/4+5
        db 2,10,opNop,opRetC
        dw sledEnd+10
        else
        dw (frameT-intFixed-5)/24
        db (frameT-intFixed-5)%24/4+2
        db 3,8,opRetC,opRet
        dw sledEnd+8
        endif
        endm

; The known machines by countFrame's rounds in a frame: each bound, then the timing for counts below it.
timings
        dw 2470                 ;fewer: unknown
        dw 2560
        borderTiming 69888,224,14344,8,16,0,0,0,1 ;Scorpion: no contention, even M1 (28 T-states a round)
        dw 2604
        borderTiming 69888,224,14336,8,16,10,2,1,0 ;48K
        dw 2637
        borderTiming 70908,228,14362,8,16,10,2,1,0 ;128K, +2
        dw 2670
        borderTiming 71680,224,17988,10,0,0,0,0,0 ;Pentagon
        dw 0                    ;more: unknown
timingPlus3                     ;the +2A/+3: the 128K's frame, the paper 3 T-states later, only memory contended
        borderTiming 70908,228,14365,8,16,10,3,0,0

; makeBorder builds the frame code for this machine. The screen is shown by then; the attributes and the border
; picture are moved to the window's end, and the code goes where the pixels were. Out: NC; CF if the machine's timing
; is unknown (the border stays in one colour). Spoils all but IX, IY.
makeBorder
        picture_speed plugin.TurboExact
        call measureFrame
        push af
        picture_speed plugin.TurboStartup
        pop af
        ret c
        ld hl,Window+borderScreenSize-1
        ld de,#FFFF
        ld bc,AttributesSize+4224
        lddr
        push ix
        call makeCode
        pop ix
        or a
        ret

; measureFrame counts the rounds of countFrame (27 T-states, 28 with the even M1) from one interrupt to the next and
; picks the timing from timings. The 128K's frame is the +2A/+3's too: its ROM tells them apart. Out: NC and timing
; set; CF if the frame is unknown or no interrupt came. IM 1, I = romI, interrupts on. Spoils AF, BC, DE, HL.
measureFrame
        di
        ld hl,borderTable
        ld bc,high borderHandler ;B = 0: 256 bytes, then the 257th
        call fill
        ld (hl),c
        ld a,opRet
        ld (borderHandler),a
        ld a,high borderTable
        ld i,a
        im 2
        ei
        halt                    ;a pending interrupt may end the first HALT at once (TS-Conf),
        ei                      ;so the second one is the frame's start
        halt
        ld a,opJp
        ld (borderHandler),a
        ld hl,measured
        ld (borderHandler+1),hl
        ld hl,0
        ei
countFrame                      ;until the next interrupt jumps to measured
        inc hl
        ld a,h
        cp high countLimit
        jp c,countFrame
        di                      ;no interrupt at all
        push hl                 ;for measured's POP
measured
        pop af                  ;drop the interrupt's return address
        im 1
        ld a,romI
        ld i,a
        ld a,opRet
        ld (borderHandler),a
        ei
        ex de,hl                ;DE = the rounds
        ld hl,timings
        call belowBound
        ret c                   ;too few
nextTiming
        ld a,(hl)
        inc hl
        or (hl)
        dec hl
        scf
        ret z                   ;too many
        call belowBound
        jr c,timingFound
        ld bc,timingSize
        add hl,bc
        jr nextTiming
timingFound                     ;HL: the timing
        ld a,(hl)
        cp 228/4
        jr nz,timingCopy        ;not the 128K's frame
        ld a,(ModelByte)        ;bit 0 is clear in the +2A/+3's ROM
        rra
        jr c,timingCopy
        ld hl,timingPlus3
timingCopy
        ld de,timing
        ld bc,timingSize
        ldir
        ld a,(retOp)
        ld (sledLast),a
        or a
        ret

belowBound                      ;CF if DE is below the word at HL; HL past it
        ld a,e
        sub (hl)
        inc hl
        ld a,d
        sbc a,(hl)
        inc hl
        ret

; loopCheck turns the line just tried (its code from trialCode) into a loop when the lines after it are alike. The
; loop needs at least 2 rounds, and all of them must come before limitQuad and before the ULA sync read, with the
; ring's changes still inside the alike lines. The line's code must be fit for a loop body: only waits and OUTs, one
; wait at least loopQuads long (trialWaits). Out: NC, the loop made and the state moved past the lines it draws
; (shiftState); CF, no loop. Spoils all but IX.
loopCheck
        ld l,(ix+7)
        ld h,(ix+8)
        dec hl
        dec hl                  ;the line before the one tried: it sets the colour the tried line starts with
        bit 7,h
        scf
        ret nz                  ;the tried line is line 0
        ld de,(runStart)
        or a
        sbc hl,de
        add hl,de
        jr c,runNew             ;before the run of alike lines we know
        ld de,(runEnd)
        sbc hl,de
        add hl,de
        jr c,runKnown           ;inside it
runNew                          ;find the run: lines with the same cells as this one, in the same part of the border
        ld (runStart),hl
        call lineAt
        ld a,b
        ld (runBytes),a
        ld (runLimit),de
        ld e,l
        ld d,h                  ;DE = runStart's cells
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a                  ;HL = the next line's cells
        ld bc,(runStart)
runLine
        inc bc                  ;HL's line
        push hl
runLimit equ $+1
        ld hl,0
        or a
        sbc hl,bc
        pop hl
        jr z,runFound           ;the end of this part of the border
        push bc
        push de
        ld a,(runBytes)
        ld b,a
runByte
        ld a,(de)
        xor (hl)
        and %00111111
        jr nz,runDiffers
        inc de
        inc hl
        djnz runByte
        pop de
        pop bc
        jr runLine
runDiffers
        pop de
        pop bc
runFound
        ld (runEnd),bc
runKnown
        push ix
        ld hl,(e0At)
        ld de,changes+changeSize
        or a
        sbc hl,de
        jr nc,farthestSlot      ;the slot before the head
        ld hl,(ringSize-1)*changeSize ;the head is the first slot: the last one
farthestSlot
        ld de,changes
        add hl,de
        push hl
        pop ix                  ;the farthest change ahead
        ld a,(ix+4)
        inc a
        jr z,noLoop             ;no changes left
        ld hl,(runEnd)
        ld e,(ix+7)
        ld d,(ix+8)
        scf
        sbc hl,de               ;how many lines the loop may skip
        jr c,noLoop
        jr z,noLoop
        ld b,l                  ;(fewer than 256)
        ld hl,(limitQuad)
        ld de,(alignQuad)
        ld a,d
        or e
        jr z,latestSet          ;no sync read
        dec de
        sbc hl,de               ;(NC)
        add hl,de
        jr c,latestSet          ;limitQuad comes first
        ex de,hl
latestSet                       ;HL = the latest quad the loop may reach
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        jr c,noLoop
        pop ix
        ld a,(lineQuads)
        ld e,a
        ld d,0
        ld c,d
countLines                      ;C = the lines that fit, B at most
        sbc hl,de               ;(NC)
        jr c,linesCounted
        inc c
        djnz countLines
linesCounted
        ld a,c
        cp 2
        ret c                   ;fewer than 2 rounds
        ld (shiftLines),a
        exx
        ld (trialEnd),hl
        exx
        call trialWaits
        ret c
        call makeLoop
        ret c                   ;too long for the JR
        jp shiftState
noLoop
        pop ix
        scf
        ret

; trialWaits checks that the tried line's code (trialCode to trialEnd) holds only waits (NOP, JR $+2, CALL into sled)
; and OUT (C),r, and finds the first wait of at least loopQuads: its length in trialWait, its start in trialAt, the
; OUT after it in trialOut. Out: CF if there is no such wait or the code holds anything else. Spoils AF, BC, DE, HL.
trialWaits
        ld hl,(trialCode)
onlyWaits
        push hl
        ld de,(trialEnd)
        or a
        sbc hl,de
        pop hl
        jr nc,onlyWaitsDone
        ld a,(hl)
        inc hl
        or a
        jr z,onlyWaits
        cp opJr
        jr z,onlySkip1
        cp opEd
        jr z,onlySkip1
        cp opCall
        scf
        ret nz
        inc hl
onlySkip1
        inc hl
        jr onlyWaits
onlyWaitsDone
        ld hl,(trialCode)
waitStart
        ld (trialAt),hl
        ld de,0                 ;the wait's quads
waitItem
        push de
        ld de,(trialEnd)
        or a
        sbc hl,de
        add hl,de
        pop de
        ccf
        ret c                   ;the code's end
        ld a,(hl)
        inc hl
        or a
        jr z,waitNop
        cp opJr
        jr z,waitJr
        cp opCall
        jr z,waitSled
        cp opEd
        scf
        ret nz                  ;a load or the sync read
        dec hl                  ;an OUT
        ld a,d
        or a
        jr nz,waitFound
        ld a,e
        cp loopQuads
        jr nc,waitFound
        inc hl
        inc hl
        jr waitStart
waitFound
        ld (trialWait),de
        ld (trialOut),hl
        or a
        ret
waitNop
        inc de
        jr waitItem
waitJr                          ;JR $+2
        inc hl
        inc de
        inc de
        inc de
        jr waitItem
waitSled                        ;CALL sledBase-q: q quads
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,(sledBase)
        or a
        sbc hl,bc
        add hl,de
        ex de,hl
        pop hl
        jr waitItem

; lineAt finds line HL (0..303) in the picture. Out: HL its cells, B their bytes, DE the line where its part of the
; border ends (64, 256 or 304). Spoils AF, C.
lineAt
        ld de,borderCells       ;above the paper
        ld bc,64
        ld a,h
        or a
        jr nz,lineUnder
        ld a,l
        sub c
        jr c,lineWide
        ld l,a                  ;beside the paper: 8 bytes a line
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,borderCells+64*24
        add hl,de
        ld b,8
        ld de,256
        ret
lineUnder
        ld h,0                  ;the line minus 256
        ld de,borderCells+64*24+192*8
        ld bc,304
lineWide                        ;HL: the line within its part, DE: the part's cells, BC: its end; 24 bytes a line
        push bc
        ld c,l
        ld b,h
        add hl,hl
        add hl,bc
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,de
        pop de
        ld b,24
        ret

; makeLoop turns the tried line into a loop of shiftLines rounds over the lines after it. The line's code is split at
; its loop wait (trialAt, the OUT after it at trialOut):
;
;       <code before the wait>
;       LD LX,n : padOp : NOP
; body: <the wait, loopQuads shorter> <code after the wait> <code before the wait>
;       DEC LX : JR NZ,body
;       padOp
;       <the wait, loopQuads shorter> <code after the wait>
;
; Each round takes exactly a line, and IX is #4000 again at the end (LX = 0). The loop is built after the code, then
; moved down over the tried line. Out: CF if the body is out of the JR's reach (the code left as it was). Spoils AF,
; BC, DE, HL.
makeLoop
        ld hl,(trialEnd)
        ld de,(trialCode)
        or a
        sbc hl,de
        ld a,l
        cp loopLineBytes+1
        ccf
        ret c                   ;too long
        call emitBefore
        ld a,opDd
        call emitA
        ld a,opLdLN
        call emitA
        ld a,(shiftLines)
        call emitA
        ld a,(padOp)
        call emitA
        xor a                   ;NOP
        call emitA
        exx
        ld (loopBody),hl
        exx
        call emitAfter
        call emitBefore
        ld a,opDd
        call emitA
        ld a,opDecL
        call emitA
        exx
        push hl
        exx
        pop de
        inc de
        inc de                  ;past the JR
        ld hl,(loopBody)
        or a
        sbc hl,de               ;the JR's offset: loopLineBytes keeps it in reach
        ld a,opJrNz
        call emitA
        ld a,l
        call emitA
        ld a,(padOp)
        call emitA
        call emitAfter
        exx
        push hl
        exx
        pop hl
        ld de,(trialEnd)
        or a
        sbc hl,de
        ld c,l
        ld b,h
        ex de,hl
        ld de,(trialCode)
        ldir
        push de
        exx
        pop hl
        exx
        ret

emitBefore                      ;the tried line's code before its loop wait
        ld hl,(trialCode)
        ld de,(trialAt)
        jr emitPart
emitAfter                       ;the loop wait, loopQuads shorter, and the code after it
        ld hl,(trialWait)
        ld de,-loopQuads
        add hl,de
        call emitDelay
        ld hl,(trialOut)
        ld de,(trialEnd)
emitPart                        ;the code from HL to DE
        ex de,hl
        or a
        sbc hl,de
        ret z
        ld c,l
        ld b,h
        ex de,hl
        jp emitCopy

; shiftState moves makeCode's state on by shiftLines lines: nowQuad, the ring of changes and the scanner. Out: NC.
shiftState
        ld a,(shiftLines)
        ld c,a
        ld b,0
        ld a,(lineQuads)
        ld e,a
        ld d,b
        ld hl,0
        push bc
shiftQuads
        add hl,de
        dec c
        jr nz,shiftQuads
        ex de,hl                ;DE = the quads
        ld hl,nowQuad
        call shiftWord
        ld hl,lineQuad
        call shiftWord
        ld hl,lineStartLo
        call shiftWord
        pop bc                  ;BC = the lines
        ld hl,changes
        ld a,ringSize
shiftRing                       ;each entry of changes moved on by DE quads and BC lines
        push af
        call shiftWord          ;the earliest quad
        call shiftWord          ;the latest quad
        inc hl                  ;the colour
        call shiftWord          ;its line's quad
        push de
        ld d,b
        ld e,c
        call shiftWord          ;its line
        pop de
        pop af
        dec a
        jr nz,shiftRing
        ld d,b
        ld e,c
        ld hl,lineY
        call shiftWord
        ld a,(runBytes)
        ld e,a
        ld hl,(scanPtr)
shiftScan
        add hl,de
        dec c
        jr nz,shiftScan
        ld (scanPtr),hl
        or a
        ret

shiftWord                       ;the word at HL plus DE; HL past it
        ld a,(hl)
        add a,e
        ld (hl),a
        inc hl
        ld a,(hl)
        adc a,d
        ld (hl),a
        inc hl
        ret

; makeCode builds the frame code at borderCode:
;
; - the prologue: C = the port, IX = the screen for the sync read;
; - the frame's first colours loaded, as many as there are free registers;
; - for each colour change, in the order the beam meets them: OUT (C),r at its cell's quad, or as early as the cells
;   before it allow; on the 48K and the 128K an OUT in a paper line goes on an odd quad, where the ULA doesn't stall
;   it; the register loaded before it, giving up the one used longest ago that none of the next changes needs; loads
;   for the next changes in the wait before it, while the wait allows;
; - a line's code made a loop for the alike lines after it (lineBoundary);
; - on the Spectrums the ULA sync read in the first paper line (emitAlign);
; - RET Cs and RET.
;
; Changes past limitQuad or past the code's room are dropped. The code's end goes to codeAt. HL' is the code pointer
; throughout (emitA). Spoils all.
makeCode
        exx
        ld hl,borderCode
        exx
        ld hl,prologue
        ld bc,prologueEnd-prologue
        call emitCopy
        ld a,(startRets)
        call emitRetCs
        ld hl,(startQuad)
        ld (nowQuad),hl
        ld hl,colourRegs        ;colourRegs and regColours: none
        ld bc,(8+6)*256+#FF
        call fill
        ld b,14                 ;regStamps: never used
        inc c                   ;(C = 0)
        call fill
        ld a,6
        ld (colourRegs+6),a     ;yellow is always in C
        ld bc,(lineQuads)       ;C = lineQuads, B = firstLine
        assert firstLine == lineQuads+1
        ld e,b
        ld d,0
        ld (lineY),de
        ld b,d                  ;BC = lineQuads
        ld hl,quadBias
        inc e
firstQuad                       ;firstLine*lineQuads
        dec e
        jr z,firstQuadSet
        add hl,bc
        jr firstQuad
firstQuadSet
        ld (lineQuad),hl
        ld hl,(lineY)           ;skip the lines above the first one drawn
        call lineAt
        ld (scanPtr),hl
preloadByte                     ;load the frame's first colours before it starts
        ld a,(hl)
        call preloadColour
        jr nz,preloaded         ;all registers taken
        ld a,(hl)
        rrca
        rrca
        rrca
        call preloadColour
        jr nz,preloaded
        inc hl
        ld a,l
        cp low (borderCells+preloadBytes)
        jr nz,preloadByte
        ld a,h
        cp high (borderCells+preloadBytes)
        jr nz,preloadByte
preloaded
        ld hl,24*256            ;D: 24 bytes of a line above the paper, E: from cell 0
        ld (scanState),hl
        ld hl,#FFFE             ;no colour yet
        ld (scanColours),hl
        ld a,l
        ld (lineLow),a          ;no line seen
        ld hl,0
        ld (inexact),hl
        ld (lineStartLo),hl     ;the first visible cell's change may come any time before it
        ld (runStart),hl        ;no alike lines known
        ld (runEnd),hl
        ld (trialQuad),hl       ;no line tried
        xor a
        ld (lineSide),a
        ld (rightHalf),a
        inc a
        ld (hoistFrom),a
        ld hl,keptColours
        ld (keptAt),hl
        ld ix,changes
        ld (e0At),ix
        ld b,ringSize
firstChanges                    ;fill the ring
        push bc
        push hl
        call nextChange
        pop hl
        call keepColour
        inc hl
        ld de,changeSize
        add ix,de
        pop bc
        djnz firstChanges
changeLoop
e0At equ $+2
        ld ix,changes           ;the change we make now, the ring's head
        ld a,(ix+4)
        cp #FF
        jp z,codeEnd            ;no more
        exx
        ld a,h
        exx
        cp high borderCodeLimit
        jr c,roomLeft
        ld (inexact),a          ;out of room: the rest is dropped
        jp codeEnd
roomLeft
        ld a,(ix+7)
lineLow equ $+1
        cp 0
        call nz,lineBoundary    ;the first change on its line
        ld hl,(alignQuad)
        ld a,h
        or l
        jr z,aligned
alignCheck
        ld e,(ix+2)             ;its latest quad
        ld d,(ix+3)
        ex de,hl
        or a
        sbc hl,de
        jr c,aligned            ;the change comes before the sync read
        ld hl,(nowQuad)
        ex de,hl                ;HL = alignQuad, DE = now
        or a
        sbc hl,de
        add hl,de
        jr nc,alignNow
        call alignLater         ;too late for it: the next paper line
        jr alignCheck
alignNow
        call emitAlign
aligned
        ld hl,(limitQuad)
        ld de,(nowQuad)
        or a
        sbc hl,de
        jr nc,inLimit
        ld (inexact),hl         ;past limitQuad: no time left for the rest
        jp codeEnd
inLimit
        ld a,(ix+4)
        call findColour
        jr z,colourIn
        call loadColour         ;C = the register
colourIn
        call touch
        ld b,0
        ld hl,regOuts
        add hl,bc
        ld a,(hl)
        ld (outOp),a            ;its OUT (C),r
        ld l,(ix+0)             ;its earliest quad
        ld h,(ix+1)
        ld de,(nowQuad)
        or a
        sbc hl,de
        jr nc,waitFor           ;HL = the quads to wait
        ld hl,0                 ;we are past it already
waitFor
        add hl,de
        ld (atQuad),hl
        ld a,(oddInPaper)
        or a
        jr z,atSet
        ld e,(ix+5)             ;its line's quad
        ld d,(ix+6)
        sbc hl,de               ;the OUT's quad within the line (NC after OR A)
        jr c,atSet              ;the line before's retrace
        ld a,h
        or a
        jr nz,atSet             ;a later line: it will be dropped as late
        ld a,l
        cp 8
        jr c,atSet              ;the left side
        cp 40
        jr nc,atSet             ;the right side
        rra
        jr c,atSet              ;an odd quad: no stall
        ld a,(ix+8)
        or a
        jr nz,atSet             ;under the paper
        ld a,(ix+7)
        cp 64
        jr c,atSet              ;above it
        ld hl,(atQuad)          ;an even quad while the paper is read: one quad later
        inc hl
        ld (atQuad),hl
atSet
        ld hl,(atQuad)
        ld e,(ix+2)             ;its latest quad
        ld d,(ix+3)
        or a
        sbc hl,de               ;how late it is
        jr c,onTime
        jr z,onTime
        ld (inexact),hl         ;late: shown late or dropped
        ld a,h
        or a
        jp nz,dropChange
        ld a,(alignQuad+1)      ;before the sync read the timing isn't certain yet: drop it
        or a
        jp nz,dropChange
        ld a,l
        cp lateQuads+1
        jp nc,dropChange        ;too late: never fall behind the beam, the frame must keep its length
        ld hl,(limitQuad)
        ld de,(atQuad)
        or a
        sbc hl,de
        jp c,dropChange         ;nor go past limitQuad
onTime
        ld hl,(atQuad)
        ld de,(nowQuad)
        or a
        sbc hl,de               ;the wait
hoistFrom equ $+1
        ld e,0                  ;the first ring change whose colour may still need a load
        ld a,(keptAt)
        add a,e
        ld (hoistAt),a
hoist                           ;load the next changes' colours in the wait
        ld a,e
        cp ringSize
        jr nc,hoisted           ;all loaded
        ld a,h
        or a
        jr nz,hoistOne
        ld a,(loadQuads)
        dec a
        cp l
        jr nc,hoisted           ;no time for a load
hoistOne
hoistAt equ $+1
        ld a,(keptColours)
        cp #FF
        jr z,hoisted            ;no change there
        push hl
        call findColour
        jr z,hoistNext          ;already in a register
        push de
        call loadColour
        pop de
        pop hl
        ld a,(loadQuads)
        ld b,a
hoistWait                       ;the wait is shorter by the load
        dec hl
        djnz hoistWait
        push hl
hoistNext
        pop hl
        ld a,(hoistAt)
        inc a
        ld (hoistAt),a
        inc e
        jr hoist
hoisted
        ld a,e
        ld (hoistFrom),a
        call emitDelay
        ld hl,(atQuad)
        ld de,3                 ;the OUT
        add hl,de
        ld (nowQuad),hl
outOp equ $+1
        ld a,0                  ;(loadColour never gives up the register of a ring change)
        exx
        ld (hl),opEd            ;OUT (C),r
        inc hl
        ld (hl),a
        inc hl
        exx
dropChange                      ;the border keeps the previous colour until the next change
        ld ix,(e0At)            ;move the ring on: the head's slot gets the next change
        call nextChange
        ld hl,(keptAt)
        call keepColour
        inc hl
        ld de,(e0At)
        ld a,l
        cp low (keptColours+ringSize)
        jr nz,ringOn
        ld hl,keptColours       ;wrap around
        ld de,changes-changeSize
ringOn
        ld (keptAt),hl
        ex de,hl
        ld de,changeSize
        add hl,de
        ld (e0At),hl
        ld hl,hoistFrom         ;the loaded colours are one change nearer now
        dec (hl)
        jp nz,changeLoop
        inc (hl)
        jp changeLoop

keepColour                      ;IX's colour into its slot HL in keptColours, and ringSize further on
        ld a,(ix+4)
        ld (hl),a
        ld de,ringSize
        add hl,de
        ld (hl),a
        sbc hl,de               ;(NC)
        ret


codeEnd
        ld hl,(alignQuad)
        ld a,h
        or l
        call nz,emitAlign       ;the sync read, if no change came after it
        ld a,(endRets)
        call emitRetCs
        ld a,opRet
        call emitA
        exx
        ld (codeAt),hl
        exx
        ret

prologue                        ;copied to the frame code's start: NC for the RET C waits, the port, the screen
        or a
        ld c,ULA
        ld ix,Screen
prologueEnd

; emitAlign puts the ULA sync read at alignQuad. On the 48K and the 128K the ULA stalls a screen read until its free
; T-state, so after the read the code is in step with the beam whatever it was before; the +2A/+3 stalls in its own
; way, with the same effect. The same cell is read in each frame, so the phase is the same too. alignRets RET Cs after
; the read bring the code back onto the cells' quads; alignQuad becomes 0. If the code is already past alignQuad, the
; read moves to the next paper line.
emitAlign
        ld hl,(alignQuad)
        ld de,(nowQuad)
        or a
        sbc hl,de
        add hl,de
        jr nc,alignWait
        call alignLater
        jr emitAlign
alignWait
        sbc hl,de               ;NC
        call emitDelay
        ld hl,alignRead
        ld bc,alignReadEnd-alignRead
        call emitCopy
        ld a,(alignRets)
        call emitRetCs
        ld hl,(alignQuad)
        ld de,10
        add hl,de
        ld (nowQuad),hl
        ld hl,0
        ld (alignQuad),hl
        ret

alignLater                      ;HL = alignQuad: the same cell of the next line
        ld a,(lineQuads)
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld (alignQuad),hl
        ret

alignRead                       ;copied: the read, 20 T-states and the stall; with alignRets RET Cs 40 in all
        bit 0,(ix+0)
alignReadEnd

; lineBoundary runs at a line's first change (IX). If the previous line was tried and took exactly a line's quads,
; it may become a loop (loopCheck). Otherwise this line is tried: its code is marked from here on. Spoils all but IX.
lineBoundary                    ;A = the line's low byte
        ld hl,lineLow
        ld e,(hl)
        ld (hl),a
        dec a
        sub e
        jr nz,trialBegin        ;not the next line
        ld hl,(nowQuad)
        ld de,(trialQuad)
        sbc hl,de               ;(NC)
        ld a,h
        or a
        jr nz,trialBegin        ;not a line's quads
        ld a,(lineQuads)
        cp l
        jr nz,trialBegin
        call loopCheck
        jr c,trialBegin
        ld a,(ix+7)
        ld (lineLow),a          ;the loop moved the line on
trialBegin
        ld hl,(nowQuad)
        ld (trialQuad),hl
        exx
        ld (trialCode),hl
        exx
        ret

; preloadColour loads colour A (bits 0-2) into a free register unless one has it already. Out: NZ when no register is
; free any more (they are taken in order, so it's enough to look at L). Keeps HL.
preloadColour
        and 7
        push hl
        call findColour
        call nz,loadColour
        pop hl
        ld a,(regColours+5)
        inc a
        ret

; findColour: A = a colour. Out: Z if a register holds it, C = that register (0..5, 6 for yellow). Keeps A; spoils HL.
findColour
        ld l,a
        ld h,high colourRegs
        ld c,(hl)
        bit 7,c
        ret

; emitRetCs adds A RET Cs (5 T-states each, as the code keeps NC), emitCopy BC bytes from HL, emitA the byte A, all at
; HL'.
emitRetCs
        or a
        ret z
        ld b,a
emitRetC
        ld a,opRetC
        call emitA
        djnz emitRetC
        ret

emitCopy
        ld a,(hl)
        call emitA
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,emitCopy
        ret

emitA
        exx
        ld (hl),a
        inc hl
        exx
        ret

; touch marks register C as used now. Keeps BC.
touch
        ld a,c
        add a,a
        add a,low regStamps
        ld l,a
        ld h,high regStamps
        ld de,(nowQuad)
        ld (hl),e
        inc l
        ld (hl),d
        ret

regOuts                         ;the second byte of OUT (C),r for A, B, D, E, H, L, C
        db #79,#41,#51,#59,#61,#69,#49

; emitDelay adds code that takes HL quads: JR $+2 (3 quads) and NOPs for waits shorter than sledQuads, a CALL into
; sled for the longer ones, several CALLs for the longest. Spoils AF, BC, DE, HL.
emitDelay
        ld a,(sledQuads)
        ld b,a                  ;the shortest sled wait
        add a,sledLength        ;the longest
        inc h
        dec h
        jr nz,longDelay
        cp l
        jr c,longDelay
        ld a,l
        cp b
        jr nc,sledDelay
shortDelay
        cp 3
        jr c,nops
        sub 3
        ld b,a
        ld a,opJr
        call emitA
        xor a
        call emitA
        ld a,b
        jr shortDelay
nops
        or a
        ret z
        ld b,a
nop1
        xor a
        call emitA
        djnz nop1
        ret
longDelay                       ;A = the longest sled wait: one such CALL, then the rest
        ld e,a
        ld d,0
        or a
        sbc hl,de
        push hl
        call sledDelay
        pop hl
        jr emitDelay
sledDelay                       ;A quads: CALL sledBase-A
        ld e,a
        ld d,0
        ld hl,(sledBase)
        or a
        sbc hl,de
emitCall
        ld a,opCall
        call emitA
        ld a,l
        call emitA
        ld a,h
        jr emitA

; loadColour loads colour A (never yellow) into a free register, or else into the one used longest ago whose colour
; none of the ring's changes needs. LD r,n and RET C take 3 quads (LD r,n alone, 2 quads, with the even M1). Such a
; register always exists: the ring has 6 colours at most and A is one of them, so the 6 registers hold 5 at most.
; Out: NC, C = the register, marked as used now. Spoils AF, B, DE, HL.
loadColour
        ld (loadingColour),a
        ld hl,#FFFF
        ld (victimStamp),hl
        ld a,l
        ld (victimReg),a
        ld c,0
victimNext
        ld a,c
        add a,low regColours
        ld l,a
        ld h,high regColours
        ld a,(hl)               ;its colour
        cp #FF
        jr z,loadInto           ;free
        ld hl,(keptAt)
        ld b,ringSize
kept
        cp (hl)
        jr z,victimSkip         ;a coming change needs it
        inc hl
        djnz kept
        ld a,c
        add a,a
        add a,low regStamps
        ld l,a
        ld h,high regStamps
        ld e,(hl)
        inc l
        ld h,(hl)
        ld l,e                  ;its last use
victimStamp equ $+1
        ld de,0
        ex de,hl
        or a
        sbc hl,de               ;CF: used later than the best so far
        jr c,victimSkip
        ld (victimStamp),de
        ld a,c
        ld (victimReg),a
victimSkip
        inc c
        ld a,c
        cp 6
        jr c,victimNext
victimReg equ $+1
        ld a,0
        ld c,a
loadInto                        ;C = the register
loadingColour equ $+1
        ld d,0                  ;the colour
        ld a,c
        add a,low regColours
        ld l,a
        ld h,high regColours
        ld a,(hl)               ;its old colour
        ld (hl),d
        cp #FF
        jr z,colourRegSet
        ld l,a
        ld (hl),#FF             ;the old colour is in no register now
colourRegSet
        ld l,d
        ld h,high colourRegs
        ld (hl),c
        ld b,0
        ld hl,regOuts
        add hl,bc
        ld a,(hl)
        sub #41-opLdB           ;LD r,n from OUT (C),r
        call emitA
        ld a,d
        or #18                  ;the MIC and speaker bits as in C (#FE), so the speaker doesn't click
        call emitA
        ld a,(loadQuads)
        ld e,a
        cp 3
        ld a,opRetC
        call z,emitA
        ld hl,(nowQuad)
        ld d,0
        add hl,de
        ld (nowQuad),hl
        call touch
        or a
        ret

; nextChange puts the next colour change into the entry at IX. It scans the picture from scanPtr on, byte by byte
; while both cells have the last colour, line by line (a line above or under the paper is one segment of 24 bytes, a
; paper line two of 4). The change's latest quad is its cell's; its earliest is right after the visible cell before
; it. Beside the paper the right side's first change may come right after cell 9: the paper's first two cells are a
; margin for machines that show the border a cell or two early. A line's first cell may change right after the
; previous line's cell 47 (lineStartLo). The colour is #FF when nothing is left (past line 303 or past limitQuad).
; Spoils all but IX.
nextChange
scanPtr equ $+1
        ld hl,borderCells
scanState equ $+1
        ld de,0                 ;D: the bytes left in the segment, E: the cell of the byte's low half
scanColours equ $+1
        ld bc,0                 ;B: the last colour in both halves of a byte (#FF none), C: the colour (#FE none)
        ld a,d
        or a
        jr z,segmentEnd
scanByte
        ld a,(hl)
        and %00111111
        cp b
        jr nz,byteChange
        inc hl
        inc e
        inc e
        dec d
        jr nz,scanByte
segmentEnd                      ;the paper line's right side after its left, else the next line
lineSide equ $+1
        ld a,0                  ;1: the left side of a paper line is done
        or a
        jr z,nextScanLine
        xor a
        ld (lineSide),a
        inc a
        ld (rightHalf),a
        ld de,4*256+40
        jr scanByte
nextScanLine
        push hl
lineY equ $+1
        ld hl,0
        inc hl
        ld (lineY),hl
        ld de,-304
        add hl,de
        jr c,scanDone           ;past line 303
        ld hl,(lineQuad)
        ld de,48
        add hl,de
        ld (lineStartLo),hl     ;after the line's cell 47
        ld a,(lineQuads)
        sub 48
        ld e,a
        ld d,0
        add hl,de
        ld (lineQuad),hl
        xor a
        ld (rightHalf),a
        ld hl,(lineY)
        ld de,24*256
        ld a,h
        or a
        jr nz,scanLineSet       ;under the paper
        ld a,l
        cp 64
        jr c,scanLineSet        ;above it
        ld a,1
        ld (lineSide),a
        ld d,4
scanLineSet
        pop hl
        jr scanByte
scanDone
        pop hl
        jr noneLeft
byteChange                      ;A: the two cells, at least one of another colour than C
        ld b,a
        and 7
        cp c
        jr z,highCell
        ld c,a                  ;the low cell changes; look at this byte again next time
        ld a,e
        jr changeAt
highCell
        ld a,b
        rrca
        rrca
        rrca
        and 7
        ld c,a                  ;the high cell changes; go on with the next byte
        inc hl
        ld a,e
        inc e
        inc e
        dec d
        inc a
changeAt                        ;A = the cell, C = the colour
        ld (scanPtr),hl
        ld (scanState),de
        ld (ix+4),c
        ld e,a
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,c
        ld b,a
        ld (scanColours),bc
        ld d,0
lineQuad equ $+1
        ld hl,0
        add hl,de               ;the latest quad (NC)
        ld bc,(limitQuad)
        sbc hl,bc
        jr z,inTime
        jr nc,pastLimit         ;past limitQuad
inTime
        add hl,bc
        ld b,h
        ld c,l
        ld a,e
        or a
        jr z,firstCell
        cp 40
        jr nz,changeLo          ;the earliest is the latest
rightHalf equ $+1
        ld a,0
        or a
        jr z,changeLo           ;cell 40 above or under the paper
        ld hl,(lineQuad)        ;beside the paper: after cell 9
        ld de,10
        add hl,de
        jr changeLo
firstCell
lineStartLo equ $+1
        ld hl,0
changeLo                        ;HL = the earliest quad, BC = the latest
        ex de,hl
        push ix
        pop hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        inc hl
        ld de,(lineQuad)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld de,(lineY)
        ld (hl),e
        inc hl
        ld (hl),d
        ret

pastLimit                       ;HL not 0: the change dropped (the last line's right on the Pentagon, TS-Conf)
        ld (inexact),hl
noneLeft
        ld (ix+4),#FF
        ld hl,304
        ld (lineY),hl           ;nothing from now on
        xor a
        ld (scanState+1),a
        ld (lineSide),a
        ret


; fill fills B bytes (0 means 256) from HL with C. Out: HL past them, B = 0.
fill
        ld (hl),c
        inc hl
        djnz fill
        ret
