; SPDX-License-Identifier: MIT (see LICENSE)
;
; PlayGS, a QC player using the firmware of General Sound or NeoGS.
; It plays MOD with four channels and PCM WAV. Modules go through the data port unchanged.
; WAV frames are converted to unsigned 8-bit mono; the sample's note follows the rate.
; The format and title are on line 22, progress and playback state on line 23. Keys: p or right click
; pauses, b restarts, Enter or 0 advances, and other keys outside the shared player controls return to QC.
; Each wait has a timeout. The card is reset if it stops taking the stream.
;
; Build: just build in the plugins' folder, or sjasmplus playgs/playgs.asm (writes the file PLAYGS).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
Command         equ #BB         ;write: a command; read: the state (bit 7 data, bit 0 command)
Data            equ #B3         ;data each way
        endmodule

        module gs
File            equ #C000       ;the window: the file's 16K
SongLengthAt    equ 950         ;the MOD header's order count
MarkAt          equ 1080        ;MOD signature
NameLength      equ 20
Polls           equ #8000       ;a wait's reads of the state (about 0.5 s at 3.5 MHz)
LongFrames      equ 1000        ;a long wait's frames, 20 s (Angry Birds' GsWait after a key): #30, #D2, the first
                                ;command past a load, a byte past Polls, #F3 before the next file
Line19          equ #5060
Line20          equ #5080
Line21          equ #50A0
PixelLine       equ #100
Line22          equ #50C0
Line23          equ #50E0
Attributes      equ #5800
Columns         equ 32
Bright          equ #40
Cyan            equ 5
White           equ 7
CharWidth       equ 5           ;QC's font's (plugin.FnPrint)
StateAt         equ 25*8        ;line 23's x of the state's word
StateWidth      equ 11          ;its characters ("Loading NN%")
        assert cardLength*CharWidth <= StateAt && StateAt+StateWidth*CharWidth <= Columns*8
