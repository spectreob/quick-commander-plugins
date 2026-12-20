; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker Pro's player for the STP plugin, written for QC from the format's description (VfNG/NEW's for Echo,
; with the decompiled player of KSA Software's compiled modules) and Sergey Bulba's Ay_Emul (Players.pas,
; STP_Get_Registers), and checked against the compiled modules' own player frame by frame (stp_test.go), whose work it
; keeps: the first rows 3 quarks on (the channels on a row of their own till then, the sound off), the next position
; when all three channels have reached their patterns' ends, a C0's period byte read too, the ornament going on with
; the sound off, the noise unmasked. Its channels' rows come in one quark (the original reads B's and C's in the two
; before and puts them in at A's: the same with a delay of 3 or more; with 1 or 2 it never reads them). The names are
; the ones the music view (../common/) wants: Init (the module at #C000), Play, Mute; setup's bit 7 set at the loop
; point.

; The module: the delay, the offsets of the positions, the patterns' table, the ornaments' and the samples' (from the
; module's start), the count of the tables' words (Init_Id; 0: the words are addresses already), maybe
; "KSA SOFTWARE COMPILATION OF " and the name (25). The positions: their count, the loop's, then 2 bytes each: the
; pattern's offset in its table (6 its number), the transposition. The patterns' table: 3 words a pattern, the
; channels' rows; the ornaments' and samples' tables: a word each. An ornament: its loop's place, its length, the notes'
; additions; a sample: its loop's place (bit 7: none), its length, 4 bytes a row (b0: bits 0-3 the volume, 4 no tone,
; 7 no noise; b1: bit 0 the envelope, 1-7 the noise; a tone's addition word).
Module          equ StpHeaderModule
headerPositions equ StpHeaderPositions
headerInitId    equ 9
HeaderName      equ 10              ;"KSA SOFTWARE COMPILATION OF " and the name, when the editor saved it
startQuarks     equ 3               ;the quarks before the first rows (the original's delay count at its start)

; A channel's state (IX): its row's place, the rows to skip and their count, the note (with the transposition), the
; volume taken off, the envelope's mask (#0F none, #1F on), the ornament (its notes, length, loop's place, place),
; the sample (its length byte's place: row k at +1+4k; its length and loop's place x4; P, 4 x the row: P+1 negative,
; the sound off), the tone's slide and its step a quark.
chRow           equ 0
chSkip          equ 2
chSkipCount     equ 3
chNote          equ 4
chVolume        equ 5
chEnvelopeMask  equ 6
chOrnament      equ 7
chOrnamentLength equ 9
chOrnamentLoop  equ 10
chOrnamentPlace equ 11
chSample        equ 12
chSampleLength  equ 14
chSampleLoop    equ 15
chSamplePlace   equ 16
chSlide         equ 17
chGlide         equ 19
channelSize     equ 21
soundOff        equ #FC             ;P of a channel off (the original's)

; Init starts the module at #C000: its tables' places (the words added to #C000 while Init_Id is not 0; Init_Id 0, KSA's
; init past: the words addresses at the module's place then, #C000 less it added), the state cleared, the channels on
; their own row (sample #61, ornament 0, no skip, volume 0, the sound off), the first rows startQuarks quarks on, the
; AY's registers written (R0-R12 0).
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,startQuarks
        ld (delayCount),a
        ld a,#FF
        ld (position),a
        ld (image+AyEnvelopeShape),a
        ld hl,0
        ld (CurrentPosition),hl
        ld hl,Module
        ld a,(hl)
        ld (delay),a
        inc hl
        ld bc,Module
        call offsetAt
        ld (positions),de
        call offsetAt
        ld (patterns),de
        call offsetAt
        ld (ornaments),de
        call offsetAt
        ld (samples),de
        ld a,(hl)               ;Init_Id
        ld bc,Module
        or a
        jr nz,baseSet           ;the words offsets
        ld hl,(patterns)        ;addresses (KSA's init past): the module's then, pattern 0's channel A's rows' word
        ld e,(hl)               ;less the header (the rows right past it, as Ay_Emul takes it)
        inc hl
        ld d,(hl)
        push de
        call ksaCheck           ;the editor's text: all of it (a byte 10 of "K" alone a position's)
        pop de
        ld hl,Module+HeaderName
        jr nz,baseHeader
        ld hl,Module+HeaderName+28+25
baseHeader
        or a
        sbc hl,de
        ld b,h
        ld c,l
baseSet
        ld (wordBase),bc
        ld hl,startRow
        ld (stateA+chRow),hl
        ld (stateB+chRow),hl
        ld (stateC+chRow),hl
        ld a,soundOff
        ld (stateA+chSamplePlace),a
        ld (stateB+chSamplePlace),a
        ld (stateC+chSamplePlace),a
        jp output
; offsetAt: DE the word at HL plus BC, HL past it.
offsetAt
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ex de,hl
        add hl,bc
        ex de,hl
        ret
; tableWord: HL the word A of the table at HL plus wordBase. Spoils AF, DE.
tableWord
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
wordBase equ $+1
        ld hl,0
        add hl,de
        ret
; The channels' row before the first position: sample #61 (a note before a channel's first sample: KSA's player takes
; its own bytes, Ay_Emul this one), ornament 0, no skip, volume 0, the sound off, the pattern's end.
startRow
        db #61,#70,#80,#F1,#D0,0

; Play plays a quark: at the delay's end each channel's row as its skip's count runs out (channel A's pattern's end:
; the next position when B's and C's ended too), then the channels' ornaments and samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
delay equ $+1
        ld (hl),0
        ld ix,stateA
        dec (ix+chSkipCount)
        jp p,rowB
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
        ld a,(hl)
        or a
        jr nz,rowA
        call nextPosition       ;Z: HL the new row
        jr nz,rowB
rowA
        call nextRow
rowB
        ld ix,stateB
        call rowDue
        ld ix,stateC
        call rowDue
playChannels
        xor a
        ld (mixer),a
        ld ix,stateA
        ld bc,(image+AyToneA)
        ld hl,mixerA
        call channelOut
        ld (image+AyToneA),bc
        ld (image+AyVolumeA),a
        ld ix,stateB
        ld bc,(image+AyToneB)
        ld hl,mixerB
        call channelOut
        ld (image+AyToneB),bc
        ld (image+AyVolumeB),a
        ld ix,stateC
        ld bc,(image+AyToneC)
        ld hl,mixerC
        call channelOut
        ld (image+AyToneC),bc
        ld (image+AyVolumeC),a
        ld a,(mixer)
        ld (image+AyMixer),a
        ld a,(image+AyEnvelopeShape) ;the period with a shape alone (KSA's: one envelope a quark, the last channel's;
        inc a                   ;a #C0 after a channel's shape in the same quark drops both)
        jr z,output
envelopePeriod equ $+1
        ld a,0
        ld (image+AyEnvelope),a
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

; rowDue reads the channel's (IX) row when its skip's count runs out and its pattern goes on.
rowDue
        dec (ix+chSkipCount)
        ret p
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
        ld a,(hl)
        or a
        ret z                   ;its pattern's end: the count goes on down
        jr nextRow

; nextPosition starts the next position (past the last the loop's: setup's bit 7, the loop point) if channels B's and
; C's patterns ended too (else NZ, nothing): CurrentPosition its number, its transposition, its pattern's rows; out:
; Z, HL channel A's row.
nextPosition
        ld hl,(stateB+chRow)
        or (hl)
        ret nz
        ld hl,(stateC+chRow)
        or (hl)
        ret nz
        ld hl,(positions)
        ld a,(position)
        inc a
        cp (hl)
        jr nz,positionSet
        inc hl
        ld a,(hl)               ;the loop's
        ld hl,Setup
        set 7,(hl)
positionSet
        ld (position),a
        ld l,a
        ld h,0
        ld (CurrentPosition),hl
        add hl,hl
        ld de,(positions)
        add hl,de
        inc hl
        inc hl
        ld c,(hl)               ;the pattern's offset in the table
        inc hl
        ld a,(hl)
        ld (transposition),a
        ld b,0
        ld hl,(patterns)
        add hl,bc
        ld b,3
        ld de,stateA+chRow
positionRows
        push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,(wordBase)
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        ld bc,channelSize-1
        add hl,bc
        ex de,hl
        pop hl
        pop bc
        djnz positionRows
        ld hl,(stateA+chRow)
        xor a
        ret

; nextRow reads the channel's (IX) row at HL: #01-#60 a note (the row's end), #61-#6F a sample, #70-#7F an ornament
; (no envelope, no glide), #80-#BF the rows to skip, #C0-#CF the envelope's shape and its period (the next byte; shape
; 0 none, and its period not written; the ornament none), #D0-#DF the sound off (the end), #E0-#EF nothing more (the end), #F0 the glide (the next
; byte), #F1-#FF the volume taken off. Then the skip's count.
nextRow
        ld a,(hl)
        inc hl
        cp #61
        jp c,rowNote
        cp #70
        jr c,rowSample
        cp #80
        jr c,rowOrnament
        cp #C0
        jr c,rowSkip
        cp #D0
        jr c,rowEnvelope
        cp #E0
        jp c,rowOff
        cp #F0
        jp c,rowDone
        jr z,rowGlide
        sub #F1
        ld (ix+chVolume),a
        jr nextRow
