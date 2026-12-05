; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Tracker 1's player for the PT1 plugin, written for QC from the format's description and Sergey Bulba's Ay_Emul
; (Players.pas, PT1_Get_Registers; his disassembly of the compiled modules' player), and checked against the compiled
; modules' own player frame by frame (pt1_test.go), whose work it keeps: a channel's row put in at its note or its
; sound off only (an empty row's sample, ornament, volume and envelope's bit wait for them), the sound off turning the
; envelope's bit off, #81 the sound on, the envelope's period written with its shape only, a note's index in a byte
; (x2: past the periods the volumes' table), the tone unmasked. Its channels' rows come in one quark (the original
; reads A's and B's in the two before and puts them in at C's: the same with a delay of 3 or more; with 1 or 2 it
; never reads A's). The names are the ones the music view (../common/) wants: Init (the module at #C000), Play, Mute;
; setup's bit 7 set at the loop point.

; The module: the delay, a byte, the loop's position, the tables' offsets from the module's start: 16 samples, 16
; ornaments, the patterns' (3 words a pattern, the channels' rows); the name (30), the positions (a byte each: the
; pattern's number; #FF past the last). A sample: its length, its loop's place, 3 bytes a row (b0: bits 0-3 the
; volume, 4-7 the tone's addition's high bits; b1: bits 0-4 the noise, 5 the addition added (0: taken off), 6 no tone,
; 7 no noise; b2 the addition's low byte); an ornament: the notes' additions, a sample's row each.
Module          equ Pt1HeaderModule
headerLoop      equ Pt1HeaderLoop
headerSamples   equ 3
headerOrnaments equ #23
headerPatterns  equ Pt1HeaderPatterns
HeaderName      equ #45
headerPositions equ Pt1HeaderPositions

; A channel's state (IX): its row's place, the rows to skip and their count; the row's part (rw: what its rows set)
; and the playing part (pl: the row's part as put in at a note or the sound off), each: the sample's rows, its length
; and loop's place, the ornament, the sound (soundOff, the envelope's bit #10 or 0), the volume (x16), the note; the
; playing sample's place.
chRow           equ 0
chSkip          equ 2
chSkipCount     equ 3
rwSample        equ 4
rwLength        equ 6
rwLoop          equ 7
rwOrnament      equ 8
rwSound         equ 10
rwVolume        equ 11
rwNote          equ 12
partSize        equ 9
plSample        equ rwSample+partSize
plLength        equ rwLength+partSize
plLoop          equ rwLoop+partSize
plOrnament      equ rwOrnament+partSize
plSound         equ rwSound+partSize
plVolume        equ rwVolume+partSize
plNote          equ rwNote+partSize
plPlace         equ plNote+1
channelSize     equ plPlace+1
soundOff        equ #FF

; TablesMake makes NoteTable, Pro Tracker 1's periods (Sound Tracker's, one of its own), and VolumeTable
; (../common/volumes.asm). Spoils AF, BC, DE, HL.
TablesMake
        call NotesMake
        ld hl,#03FD
        ld (NoteTable+23*2),hl
        ld hl,VolumeTable
        jp VolumesMake

; Init starts the module at #C000: the state cleared, the channels' sound off (the rows' part: volume 15, sample 0,
; ornament 0), the first position, the first rows a delay on, PositionCount the positions', the AY's registers
; written (R0-R12 0).
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        ld a,(Module)
        ld (delay),a
        ld (delayCount),a
        ld hl,Module+headerPositions
        ld (positionAt),hl
        ld a,(Module+headerPatterns) ;the positions' count: Start's
        sub headerPositions+1
        ld (PositionCount),a
        ld ix,stateA
        ld b,3
channelInit
        push bc
        ld a,soundOff
        ld (ix+rwSound),a
        ld (ix+plSound),a
        ld (ix+rwVolume),15*16
        ld hl,(Module+headerOrnaments)
        ld de,Module
        add hl,de
        ld (ix+rwOrnament),l
        ld (ix+rwOrnament+1),h
        xor a
        call sampleSet
        ld de,channelSize
        add ix,de
        pop bc
        djnz channelInit
        call nextPosition
        jp output

; Play plays a quark: at the delay's end each channel's row as its skip's count runs out (channel A's pattern's end:
; the next position first), the delay counted again (a row's new one too); then the channels' samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
        ld ix,stateA
        dec (ix+chSkipCount)
        jp p,rowB
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
        ld a,(hl)
        inc a
        call z,nextPosition
        call rowRead
rowB
        ld ix,stateB
        call rowDue
        ld ix,stateC
        call rowDue
delay equ $+1
        ld a,0
        ld (delayCount),a
playChannels
        xor a
        ld (image+AyMixer),a
        ld ix,stateA
        ld bc,#0801             ;the channel's mixer bits: no noise, no tone
        ld de,image+AyToneA
        call channelOut
        ld (image+AyVolumeA),a
        ld ix,stateB
        ld bc,#1002
        ld de,image+AyToneB
        call channelOut
        ld (image+AyVolumeB),a
        ld ix,stateC
        ld bc,#2004
        ld de,image+AyToneC
        call channelOut
        ld (image+AyVolumeC),a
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

; nextPosition starts the next position (past the last the loop's: setup's bit 7, the loop point): CurrentPosition
; its number, the channels' rows its pattern's. Spoils AF, BC, DE, HL.
nextPosition
        ld hl,(positionAt)
        ld a,(hl)
        add a,a
        jr nc,positionSet
        ld a,(Module+headerLoop)
        ld l,a
        ld h,high Module
        ld de,headerPositions
        add hl,de
        ld a,(hl)
        add a,a
        ld de,Setup
        ex de,hl
        set 7,(hl)
        ex de,hl
positionSet
        ld de,-Module-headerPositions
        add hl,de
        ld (CurrentPosition),hl
        ld de,Module+headerPositions+1
        add hl,de
        ld (positionAt),hl
        ld c,a                  ;the pattern's place in its table: x6 in a byte, as the original
        add a,a
        add a,c
        ld hl,(Module+headerPatterns)
        ld de,Module
        add hl,de
        ld e,a
        ld d,0
        add hl,de
        ld de,stateA+chRow
        ld b,3
positionRows
        push bc
        ld a,(hl)
        inc hl
        ld (de),a
        inc de
        ld a,(hl)
        inc hl
        add a,high Module
        ld (de),a
        ex de,hl
        ld bc,channelSize-1
        add hl,bc
        ex de,hl
        pop bc
        djnz positionRows
        ret

; rowDue reads the channel's (IX) row when its skip's count runs out.
rowDue
        dec (ix+chSkipCount)
        ret p
; rowRead reads the channel's (IX) row: #00-#5F a note (the end), #60-#6F a sample, #70-#7F an ornament, #80 the sound
; off (the end), #81 no envelope (the sound on), #82-#8F the envelope's shape (1-14) and its period (the next word),
; #90 nothing more (the end), #91-#A0 the delay, #A1-#B0 the volume, #B1-#FF the rows to skip. At a note or the sound
; off the row's part put in, the sample from its start. Then the skip's count.
rowRead
        ld a,(ix+chSkip)
        ld (ix+chSkipCount),a
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
rowNext
        ld a,(hl)
        inc hl
        cp #60
        jp c,rowNote
        cp #70
        jr c,rowSample
        cp #80
        jr c,rowOrnament
        jr z,rowOff
        cp #90
        jr c,rowEnvelope
        jp z,rowDone
        cp #A1
        jr c,rowDelay
        cp #B1
        jr c,rowVolume
        sub #B1
        ld (ix+chSkip),a
        ld (ix+chSkipCount),a
        jr rowNext
rowDelay
        sub #91
        ld (delay),a
        jr rowNext
rowVolume
        sub #A1
        add a,a
        add a,a
        add a,a
        add a,a
        ld (ix+rwVolume),a
        jr rowNext
rowSample
        sub #60
        push hl
        call sampleSet
        pop hl
        jr rowNext
rowOrnament
        sub #70
        push hl
        ld hl,headerOrnaments
        call tableWord
        ld (ix+rwOrnament),l
        ld (ix+rwOrnament+1),h
        pop hl
        jr rowNext
rowEnvelope
        sub #81
        jr z,envelopeSet
        ld (image+AyEnvelopeShape),a
        ld a,(hl)
        inc hl
        ld (image+AyEnvelope),a
        ld a,(hl)
        inc hl
        ld (image+AyEnvelope+1),a
        ld a,#10
envelopeSet
        ld (ix+rwSound),a
        jr rowNext
rowNote
        ld (ix+rwNote),a
        ld a,(ix+rwSound)
        cp #10
        jr z,rowPut
        xor a
        ld (ix+rwSound),a
        jr rowPut
rowOff
        ld (ix+rwSound),soundOff
rowPut
        push hl
        push ix
        pop hl
        ld de,rwSample
        add hl,de
        ld d,h
        ld e,l
        ld bc,partSize
        add hl,bc
        ex de,hl
        ldir
        xor a
        ld (ix+plPlace),a
        pop hl
rowDone
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ret

; sampleSet sets the channel's (IX) rows' part's sample A: its rows, length and loop's place. Spoils AF, DE, HL.
sampleSet
        ld hl,headerSamples
        call tableWord
        ld a,(hl)
        ld (ix+rwLength),a
        inc hl
        ld a,(hl)
        ld (ix+rwLoop),a
        inc hl
        ld (ix+rwSample),l
        ld (ix+rwSample+1),h
        ret
; tableWord: HL the module's place of the offset A of the table at HL (the table's offset). Spoils AF, DE.
tableWord
        ld de,Module
        add hl,de
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,Module
        add hl,de
        ret

; channelOut: the channel's (IX) quark, its sound on: its sample's row at the place (the place on, at the length the
; loop's): the mixer's bits (b1's 7 no noise, 6 no tone; R6 b1's bits 0-4 with the noise), the volume (the volumes'
; table's, the envelope's bit), the tone (the note with the ornament's addition at the place, the sample's addition
; added or taken off, 16 bits); the sound off: the volume 0, the tone kept, no bits. In: B the channel's no noise
; bit, C its no tone bit, DE its tone in the image. Out: A the volume.
channelOut
        ld a,(ix+plSound)
        inc a
        ret z
        ld (toneAt),de
        ld a,(ix+plPlace)
        ld (place),a
        ld e,a
        inc a
        cp (ix+plLength)
        jr nz,placeNext
        ld a,(ix+plLoop)
placeNext
        ld (ix+plPlace),a
        ld a,e
        add a,a
        add a,e                 ;x3 in a byte, as the original
        ld e,a
        ld d,0
        ld l,(ix+plSample)
        ld h,(ix+plSample+1)
        add hl,de
        ld a,(hl)
        ld (rowB0),a
        inc hl
        ld a,(hl)
        ld (rowB1),a
        inc hl
        ld a,(hl)
        ld (rowB2),a
        ld a,(rowB1)
        rla
        ld a,b
        jr c,noiseOff
        ld a,(rowB1)
        and #1F
        ld (image+AyNoise),a
        xor a
noiseOff
        ld b,a
        ld a,(rowB1)
        and #40
        jr z,toneOn
        ld a,b
        or c
        ld b,a
toneOn
        ld hl,image+AyMixer
        ld a,(hl)
        or b
        ld (hl),a
rowB0 equ $+1
        ld a,0
        and #0F
        add a,(ix+plVolume)
        ld e,a
        ld d,0
        ld hl,VolumeTable
        add hl,de
        ld a,(hl)
        or (ix+plSound)
        ld (volume),a
        ld l,(ix+plOrnament)
        ld h,(ix+plOrnament+1)
place equ $+1
        ld e,0
        add hl,de
        ld a,(hl)
        add a,(ix+plNote)
        add a,a                 ;in a byte, as the original: past the periods the volumes' table
        ld l,a
        ld h,high NoteTable
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        ld a,(rowB0)
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld d,a
rowB2 equ $+1
        ld e,0
rowB1 equ $+1
        ld a,0
        and #20
        jr z,toneLess
        add hl,de
        jr toneSet
toneLess
        or a
        sbc hl,de
toneSet
        ex de,hl
toneAt equ $+1
        ld hl,0
        ld (hl),e
        inc hl
        ld (hl),d
volume equ $+1
        ld a,0
        ret

; Mute silences the AY: the mixer #FF, the volumes 0 (as the other players').
Mute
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

; The player's variables: the next position's place, the delay's count, the positions' count (the position bar's),
; the position played (CurrentPosition its number: the position bar's list at 0), IsTurboSound (none), setup
; (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the loop point); the state Init clears (the
; channels, the image of the AY's registers) and output's copy.
positionAt
        dw 0
delayCount
        db 0
PositionCount
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
state
stateA
        ds channelSize
stateB
        ds channelSize
stateC
        ds channelSize
image
        ds 14
stateSize       equ $-state
imageOut
        ds 14