SoundFrames     equ 60          ;the firmware starts in 0.17 s
quietReadTStates equ 11+7+7+6+4+4+12 ;a quiet read's loop: in a,(n), and, jr nz, dec hl, ld a,h, or l, jr nz
quietReads      equ (70908+quietReadTStates-1)/quietReadTStates ;a frame at least (the 128K's, the longest with a
                                ;floating bus: mouse.Find's)
StackRoom       equ 72          ;our calls, the WAV recorder's registers and the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
Start
        assert Start == plugin.Entry
        jp detectFormat

fits
        call screenSet
        ld a,(loadCommand)
        cp #38
        call z,waveRate
; the file to the card: a warm restart, the load (#30, #38), #D1, its bytes (a byte each time the card took the last),
; #D2; then played. The sending in turbo (ValTurbo 1, 0 past the last byte): each byte waits for the card to take the
; last, so a faster Spectrum only waits more on the card (GS at 12 MHz); a refusal of the turbo doesn't matter. QC's
; slow calls (the file's 16K reads) go at the start's speed anyway; leaving the plugin turns the turbo off.
        ld hl,1
        call turbo
        ld a,#F3
        call command
        jp c,deaf
        ld a,(loadCommand)      ;(waited for by frames: PI-MUSICA holds the command bit as it readies the memory)
        call commandLong
        jp c,deaf
        ld a,#D1
        call command
        jp c,deaf
        ld a,(loadCommand)
        cp #38
        call z,waveRecord
        ld hl,(start)
sendWindow                      ;HL in the window: its sends there (#10000-HL+stride-1)/stride, the rest's at most
        ex de,hl
        ld hl,(stride)
        dec hl
        or a
        sbc hl,de
        ld a,(shift)
        or a
        jr z,windowSends
        ld b,a
windowShift
        srl h
        rr l
        djnz windowShift
windowSends
        ld b,h                  ;BC: this window's, at most the sends left
        ld c,l
        ld hl,(sends)
        ld a,(sends+2)
        or a
        sbc hl,bc
        sbc a,0
        jr nc,sendsLeft
        add hl,bc               ;fewer left: those
        ld b,h
        ld c,l
        ld hl,0
        xor a
sendsLeft
        ld (sends),hl
        ld (sends+2),a
        ld (portion),bc
        ex de,hl
        ld de,(sampleHigh)            ;DE: the step, a sample's bytes (a stereo sound's: a channel's, its frame two steps)
        inc e
sendByte
        ld a,(hl)
xorMask equ $+1
        xor 0                   ;a 16 bits' sample's sign (#80)
sendOut
        out (ports.Data),a      ;(a stereo sound's: jr mix)
sendSent
        in a,(ports.Command)
        rla
        jr c,sendSlow           ;(the usual card's taken at once)
sendTaken
        add hl,de
        dec bc
        ld a,b
        or c
        jr nz,sendByte
sendWindowDone
        ld a,(sends)            ;none left: the end
        ld bc,(sends+1)
        or b
        or c
        jp z,sent
        push hl
        exx
        push bc
        push de
        exx
        call progress
        exx
        pop de
        pop bc
        exx
        pop hl
        call windowNext
        jr nc,sendWindow
        ld bc,0                 ;this window's portion was sent whole
        jp shortened
sendSlow                        ;the byte not taken at once: a second read (the card in its interrupt), then bitOff's
        in a,(ports.Command)    ;Polls reads, then by frames with a key each (a card hung or taken out, its state #FF:
        rla                     ;no wait without an end)
        jr nc,sendTaken
        push bc
        push de
        push hl
        ld a,#80
        call bitOff
        call c,bitOffFrames
        pop hl
        pop de
        pop bc
        jp nc,sendTaken
        jp deaf
mix                             ;a stereo sound's frame: its channels' high bytes' mean (A the left's, its sign flipped
        ld (mixLeft),a          ;as the right's: unsigned, the carry the sum's bit 8)
        add hl,de
        jr c,mixCross
mixRight
        ld a,(xorMask)
        xor (hl)
mixLeft equ $+1
        add a,0
        rra
        jr waveOutput
mixCross                        ;the right's in the next 16K (16 bits, the data at 2 mod 4: the window's last frame, its
        push bc                 ;left at #FFFF), HL its place there; the frame sent, windowNext reads none
        push de
        call windowNext
        pop de
        pop bc
        jr nc,mixRight
        jp shortened            ;BC includes the unsent stereo frame
waveOutput
        assert waveOutput-sendOut-2 < 128 && mix-sendOut-2 < 128
        out (ports.Data),a
waveCapture
        exx
        rlca                    ;fold the signed halves to the same range, doubled
        jr c,waveUnsigned
        cpl
waveUnsigned
        cp c
        jr c,waveCountSample
        ld c,a
waveCountSample
        dec e
        jr nz,waveCounted
        dec d
        call z,waveWriteBin
waveCounted
        exx
        ; Keep the ready byte on the WAV path. The slow wait can use the common sendTaken.
        in a,(ports.Command)
        rla
        jr c,sendSlow
        add hl,de
        dec bc
        ld a,b
        or c
        jp nz,sendByte
        jp sendWindowDone
; windowNext reads the next 16K (HL past #FFFF: its place there; in the window, past mixCross: none read), a key
; first. Out: HL its place in the window, CF on ErrEnd. Spoils AF, BC, DE. Another read error ends the plugin.
windowNext
        or a
        bit 7,h
        ret nz
        push hl
        call loadKey
        ld hl,(block)
        ld de,#4000/256
        add hl,de
        ld (block),hl
        ld d,0                  ;the file's page
        ld bc,#4000
        ld a,plugin.FnRead
        exx
        push bc
        push de
        push hl
        exx
        call plugin.Call
        exx
        pop hl
        pop de
        pop bc
        exx
        pop hl
        jr c,readFailed
        ld de,File
        add hl,de
        ret
readFailed
        cp plugin.ErrEnd
        scf
        ret z
        ld hl,0                 ;the medium's error: the card out of its loading, QC's text
        jp failedF3
shortened
        ld hl,(total)
        or a
        sbc hl,bc
        ld a,(total+2)
        sbc a,0
        ld de,(sends)
        ld b,a
        ld a,(sends+2)
        ld c,a
        ld a,b
        or a
        sbc hl,de
        sbc a,c
        ld (total),hl
        ld (total+2),a
sent
        ld a,(loadCommand)
        cp #38
        call z,waveRecorded     ;(the sending's alternate registers: before the turbo's call)
        ld hl,0
        call turbo
        ld hl,statePreparing
        call stateShow
        ld a,#D2
        call commandLong        ;(PI-MUSICA holds the command bit as it takes the module)
        jp c,deaf
        in a,(ports.Data)       ;its number
        ld (handle),a
        call savePositionLine
        call play
        jp c,deaf               ;(#F3 over the command left: no music once the text is shown)
        ld hl,stateNone
        call stateShow
; the keys: p or the right button the pause, b from the beginning, Enter or 0 the next file, f, l, c, 5, 8 and Space
; nothing (keys.asm), another back to QC (the music stopped)
frameWait
        call WaitPageIn
frame
        ei
        halt
        call WaitPageOut
        call KeyRead
        jr z,frameIdle
        push af
        call cancelTelemetry
        pop af
        cp plugin.KeyMouse|plugin.MouseRight
        jr z,pause
        cp "p"
        jr z,pause
        cp "b"
        jr z,fromStart
        call KeyOthers
        jr nz,keyOther
        jr frameWait
pause                           ;the state and its word changed only when the card took the command
        ld a,(paused)
        or a
        jr nz,pauseOff
        call stop
        ld hl,statePause
        jr pauseTaken
pauseOff
        call resume
        ld hl,stateNone
pauseTaken
        jr c,frameWait
        ld a,(paused)
        xor 1
        ld (paused),a
        call stateShow
        jr frameWait
frameIdle
        ld a,(waveMark)         ;a WAV's end by its time mark, shown a frame (a module's: 0): the next file with the
        cp PositionSteps+1      ;looping off (QC's l), else from its start
        jr z,waveEnded
        ld a,(ModuleEnded)      ;a module's end: the next file with the looping off, else it plays on
        or a
        jr nz,moduleEnded
        call updateView
        jr frameWait
moduleEnded
        xor a
        ld (ModuleEnded),a
        ld a,plugin.ValMusic
        call plugin.Get
        bit 6,l
        ld a,13                 ;as Enter
        jr nz,keyOther
        jr frameWait
waveEnded
        ld a,plugin.ValMusic
        call plugin.Get
        bit 6,l
        assert plugin.MusicNoLoop == 1<<6
        ld a,13                 ;as Enter
        jr z,fromStart
keyOther
        push af
        call restorePositionLine
        call restoreAnalyzer
        call stop
        jr c,deaf               ;(the music maybe on: #F3 tried)
        pop af
leaveKey                        ;A the key: Enter or 0 the next file, another back to QC
        cp 13                   ;Enter
        jr z,nextFile
        cp "0"                  ;(the Cursor joystick's fire)
        ld a,plugin.ReasonEnd
        jp nz,leave
nextFile
        call bitOffFrames       ;(past a cancel: its #F3 waited for; else at once)
nextFileNow
        ld a,plugin.ReasonNext
        jp leave
fromStart                       ;the module or the sound stopped and played anew, the pause over
        call stop
        jr c,deaf
        xor a
        ld (paused),a
        ld (positionOrder),a    ;from the first order again: no end
        ld (ModuleEnded),a
        call play
        jr c,deaf
        ld hl,stateNone
        call stateShow
        jp frameWait
; turbo asks QC for the turbo (HL 1) or the start's speed (HL 0); its refusal ignored. Spoils AF, BC, DE, HL.
turbo
        ld a,plugin.ValTurbo
        jp plugin.Put
deaf                           ;a command or a byte not taken: the card out of its work (#F3, over a command left),
        ld hl,deafText          ;"doesn't answer"
failedF3                        ;the same, text HL (0: QC's)
        ld a,#F3
        call command
failed
        ld a,h                  ;(0: QC's text for a disk's error, or this one after the SD card was turned off)
        or l
        ld (leaveText),hl
        jr nz,failedText
        ld de,readText
        ld (leaveText),de
failedText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp leave

; On a key, cancel the transfer or preparation with #F3 and apply the playback keys. Enter or 0 advances
; to the next file; another exit key returns to QC. Before advancing, wait for #F3, since PLAYMD can keep
; the firmware busy while it prepares the module. With no key, or one of the players' set but Enter and 0
; (keys.asm), return immediately. Spoils AF, BC, DE, HL.
loadKey
        call KeyRead
        ret z
        call KeyShared          ;the players' keys but Enter and 0: none in a load
        ret z
loadKeyTo equ $+1
        jr cancel               ;(in nextFile's wait for #F3: nextFileNow)
cancel
        ld d,a
        ld a,nextFileNow-(loadKeyTo+1)
        ld (loadKeyTo),a
        ld a,#F3
        call command
        ld a,d
        jr leaveKey

; leave ends the plugin with reason A. After the SD card was turned off QC looks for its drivers again, so the card's
; drive goes from the list: an error is shown here first, as that reason has no text of its own. The next file of a
; chain is played first. With no installer kept in the memory (128K) QC has to be started again.
leave
        ld e,a
        ld a,(cardOff)
        dec a
        ld d,a
        ld a,e
        jp m,plugin.Exit
        cp plugin.ReasonNext
        jp z,plugin.Exit
        ld hl,(leaveText)
        ld a,d
        or a
        jr nz,leaveRescan
        ld a,h                  ;128K: its error, or what to do
        or l
        jr nz,leaveError
        ld hl,restartText
leaveError
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
leaveRescan
        ld a,h
        or l
        jr z,leaveQuiet
        ld bc,-1
        push hl
        xor a
leaveLength
        inc bc
        cp (hl)
        inc hl
        jr nz,leaveLength
        pop hl
        ld e,plugin.PromptFlash
        ld a,plugin.FnPrompt
        call plugin.Call
leaveQuiet
        ld a,(cardRescan)
        or plugin.ReasonRescanDrivers
        jp plugin.Exit

; Start a module (#31) or play the sample (note #40, then #39). The firmware can take several frames to prepare
; a large module after #D2 (PLAYMD), so the first playback command uses commandLong. Resume uses #33 for a module
; and restarts a sample. CF means the card did not accept a command.
play
        ld a,(loadCommand)
        cp #30
        jr z,playModule
        ld a,(note)
        out (ports.Data),a
        ld a,#40
        call commandLong
        ret c
resume
        ld a,(loadCommand)
        cp #30
        ld a,#33
        jr z,command
        ld a,(handle)
        out (ports.Data),a
        ld a,#39
        call command
        ret c
        jp waveStart
playModule
        ld a,(handle)
        out (ports.Data),a
        ld a,#31
; commandLong gives command A and waits for the card to take it (bitOffFrames). CF: not then. Spoils AF, BC, DE, HL.
commandLong
        out (ports.Command),a
        ld a,1
        ld (bitMask),a
; bitOffFrames waits for the state's bits bitMask off by frames (the interrupts on), LongFrames at most, a key each
; (loadKey). CF: not then. Spoils AF, BC, DE, HL.
bitOffFrames
        ld bc,LongFrames
bitOffFrame
        in a,(ports.Command)
        ld hl,bitMask
        and (hl)
        ret z
        ei
        halt
        push bc
        call loadKey
        pop bc
        dec bc
        ld a,b
        or c
        jr nz,bitOffFrame
        scf
        ret

; stop: the module stopped (#32), the sample's channels (#3A, all).
stop
        ld a,(loadCommand)
        cp #30
        ld a,#32
        jr z,command
        ld a,#FF
        out (ports.Data),a
        ld a,#3A
; command gives command A (#BB); back when the card took it (the command bit off). CF: not in Polls reads. Spoils
; AF, BC.
command
        out (ports.Command),a
        ld a,1
; bitOff waits for the state's bits A off, Polls reads at most. CF: not then. Spoils AF, BC.
bitOff
        ld (bitMask),a
        ld bc,Polls
bitOffWait
        in a,(ports.Command)
bitMask equ $+1
        and 1
        ret z
        dec bc
        ld a,b
        or c
        jr nz,bitOffWait
        scf
        ret

; answer: the card's next byte to A (the data bit on, then #B3). CF: none in Polls reads. Spoils BC.
answer
        push bc
        ld bc,Polls
answerWait
        in a,(ports.Command)
        and #81
        cp #80                  ;the data bit, no command (#FF: no card)
        jr z,answerTaken
        dec bc
        ld a,b
        or c
        jr nz,answerWait
        pop bc
        scf
        ret
answerTaken
        pop bc
        in a,(ports.Data)
        or a
        ret

; same4: Z if the 4 bytes at HL are those at DE. Out: DE past DE's 4. Spoils AF, B, HL.
same4
        ld b,4
sameByte
        ld a,(de)
        cp (hl)
        jr nz,sameNot
        inc de
        inc hl
        djnz sameByte
        ret
sameNot
        inc de
        djnz sameNot
        or 1                    ;NZ
        ret

; wave: a RIFF's WAVE, its chunks in the window: fmt (PCM, 1 or 2 channels, 8 or 16 bits, the rate under 65536),
; then data; else QC's
wave
        ld hl,File+8
        ld de,waveText
        call same4
        jp nz,notMine
        ld hl,File+12
chunk
        ld a,h                  ;its id and size in the window
        cp #FF
        jr c,chunkIn
        ld a,l
        cp #F8
        jp nc,notMine
chunkIn
        push hl
        ld de,fmtText
        call same4
        pop hl
        jr z,format
        push hl
        ld de,dataText
        call same4
        pop hl
        jp z,data
chunkNext
        ld de,4                 ;past it: 8 and its size (an odd one padded), under 64K, in the window
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        jp nz,notMine
        add hl,de
        jp c,notMine
        bit 0,e
        jr z,chunk
        inc hl
        ld a,h
        or l
        jr nz,chunk
        jp notMine
format
        push hl
        ld de,8
        add hl,de
        ld a,(hl)               ;PCM: 1
        dec a
        inc hl
        or (hl)
        inc hl
        jr nz,formatNot
        ld a,(hl)               ;the channels: 1 or 2 (the shift 0, 1; 2: their mean, mix)
        dec a
        ld (shift),a
        jr z,formatMono
        dec a
        jr nz,formatNot
        ld bc,(mix-sendOut-2)*256+#18 ;(jr mix)
        ld (sendOut),bc
formatMono
        inc hl
        ld a,(hl)
        inc hl
        or a
        jr nz,formatNot
        ld e,(hl)               ;the rate
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        or (hl)
        jr nz,formatNot
        ld a,d
        or e
        jr z,formatNot
        ld bc,7                 ;past the byte rate and the block's size: the bits
        add hl,bc
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc c
        dec c
        jr nz,formatNot
        cp 8
        jr z,formatBits
        cp 16
        jr nz,formatNot
        ld hl,shift             ;16 bits: twice the bytes, the high one the sample's, its sign flipped (unsigned)
        inc (hl)
        ld a,#80
        ld (xorMask),a
        ld a,1
formatBits
        and 1                   ;(8: 0; 16: 1)
        ld (sampleHigh),a
        ex de,hl
        call noteOf
        ld (note),a
        ld a,#38
        ld (loadCommand),a
        ld hl,waveFormat
        ld (formatName),hl
        pop hl
        jp chunkNext
formatNot
        pop hl
        jp notMine
data                            ;its bytes from HL+8: as many as it says, at most to the file's end; the sample's
        ld a,(loadCommand)      ;high byte first (a fmt chunk before it)
        cp #38
        jp nz,notMine
        ld de,8
        add hl,de
        ld a,(sampleHigh)
        ld e,a
        add hl,de
        ld (start),hl
        sbc hl,de               ;(no carry: HL under #FFFF)
        ld de,-8+4              ;its size, 24 bits (past 16M: 16M)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        or a
        jr z,dataSized
        ld de,#FFFF
        ld c,e
dataSized
        inc hl                  ;HL: its first byte's place, its offset in the file HL-#C000
        push de
        ld de,-File             ;the file's bytes past it: its length less the offset
        add hl,de
        ex de,hl
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or a
        sbc hl,de
        sbc a,0
        pop de
        jp c,notMine
        push hl                 ;A:HL the file's, C:DE the chunk's: the less
        sbc hl,de
        ld b,a
        sbc a,c
        pop hl
        jr c,dataFile
        ex de,hl
        ld b,c
dataFile
        ld a,(sampleHigh)             ;less the high byte's place
        ld e,a
        ld d,0
        or a
        sbc hl,de
        ld a,b
        sbc a,0
        jp c,notMine
        ld (rest),hl
        ld (rest+2),a
        or h
        or l
        jp z,notMine
        jp card

; noteOf: the card's note (0..95; 60 C-3, 16 574 Hz: Amiga's, its period 214) of rate HL (not 0). Out: A. Spoils BC,
; DE, HL.
noteOf
        ld c,60
noteUp
        push hl
        ld de,-32205            ;an octave up: CF at 32205 and over
        add hl,de
        pop hl
        jr nc,noteDown
        srl h
        rr l
        ld a,c
        add a,12
        ld c,a
        jr noteUp
noteDown
        push hl
        ld de,-16102            ;an octave down: no CF under 16102
        add hl,de
        pop hl
        jr c,noteOctave
        add hl,hl
        ld a,c
        sub 12
        ld c,a
        jr noteDown
noteOctave
        ex de,hl
        ld hl,noteBounds
        ld b,11
noteSemitone
        ld a,e
        sub (hl)
        inc hl
        ld a,d
        sbc a,(hl)
        inc hl
        jr c,noteFound          ;the rate under this bound
        inc c
        djnz noteSemitone
noteFound
        ld a,c
        cp 96
        ret c
        rla                     ;past 95: 95; under 0 (128..255): 0
        ld a,95
        ret nc
        xor a
        ret

; progress adds the window's sends (portion) to the card's share at line 23's right, "Loading NN%" (the percent of
; all the sends, 0..99: called with some left): done, the sends so far times 100 less the total for each percent
; counted, stays under the total (no division; C:HL under 16M: a card's memory, 4M at most, and a window's sends
; times 100). Spoils AF, BC, DE, HL.
progress
        ld de,(portion)
        ld hl,(done)
        ld a,(done+2)
        ld b,100
progressAdd
        add hl,de
        adc a,0
        djnz progressAdd
        ld c,a
        ld de,(total)           ;B:DE
        ld a,(total+2)
        ld b,a
progressStep                    ;C:HL less the total: a percent more
        or a                    ;(CF 0)
        sbc hl,de
        ld a,c
        sbc a,b
        jr c,progressCounted
        ld c,a
        ld a,(percentText+1)    ;the ones up; past 9: 0, the tens up (or #10: " " to "0", a digit kept)
        inc a
        cp "9"+1
        jr c,progressOnes
        ld a,(percentText)
        or #10
        inc a
        ld (percentText),a
        ld a,"0"
progressOnes
        ld (percentText+1),a
        jr progressStep
progressCounted
        add hl,de               ;(C:HL back)
        ld (done),hl
        ld a,c
        ld (done+2),a
        jr loadingShow

; screenSet clears lines 22 and 23 (the panels' drive buttons, the clock, the key bar), line 22 bright white, 23
; bright cyan; line 22 the format and the module's name (its first 20 bytes to a 0; none, or a WAV: the file's), line
; 23 the card and "Loading  0%".
screenSet
        ld hl,Line22
        ld b,Columns
        call ClearRows
        ld hl,Line23
        ld b,Columns
        call ClearRows
        ld hl,Attributes+22*Columns
        ld a,Bright|White
        call colourRow
        ld a,Bright|Cyan
        call colourRow
        ld hl,(formatName)
        ld de,22*256
        ld b,8
        call Print
        ld b,0
        ld a,(loadCommand)
        cp #30
        jr nz,nameMeasured
        ld hl,File
nameEnd
        ld a,(hl)
        or a
        jr z,nameMeasured
        inc hl
        inc b
        ld a,b
        cp NameLength
        jr c,nameEnd
nameMeasured
        ld a,b
        or a
        jr nz,namePrint
        call ShowFileName
        jr cardShow
namePrint
        ld hl,File
        ld de,22*256+8*CharWidth
        call Print
cardShow
        ld hl,cardText
        ld de,23*256
        ld b,cardLength
        call Print
loadingShow
        ld hl,stateLoading
; stateShow prints the state's word (StateWidth characters at HL) at line 23's right.
stateShow
        ld de,23*256+StateAt
        ld b,StateWidth
; Print prints B characters from HL at D (the line), E (x) in QC's font (plugin.FnPrint). Out: HL past them.
Print
        ld a,plugin.FnPrint
        jp plugin.Call

; colourRow sets a line's attributes from HL to A. Out: HL the next line's.
colourRow
        ld b,Columns
colourByte
        ld (hl),a
        inc hl
        djnz colourByte
        ret

        include "../common/name.asm"
        include "position.asm"
        include "telemetry.asm"
        include "wave-view.asm"
        include "../common/analyzer-bars.asm"
        include "../common/keys.asm"
        include "../common/wait-page.asm"

; the notes' lower bounds in an octave, C# .. B (C's: 16 102, 16 574 Hz less a quarter tone)
noteBounds
        dw 17060, 18074, 19149, 20288, 21494, 22772, 24126, 25561, 27081, 28691, 30397
waveText
        db "WAVE"
fmtText
        db "fmt "
dataText
        db "data"
moduleFormat
        db "MOD   : "
waveFormat
        db "WAV   : "
cardText
        db "General Sound"
cardLength      equ $-cardText
stateLoading
        db "Loading "
percentText
        db " 0%"
statePreparing
        db "Preparing  "
statePause
        db "Pause"              ;and the spaces past it
stateNone
        db "           "
        assert statePreparing-stateLoading == StateWidth && statePause-statePreparing == StateWidth
        assert $-stateNone == StateWidth
bigText
        db "Too big for GS's memory",0
deafText
        db "General Sound doesn't answer",0
onCardText
        db "Copy it from NS1 first.",0
readText
        db "Cannot read the file.",0
restartText
        db "Restart QC to see the change.",0
formatName
        dw moduleFormat
loadCommand
        db #30                  ;a module's; a sample's #38
start
        dw File                 ;the first byte's place in the window
shift
        db 0                    ;the stride 2^shift: a sound's sample's bytes, twice them ...
sampleHigh
        db 0                    ;a sound's sample's high byte's place (16 bits: 1)
paused                          ;(0 in the load: sampleHigh's word's high byte)
        db 0
        assert paused == sampleHigh+1
note
        db 60
block
        dw 0
handle
        db 0
memory
        ds 3
rest
        ds 3                    ;the bytes from start on
sends
        ds 3
total
        ds 3                    ;the sends of the whole load
done
        ds 3                    ;progress's
portion
        dw 0                    ;the window's sends
stride
        dw 1
cardOff         db 0            ;the SD card turned off by this start: 1, or 2 with the installer kept (TagRescan)
cardRescan      db 0            ;plugin.RescanStorage if the host takes it
leaveText       dw 0            ;the error's text to show in leave
LiveEnd
; These routines run before screenSet uses NameText and before playback uses the analyzer or WAV bins.
module                          ;the file whole, a byte each
        ld a,(File+SongLengthAt)
        dec a
        cp 128
        jr nc,moduleSize        ;an unusual order count: still play the file, with no position bar
        inc a
        ld (positionLength),a
moduleSize
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (rest),hl
        ld a,(ix+plugin.BlockLength+2)
        ld (rest+2),a
; the card: first its state quiet for a whole frame, as QC finds the mouse (mouse.Find): the command bit 0 in each of
; quietReads reads, a stale answer dropped first (the data bit not looked at: an emulator's card may hold it till a
; command, as Unreal Speccy's BASS). No GS reads #FF (the command bit) or, on a floating bus, #FF in the border: no
; command is written to its ports then (a DivMMC decoding its ports in part may take #BB and #B3 for its own). Then
; its pages (#23: 1..127) answered (twice asked: a card the emulator turns on at the first #BB clears the command bit
; in its start before its loop runs: Angry Birds' GsAlive), then its memory (#20) 64K at least and no more than its
; pages hold (each 32K, one more for the firmware's)
card
        ld hl,"N"|"S"<<8        ;a NeoGS with its SD card's program in: the sound firmware is put back
        ld bc,#00FF             ;older hosts leave C unchanged
        ld e,"D"
        ld a,plugin.ValTag
        call plugin.Get
        jr c,probeSound
        dec l
        jr nz,probeSound
        ld d,h
        ld a,c
        ld hl,onCardText
        cp plugin.TagPanelExternal
        jr nz,cardOnOther
        bit 2,d
        assert plugin.TagFixedStorage == 1<<2
        jp z,failed             ;only the NeoGS card itself needs to stay on
cardOnOther
        inc a
        jr z,cardMode
        ld a,plugin.RescanStorage
cardMode
        ld (cardRescan),a
        ld a,d
        and plugin.TagRescan
        inc a
        ld (cardOff),a
        call soundBack
probeSound
        in a,(ports.Data)       ;(a stale answer dropped)
        ld hl,quietReads
quiet
        in a,(ports.Command)
        and 1
        jp nz,notMine
        dec hl
        ld a,h
        or l
        jr nz,quiet
        ld e,2
probe
        in a,(ports.Data)       ;(a stale answer dropped)
        ld a,#23
        out (ports.Command),a
        ld bc,Polls
probeWait
        in a,(ports.Command)
        and #81
        cp #80                  ;the data bit, no command: the answer
        jr z,probeAnswered
        dec bc
        ld a,b
        or c
        jr nz,probeWait
        dec e
        jr nz,probe
        jp notMine
probeAnswered
        in a,(ports.Data)       ;its pages: 1..127
        dec a
        cp 127
        jp nc,notMine
        add a,4
        rra                     ;(pages+3)/2: past the most 64K its pages hold (NC from the add)
        ld (memoryOver),a
        ld a,#20
        call command
        jp c,notMine
        ld hl,memory
        ld b,3
memoryByte
        call answer
        jp c,notMine
        ld (hl),a
        inc hl
        djnz memoryByte
        ld a,(memory+2)
        or a
        jp z,notMine            ;under 64K: not a GS
memoryOver equ $+1
        cp 0
        jp nc,notMine           ;more than its pages hold: not a GS
; Check the required space before sending samples: round the data length up to a multiple of the sample stride
; (2^shift), then compare the resulting sample count with the card's memory.
        ld a,(shift)
        ld b,a
        ld hl,1
        inc b
        jr strideNext
strideMade
        add hl,hl
strideNext
        djnz strideMade
        ld (stride),hl
        dec hl
        ld de,(rest)
        ld a,(rest+2)
        add hl,de
        adc a,0
        ld c,a
        ld a,(shift)
        or a
        jr z,sendsMade
        ld b,a
sendsShift
        srl c
        rr h
        rr l
        djnz sendsShift
sendsMade
        ld (sends),hl
        ld (total),hl
        ld a,c
        ld (sends+2),a
        ld (total+2),a
        ex de,hl                ;memory - sends: no borrow, they fit
        ld hl,(memory)
        or a
        sbc hl,de
        ld a,(memory+2)
        sbc a,c
        ld hl,bigText
        jp c,failed
        jp fits

detectFormat
        ld hl,File
        ld de,riffText
        call same4
        jp z,wave
        ld a,(ix+plugin.BlockLength+2) ;a module: the mark in the file
        or a
        jr nz,markCheck
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,MarkAt+4
        sbc hl,de
        jr c,notMine
markCheck
        ld de,marks
markNext
        ld hl,File+MarkAt
        call same4
        jp z,module
        ld a,e
        cp low marksEnd
        jr nz,markNext
notMine
        ld hl,deafText          ;(shown if the SD card was turned off for this file)
        ld (leaveText),hl
        ld a,plugin.ReasonNotMine
        jp leave

; soundBack: the SD card's program out (#F3), the firmware waited for till it has counted its memory, SoundFrames at
; most. The next #23 goes two frames later: an adapter may leave #F3 as it is and not confirm it. Spoils AF, BC.
soundBack
        ei
        in a,(ports.Data)       ;(a stale answer dropped)
        ld a,#F3
        out (ports.Command),a
        halt
        halt
        in a,(ports.Command)
        ld a,#23
        out (ports.Command),a
        ld bc,SoundFrames
soundWait
        halt
        in a,(ports.Command)
        and #81
        cp #80
        jr nz,soundNext
        in a,(ports.Data)
        dec a
        cp 127
        ret c                   ;its pages: it is ready
        ld a,#23                ;the memory is not counted yet
        out (ports.Command),a
soundNext
        dec bc
        ld a,b
        or c
        jr nz,soundWait
        ret

marks
        db "M.K.M!K!FLT44CHN"
marksEnd
riffText
        db "RIFF"
CodeEnd
NameText        equ (LiveEnd+#FF)&#FF00 ;ValLongName's buffer before play
Bars            equ NameText            ;then the analyzer's 128 bytes and the pixels saved under it
AnalyzerSaved   equ Bars+128
        assert BarsShown*4 <= AnalyzerSaved-Bars && 2*8*PositionWidth <= NameText+256-AnalyzerSaved
WaveLevels      equ NameText+256
WaveBytes       equ 5*1024       ;10 240 tenths; with the resident data, fits the kit's first packed chunk
WaveWindow      equ WaveLevels+WaveBytes
Size            equ WaveWindow+BarsShown-plugin.At+StackRoom
        assert CodeEnd <= plugin.At+Size
        assert Size <= #2300    ;fits the kit's first packed chunk

        savebin "PLAYGS",plugin.At,CodeEnd-plugin.At
        endmodule