rowSkip
        sub #80
        ld (ix+chSkip),a
        jr nextRow
rowGlide
        ld a,(hl)
        inc hl
        ld (ix+chGlide),a
        rla
        sbc a,a
        ld (ix+chGlide+1),a
        jr nextRow
rowSample
        push hl
        sub #61
        ld hl,(samples)
        call tableWord
        ld a,(hl)               ;the loop's place, the length: x4
        add a,a
        add a,a
        ld (ix+chSampleLoop),a
        inc hl
        ld a,(hl)
        add a,a
        add a,a
        ld (ix+chSampleLength),a
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        pop hl
        jr nextRow
rowOrnament
        push hl
        sub #70
        ld hl,(ornaments)
        call tableWord
        ld a,(hl)
        ld (ix+chOrnamentLoop),a
        inc hl
        ld a,(hl)
        ld (ix+chOrnamentLength),a
        inc hl
        ld a,#0F
        jr ornamentSet
rowEnvelope
        sub #C0
        ld (image+AyEnvelopeShape),a
        jr nz,envelopeShape
        dec a                   ;0: none written, nor its period (R11 goes to the AY with a shape alone)
        ld (image+AyEnvelopeShape),a
        inc hl
        jr envelopeSet
envelopeShape
        ld a,(hl)
        inc hl
        ld (envelopePeriod),a   ;R11 at the quark's end with the shape
