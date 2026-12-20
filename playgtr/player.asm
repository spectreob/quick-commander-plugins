; SPDX-License-Identifier: MIT (see LICENSE)
;
; Global Tracker's player for the GTR plugin, written for QC from the format's description (Doctor Max's in his
; player's source of 1998) and Sergey Bulba's Ay_Emul (Players.pas, GTR_Get_Registers), and checked against Global
; Tracker's own players, 1.0's and 1.1's, frame by frame (gtr_test.go), whose work it keeps: the first rows 3 quarks
; on, the next position at channel A's pattern's end, the envelope's shape 0 not written (nor its period then), the
; tone and the noise unmasked; a 1.1 module (its version byte not #10) as 1.1's player plays it: an ornament turns the
; channel's envelope off, the sound off ends the row. Its channels' rows come in one quark (the originals read A's and
; B's in the two before and put them in at C's: the same with a delay of 3 or more; with 1 or 2 they never read A's).
; The names are the ones the music view (../common/) wants: Init (the module at #C000), Play, Mute; setup's bit 7 set
; at the loop point.

; The module: the delay, "GTR", the version (#10: 1.0), the address it was saved for (the tables' words are addresses
; there), the name (32), the tables' words: 15 samples, 16 ornaments, 32 patterns (3 words each, the channels' rows);
; the positions' count, the loop's, the positions (a byte each: the pattern's place in its table, 6 its number). An
; ornament: its loop's place, its length, the notes' additions; a sample: its loop's place, its length (bytes), 4
; bytes a row: the volume, the flags (bits 0-4 the noise, 5 no tone, 6 no noise, 7 the envelope), a tone's addition
; word.
Module          equ #C000
headerId        equ 1
headerVersion   equ 4
headerAddress   equ 5
HeaderName      equ 7
headerSamples   equ 39
headerOrnaments equ 69
headerPatterns  equ 101
headerPositionCount equ 293
headerPositions equ 295
version10       equ #10
startQuarks     equ 3               ;the quarks before the first rows (the originals' delay count at their start)

; A channel's state (IX): its row's place, the rows to skip, the note, the volume taken off, the envelope's bit (#10
; on), the ornament (its additions, length, loop's place, place), the sample (its rows, length, loop's place, place:
; soundOff, the sound off).
chRow           equ 0
chSkip          equ 2
chNote          equ 3
chVolume        equ 4
chEnvelope      equ 5
chOrnament      equ 6
chOrnamentLength equ 8
chOrnamentLoop  equ 9
chOrnamentPlace equ 10
chSample        equ 11
chSampleLength  equ 13
chSampleLoop    equ 14
chSamplePlace   equ 15
channelSize     equ 16
soundOff        equ #FF

; Init starts the module at #C000: the state cleared, the channels with no sample, no ornament, the sound off, A at
; a pattern's end, the first rows startQuarks quarks on, the AY's registers written (R0-R12 0).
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
        ld a,(Module)
        ld (delay),a
        ld a,(Module+headerVersion)
        sub version10
        ld (newer),a
        ld de,(Module+headerAddress)
        ld hl,Module
        or a
        sbc hl,de
        ld (displacement),hl
        ld ix,stateA
        ld b,3
channelInit
        ld hl,emptyPattern
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld hl,silence
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
        ld (ix+chSampleLength),4
        ld (ix+chOrnamentLength),1
        ld (ix+chSamplePlace),soundOff
        ld de,channelSize
        add ix,de
        djnz channelInit
        jp output
; The channels' start: a pattern's end, a sample and an ornament of zeroes.
emptyPattern
        db #FF
silence
        db 0,0,0,0

; Play plays a quark: at the delay's end each channel's row as its skip runs out (channel A's pattern's end: the next
; position first), then the channels' ornaments and samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
delay equ $+1
        ld (hl),0
        ld ix,stateA
        call rowDue
        jr nz,rowB
        inc a                   ;#FF: the pattern's end
        jr nz,rowA
        call nextPosition
rowA
        call nextRow
rowB
        ld ix,stateB
        call rowDue
        call z,nextRow
        ld ix,stateC
        call rowDue
        call z,nextRow
playChannels
        xor a
        ld (image+AyMixer),a
        ld (image+AyNoise),a
        ld ix,stateA
        ld hl,image+AyToneA
        ld de,image+AyVolumeA
        ld a,%001001            ;channel A's mixer bits: no tone, no noise
channelLoop
        ld (channelBits),a
        push hl
        push de
        call channelOut
        pop de
        ld (de),a
        inc de
        pop hl
        jr c,toneKept
        ld (hl),c
        inc hl
        ld (hl),b
        dec hl
toneKept
        inc hl
        inc hl
        ld bc,channelSize
        add ix,bc
        ld a,(channelBits)
        add a,a
        cp %001001<<3
        jr c,channelLoop
        ld a,(image+AyEnvelopeShape)
        inc a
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

; rowDue: Z when the channel's (IX) row is due (its skip run out), HL its place, A its first byte.
rowDue
        dec (ix+chSkip)
        jp m,rowRead
        or 1
        ret
rowRead
        ld (ix+chSkip),0
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
        ld a,(hl)
        cp a
        ret

; nextPosition starts the next position (past the last the loop's: setup's bit 7, the loop point): CurrentPosition
; its number, its pattern's rows. Out: HL channel A's row.
nextPosition
        ld a,(position)
        inc a
        ld hl,Module+headerPositionCount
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
        ld de,Module+headerPositions
        add hl,de
        ld l,(hl)               ;the pattern's place in the table
        ld h,0
        ld de,Module+headerPatterns
        add hl,de
        ld de,stateA+chRow
        ld b,3
positionRows
        push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,(displacement)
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
        ret

; nextRow reads the channel's (IX) row at HL: #00-#5F a note (the row's end), #60-#6F a sample, #70-#7F an ornament
; (1.1: no envelope), #80-#BF the rows to skip, #C0-#CF the envelope's shape and its period (the next byte), #D0-#DF
; nothing more (the end), #E0 the sound off (1.1: the end), #E1-#FF the volume taken off (15 less the low 4 bits).
nextRow
        ld a,(hl)
        inc hl
        cp #60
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
        jp c,rowDone
        jr z,rowOff
        cpl
        and #0F
        ld (ix+chVolume),a
        jr nextRow
rowOff
        ld (ix+chSamplePlace),soundOff
        ld a,(newer)
        or a
        jr nz,rowDone
        jr nextRow
rowSkip
        sub #80
        ld (ix+chSkip),a
        jr nextRow
rowEnvelope
        sub #C0
        jr nz,envelopeShape
        dec a                   ;0: none written (the originals')
envelopeShape
        ld (image+AyEnvelopeShape),a
        ld a,(hl)
        inc hl
        ld (envelopePeriod),a
        ld (ix+chEnvelope),#10
        jr nextRow
rowSample
        push hl
        sub #60
        ld hl,Module+headerSamples
        call tableWord
        ld a,(hl)
        ld (ix+chSampleLoop),a
        inc hl
        ld a,(hl)
        ld (ix+chSampleLength),a
        inc hl
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        pop hl
        jr nextRow
rowOrnament
        push hl
        sub #70
        ld hl,Module+headerOrnaments
        call tableWord
        ld a,(hl)
        ld (ix+chOrnamentLoop),a
        inc hl
        ld a,(hl)
        ld (ix+chOrnamentLength),a
        inc hl
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
        ld (ix+chOrnamentPlace),0
        ld a,(newer)
        or a
        jr z,ornamentSet
        ld (ix+chEnvelope),0
ornamentSet
        pop hl
        jp nextRow
rowNote
        ld (ix+chNote),a
        xor a
        ld (ix+chOrnamentPlace),a
        ld (ix+chSamplePlace),a
rowDone
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ret

; tableWord: HL the word A of the module's table at HL, its place in the plugin's memory. Spoils AF, DE.
tableWord
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,(displacement)
        add hl,de
        ret

; channelOut: the channel's (IX) quark: the sound off, no tone, no noise (channelBits to the mixer), the tone kept;
; else its ornament's step and its sample's row: the note's period with the ornament's addition (its index's low 7
; bits) and the sample's (16 bits), the noise's bits ORed in R6, the mixer's bits (the flags' 5 and 6 to
; channelBits' places), the volume less the channel's (at least 0; bit 4 the channel's envelope's bit with the flags'
; 7). Out: A the volume; CF the tone kept, else BC the tone.
channelOut
        ld a,(ix+chSamplePlace)
        cp soundOff
        jr nz,channelOn
        ld a,(channelBits)
        call mixerAdd
        xor a
        scf
        ret
channelOn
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
        and #7F                 ;the originals' index: x2 in a byte
        cp 96
        jr c,noteIn
        ld a,95                 ;(the originals' past their table: their own bytes)
noteIn
        add a,a
        ld l,a
        ld h,high NoteTable
        ld c,(hl)
        inc l
        ld b,(hl)               ;BC the note's period
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld e,(ix+chSamplePlace)
        add hl,de
        ld a,e
        add a,4
        cp (ix+chSampleLength)
        jr nz,sampleNext
        ld a,(ix+chSampleLoop)
sampleNext
        ld (ix+chSamplePlace),a
        ld e,(hl)               ;the volume
        inc hl
        ld d,(hl)               ;the flags
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,bc
        push hl                 ;the tone
        ld a,(image+AyNoise)
        or d
        ld (image+AyNoise),a
        ld a,(channelBits)
        ld c,a
        xor a
        bit 5,d
        jr z,toneOn
        ld a,c
        and %000111
toneOn
        bit 6,d
        jr z,noiseOn
        ld b,a
        ld a,c
        and %111000
        or b
noiseOn
        call mixerAdd
        ld a,e
        sub (ix+chVolume)
        jr nc,volumeOn
        xor a
volumeOn
        bit 7,d
        jr z,volumeSet
        or (ix+chEnvelope)
volumeSet
        pop bc
        or a
        ret
; mixerAdd: A's bits set in the image's mixer. Spoils HL.
mixerAdd
        ld hl,image+AyMixer
        or (hl)
        ld (hl),a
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

; The player's variables: the module's place less the address it was saved for, the version (0: 1.0), the delay's
; count, the position played (CurrentPosition its number: the position bar's list at 0; position #FF before the
; first), IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the loop
; point), channelOut's channel (its mixer bits); the state Init clears (the channels, the image of the AY's registers)
; and output's copy.
displacement
        dw 0
newer
        db 0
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
channelBits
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
