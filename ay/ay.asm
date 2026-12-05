; SPDX-License-Identifier: MIT (see LICENSE)
;
; AY, a QC plugin playing AY files (.ay, ZXAYEMUL: Z80 code with its music, mostly ripped from games; the format by
; Patrik Rak and James McKay, as Sergey Bulba's Ay_Emul plays it). A song gets the memory the format gives it, #5B00
; to #FFFF, as the format fills it (zeros, its blocks); QC is put away meanwhile and back after: its #5E00-#78FF in
; page 7 (#C000-#DAFF), the rest of its #5B00-#7FFF and its #BF00-#BFFF in the main screen's pixels (Kept), under
; attributes with the ink as the paper. The player runs from the screen too (the resident, its top third on), past
; QC's functions while the song plays: its own keys, frames and view. The screen: the top two thirds an attributes'
; picture ("PLAYING AY SONG" in blue), the bottom third the view: the channels' volumes (lines 19..21, attributes),
; line 22 the format and the song's name, line 23 its author, the song's number of all, the time, the modes.
;
; As the format's player: init called (below #4000 not: the format's RET there), then each frame the interrupt routine
; (#4000 on, the interrupts on: tuneInterrupt) past the ROM's interrupt (IM 1; the system variables it writes kept round
; it); an interrupt of 0 the song's own IM 2; one below #4000 none (init the music, the beeper's). Blocks below #4000 of
; the BASIC 48 ROM's bytes (the format's machine has RAM there) are skipped, others refused, as blocks in the screen and
; a stack below #5B00. Keys: p the pause and f fast (3 interrupts a frame; songs with an interrupt routine), l the
; looping (on: the song plays on; off: at the song's end, its length or 3 minutes, or init back, the next song, past the
; last the next file), 5 (cursor left) the previous song, 8 (cursor right) or Space the next, b from the beginning,
; Enter or 0 the next file, c nothing (the songs write the AY themselves), any other key (Edit and Break too) back to
; QC. l and f are QC's settings (plugin.ValMusic).
;
; Build: just build in the plugins' folder, or sjasmplus ay/ay.asm (writes the file AY).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
MouseButtons    equ #FADF       ;a Kempston mouse's buttons, 0 pressed
        endmodule

StackRoom       equ 32          ;the image's start (QC's Get; its stack at plugin.At+Size)

        org plugin.At
        pluginHeaderCovers Size
        module ay

; The memory as the song plays: the song #5B00-#FFFF; QC's kept parts (Kept: keptParts) and the player in the main
; screen.
Window          equ #C000       ;the file's first 16K (the plugin's page 0), the song's #C000-#FFFF as it plays
Part2           equ #8000       ;the file's bytes past 16K, Part2Size of them (FnRead puts QC's overlay past them)
Part2Size       equ #2300
FileLimit       equ #4000+Part2Size ;the file's bytes the plugin reads (25 344)
FileAt          equ #5B00       ;the file laid from here as the blocks go to their places
; Keep the player in #4000-#47FF and QC's saved data after it. AY songs that draw on screen tend to write
; the lower parts more often. keptSum detects changes to the saved QC data before returning to QC.
ResidentAt      equ #4000       ;the player
DataAt          equ tuneVector-BlocksMax*6 ;its data: Blocks, the variables (Data), the time's characters (glyphs),
                                ;the stack
NameBuffer      equ #BE00       ;plugin.ValLongName's 256 bytes (the plugin's second chunk: its size plugin.SizeMost)
KeptBig         equ #4B00       ;QC's #5B00-#5DFF, #BF00-#BFFF, #7900-#79FF (keptParts)
Third3          equ #5000       ;the bottom third: its pixel lines' first 192 bytes (lines 16..21) QC's #7A00-#7FFF
Chunk           equ 6*32
Stack           equ KeptBig
Blocks          equ DataAt      ;the song's blocks, 6 bytes each: the place, the length, the offset in the file
BlocksMax       equ 32
Data            equ Blocks+BlocksMax*6
Kept7           equ #5E00       ;QC's #5E00-#78FF: page 7's #C000-#DAFF
Kept7Size       equ #1B00
Line22          equ #50C0
Line23          equ #50E0
Attributes      equ #5800
RomFont         equ #3D00       ;the BASIC 48 ROM's characters (its space the empty icon)
CharWidth       equ 5           ;QC's font's (plugin.FnPrint)
Bright          equ #40
Paper           equ 8
Blue            equ 1
Red             equ 2
Green           equ 4
Cyan            equ 5
Yellow          equ 6
White           equ 7
DefaultLength   equ 3*60*50     ;a song's of no length (its 0) with no looping: 3 minutes, as Ay_Emul's
KindRoutine     equ 1           ;kind: an interrupt routine (#4000 on)
KindIm2         equ 2           ;the song's own IM 2 (its interrupt 0); neither: init alone

; Data: the player's variables
tuneVector      equ #49FF       ;tuneInterrupt (I tuneTable, the bus #FF): the player's, not the song's
        assert Data == tuneVector
tuneRegs        equ tuneVector+2 ;the song's registers between its calls: AF, BC, DE, HL, IX, IY, AF', BC', DE', HL'
tuneRegsEnd     equ tuneRegs+20
varsKept        equ tuneRegsEnd ;13 bytes: the ROM's interrupt's system variables (swapVars)
savedVolumes    equ varsKept+13 ;3: the AY's volumes as the pause came
levels          equ savedVolumes+3 ;3: the bars' levels
timeText        equ levels+4    ;"00:00" (its byte before it the sentinel: timeStart)
numberText      equ timeText+5  ;the song's number of all ("255/255")
song            equ numberText+7 ;the song playing (0 the first)
lastSong        equ song+1      ;the songs less 1
music           equ lastSong+1  ;QC's settings for music (plugin.Music*)
fileLength      equ music+1     ;3 bytes
length          equ fileLength+3 ;the song's length in frames (its 0: DefaultLength)
played          equ length+2    ;its frames played (a fast frame's 3)
init            equ played+2
interrupt       equ init+2
kind            equ interrupt+2 ;Kind*
tick            equ kind+1      ;frames into the second
paused          equ tick+1      ;#FF the pause
quarks          equ paused+1    ;the interrupt routine's calls a frame (1, or 3 fast)
keyHeld         equ quarks+1    ;keyScan's last (a press: another)
ended           equ keyHeld+1   ;1: init alone, back; 2: an IM 2 of the song's not taken (I below #38)
keptSumAt       equ ended+1     ;keptSum's as QC went away
fileBlock       equ keptSumAt+2 ;IX at the start: the file's block (QC's: its name)
glyphs          equ fileBlock+2 ;"0".."9", ":" as QC's font has them (FnPrint at a cell's left), 8 bytes each
DataEnd         equ glyphs+11*8
        assert high glyphs == high (DataEnd-1) && DataEnd+88 <= Stack ;room for calls and interrupts

