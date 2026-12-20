; SPDX-License-Identifier: MIT (see LICENSE)
;
; SQ-Tracker's player for the SQT plugin, written for QC from Sergey Bulba's Ay_Emul (Players.pas,
; SQT_Get_Registers) and his disassembly of the compiled modules' player, and checked against that player frame by
; frame (sqt_test.go), whose work it keeps: the rows of channels C, B, A in that order, the first in the first quark;
; the mixer's bits 6 and 7 set; the tone unmasked; an envelope's shape and period written as its command comes; an
; ornament with no sample in its row going to the channel whose sample was set last (its slip, the modules' sound;
; the channel's own ornament turned on); an ornament's loop #20 taking the sample's loop and length as they reloaded
; in the quark, else the original's #BF and #FD. Not kept: a note past the table plays its last (the original reads
; its own bytes); a position is read whole as it starts (the original reads the next a channel a row in the last 3
; rows of channel C's pattern: one of 1 or 2 rows has the next position misread). The module keeps its tables'
; addresses (where it was saved: its samples' table's less 10); the plugin adds the difference. The plugin (sqt.asm)
; gives the music view (../common/) its Init, Play and Mute from InitModule (the module at HL), PlayModule and MuteChip
; (TurboSound's two modules: the player's variables swapped, swapped..swapSize); setup's bit 7 set at the loop point.

; The module: its size, the addresses of the samples' table, the ornaments', the patterns', the positions and the
; loop's position. A position: 7 bytes, a channel's pattern (bit 7: the volume's commands on) and its volume (bits
; 0-3) and transposition (bits 4-7: 0-8 up, 9-15 down 1-7) for C, B and A, then the delay (0: the positions' end). A
; pattern: its rows' count, the rows. A sample: its loop's row and its length, 3 bytes a row (b0: bits 0-3 the
; volume, 4-7 the noise; b1: bit 7 the noise's lowest, 6 the tone on, 5 the noise on, 4 the tone up, 0-3 with b2 the
; tone's change); an ornament: its loop's place, its length, a byte a row (#20 for the loop's place: the sample's).
headerSamples   equ 2
headerOrnaments equ 4
headerPatterns  equ 6
headerPositions equ 8
headerLoop      equ 10

; A channel's state (IX): its flags (bit 0 the envelope, 1 the ornament on, 2 the slide, 3 the sound off, 4 the
; volume's commands on, 6 the row's place still to keep, 7 the note repeated), the sample (its header, row, rows'
; count), the ornament (the same), the volume taken off, the note, the slide and its step, its number (0 A), the row's
; place, the transposition, the rows to skip, the last note's row.
chFlags         equ 0
chSample        equ 1
chSampleAt      equ 3
chSampleCount   equ 5
chOrnament      equ 6
chOrnamentAt    equ 8
chOrnamentCount equ 10
chVolume        equ 11
chNote          equ 12
chSlide         equ 13
chSlideStep     equ 15
chNumber        equ 17
chRow           equ 18
chTranspose     equ 20
chSkip          equ 21
chNoteRow       equ 22
channelSize     equ 24

; InitModule starts the module at HL: the state cleared (the channels off), its header's tables (header), their
; places (the module's address the samples' table's less 10), the positions counted, ornamentSet's place none, the
; first rows the first quark's, the AY's registers written (R7 #3F, the others 0).
InitModule
        push hl
        inc hl
        inc hl
        ld de,header
        ld bc,headerSize
        ldir
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,1
        ld (delayCount),a
        ld (lines),a
        ld (stateB+chNumber),a
        ld a,2
        ld (stateC+chNumber),a
        ld a,#3F
        ld (image+AyMixer),a
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        ld hl,ornamentNone      ;an ornament before any sample: its place none (TurboSound's second module's too)
        ld (ornamentTo),hl
        ld hl,(header+headerSamples-2)
        ld de,10
        or a
        sbc hl,de
        ex de,hl
        pop hl                  ;the module
        or a
        sbc hl,de
        ld (displacement),hl
        ld b,h
        ld c,l
        ld hl,(header+headerPositions-2)
        add hl,bc
        ld (positions),hl
        ld (positionNext),hl
        ld de,7
        ld c,0
positionsCount
        ld a,(hl)
        or a
        jr z,positionsCounted
        add hl,de
        inc c
        jr nz,positionsCount
        dec c
positionsCounted
        ld a,c
        ld (PositionCount),a
        ld a,%1000              ;the channels off
        ld (stateC+chFlags),a
        ld (stateB+chFlags),a
        ld (stateA+chFlags),a
        jp output

; Play plays a quark: at the delay's end the next position as the rows run out, the channels' rows (C, B, A); then
; their samples and ornaments to the AY.
PlayModule
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
        ld a,(delay)
        ld (hl),a
        ld hl,lines
        dec (hl)
        call z,nextPosition
        ld ix,stateC
        call rowDue
        ld ix,stateB
        call rowDue
        ld ix,stateA
        call rowDue
playChannels
        xor a
        ld (mixer),a
        ld ix,stateC
        call channelOut
        ld ix,stateB
        call channelOut
        ld ix,stateA
        call channelOut
        ld a,(mixer)
        cpl                     ;bits 6 and 7 set (the original's)
        ld (image+AyMixer),a
; output writes the image to the AY through a copy (OutputChip swaps the channels in place: the image's tones are the
; silent channels' next ones), R13 when a row set a shape (then #FF: not written again).
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        ld ix,imageOut
        jp OutputChip

; nextPosition starts the next position (the positions' end: the loop's, setup's bit 7, the loop point): each
; channel's (C, B, A) pattern from its row past the rows' count, volume, transposition, the volume's commands on as
; its pattern's bit 7, no rows to skip; the rows' count (channel C's pattern's), the delay; CurrentPosition its number.
nextPosition
        ld hl,(positionNext)
        ld ix,stateC
        ld b,3
positionChannel
        ld a,(hl)
        or a
        jr nz,positionThere
        ld hl,(header+headerLoop-2)
        ld de,(displacement)
        add hl,de
        ld a,(Setup)
        set 7,a
        ld (Setup),a
        ld a,(hl)
positionThere
        push bc
        ld c,a
        ld a,(ix+chFlags)
        and %11101111
        bit 7,c
        jr z,positionCommands
        or %00010000
positionCommands
        ld (ix+chFlags),a
        inc hl
        push hl
        ld a,c
        add a,a
        ld l,a
        ld h,0
        ld de,(header+headerPatterns-2)
        add hl,de
        ld de,(displacement)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(displacement)
        add hl,de
        pop de
        pop bc
        ld a,b
        cp 3
        jr nz,positionRows
        ld a,(hl)               ;channel C's pattern: the rows' count
        ld (lines),a
positionRows
        inc hl
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ex de,hl
        ld a,(hl)
        inc hl
        ld c,a
        and #0F
        ld (ix+chVolume),a
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and #0F
        cp 9
        jr c,transposeSet
        sub 9
        cpl
transposeSet
        ld (ix+chTranspose),a
        ld (ix+chSkip),0
        ld de,channelSize
        add ix,de
        djnz positionChannel
        ld a,(hl)
        inc hl
        ld (delay),a
        ld (delayCount),a
        ld (positionNext),hl
        ld de,(positions)       ;its number: (the next's place - the positions')/7 - 1
        or a
        sbc hl,de
        ld de,7
        ld c,-1
positionNumber
        inc c
        or a
        sbc hl,de
        jr z,positionNumbered
        jr nc,positionNumber
positionNumbered
        ld l,c
        ld h,0
        ld (CurrentPosition),hl
        ret

; rowDue reads the channel's (IX) row as its skip runs out (a repeated note's row again while it counts): #00-#5F a
; note and its row's rest (noteRest), #60-#6E a command (#60: 0), #6F-#7F the sound off and a command (#6F none),
; #80-#9F the note moved (bits 0-3, bit 4 down) and the note's row again, #A0-#BF the rows to skip (bits 0-3; bit 4:
; the note's row again, each row while it counts), #C0-#FF a sample (bits 0-4).
rowDue
        ld a,(ix+chSkip)
        or a
        jr z,rowRead
        dec (ix+chSkip)
        bit 7,(ix+chFlags)
        ret z
        jr noteAgain
rowRead
        ld e,(ix+chRow)
        ld d,(ix+chRow+1)
        set 6,(ix+chFlags)
        res 7,(ix+chFlags)
        ld a,(de)
        inc de
        bit 7,a
        jr z,rowBelow80
        ld (ix+chRow),e
        ld (ix+chRow+1),d
        ld b,a
        bit 6,a
        jr z,rowMoveSkip
        dec de
        ld (ix+chNoteRow),e
        ld (ix+chNoteRow+1),d
        and #1F
        jp sampleSet
rowMoveSkip
        bit 5,a
        jr nz,rowSkip
        and #0F
        bit 4,b
        jr z,noteMove
        neg
noteMove
        add a,(ix+chNote)
        ld (ix+chNote),a
noteAgain
        ld e,(ix+chNoteRow)
        ld d,(ix+chNoteRow+1)
        res 6,(ix+chFlags)
        ld a,(de)
        bit 7,a
        jr z,noteAgainRest
        and #1F
        jp sampleSet
noteAgainRest
        inc de
        jr noteRest
rowSkip
        and #0F
        ld (ix+chSkip),a
        bit 4,b
        ret z
        or a
        jr z,noteAgain
        set 7,(ix+chFlags)
        jr noteAgain
rowBelow80
        cp #60
        jr c,rowNote
        sub #60
        cp #0F
        jr c,command
        set 3,(ix+chFlags)
        sub #0F
        jr nz,command
rowKept
        ld (ix+chRow),e
        ld (ix+chRow+1),d
        ret
rowNote
        ld (ix+chNote),a
        dec de
        ld (ix+chNoteRow),e
        ld (ix+chNoteRow+1),d
        inc de
        call noteRest
        bit 6,(ix+chFlags)
        ret z
        jr rowKept

; noteRest reads a note's row's rest at DE: below #80 a command; else bits 1-5 a sample (0: none), bit 6 a byte
; more: bits 4-7 with the first's bit 0 an ornament (0: none), bits 0-3 a command (0: none).
noteRest
        ld a,(de)
        inc de
        bit 7,a
        jr z,command
        ld b,a
        rra
        and #1F
        call nz,sampleSet
        bit 6,b
        ret z
        ld a,(de)
        and #F0
        rr b
        rra
        rrca
        rrca
        rrca
        and #1F
        call nz,ornamentSet
        ld a,(de)
        inc de
        and #0F
        ret z
; command A (its byte at DE): 0-5 with the volume's commands on: the volume (5: its addition), the volumes of all
; (their addition), the delay (its addition: 1-32); 6, 7 a slide down, up (its step); 8-15 and 0 the envelope's shape
; (A-1, its 4 bits: 0's 15) and period. The row's place kept past the byte if still to keep.
command
        dec a
        ld c,a
        ld a,(de)
        inc de
        bit 6,(ix+chFlags)
        jr z,commandRun
        res 6,(ix+chFlags)
        ld (ix+chRow),e
        ld (ix+chRow+1),d
commandRun
        ld b,a                  ;the byte
        ld a,c
        cp 8
        jr c,commandBelow8
        set 0,(ix+chFlags)
        and #0F                 ;command 0's #FF: shape 15, written (the AY takes 4 bits)
        ld (image+AyEnvelopeShape),a
        ld a,b
        ld (image+AyEnvelope),a
        ret
commandBelow8
        sub 6
        jr c,commandVolume
        ld c,b
        ld b,0
        jr nz,slideSet
        dec b
        ld a,c
        neg
        ld c,a
slideSet
        set 2,(ix+chFlags)
        ld (ix+chSlide),0
        ld (ix+chSlide+1),0
        ld (ix+chSlideStep),c
        ld (ix+chSlideStep+1),b
        ret
commandVolume
        bit 4,(ix+chFlags)
        ret z
        add a,6
        jr nz,volumeAdd
        ld a,b
        and #0F
        ld (ix+chVolume),a
        ret
volumeAdd
        dec a
        jr nz,volumesSet
        ld a,b
        add a,(ix+chVolume)
        and #0F
        ld (ix+chVolume),a
        ret
volumesSet
        dec a
        jr nz,volumesAdd
        ld a,b
        ld (stateA+chVolume),a
        ld (stateB+chVolume),a
        ld (stateC+chVolume),a
        ret
volumesAdd
        dec a
        jr nz,delaySet
        ld hl,stateC+chVolume
        ld de,channelSize
        ld c,3
volumesNext
        ld a,(hl)
        add a,b
        and #0F
        ld (hl),a
        add hl,de
        dec c
        jr nz,volumesNext
        ret
delaySet
        dec a
        ld a,b
        jr z,delayNew
        ld a,(delayCount)
        add a,b
delayNew
        and #1F
        jr nz,delayIn
        ld a,#20
delayIn
        ld (delayCount),a
        ld (delay),a
        ret

; sampleSet: sample A for the channel (IX): the envelope, the ornament, the slide off, the sound on; its rows from
; the first, 32 of them. ornamentSet: ornament A for the channel whose sample was set last (the original's), the
; channel's (IX) ornament on. Keep DE.
sampleSet
        push bc
        ld hl,(header+headerSamples-2)
        call tableWord
        ld a,(ix+chFlags)
        and #F0
        ld (ix+chFlags),a
        push ix
        pop bc
        ld a,c
        add a,chOrnament
        ld (ornamentTo),a
        ld a,b
        adc a,0
        ld (ornamentTo+1),a
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        inc hl
        inc hl
        ld (ix+chSampleAt),l
        ld (ix+chSampleAt+1),h
        ld (ix+chSampleCount),32
        pop bc
        ret
ornamentSet
        ld hl,(header+headerOrnaments-2)
        call tableWord
        ld b,h
        ld c,l
        ld hl,(ornamentTo)
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        inc bc
        inc bc
        ld (hl),c
        inc hl
        ld (hl),b
        inc hl
        ld (hl),32
        set 1,(ix+chFlags)
        ret
; tableWord: HL the word A of the module's table at the address HL, both in the plugin's memory. Keep DE.
tableWord
        push de
        ld de,(displacement)
        add hl,de
        add a,a
        ld c,a
        ld b,0
        add hl,bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        ex de,hl
        add hl,bc
        pop de
        ret

; channelOut: the channel's (IX) quark: the sound off: the volume 0, no tone, no noise; else its sample's row: the
; volume (its 0: the envelope's or none; else less the channel's, at least 0), the noise (R6) with the noise on, the
; mixer's bits, the next row (past the last: the loop's; its loop #20: the sound and the ornament off); the note with
; the ornament's row (past the last: the loop's; its loop #20: the sample's, as it reloaded in the quark, or the
; original's #BF row and #FD count) and the transposition, its period (past the table: the last's) with the sample's
; change and the slide.
channelOut
        ld e,(ix+chNumber)
        ld d,0
        ld hl,image+AyVolumeA
        add hl,de
        ld (volumeTo),hl
        bit 3,(ix+chFlags)
        jr z,channelOn
        xor a
        call volumeSet
        jp mixerBits
channelOn
        ld l,(ix+chSampleAt)
        ld h,(ix+chSampleAt+1)
        ld a,(hl)
        and #0F
        jr nz,volumeLess
        bit 0,(ix+chFlags)
        jr z,volumeOut
        ld a,#10
        jr volumeOut
volumeLess
        sub (ix+chVolume)
        jr nc,volumeOut
        xor a
volumeOut
        call volumeSet
        ld a,(hl)
        inc hl
        and #F0
        rrca
        rrca
        rrca
        ld c,(hl)               ;b1
        bit 5,c
        jr z,noiseOff
        bit 7,c
        jr z,noiseSet
        inc a
noiseSet
        ld (image+AyNoise),a
noiseOff
        xor a                   ;the tone's and the noise's bits on: bits 0 (the tone), 3 (the noise)
        bit 6,c
        jr z,mixerTone
        or %0001
mixerTone
        bit 5,c
        jr z,mixerNoise
        or %1000
mixerNoise
        push hl
        call mixerAdd
        pop hl
        ld a,c
        and #1F
        ld b,a
        inc hl
        ld c,(hl)
        inc hl
        push bc                 ;the change
        ld a,#BF                ;the sample's loop and length as the ornament takes them (not reloaded: the
        ld (sampleLoop),a       ;original's)
        ld a,#FD
        ld (sampleLength),a
        dec (ix+chSampleCount)
        jr nz,sampleNext
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld a,(hl)               ;the loop's row
        inc hl
        ld c,(hl)               ;the length
        inc hl
        ld (ix+chSampleCount),c
        ld (sampleLoop),a
        ld b,a
        ld a,c
        ld (sampleLength),a
        ld a,b
        cp #20
        jr nz,sampleLoopAt
        set 3,(ix+chFlags)
        res 1,(ix+chFlags)
sampleLoopAt
        ld c,a
        add a,a
        add a,c
        ld e,a
        ld d,0
        add hl,de
sampleNext
        ld (ix+chSampleAt),l
        ld (ix+chSampleAt+1),h
        ld a,(ix+chNote)
        bit 1,(ix+chFlags)
        jr z,ornamentDone
        ld l,(ix+chOrnamentAt)
        ld h,(ix+chOrnamentAt+1)
        add a,(hl)
        inc hl
        dec (ix+chOrnamentCount)
        jr nz,ornamentNext
        push af
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld a,(hl)               ;the loop's place
        inc hl
        cp #20
        jr nz,ornamentOwn
        ld a,(sampleLoop)
        ld e,a
        ld a,(sampleLength)
        jr ornamentLoopAt
ornamentOwn
        ld e,a
        ld a,(hl)               ;the length
ornamentLoopAt
        ld (ix+chOrnamentCount),a
        inc hl
        ld d,0
        add hl,de
        pop af
ornamentNext
        ld (ix+chOrnamentAt),l
        ld (ix+chOrnamentAt+1),h
ornamentDone
        add a,(ix+chTranspose)
        cp 96
        jr c,noteIn
        ld a,95                 ;(the original's past its table: its own bytes)
noteIn
        add a,a
        ld l,a
        ld h,high NoteTable
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        pop de                  ;the change: D bit 4 up
        bit 4,d
        res 4,d
        jr z,toneDown
        add hl,de
        jr toneChanged
toneDown
        or a
        sbc hl,de
toneChanged
        bit 2,(ix+chFlags)
        jr z,toneSet
        ld e,(ix+chSlide)
        ld d,(ix+chSlide+1)
        add hl,de
        ex de,hl
        ld c,(ix+chSlideStep)
        ld b,(ix+chSlideStep+1)
        add hl,bc
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        ex de,hl
toneSet
        ex de,hl
        ld a,(ix+chNumber)
        add a,a
        ld l,a
        ld h,0
        ld bc,image+AyToneA
        add hl,bc
        ld (hl),e
        inc hl
        ld (hl),d
        ret
mixerBits
        xor a
; mixerAdd: the channel's (IX) bits on (A: bit 0 the tone, 3 the noise) to the mixer's (bit 0 its, 3 its noise).
mixerAdd
        ld b,(ix+chNumber)
        inc b
        jr mixerShifts
mixerShift
        add a,a
mixerShifts
        djnz mixerShift
        ld hl,mixer
        or (hl)
        ld (hl),a
        ret
; volumeSet: A the channel's volume in the image (volumeTo).
volumeSet
        push hl
        ld hl,(volumeTo)
        ld (hl),a
        pop hl
        ret

; NotesMake copies SQ-Tracker's periods (Ay_Emul's table, the original player's) to NoteTable. Spoils BC, DE, HL.
NotesMake
        ld hl,notes
        ld de,NoteTable
        ld bc,96*2
        ldir
        ret
notes
        dw #D5D,#C9C,#BE7,#B3C,#A9B,#A02,#973,#8EB,#86B,#7F2,#780,#714
        dw #6AE,#64E,#5F4,#59E,#54F,#501,#4B9,#475,#435,#3F9,#3C0,#38A
        dw #357,#327,#2FA,#2CF,#2A7,#281,#25D,#23B,#21B,#1FC,#1E0,#1C5
        dw #1AC,#194,#17D,#168,#153,#140,#12E,#11D,#10D,#0FE,#0F0,#0E2
        dw #0D6,#0CA,#0BE,#0B4,#0AA,#0A0,#097,#08F,#087,#07F,#078,#071
        dw #06B,#065,#05F,#05A,#055,#050,#04C,#047,#043,#040,#03C,#039
        dw #035,#032,#030,#02D,#02A,#028,#026,#024,#022,#020,#01E,#01C
        dw #01B,#019,#018,#016,#015,#014,#013,#012,#011,#010,#00F,#00E

; MuteChip silences the AY: the mixer #FF, the volumes 0 (as the other players').
MuteChip
        ld bc,ports.AyRegister
        ld a,AyMixer
        out (c),a
        ld b,high ports.AyData
        ld a,#FF
        out (c),a
        ld e,AyVolumeA
muteVolume
        ld b,high ports.AyRegister
        out (c),e
        ld b,high ports.AyData
        xor a
        out (c),a
        inc e
        ld a,e
        cp AyVolumeC+1
        jr c,muteVolume
        ret

; The player's variables. A module's (swapped..swapSize; TurboSound's second module's swapped with them): the
; module's place less its address, the positions' place and the next one's, their count, the delay and its count,
; the rows' count, the channel whose sample was set last (its ornament's place: ornamentSet's), the position played
; (CurrentPosition its number: the position bar's list at 0), the header's tables (samples, ornaments, patterns,
; positions, the loop's position: the module's own addresses), the state InitModule clears (the channels C, B, A,
; the image of the AY's registers). Then a quark's: the mixer's bits on, the image's volume's place, the sample's
; loop and length as the ornament takes them, output's copy of the image; IsTurboSound (the plugin's: 0 one module),
; setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the loop point).
swapped
displacement
        dw 0
positions
        dw 0
positionNext
        dw 0
PositionCount
        db 0
delay
        db 0
delayCount
        db 0
lines
        db 0
ornamentTo
        dw 0
CurrentPosition
        dw 0
header
        ds 10
headerSize      equ $-header
state
stateC
        ds channelSize
stateB
        ds channelSize
stateA
        ds channelSize
image
        ds 14
stateSize       equ $-state
swapSize        equ $-swapped
ornamentNone                    ;ornamentSet's place with no channel's sample set yet
        ds 5
mixer
        db 0
volumeTo
        dw 0
sampleLoop
        db 0
sampleLength
        db 0
imageOut
        ds 14
IsTurboSound
        db 0
Setup
        db 0