envelopeSet
        push hl
        xor a
        ld (ix+chOrnamentLoop),a
        inc a
        ld (ix+chOrnamentLength),a
        ld hl,noOrnament
        ld a,#1F
ornamentSet
        ld (ix+chEnvelopeMask),a
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
        xor a
        ld (ix+chGlide),a
        ld (ix+chGlide+1),a
        pop hl
        jp nextRow
rowNote
        dec a
transposition equ $+1
        add a,0
        ld (ix+chNote),a
        xor a
        ld (ix+chOrnamentPlace),a
        ld (ix+chSamplePlace),a
        ld (ix+chSlide),a
        ld (ix+chSlide+1),a
        jr rowDone
rowOff
        ld (ix+chSamplePlace),soundOff
rowDone
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld a,(ix+chSkip)
        ld (ix+chSkipCount),a
        ret
noOrnament
        db 0

; channelOut: the channel's (IX) quark: its ornament's step (the sound off too), then its sample's row: the volume
; (less the channel's, bit 4 the envelope, as the mask lets), the mixer's bits (b0's bits 4-7 rotated to the
; channel's place: its tone's, its noise's 3 on; the sound off: no tone, no noise), the noise (R6: b1's bits 1-7 if
; b0's bit 7 is 0), the tone (the note's with the ornament's addition, the slide stepped and the sample's addition: 12
; bits). In: BC the tone so far (kept with the sound off), HL the channel's mixer figures (mixerA). Out: A the volume,
; BC the tone.
channelOut
        ld (figures),hl
        push bc
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld e,(ix+chOrnamentPlace)
        ld d,0
        add hl,de
        ld a,e
        inc a
        cp (ix+chOrnamentLength)
        jr nz,ornamentNext
        ld a,(ix+chOrnamentLoop)
ornamentNext
        ld (ix+chOrnamentPlace),a
        ld a,(ix+chNote)
        add a,(hl)
        and #7F                 ;the original's index: x2 in a byte
        cp 96
        ld h,high NoteTable
        jr c,noteIn
        sub 96                  ;past the table: the module's words (the original's table right before it)
        ld h,high Module
