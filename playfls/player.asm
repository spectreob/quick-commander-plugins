; SPDX-License-Identifier: MIT (see LICENSE)
;
; Flash Tracker's player for the FLS plugin, written for QC from the format's description in Sergey Bulba's Ay_Emul
; (Players.pas, FLS_Get_Registers: "use freely, reference the author") and checked against Wild Commander's FLS
; player frame by frame (fls_test.go). The names are the ones the music view (../common/) wants: Init (the module at
; #C000, its pointers moved there: fls.asm's Start), Play (a quark: the rows due, the channels' samples and ornaments,
; the AY's registers in the image, then written through OutputChip: ../common/output.asm, the channels in setup's
; order), Mute; setup's bit 7 set at the loop point.

; The module: the pointers to the positions, the ornaments' table and the samples' table, then the patterns' table
; (from pattern 1: its channels' rows A, B, C); the ornaments' table a pointer each (32 notes), the samples' table 4
; bytes each (the loop's row from 1, 0 none; the loop's rows; a pointer to the 32 rows of 3 bytes: the volume and the
; tone's shift's high 4 bits, the masks (7 no noise, 6 no tone, 5 the shift up) and the noise, the shift's low byte);
; the positions the delay, then the patterns' numbers, a 0 their end.
Module          equ #C000
HeaderPositions equ 0
HeaderOrnaments equ 2
HeaderSamples   equ 4
HeaderPatterns  equ 6
sampleRows      equ 32

; A channel's state (IX): the row's place, the ornament's notes, the sample's rows, its loop's row (from 1, 0: none),
; the loop's rows, the sample's row, the rows to skip after a row and their count, the note, the sample's quarks'
; count (#FF: silent), the flags.
chAddress       equ 0
chOrnament      equ 2
chSample        equ 4
chLoop          equ 6
chLength        equ 7
chPos           equ 8
chSkip          equ 9
chSkipCount     equ 10
chNote          equ 11
chTick          equ 12
chFlags         equ 13          ;bit 0 the envelope, 1 the ornament
channelSize     equ 14
flagEnvelope    equ 1<<0
flagOrnament    equ 1<<1

; Init starts the module at #C000: the delay, the positions' count, the state cleared (the channels silent, their
; samples' rows the module's start, as Ay_Emul's 0), the first position's patterns, the delay's count 1 (the first
; Play reads the rows), CurrentPosition the first, the AY's registers 0 written (R13 not).
Init
        ld hl,(Module+HeaderPositions)
        ld a,(hl)
        ld (delay),a
        ld b,0
positionsCount
        inc hl
        inc b
        ld a,(hl)
        or a
        jr nz,positionsCount
        dec b
        ld a,b
        ld (PositionCount),a
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),b
        ldir
        ld a,#FF
        ld (stateA+chTick),a
        ld (stateB+chTick),a
        ld (stateC+chTick),a
        ld (image+AyEnvelopeShape),a
        ld hl,Module
        ld (stateA+chSample),hl
        ld (stateB+chSample),hl
        ld (stateC+chSample),hl
        ld a,1
        ld (delayCount),a
        ld hl,(Module+HeaderPositions)
        inc hl
        ld a,(hl)
        call patternsSet
        jp output

; patternsSet: pattern A's channels' rows (its pointers in the patterns' table, from 1) to the channels. Spoils AF,
; BC, DE, HL.
patternsSet
        dec a
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,Module+HeaderPatterns
        add hl,de
        ld de,stateA+chAddress
        ldi
        ldi
        ld de,stateB+chAddress
        ldi
        ldi
        ld de,stateC+chAddress
        ldi
        ldi
        ret

; nextPosition: the next position's patterns (past the last the first again: setup's bit 7, the loop point);
; CurrentPosition the position (the music view's position bar).
nextPosition
        ld a,(CurrentPosition)
        inc a
        ld e,a
        ld d,0
        ld hl,(Module+HeaderPositions)
        inc hl
        add hl,de
        ld a,(hl)
        or a
        jr nz,positionTaken
        ld e,a                  ;past the last: the first
        ld hl,Setup
        set 7,(hl)
        ld hl,(Module+HeaderPositions)
        inc hl
        ld a,(hl)
positionTaken
        ld (CurrentPosition),de
        jr patternsSet

; Play plays a quark: at the delay's end each channel's next row as its rows to skip count (channel A's pattern's end:
; the next position), then the channels' samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
delay equ $+1
        ld (hl),0
        ld ix,stateA
        dec (ix+chSkipCount)
        jp p,rowsB
        ld l,(ix+chAddress)
        ld h,(ix+chAddress+1)
        ld a,(hl)
        inc a
        call z,nextPosition     ;its end (#FF)
        call nextRow
rowsB
        ld ix,stateB
        dec (ix+chSkipCount)
        call m,nextRow
        ld ix,stateC
        dec (ix+chSkipCount)
        call m,nextRow
playChannels
        xor a
        ld (mixer),a
        ld ix,stateA
        ld hl,image+AyVolumeA
        ld de,image+AyToneA
        call channelOut
        ld ix,stateB
        ld hl,image+AyVolumeB
        ld de,image+AyToneB
        call channelOut
        ld ix,stateC
        ld hl,image+AyVolumeC
        ld de,image+AyToneC
        call channelOut
        ld a,(mixer)
        ld (image+AyMixer),a
; output writes the image to the AY through a copy (OutputChip swaps the channels in place: the image's tones of the
; silent channels are kept for the next quarks), R13 once a shape is set (bit 7 set after: not written again).
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld hl,image+AyEnvelopeShape
        ld (hl),#FF
        ld ix,imageOut
        jp OutputChip

; nextRow reads the channel's (IX) rows up to a note's: #00-#5F a note (its sample from its first row), #60-#6F the
; sample, #70 no ornament nor envelope, #71-#7F the ornament (no envelope), #80 silent, #81 none, #82-#8E the
; envelope's shape and its period's low byte (no ornament), the rest the rows to skip (the byte less #A1). Then the
; skip's count from them.
nextRow
        ld l,(ix+chAddress)
        ld h,(ix+chAddress+1)
rowByte
        ld a,(hl)
        inc hl
        cp #60
        jr c,rowNote
        cp #70
        jr c,rowSample
        jr z,rowPlain
        cp #80
        jr c,rowOrnament
        jr z,rowSilent
        cp #81
        jr z,rowEnd
        cp #8F
        jr c,rowEnvelope
        sub #A1
        ld (ix+chSkip),a
        jr rowByte
rowNote
        ld (ix+chNote),a
        ld (ix+chPos),0
        ld (ix+chTick),sampleRows
        jr rowEnd
rowSilent
        ld (ix+chTick),#FF
rowEnd
        ld (ix+chAddress),l
        ld (ix+chAddress+1),h
        ld a,(ix+chSkip)
        ld (ix+chSkipCount),a
        ret
rowPlain
        xor a
        jr rowFlags
rowSample
        push hl
        sub #60
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,(Module+HeaderSamples)
        add hl,de
        ld a,(hl)
        ld (ix+chLoop),a
        inc hl
        ld a,(hl)
        ld (ix+chLength),a
        inc hl
        ld a,(hl)
        ld (ix+chSample),a
        inc hl
        ld a,(hl)
        ld (ix+chSample+1),a
        pop hl
        jr rowByte
rowOrnament
        push hl
        sub #71
        add a,a
        ld e,a
        ld d,0
        ld hl,(Module+HeaderOrnaments)
        add hl,de
        ld a,(hl)
        ld (ix+chOrnament),a
        inc hl
        ld a,(hl)
        ld (ix+chOrnament+1),a
        pop hl
        ld a,flagOrnament
rowFlags
        ld (ix+chFlags),a
        jr rowByte
rowEnvelope
        sub #80
        ld (image+AyEnvelopeShape),a
        ld a,(hl)
        inc hl
        ld (image+AyEnvelope),a
        ld a,flagEnvelope
        jr rowFlags

; channelOut: the channel's (IX) sample's row to the image: its volume to HL (0: silent), its tone to DE (silent: the
; last one kept), the noise; its tone's and noise's off bits to mixer, shifted for the next channel. The sample's
; quarks counted: at their end the loop (its row, its rows), none: silent.
channelOut
        ld a,(ix+chTick)
        or a
        jp m,channelSilent
        dec (ix+chTick)
        jr nz,channelRow
        ld a,(ix+chLoop)
        or a
        jr nz,channelLoop
        dec (ix+chTick)         ;#FF: silent from now
channelSilent
        ld (hl),0
        jp mixerShift
channelLoop
        dec a
        ld (ix+chPos),a
        ld a,(ix+chLength)
        ld (ix+chTick),a
channelRow
        push de
        ld a,(ix+chPos)
        ld c,a
        add a,a
        add a,c
        ld c,a
        ld b,0
        push hl
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        add hl,bc
        ld b,(hl)               ;the volume, the shift's high bits
        inc hl
        ld c,(hl)               ;the masks, the noise
        inc hl
        ld e,(hl)               ;the shift's low byte
        pop hl
        ld a,b
        and #0F
        bit 0,(ix+chFlags)
        jr z,volumeTaken
        or #10                  ;the envelope
volumeTaken
        ld (hl),a
        ld hl,mixer
        bit 7,c
        jr nz,noiseOff
        ld a,c                  ;the masks' byte whole (bit 7 0 here) as WC's player writes it (Ay_Emul's its 5 bits:
        ld (image+AyNoise),a    ;the AY hears 5)
        jr noiseTaken
noiseOff
        set 6,(hl)
noiseTaken
        bit 6,c
        jr z,toneTaken
        set 3,(hl)
toneTaken
        xor a
        bit 1,(ix+chFlags)
        jr z,ornamentTaken
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld a,(ix+chPos)
        add a,l
        ld l,a
        adc a,h
        sub l
        ld h,a
        ld a,(hl)
ornamentTaken
        add a,(ix+chNote)
        cp #60
        jr c,noteTaken
        ld a,#5F
noteTaken
        add a,a
        ld l,a
        ld h,high NoteTable
        assert low NoteTable == 0
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld d,a                  ;DE the shift
        bit 5,c
        jr nz,shiftUp
        or a
        sbc hl,de
        jr shifted
shiftUp
        add hl,de
shifted
        ex de,hl                ;(16 bits, as WC's player writes it; Ay_Emul's its 12: the AY hears 12)
        pop hl                  ;the tone's place
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,(ix+chPos)
        inc a
        and sampleRows-1
        ld (ix+chPos),a
mixerShift
        ld hl,mixer
        srl (hl)
        ret

; Mute silences the AY: the mixer #FF, the volumes 0 (as PTSPlay's, ../playpt3/player.asm).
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

; The player's variables: the delay's count, the positions' count (PositionCount: the position bar's), CurrentPosition
; the position played (its number: the position bar's list at 0), IsTurboSound (none), setup (view.asm's: bit 0 no
; looping, bits 2-3 the channels' order; bit 7 the loop point), the mixer's bits as the channels go; the state Init
; clears (the channels', CurrentPosition, the image of the AY's registers) and output's copy.
delayCount
        db 1
PositionCount
        db 0
IsTurboSound
        db 0
Setup
        db 0
mixer
        db 0
state
stateA
        ds channelSize
stateB
        ds channelSize
stateC
        ds channelSize
CurrentPosition
        dw 0
image
        ds 14
stateSize       equ $-state
imageOut
        ds 14