; Start: the file's signature (else QC's: plugin.ReasonNotMine), the resident to its place, QC's settings for music,
; the file's length, the keys down now (Enter) no press, the screen's attributes (the picture: sprite; the view's:
; runs), the first song.
Start
        assert Start == plugin.Entry
        ld hl,Window
        ld de,signature
        ld b,8
signatureByte
        ld a,(de)
        cp (hl)
        jp nz,notMine
        inc de
        inc hl
        djnz signatureByte
; the attributes first (the picture: sprite; the bottom third black), the code's bytes hidden as they come; then the
; code, lines 22 and 23 cleared, their colours (runs): before QC's slow functions below
        ld hl,Attributes
        ld de,sprite
spriteByte
        ld a,(de)
        inc de
        ld b,8
spriteBit
        ld (hl),0
        add a,a
        jr nc,spriteDark
        ld (hl),Blue*Paper+Blue
spriteDark
        inc hl
        djnz spriteBit
        ld a,e
        cp low spriteEnd
        jr nz,spriteByte
clearBottom
        ld (hl),b               ;(B 0)
        inc hl
        ld a,h
        cp high (Attributes+24*32)
        jr nz,clearBottom
        ld hl,tuneInterrupt
        ld (tuneVector),hl
        ld hl,residentImage
        ld de,ResidentAt
        ld bc,ResidentSize
        ldir
        call clearText
        ld hl,Attributes+22*32
        ld de,runs
run
        ld a,(de)
        ld b,a
        inc de
        ld a,(de)
        inc de