noteIn
        add a,a
        ld l,a
        ld e,(hl)
        inc l
        ld d,(hl)               ;DE the note's tone
        ld a,(ix+chSamplePlace)
        inc a
        jp m,channelOff
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld c,a
        ld b,0
        add hl,bc               ;the row: P+1 past the length's byte
        add a,3
        cp (ix+chSampleLength)
        jr nz,sampleNext
        ld a,(ix+chSampleLoop)
sampleNext
        ld (ix+chSamplePlace),a
        ld a,(hl)
        ld (rowB0),a
        inc hl
        ld a,(hl)
        ld (rowB1),a
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        ex de,hl
        add hl,bc               ;the note's tone and the sample's addition
        ex de,hl
        ld l,(ix+chSlide)
        ld h,(ix+chSlide+1)
        ld c,(ix+chGlide)
        ld b,(ix+chGlide+1)
        add hl,bc
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        add hl,de
        ld a,h
        and #0F
        ld h,a
        pop bc
        push hl                 ;the tone
rowB0 equ $+1
        ld a,0
        and #0F
        sub (ix+chVolume)
        jr nc,volumeOn
        xor a
volumeOn
        ld e,a
rowB1 equ $+1
        ld a,0
        srl a
        ld d,a                  ;the noise
        ld a,e
        jr nc,volumeMask
        or #10
volumeMask
        and (ix+chEnvelopeMask)
        ld e,a
        ld hl,(figures)
        ld b,(hl)
        inc hl
        ld a,(rowB0)
mixerRotate
        rrca
        djnz mixerRotate
        and (hl)
        inc hl
        ld c,a
        and (hl)
        jr nz,noiseOff
        ld a,d
        ld (image+AyNoise),a
noiseOff
        ld a,(mixer)
        or c
        ld (mixer),a
        pop bc
        ld a,e
        ret
channelOff
        ld hl,(figures)
        inc hl
        inc hl
        inc hl
        ld a,(mixer)
        or (hl)
        ld (mixer),a
        pop bc
        xor a
        ret
; The channels' mixer figures: b0's right rotations to the channel's place, the mask of its bits there, the noise's
; bit (b0's 7) there, the bits with the sound off (no tone, no noise).
mixerA
        db 4,#0F,#08,#09
mixerB
        db 3,#1E,#10,#12
mixerC
        db 2,#3C,#20,#24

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

; The player's variables: the tables' places, the delay's count, the position played (CurrentPosition its number: the
; position bar's list at 0; position #FF before the first), IsTurboSound (none), setup (view.asm's: bit 0 no looping,
; bits 2-3 the channels' order; bit 7 the loop point); the state Init clears (the channels, the image of the AY's
; registers) and output's copy.
positions
        dw 0
patterns
        dw 0
ornaments
        dw 0
samples
        dw 0
delayCount
        db 0
position
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
figures
        dw 0
mixer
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