runCell
        ld (hl),a
        inc hl
        djnz runCell
        ld a,h
        cp high (Attributes+24*32)
        jr nz,run
        ld a,plugin.ValMusic
        call plugin.Get
        jr nc,musicTaken
        ld l,0                  ;(an earlier QC's: looping, not fast)
musicTaken
        ld a,l
        ld (music),a
        ld a,plugin.ValControls ;the mouse: mouseOn, mouseRight
        call plugin.Get
        jr c,mouseTaken         ;(an earlier QC's: none)
        bit 0,l
        jr z,mouseTaken
        xor a
        ld (mouseOn),a
        bit 1,l
        jr z,mouseTaken
        ld a,2
        ld (mouseRight),a
mouseTaken
        assert plugin.ControlMouse == 1 && plugin.ControlSwapped == 2
        ld hl,glyphChars        ;QC's font's "0".."9", ":" (FnPrint at line 23's left, clearText's) to glyphs
        ld de,glyphs
glyphTake
        push hl
        push de
        ld de,23*256
        ld b,1
        call print
        pop de
        ld hl,Line23
glyphTakeLine
        ld a,(hl)
        ld (de),a
        ld (hl),0
        inc de
        inc h
        bit 3,h
        jr z,glyphTakeLine
        pop hl
        inc hl
        ld a,e
        cp low (glyphs+11*8)
        jr nz,glyphTake
        ld (fileBlock),ix
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (fileLength),hl
        ld a,(ix+plugin.BlockLength+2)
        ld (fileLength+2),a
; Set both copy sizes before the first song. All songs use the same file.
        ld de,#4000
        or a
        jr nz,layoutMax
        sbc hl,de
        jr nc,layoutLong
        add hl,de
        ld (layoutHeadSize),hl
        jr layoutReady
layoutLong
        ld de,Part2Size
        sbc hl,de
        add hl,de
        jr c,layoutTailSet
layoutMax
        ld hl,Part2Size
layoutTailSet
        ld (layoutTailSize),hl
layoutReady
        call keyScan
        ld (keyHeld),a
        ld a,(Window+17)        ;the first song
        jp SongPlay
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
signature
        db "ZXAYEMUL"
glyphChars
        db "0123456789:"
runs                            ;lines 22 and 23's attributes: a count, a colour (lines 16..21 black: QC's kept bytes,
        db 32,Bright|White      ;the bars); line 22
        db 25,White             ;line 23: the author, the song's number
        db 5,Bright|White       ;the time
        db 1,Bright|Yellow      ;fast or the pause
        db 1,Bright|Cyan        ;the looping
sprite                          ;"PLAYING AY SONG": a bit a cell of lines 0..15 (N 4 cells wide)
        dg ................................
        dg ................................
        dg ..###.#....#..#.#.###.#..#..##..
        dg ..#.#.#...#.#.#.#..#..##.#.#....
        dg ..###.#...###..#...#..#.##.#.#..
        dg ..#...#...#.#..#...#..#..#.#.#..
        dg ..#...###.#.#..#..###.#..#..##..
        dg ................................
        dg ................................
        dg ...#..#.#......##..#..#..#..##..
        dg ..#.#.#.#.....#...#.#.##.#.#....
        dg ..###..#.......#..#.#.#.##.#.#..
        dg ..#.#..#........#.#.#.#..#.#.#..
        dg ..#.#..#......##...#..#..#..##..
        dg ................................
        dg ................................
spriteEnd

residentImage
        disp ResidentAt
; tuneInterrupt: the frame's interrupt while the song's interrupt routine runs (IM 2, I tuneTable: its vector
; tuneVector in the player's data, not in memory the song owns), as the format's player's #38 (EI, RET): the
; routine runs with the interrupts on there, so a HALT in it waits for the next frame (with them off it hung for good:
; zxart 55898, 44417, 76114); a machine whose bus isn't #FF at the interrupt only for such a routine's HALT.
tuneInterrupt
        ei
        ret
        assert tuneInterrupt == #4000
tuneTable       equ high tuneVector
        assert low tuneVector == #FF
; SongPlay plays song A of the file (0 the first; past the last the first), QC in place, its interrupts on: the file
; read (FnRead; fresh: its first 16K in the window already, from QC), the song's names shown, its blocks taken
; (blockCheck), checked and ordered, QC put away, the file laid at FileAt and the blocks to their places in order,
; zeros between, the song played. Never comes back.
SongPlay
        ld sp,Stack
        ld (song),a
        ld hl,(fileLength)
        ld a,(fileLength+2)
        or a
        jr nz,readTwo           ;64K and more
        ld de,#4001
        sbc hl,de               ;(CF 0: OR's)
        jr c,readOne            ;16K at most: the window's alone
readTwo                         ;its bytes past 16K directly to Part2
        ld hl,#40
        ld bc,Part2Size
        ld d,high Part2
        call read
readOne
fresh equ $+1
        ld a,1
        or a
        jr nz,readDone
        ld l,a
        ld h,a
        ld bc,#4000
        ld d,a
        call read
readDone
        xor a
        ld (fresh),a
        ld (ended),a
        ld hl,Attributes+19*32  ;the bars gone (an init alone's song draws none)
        ld b,3*32
clearBar
        ld (hl),a
        inc l
        djnz clearBar
        call clearText          ;(the time too: shown at the first frame)
        ld hl,formatText
        ld de,22*256
        ld b,8
        call print
        ld hl,Window+16         ;the songs less 1
        ld a,(hl)
        ld (lastSong),a
        ld hl,song
        cp (hl)
        jr nc,songTaken
        ld (hl),0               ;past the last: the first
songTaken
        ld hl,Window+18
        call relWindow          ;the songs
        jp c,badFile
        ld a,(song)
        ld e,a
        ld d,0
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,de               ;the song's: its name, its data
        push hl
        call relWindow
        ld de,22*256+8*CharWidth
        jr c,songNameless
        ld a,(hl)
        or a
        jr nz,songNamed
songNameless                    ;none: the file's long name (plugin.ValLongName), else its block's name (8 characters)
        ld hl,NameBuffer
        ld a,plugin.ValLongName
        call plugin.Get
        ld de,22*256+8*CharWidth
        jr c,songShortName      ;(an earlier QC's: none such)
        ld a,l
        ld hl,NameBuffer
        or a                    ;(CF 0)
        jr nz,songNamed
songShortName
        ld hl,(fileBlock)
        ld b,8
        call print
        jr songNameShown
songNamed
        ld b,51-8
        call printText
songNameShown
        ld hl,Window+12
        call relWindow          ;the author
        ld de,23*256
        ld b,30
        call printText
        ld de,numberText
        ld a,(song)
        call decimal
        ld a,"/"
        ld (de),a
        inc de
        ld a,(lastSong)
        call decimal
        ld a,e
        sub low numberText
        ld b,a
        ld hl,numberText
        ld de,23*256+19*8
        call print
        pop hl
        inc hl
        inc hl
        call relWindow          ;the song's data: +4 its length, +8 the registers' bytes, +10 its points, +12 blocks
        jp c,badFile
        ld de,4
        add hl,de
        call getWord
        ld a,d
        or e
        jr nz,lengthKnown
        ld de,DefaultLength
lengthKnown
        ld (length),de
        inc hl
        inc hl                  ;(the fade)
        ld d,(hl)               ;the registers' high bytes'
        inc hl
        ld e,(hl)               ;their low bytes'
        inc hl
        push hl
        ld hl,tuneRegs
        ld b,10
regsSet
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        djnz regsSet
        ld hl,#5C3A             ;IY as the ROM's interrupt needs it
        ld (tuneRegs+10),hl
        pop hl
        push hl
        call relWindow          ;the points: the stack, init, the interrupt
        jp c,badFile
        call getWord
        ld (tuneSp),de
        call getWord
        ld (init),de
        call getWord
        ld (interrupt),de
        pop hl
        inc hl
        inc hl
        call relWindow          ;the blocks: the place, the length, the offset (relative); a place of 0 the end
        jp c,badFile
        ld de,(init)            ;init 0: the first block's place
        ld a,d
        or e
        jr nz,initGiven
        push hl
        call getWord
        ld (init),de
        pop hl
initGiven
        ld ix,Blocks
blockNext
        call getWord
        ld a,d
        or e
        jr z,blocksTaken
        ld a,ixl
        cp low (Blocks+BlocksMax*6)
        jp z,noRoom             ;too many
        ld (ix+0),e
        ld (ix+1),d
        call getWord
        ld (ix+2),e
        ld (ix+3),d
        push hl
        call relOffset
        ld (ix+4),l
        ld (ix+5),h
        call blockCheck
        pop hl
        inc hl
        inc hl
        jr z,blockNext          ;skipped
        ld de,6
        add ix,de
        jr blockNext
blocksTaken
        ld a,ixl
        ld (blocksEnd),a
        ld hl,(tuneSp)          ;a stack below #5B00 refused (0: #FFFF on)
        ld de,FileAt
        or a
        sbc hl,de
        add hl,de
        jr nc,stackTaken
        ld a,h
        or l
        jp nz,refusedLow
stackTaken
        ld hl,(interrupt)
        ld a,h
        cp #40
        ld a,KindRoutine
        jr nc,kindTaken
        ld a,h
        or l
        ld a,KindIm2
        jr z,kindTaken
        ld a,(init+1)           ;init alone: none (below #4000) nothing to play
        cp #40
        jp c,badFile
        xor a
kindTaken
        ld (kind),a
; order: the blocks in the order they go to their places: each the first left whose place meets no other's bytes yet
; to go (meets: the file at FileAt), swapped to the first left's place; none such: refused.
        ld hl,Blocks
orderNext
        ld (orderFirst),hl
        push hl
        pop ix
        ld a,l
        call isEnd
        jr z,ordered
orderTry
orderFirst equ $+1
        ld hl,0
orderOther
        ld a,l
        call isEnd
        jr z,orderFree
        ld a,ixl
        cp l
        jr z,orderSkip          ;itself
        call meets
        jr c,orderBusy
orderSkip
        ld de,6
        add hl,de
        jr orderOther
orderBusy
        ld de,6
        add ix,de
        ld a,ixl
        call isEnd
        jr nz,orderTry
        jp noRoom
orderFree
        ld hl,(orderFirst)
        ld b,6
orderSwap
        ld a,(hl)
        ld c,(ix+0)
        ld (ix+0),a
        ld (hl),c
        inc hl
        inc ix
        djnz orderSwap
        jr orderNext
ordered
; QC away: page 7's part (FnPage7), the window back (FnPage), the interrupts off, the screen's parts (keptMove); the
; ROM's interrupt's system variables QC's (varsKept: swapVars)
        or a                    ;NC: save QC's memory to the second screen
        call page7Move
        di
        xor a                   ;(NOP) QC's to the screen
        call keptMove
        call keptSum
        ld (keptSumAt),de
        call swapVars
; Copy only the file's bytes. Their destinations always overlap the end of Part2, so move that tail backwards.
layoutTailSize equ $+1
        ld bc,0
        ld a,b
        or c
        jr z,layoutFirst
        ld hl,Part2-1
        add hl,bc
        assert low (FileAt+#4000-Part2) == 0
        ld e,l
        ld a,h
        add a,high (FileAt+#4000-Part2)
        ld d,a
        lddr
layoutFirst
        ld hl,Window
        ld de,FileAt
layoutHeadSize equ $+1
        ld bc,#4000
        ldir
; the blocks to their places in order, each as a memmove
        ld ix,Blocks
place
        ld a,ixl
        call isEnd
        jr z,placed
        ld c,(ix+2)
        ld b,(ix+3)
        ld l,(ix+4)
        ld h,(ix+5)
        ld de,FileAt
        add hl,de
        ld e,(ix+0)
        ld d,(ix+1)
        sbc hl,de               ;(CF 0: ADD's)
        add hl,de
        jr nc,placeUp           ;its bytes at its place or above: from their start
        add hl,bc
        dec hl
        ex de,hl
        add hl,bc
        dec hl
        ex de,hl
        lddr
        jr placeNext
placeUp
        ldir
placeNext
        ld de,6
        add ix,de
        jr place
placed
; zeros where no block is: from FileAt, to each next block's place on
        ld hl,FileAt
gap
        push hl
        ld de,0                 ;the next block's place (0: none, #10000)
        ld ix,Blocks
gapBlock
        ld a,ixl
        call isEnd
        jr z,gapFound
        ld a,(ix+0)
        sub l
        ld a,(ix+1)
        sbc a,h
        jr c,gapSkip            ;below
        ld a,d
        or e
        jr z,gapNearer
        ld a,(ix+0)
        sub e
        ld a,(ix+1)
        sbc a,d
        jr nc,gapSkip
gapNearer
        ld e,(ix+0)
        ld d,(ix+1)
        ld c,(ix+2)
        ld b,(ix+3)
gapSkip
        ld a,ixl
        add a,6
        ld ixl,a
        jr gapBlock
gapFound
        pop hl
        push bc
        push de
        ex de,hl
        or a
        sbc hl,de               ;the gap's length
        jr z,gapZeroed
        ld (gapStack),sp
        ld b,l
        ld c,h
        add hl,de               ;the first address after the gap
        ld sp,hl
        ld hl,0
        srl c
        rr b                    ;pairs of bytes
        jr nc,gapEven
        xor a
        ld (de),a               ;an odd byte at the start
gapEven
        ld a,b
        or a
        jr z,gapMore
gapPush
        push hl
        djnz gapPush
gapMore
        dec c
        jp p,gapPush            ;256 more pairs
gapStack equ $+1
        ld sp,0
gapZeroed
        pop hl
        pop bc
        ld a,h
        or l
        jr z,laidOut            ;no block: the end
        add hl,bc
        jr nc,gap               ;(#10000: the end)
laidOut
; pagesOff: the song's 128K paging off (a game's rip's: zxart's 294 songs of 17 554 write #7FFD, mostly page 0 or 1 to
; #C000, QC's page there then): the first OUT (C),r in the 8 bytes past each LD BC,#7FFD made two NOPs, as the format's
; machine has no #7FFD (its port, not the AY's: C kept, songs take it for the AY's ports past it; zxart's past it: LD
; A,n, LD (BANK_M),A, LD HL,nn, AND, CP and JR, 1 song writing #7FFD left, by a second OUT)
        ld hl,FileAt
        ld bc,-FileAt
pagesFind
        ld a,1
        cpir
        jr nz,pagesOff          ;(past #FFFF ROM's bytes read: a few, none written; BC counts CPIR's bytes alone)
        ld a,h
        cp high FileAt
        jr c,pagesOff           ;past #FFFF (BC 0 there would search 64K again)
        ld a,(hl)
        cp #FD
        jr nz,pagesFind
        inc hl
        ld a,(hl)
        cp #7F
        jr nz,pagesFind
        push bc
        ld b,8
pagesOut
        inc hl
        ld a,(hl)
        cp #ED
        jr nz,pagesNext
        inc hl
        ld a,(hl)
        and #C7
        cp #41                  ;OUT (C),r
        dec hl
        jr nz,pagesNext
        xor a
        ld (hl),a
        inc hl
        ld (hl),a
        ld b,1
pagesNext
        djnz pagesOut
        pop bc
        jr pagesFind
pagesOff
; Play: the AY's registers 0, the time 0, init called (#4000 on), then the frames: the ROM's interrupt (swapVars round
; it) or the song's own IM 2, the time, the bars, the keys, the song's end, the interrupt routine.
        ld de,13*256
ayQuiet
        call ayWrite
        dec d
        jp p,ayQuiet
        ld hl,timeStart
        ld de,timeText-1
        ld bc,6
        ldir
        ld h,b
        ld l,b
        ld (played),hl
        ld (levels),hl
        ld (levels+1),hl
        xor a
        ld (tick),a
        ld (paused),a
        call quarksSet
        ld a,3                  ;I as the format's player has it
        ld i,a
        ld hl,(init)
        ld a,h
        cp #40
        call nc,callTune
        ld a,i                  ;I below #5B (3 still, the ROM's #3F back): an IM 2 table of the song's only at #38-#3B
        cp high FileAt          ;(the 48 ROM's #FF bytes: the vector #FFFF, the games' way); else init alone (the
        jr nc,im2Taken          ;format's player plays nothing past it then; zxart 55067's beeper init plays till a key)
        sub #38
        cp 4
        jr c,im2Taken
        ld hl,kind
        res 1,(hl)
        assert KindIm2 == 1<<1
        ld a,2                  ;its init quick: not again (looping: read each frame), its length played (silence)
        jr initBack
im2Taken
        ld a,(kind)
        or a
        jr nz,frame
        inc a                   ;init alone: back, the song's end
initBack
        ld (ended),a
frame
        ld a,(kind)
        and KindIm2
        jr z,frameRom
        im 2
        ei
        halt
        jr frameTaken
frameRom
        di
        call swapVars
        im 1
        ei
        halt
        di
        call swapVars
frameTaken
        ld a,(kind)             ;the interrupt routine first, at the frame's start as the format's player calls it (it
        rra                     ;ran past the view and the keys, from T 23 000: a long one took the next interrupt,
        jr nc,quarksDone        ;56785 Dragon Spirit's, its SP in the ROM, crashed)
        ld a,(paused)
        or a
        jr nz,quarksDone
        ld a,tuneTable
        ld i,a
        im 2
        ei
        ld a,(quarks)
        ld b,a
quark
        push bc
        ld hl,(interrupt)
        call callTune
        pop bc
        djnz quark
        di
quarksDone
        ld a,(paused)
        or a
        jr nz,timeShown
        ld a,(quarks)
        ld e,a
        ld d,0
        ld hl,(played)
        add hl,de
        jr nc,playedSet
        ld hl,#FFFF             ;saturate the counter even when a fast frame adds three ticks
playedSet
        ld (played),hl
        ld hl,tick
        add a,(hl)
        ld (hl),a
        sub 50
        jr c,timeShown
        ld (hl),a
        ld hl,timeText+4
        ld de,timeLimits+4
timeDigit
        ld a,(hl)
        cp ":"
        jr z,timeNext
        ex de,hl
        cp (hl)
        ex de,hl
        jr nz,timeUp
        ld (hl),"0"
timeNext
        dec hl
        dec de
        jr timeDigit
timeUp
        inc (hl)
timeShown
        call show
        call bars
        call keyScan
        ld hl,keyHeld
        cp (hl)
        ld (hl),a
        jr z,keysDone           ;the same: held, or none
        inc a
        jr z,keysDone
        dec a
        ld hl,keyTable
keyFind
        ld c,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        inc c                   ;#FF: the table's end, any other key
        jr z,keyFound
        dec c
        cp c
        jr nz,keyFind
keyFound
        ex de,hl
        jp (hl)
keysDone
        ld a,(ended)
        dec a
        jr z,songEnd
        ld a,(music)
        and plugin.MusicNoLoop
        jp z,frame
        ld hl,(length)
        ld de,(played)
        or a
        sbc hl,de
        jr z,songEnd
        jp nc,frame
; songEnd: looping on the song again (init alone's back), off the next song, past the last the next file
songEnd
        ld a,(music)
        and plugin.MusicNoLoop
        ld a,(song)
        jr z,songOther
        ld hl,lastSong
        cp (hl)
        jr z,nextFile
        inc a
        jr songOther

; p pauses, f toggles fast playback, l toggles looping and b restarts the song. 5 and 8 select songs;
; Space selects the next song as well. Enter or 0 advances to the next file; Edit, Break and other exit keys return
; to QC. c is ignored.
keyPause
        ld a,(kind)
        rra
        jr nc,keysDone
        ld hl,paused
        ld a,(hl)
        cpl
        ld (hl),a
        rla                     ;CF: the pause
        call volumes
        jr keysDone
keyFast
        ld a,(kind)
        rra
        jr nc,keysDone
        ld a,plugin.MusicFast
keyFlip                         ;A's bits of music flipped
        ld hl,music
        xor (hl)
        ld (hl),a
        call quarksSet
        jr keysDone
keyLoop
        ld a,plugin.MusicNoLoop
        jr keyFlip
keyBegin
        ld a,(song)
        jr songOther
keyPrevious
        ld a,(song)
        or a
        jr nz,songBefore
        ld a,(lastSong)
        inc a
songBefore
        dec a
        jr songOther
keySpace
        call capsDown
        jr nc,keyOther          ;Break
keyNext
        ld a,(song)
        inc a                   ;(past the last: SongPlay's first)
songOther
        push af
        call leave
        pop af
        jp SongPlay
nextFile
        ld a,plugin.ReasonNext
        jr leaveFor
keyOther
        ld a,plugin.ReasonEnd
leaveFor
        push af
        call leave
        pop af
        jp plugin.Exit
keyTable                        ;keyScan's number, its way; #FF the end
        db 25
        dw keyPause             ;p
        db 8
        dw keyFast              ;f
        db 31
        dw keyLoop              ;l
        db 39
        dw keyBegin             ;b
        db 40
        dw keyPause             ;the mouse's right button
        db 30
        dw nextFile             ;Enter
        db 20
        dw nextFile             ;0
        db 19
        dw keyPrevious          ;5
        db 22
        dw keyNext              ;8
        db 35
        dw keySpace             ;Space (with Caps Shift Break: back to QC)
        db 3
        dw keysDone             ;c: none (the music plugins' order of the channels: the song writes the AY itself)
        db #FF
        dw keyOther

; capsDown: NC if Caps Shift is down.
capsDown
        ld a,#FE                ;Caps Shift's half-row
        in a,(#FE)
        rra
        ret

; quarksSet: quarks by music's fast for a song with an interrupt routine (1, or 3), else 1.
quarksSet
        ld a,(kind)
        rra
        ld a,1
        jr nc,quarksTaken
        ld a,(music)
        and plugin.MusicFast
        inc a
quarksTaken
        ld (quarks),a
        ret

; leave: the song stopped (the AY's volumes 0), QC put back (the screen's parts: keptMove, summed first: spoilt;
; page 7's: FnPage7, the window back), its interrupts (IM 1, I as QC's), the music's settings put (plugin.ValMusic).
leave
        di
        scf
        call volumes
        call keptSum
        ld hl,(keptSumAt)
        or a
        sbc hl,de
        jp nz,spoilt
        ld a,#EB                ;(EX DE,HL) the screen's to QC
        call keptMove
        scf                     ;restore QC's memory from the second screen
        call page7Move
        ld a,#3F
        ld i,a
        im 1
        ei
        ld a,(music)
        ld l,a
        ld h,0
        ld a,plugin.ValMusic
        jp plugin.Put

; Save QC's memory in page 7 (NC) or restore it (CF), then put the song's window back.
page7Move
        push af
        ld a,plugin.FnPage7
        call plugin.Call
        pop af
        ld hl,Kept7
        ld de,Window
        jr nc,page7Copy
        ex de,hl
page7Copy
        ld bc,Kept7Size
        ldir
        xor a
        ld l,a
        jp plugin.Call

; keptMove moves QC's kept parts: keptParts (QC's place, the screen's, the length), then #7A00-#7FFF (the fast
; functions at #7F00 among them) in pieces of Chunk bytes to the bottom third's pixel lines: A 0 (NOP) to the screen,
; #EB (EX DE,HL) back to QC.
keptMove
        ld (keptWay),a
        ld ix,keptParts
        ld a,3
keptPart
        ld l,(ix+0)
        ld h,(ix+1)
        ld e,(ix+2)
        ld d,(ix+3)
        ld c,(ix+4)
        ld b,(ix+5)
        call keptWay
        ld bc,6
        add ix,bc
        dec a
        jr nz,keptPart
        ld hl,#7A00
        ld de,Third3
keptPiece
        push hl
        push de
        ld bc,Chunk
        call keptWay
        pop de
        pop hl
        ld bc,Chunk
        add hl,bc
        inc d
        bit 3,d                 ;(past pixel line 7: #58)
        jr z,keptPiece
        ret
keptWay
        nop
        ldir
        ret
keptParts
        dw #5B00,KeptBig,#300   ;the printer buffer (the plugins' switcher, the page switch) among them
        dw #BF00,KeptBig+#300,#100
        dw #7900,KeptBig+#400,#100
        assert KeptBig+#500 == Third3 && #7A00+8*Chunk == #8000 && #5B00+#300 == Kept7 && Kept7+Kept7Size == #7900

; keptSum: DE the sum of QC's kept parts in the screen (KeptBig on, the bottom third's pieces). Spoils AF, BC, HL.
keptSum
        ld de,0
        ld hl,KeptBig
        ld bc,#500
        call sumBytes
        ld hl,Third3
sumPiece
        ld bc,Chunk
        push hl
        call sumBytes
        pop hl
        inc h
        bit 3,h
        jr z,sumPiece
        ret
sumBytes
        ld a,(hl)
        add a,e
        ld e,a
        jr nc,sumNext
        inc d
sumNext
        cpi                     ;(HL on, BC less 1)
        jp pe,sumBytes
        ret

; spoilt: QC's kept parts spoilt (the song wrote the screen there): no way back to QC; a text on line 22 (the ROM's
; characters), a key, a reset (#7FFD 0: the 128's ROM).
spoilt
        call clearText
        ld hl,spoiltText
        ld e,low Line22
spoiltChar
        push hl
        ld l,(hl)               ;the ROM's character
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        add a,high (RomFont-#100)
        ld h,a
        call glyph
        ld h,high (Attributes+22*32) ;bright white on black (the song's own colours there maybe)
        ld l,e
        ld (hl),Bright|White
        assert low (Attributes+22*32) == low Line22
        pop hl
        inc hl
        inc e
        ld a,e
        cp low Line22+32
        jr nz,spoiltChar
spoiltUp
        call keyScan
        inc a
        jr nz,spoiltUp          ;the key that ended the song let go first
spoiltKey
        call keyScan
        inc a
        jr z,spoiltKey
spoiltReset
        xor a                   ;reset with the main screen and a known ROM and RAM page
        ld bc,#7FFD
spoiltOut
        out (c),a
        jp 0
spoiltText
        db "Song wrote over QC: a key resets"
        assert $-spoiltText == 32

; swapVars swaps the system variables the ROM's interrupt writes (KSTATE..LAST_K, FLAGS, FRAMES) with varsKept.
swapVars
        ld hl,#5C00             ;KSTATE..LAST_K
        ld de,varsKept
        ld b,9
        call swapBytes
        ld l,#3B                ;FLAGS
        inc b
        call swapBytes
        ld l,#78                ;FRAMES
        ld b,3
swapBytes
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz swapBytes
        ret

; callTune calls the song's HL with its registers (tuneRegs) and its stack (tuneSp), and keeps them after; IY #5C3A
; then.
callTune
        ld (tuneAddress),hl
        ld (ourSp),sp
        ld sp,tuneRegs
        pop af
        pop bc
        pop de
        pop hl
        pop ix
        pop iy
        exx
        ex af,af'
        pop af
        pop bc
        pop de
        pop hl
        exx
        ex af,af'
tuneSp equ $+1
        ld sp,0
tuneAddress equ $+1
        call 0
        ld (tuneSp),sp
        ld sp,tuneRegsEnd
        exx
        ex af,af'
        push hl
        push de
        push bc
        push af
        exx
        ex af,af'
        push iy
        push ix
        push hl
        push de
        push bc
        push af
ourSp equ $+1
        ld sp,0
        ld iy,#5C3A
        ret

; volumes: CF the AY's volumes kept (savedVolumes) and 0, NC put back.
volumes
        ld hl,savedVolumes+2
        ld d,10
volume
        ld e,(hl)
        jr nc,volumeSet
        call ayRead
        ld (hl),a
        ld e,0
volumeSet
        call ayWrite
        dec hl
        dec d
        bit 3,d
        jr nz,volume
        ret

; ayRead: A the AY's register D. Spoils BC.
ayRead
        ld bc,ports.AyRegister
        out (c),d
        in a,(c)
        ret

; ayWrite: E to the AY's register D. Spoils BC.
ayWrite
        ld bc,ports.AyRegister
        out (c),d
        ld b,high ports.AyData
        out (c),e
        ret

; bars: each channel's volume (the AY's registers 8..10 read back; the envelope's 16) as a bar of attributes on lines
; 19..21, its level falling a step a frame: green, yellow from cell 16, red from 24.
bars
        ld hl,Attributes+19*32
        ld ix,levels
        ld d,8
bar
        call ayRead
        and #1F
        cp #10
        jr c,barLevel
        ld a,#10
barLevel
        cp (ix+0)
        jr nc,barSet
        ld a,(ix+0)
        dec a
barSet
        ld (ix+0),a
        add a,a
        ld e,a                  ;its cells
        ld b,0
barCell
        ld a,b
        cp e
        ld a,0
        jr nc,barPut
        ld a,Bright|Green*Paper|Green
        bit 4,b
        jr z,barPut
        ld a,Bright|Yellow*Paper|Yellow
        bit 3,b
        jr z,barPut
        ld a,Bright|Red*Paper|Red
barPut
        ld (hl),a
        inc hl
        inc b
        bit 5,b
        jr z,barCell
        inc ix
        inc d
        ld a,d
        cp 11
        jr nz,bar
        ret

; clearText clears lines 22 and 23's pixels. Out: A 0.
clearText
        ld hl,Line22
clearLine
        ld b,2*32
clearByte
        ld (hl),0
        inc l
        djnz clearByte
        ld l,low Line22
        inc h
        bit 3,h
        jr z,clearLine
        xor a
        ret

; show: the time (timeText in QC's font: glyphs) at line 23 from x 200 (cells 25..28), 5 dots a character as
; FnPrint has them; fast or the pause at cell 30, the looping at 31.
show
        ld hl,Line23+25
timeClear
        ld b,4
timeClearByte
        ld (hl),0
        inc l
        djnz timeClearByte
        ld l,low Line23+25
        inc h
        bit 3,h
        jr z,timeClear
        ld ix,timeText
        ld c,25*8               ;x
timeChar
        ld a,(ix+0)
        sub "0"                 ;(":" 10)
        add a,a
        add a,a
        add a,a
        add a,low glyphs
        ld l,a
        ld h,high glyphs
        ld a,c
        and 7
        ld (timeShift),a
        xor c
        rrca
        rrca
        rrca
        add a,low Line23
        ld e,a
        ld d,high Line23
timeLine
        push bc
        ld b,(hl)               ;the line's dots from bit 7
        ld c,0
timeShift equ $+1
        ld a,0
        or a
        jr z,timeShifted
timeShiftBit
        srl b
        rr c
        dec a
        jr nz,timeShiftBit
timeShifted
        ld a,(de)
        or b
        ld (de),a
        inc e
        ld a,(de)
        or c
        ld (de),a
        dec e
        inc hl
        inc d
        pop bc
        bit 3,d
        jr z,timeLine
        inc ix
        ld a,c
        add a,CharWidth
        ld c,a
        cp 25*8+5*CharWidth
        jr c,timeChar
        ld e,low Line23+30
        ld hl,iconPause
        ld a,(paused)
        or a
        jr nz,showFast
        ld hl,iconFast
        ld a,(quarks)
        cp 3
        jr z,showFast
        ld hl,RomFont
showFast
        call glyph
        inc e
        ld hl,iconLoop
        ld a,(music)
        and plugin.MusicNoLoop
        jr z,glyph
        ld hl,RomFont
; glyph draws the 8 bytes at HL in line 23's cell E. Spoils AF, D, HL.
glyph
        push bc
        ld d,high Line23
        ld b,8
glyphLine
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz glyphLine
        pop bc
        ret

; keyScan: A the first key down but the shifts, its number (half-rows from #FEFE, keys from bit 0: 5 each), else the
; mouse's buttons (mouseOn), #FF none.
keyScan
        ld bc,#FEFE
        ld d,0
keyRow
        in a,(c)
        ld e,5
keyBit
        rra
        jr c,keyUp
        ld h,a
        ld a,d
        or a                    ;Caps Shift
        jr z,keyShift
        cp 36                   ;Symbol Shift
        ret nz
keyShift
        ld a,h
keyUp
        inc d
        dec e
        jr nz,keyBit
        rlc b
        jr c,keyRow
        ld a,#FF
; the mouse (QC's: plugin.ValControls, the image's start): its right button 40 (keyPause), another 41 (keyOther)
mouseOn
        ret                     ;NOP: a mouse
        ld bc,ports.MouseButtons
        in e,(c)
        ld a,e
        or %11111000
        inc a
        ld a,#FF
        ret z                   ;none pressed
        ld a,e
mouseRight equ $+1
        and 1                   ;the right button's bit (2: swapped)
        ld a,40
        ret z
        inc a
        ret

; read: BC bytes of the file from block HL to D (FnRead). An error back to QC, its text QC's.
read
        ld a,plugin.FnRead
        call plugin.Call
        ret nc
        ld a,plugin.ReasonError
        jp plugin.Exit

; printText prints the text at HL (to a 0; CF: none), B characters at most, at line D, x E.
printText
        ret c
        ld c,0
        push hl
textLength
        ld a,(hl)
        or a
        jr z,textEnd
        inc hl
        inc c
        djnz textLength
textEnd
        pop hl
        ld b,c
        inc b
        dec b
        ret z
; print prints B characters from HL at line D, x E (plugin.FnPrint).
print
        ld a,plugin.FnPrint
        jp plugin.Call

; decimal: A+1 (1..255; 256 shows 0) to DE on in decimal. Out: DE past it.
decimal
        inc a
        ld b,0
decimalDivide
        ld c,-1
decimalStep
        inc c
        sub 10
        jr nc,decimalStep
        add a,"0"+10
        push af
        inc b
        ld a,c
        or a
        jr nz,decimalDivide
decimalDigit
        pop af
        ld (de),a
        inc de
        djnz decimalDigit
        ret

; getWord: DE the big-endian word at HL, HL past it.
getWord
        ld d,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ret

; relOffset: HL the place in the file of the relative pointer at HL (in the window). Spoils DE.
relOffset
        call getWord
        dec hl
        dec hl
        add hl,de
        ld de,#10000-Window
        add hl,de
        ret

; relWindow: HL the window's place of the relative pointer at HL; CF past the file's first 16K. Spoils DE.
relWindow
        call relOffset
        ld a,h
        cp #40
        ccf
        ret c
        add a,high Window
        ld h,a
        ret

; isEnd: Z if A is the blocks' end's low byte.
isEnd
blocksEnd equ $+1
        cp 0
        ret

; blockCheck takes block IX as the format's player does (its length to #FFFF and to the file's end at most). Z: none
; left or the ROM's bytes below #4000 (skipped); NZ: kept. Refused: past FileLimit, below #5B00 but those.
blockCheck
        xor a
        ld l,a
        ld h,a
        ld e,(ix+0)
        ld d,(ix+1)
        sbc hl,de               ;the room to #FFFF (CF 0: XOR's)
        ex de,hl
        ld l,(ix+2)
        ld h,(ix+3)
        or a
        sbc hl,de
        add hl,de
        jr c,lengthLess
        ex de,hl                ;the smaller
lengthLess
        ld a,(fileLength+2)
        or a
        jr nz,lengthTaken       ;64K and more: past FileLimit anyway
        push hl
        ld e,(ix+4)
        ld d,(ix+5)
        add hl,de               ;its end in the file
        jp c,badFile
        ex de,hl
        ld hl,(fileLength)
        sbc hl,de               ;(CF 0: ADD's)
        pop hl
        jp c,badFile            ;the block cut by the file's end (it played zeros to the ROM)
lengthTaken
        ld (ix+2),l
        ld (ix+3),h
        ld a,h
        or l
        ret z
        ld e,(ix+4)
        ld d,(ix+5)
        add hl,de
        jr c,refusedBig
        ld de,FileLimit+1
        sbc hl,de               ;(CF 0: ADD's)
        jr nc,refusedBig
        ld a,(ix+1)
        cp #40
        jr c,romBlock
        cp high FileAt
        jr c,refusedLow         ;the screen
        or a                    ;NZ (#5B too: CP's Z there took the block for a skipped one)
        ret
romBlock                        ;the ROM's place: its bytes the same to #3FFF
        ld e,(ix+0)
        ld d,a
        ld l,(ix+2)
        ld h,(ix+3)
        add hl,de
        jr c,refusedLow
        ld bc,#4001
        sbc hl,bc               ;(CF 0: ADD's)
        jr nc,refusedLow        ;into the screen
        ld c,(ix+2)
        ld b,(ix+3)
        ld l,(ix+4)
        ld h,(ix+5)
        ld a,h                  ;the file's bytes: the window's below 16K, Part2's past it
        cp #40
        ld a,high Window
        jr c,romFile
        ld a,high (Part2-#4000)
romFile
        add a,h
        ld h,a
romByte
        ld a,(de)
        cp (hl)
        jr nz,refusedLow
        inc de
        inc hl
        ld a,h
        or a
        jr nz,romNext
        ld h,high Part2
romNext
        dec bc
        ld a,b
        or c
        jr nz,romByte
        ret                     ;Z: skipped

; meets: CF if block IX's place meets block HL's bytes (the file at FileAt). Spoils AF, BC, DE.
meets
        push hl
        inc hl
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)               ;its length
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,FileAt
        add hl,de               ;its bytes
        ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de               ;its bytes less the place
        ld a,l
        sub (ix+2)
        ld a,h
        sbc a,(ix+3)
        jr c,meetsEnd           ;within the place
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a                  ;the place less its bytes
        or a
        sbc hl,bc               ;CF: within its bytes
meetsEnd
        pop hl
        ret

; The refusals: the text where QC reads it (the plugin's memory), back to QC.
refusedBig
        ld hl,bigText
        jr refused
refusedLow
        ld hl,lowText
        jr refused
badFile
        ld hl,badText
        jr refused
noRoom
        ld hl,roomText
refused
        ld de,plugin.At
        push de
        ld bc,32
        ldir
        pop hl
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
lowText
        db "Needs RAM below #5B0","0"+#80
bigText
        db "Song's data past 25","K"+#80
badText
        db "Bad AY fil","e"+#80
roomText
        db "No room for the playe","r"+#80

formatText
        db "AY    : "
timeStart                       ;the sentinel (never its limit), "00:00"
        db 1,"00:00"
        db 0                    ;the sentinel's limit
timeLimits                      ;each digit's last
        db "99:59"
iconFast                        ;>> (as the music plugins')
        dg ........
        dg ##.##...
        dg .##.##..
        dg ..##.##.
        dg .##.##..
        dg ##.##...
        dg ........
        dg ........
iconLoop
        dg ....##.#
        dg ...#..##
        dg ..#..###
        dg ..#.....
        dg ..#....#
        dg ...#..#.
        dg ....##..
        dg ........
iconPause
        dg ........
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg ........
        dg ........
ResidentEnd
        ent
ResidentSize    equ ResidentEnd-ResidentAt
        assert ResidentAt+ResidentSize <= DataAt
        endmodule

CodeEnd
; Size: all the plugin may have, the song's #8000-#BEFF its memory (QC keeps its overlay's area, #A300 on, past a
; smaller plugin's: the second chunk's swap puts it away and back; QC's screen drawn again after)
Size            equ plugin.SizeMost
        assert CodeEnd+StackRoom <= plugin.At+Size

        savebin "AY",plugin.At,CodeEnd-plugin.At
