; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker's player for the STC plugin: Ivan Tatarinov's playstc.inc (2021, Unlicense: the public domain; ZX-Uno's
; SDK, sdk/include; reverse-engineered from the player of Bzyk/Pentagram's binary given by Yerzmyey, 2016), its bytes'
; work in QC's project style with the names the music view (../common/) wants: Init (the module at #C000), Play (a
; quark: the next row's notes, the channels' samples and ornaments, the AY's registers in the image, then written
; through OutputChip: ../common/output.asm, the channels in setup's order), Mute; setup's bit 7 set at the loop point
; (the positions past the last: the first again). The note table is Sound Tracker's own (3832>>octave...: the compiled
; modules' "SONG BY ST COMPILE" player's, byte for byte), as is the order of the work, so the AY's registers are the
; original player's frame by frame (stc_test.go).

; The module (Sound Tracker's): the header (the delay, the positions', ornaments' and patterns' offsets, the name of 18,
; the size), the samples (their numbers, 32 rows of 3 bytes, the repeat's place and length), the positions (their
; count less 1, then a pattern's number and the transposition each), the ornaments (their numbers, 32 notes), the
; patterns (their numbers, the channels' offsets).
Module          equ StcHeaderModule
headerDelay     equ 0
headerPositions equ StcHeaderPositions
headerOrnaments equ StcHeaderOrnaments
headerPatterns  equ StcHeaderPatterns
HeaderName      equ 7
headerSamples   equ StcHeaderSamples
sampleSize      equ 99
sampleRepeat    equ 97
ornamentSize    equ StcHeaderOrnamentSize
patternSize     equ StcHeaderPatternSize
sampleRows      equ 32

; A channel's state (IX at its chSamplePos: chSampleFlag and chNoteDelay before it): the envelope's flag (0 an
; ornament, 1 an envelope, 2 its shape written), the rows' delay, the sample's row, the note, the delay's count, the
; sample's rows, the ornament's notes, the repeat's count (#FF: the channel off).
chSampleFlag    equ -2
chNoteDelay     equ -1
chSamplePos     equ 0
chNote          equ 1
chDelayCount    equ 2
chSampleData    equ 3
chOrnamentData  equ 5
chRepeat        equ 7
channelSize     equ 10

; Init starts the module at #C000: its parts' places, the state cleared, the channels off on ornament 0, the delay's
; count at its end (the first Play reads the first rows), CurrentPosition the first, the AY's registers 0 written.
Init
        ld hl,Module
        ld a,(hl)
        ld (delay),a
        inc hl
        call readOffset         ;the positions
        ld a,(de)
        inc de
        inc a
        ld (PositionCount),a
        ld (positions),de
        call readOffset         ;the ornaments
        ld (ornaments),de
        push de
        call readOffset         ;the patterns
        ld (patterns),de
        ld hl,Module+headerSamples
        ld (samples),hl
        ld hl,emptyChannel
        ld (channelA),hl
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),b
        ldir
        pop hl
        ld bc,ornamentSize
        xor a
        call findItem           ;ornament 0
        dec a
        ld (stateA+chRepeat),a
        ld (stateB+chRepeat),a
        ld (stateC+chRepeat),a
        ld a,1
        ld (delayCount),a
        inc hl
        ld (stateA+chOrnamentData),hl
        ld (stateB+chOrnamentData),hl
        ld (stateC+chOrnamentData),hl
        ld hl,0
        ld (CurrentPosition),hl
        jp output
; findItem: HL the item numbered A in a list of BC-byte items from HL (their numbers first). Spoils nothing else.
findItem
        cp (hl)
        ret z
        add hl,bc
        jp findItem
; readOffset: DE = the module's place of the offset at HL (#C000 on), HL past it.
readOffset
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ex de,hl
        ld bc,Module
        add hl,bc
        ex de,hl
        ret

; readSample: the sample's row A (0..31) of the sample's rows at IX: B #02 no tone, C #10 no noise, H the noise, L the
; volume, DE the tone's shift (12 bits) and #1000 to add it. Spoils AF, IX.
readSample
        ld d,0
        ld e,a
        add a,a
        add a,e
        ld e,a
        add ix,de
        ld a,(ix+1)
        bit 7,a                 ;the noise's mask
        ld c,#10
        jp nz,sampleNoNoise
        ld c,d
sampleNoNoise
        bit 6,a                 ;the tone's mask
        ld b,#02
        jp nz,sampleNoTone
        ld b,d
sampleNoTone
        and %00011111           ;the noise
        ld h,a
        ld e,(ix+2)             ;the shift's low byte
        ld a,(ix+0)
        push af
        and %11110000
        rrca
        rrca
        rrca
        rrca
        ld d,a                  ;its high bits
        pop af
        and %00001111
        ld l,a                  ;the volume
        bit 5,(ix+1)            ;the shift's direction: 1 up
        ret z
        set 4,d
        ret

; nextPattern: the next position's pattern (past the last the first again: setup's bit 7, the loop point), its
; transposition, its channels' places; CurrentPosition the position (the music view's position bar).
nextPattern
        ld a,(position)
        ld c,a
        ld hl,PositionCount
        cp (hl)
        jp c,patternPosition
        xor a                   ;past the last: the first
        ld c,a
        ld hl,Setup
        set 7,(hl)
patternPosition
        ld l,c
        ld h,0
        ld (CurrentPosition),hl
        inc a
        ld (position),a
        add hl,hl
        ld de,(positions)
        add hl,de
        ld c,(hl)               ;the pattern's number
        inc hl
        ld a,(hl)
        ld (transposition),a
        ld a,c
        ld hl,(patterns)
        ld bc,patternSize
        call findItem
        inc hl
        call readOffset
        ld (channelA),de
        call readOffset
        ld (channelB),de
        call readOffset
        ld (channelC),de
        ret

; nextTick counts the channel's (IX) rows' delay down. Out: S (M) when it went round (the next row's time).
nextTick
        dec (ix+chDelayCount)
        ret p
        ld a,(ix+chNoteDelay)
        ld (ix+chDelayCount),a
        ret

; Play plays a quark: at the song's delay's end each channel's next row as its delay counts (channel A's pattern's end:
; the next pattern), then the channels' samples to the AY.
Play
        ld a,(delayCount)
        dec a
        ld (delayCount),a
        jp nz,playChannels
delay equ $+1
        ld a,0
        ld (delayCount),a
        ld ix,stateA
        call nextTick
        jp p,nextB
        ld hl,(channelA)
        ld a,(hl)
        inc a
        call z,nextPattern      ;its end (#FF)
        ld hl,(channelA)
        call nextRow
        ld (channelA),hl
nextB
        ld ix,stateB
        call nextTick
        jp p,nextC
        ld hl,(channelB)
        call nextRow
        ld (channelB),hl
nextC
        ld ix,stateC
        call nextTick
        jp p,playChannels
        ld hl,(channelC)
        call nextRow
        ld (channelC),hl
        jp playChannels

; nextRow takes the channel's (IX) row at HL: #00-#5F a note (the row's end), #60-#6F a sample, #70-#7F an ornament,
; #80 the channel off (the end), #81 no note (the end), #82 no envelope nor ornament, #83-#8E an envelope's shape and
; its period's low byte (no ornament), #A2-#FE the rows' delay (1..93). Out: HL past the row.
nextRow
        ld a,(hl)
        cp #60
        jp c,rowNote
        cp #70
        jp c,rowSample
        cp #80
        jp c,rowOrnament
        jp z,rowOff
        cp #81
        jp z,rowEmpty
        cp #82
        jp z,rowPlain
        cp #8F
        jp c,rowEnvelope
        sub #A1
        ld (ix+chDelayCount),a
        ld (ix+chNoteDelay),a
        inc hl
        jp nextRow
rowNote
        ld (ix+chNote),a
        ld (ix+chSamplePos),0
        ld (ix+chRepeat),sampleRows
rowEmpty
        inc hl
        ret
rowSample
        sub #60
        push hl
        ld bc,sampleSize
        ld hl,(samples)
        call findItem
        inc hl
        ld (ix+chSampleData),l
        ld (ix+chSampleData+1),h
        pop hl
        inc hl
        jp nextRow
rowOff
        inc hl
repeatOff
        ld (ix+chRepeat),-1
        ret
rowPlain
        xor a
        jr rowOrnamentSet
rowOrnament
        sub #70
rowOrnamentSet
        push hl
        ld bc,ornamentSize
        ld hl,(ornaments)
        call findItem
        inc hl
        ld (ix+chOrnamentData),l
        ld (ix+chOrnamentData+1),h
        ld (ix+chSampleFlag),0
        pop hl
        inc hl
        jp nextRow
rowEnvelope
        sub #80
        ld (image+AyEnvelopeShape),a
        inc hl
        ld a,(hl)
        inc hl
        ld (image+AyEnvelope),a
        ld (ix+chSampleFlag),1
        push hl
        xor a
        ld bc,ornamentSize
        ld hl,(ornaments)
        call findItem
        inc hl
        ld (ix+chOrnamentData),l
        ld (ix+chOrnamentData+1),h
        pop hl
        jp nextRow

; sampleStep steps the channel's (IX) sample: its repeat counted down, its row on (32 rows round), at the count's end
; the sample's repeat (its place and length; none: the channel off). Out: C the row to play.
sampleStep
        ld a,(ix+chRepeat)
        inc a
        ret z                   ;the channel off
        dec a
        dec a
        ld (ix+chRepeat),a
        push af
        ld a,(ix+chSamplePos)
        ld c,a
        inc a
        and sampleRows-1
        ld (ix+chSamplePos),a
        pop af
        ret nz
        ld e,(ix+chSampleData)
        ld d,(ix+chSampleData+1)
        ld hl,sampleRepeat-1
        add hl,de
        ld a,(hl)
        dec a
        jp m,repeatOff          ;no repeat
        ld c,a
        inc a
        and sampleRows-1
        ld (ix+chSamplePos),a
        inc hl
        ld a,(hl)
        inc a
        ld (ix+chRepeat),a
        ret

; noiseSet: the noise H to the image when C is 0 (the noise on).
noiseSet
        ld a,c
        or a
        ret nz
        ld a,h
        ld (image+AyNoise),a
        ret

; envelopeSet: the channel's (IX) volume at HL on the envelope while it is (its flag: 1 the shape written now, 2 then
; the shape 0: not written again).
envelopeSet
        ld a,(ix+chRepeat)
        inc a
        ret z
        ld a,(ix+chSampleFlag)
        or a
        ret z
        cp 2
        jp z,envelopeDone
        ld (ix+chSampleFlag),2
        jp envelopeOn
envelopeDone
        xor a
        ld (image+AyEnvelopeShape),a
envelopeOn
        set 4,(hl)
        ret

; pitchOf: HL the tone of the channel's (IX) note with its ornament's (the sample's row) and the position's
; transposition, shifted by DE (12 bits; #1000: up), A the volume L.
pitchOf
        ld a,l
        push af
        push de
        ld l,(ix+chOrnamentData)
        ld h,(ix+chOrnamentData+1)
ornamentRow equ $+1
        ld de,0
        add hl,de
        ld a,(ix+chNote)
        add a,(hl)
transposition equ $+1
        add a,0
        add a,a
        ld e,a
        ld d,0
        ld hl,NoteTable
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        pop de
        pop af
        bit 4,d
        jr z,pitchDown
        res 4,d
        add hl,de
        ret
pitchDown
        and a
        sbc hl,de
        ret

; playChannels: the channels' samples to the image (A sets the mixer, B and C add theirs), then output.
playChannels
        ld ix,stateA
        call sampleStep
        ld a,c
        ld (ornamentRow),a
        ld ix,(stateA+chSampleData)
        call readSample
        ld a,c
        or b
        rrca
        ld (image+AyMixer),a
        ld ix,stateA
        ld a,(ix+chRepeat)
        inc a
        jp z,volumeA
        call noiseSet
        call pitchOf
        ld (image+AyToneA),hl
volumeA
        ld hl,image+AyVolumeA
        ld (hl),a
        call envelopeSet
        ld ix,stateB
        call sampleStep
        ld a,(ix+chRepeat)
        inc a
        jp z,volumeB
        ld a,c
        ld (ornamentRow),a
        ld ix,(stateB+chSampleData)
        call readSample
        ld a,(image+AyMixer)
        or c
        or b
        ld (image+AyMixer),a
        call noiseSet
        ld ix,stateB
        call pitchOf
        ld (image+AyToneB),hl
volumeB
        ld hl,image+AyVolumeB
        ld (hl),a
        call envelopeSet
        ld ix,stateC
        call sampleStep
        ld a,(ix+chRepeat)
        inc a
        jp z,volumeC
        ld a,c
        ld (ornamentRow),a
        ld ix,(stateC+chSampleData)
        call readSample
        ld a,(image+AyMixer)
        rlc c
        rlc b
        or b
        or c
        ld (image+AyMixer),a
        call noiseSet
        ld ix,stateC
        call pitchOf
        ld (image+AyToneC),hl
volumeC
        ld hl,image+AyVolumeC
        ld (hl),a
        call envelopeSet
; output writes the image to the AY through a copy (OutputChip swaps the channels in place: the image's tones of the
; channels off are kept for the next quarks), R11 and R13 with a shape not 0 alone, as the original's (else R13's bit
; 7 set in the copy: not written; R11 the one written last).
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld hl,imageOut+AyEnvelopeShape
        ld a,(hl)
        or a
        jr nz,outputShape
        dec (hl)                ;#FF: not written
        ld a,(envelopeHeard)
        ld (imageOut+AyEnvelope),a
        jr outputWrite
outputShape
        ld a,(imageOut+AyEnvelope)
        ld (envelopeHeard),a
outputWrite
        ld ix,imageOut
        jp OutputChip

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

; The player's variables: the parts' places, the delay's count, the positions' count (PositionCount: the position
; bar's), CurrentPosition the position played (its number: the position bar's list at 0), channel A's, B's, C's rows,
; an empty channel's end, IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit
; 7 the loop point); the state Init clears (the channels', the position, the image of the AY's registers) and
; output's copy.
positions
        dw 0
ornaments
        dw 0
patterns
        dw 0
samples
        dw 0
delayCount
        db 1
PositionCount
        db 0
CurrentPosition
        dw 0
channelA
        dw 0
channelB
        dw 0
channelC
        dw 0
emptyChannel
        db #FF
IsTurboSound
        db 0
Setup
        db 0
state
        ds 2
stateA
        ds channelSize-2+2
stateB  equ stateA+channelSize
stateC  equ stateB+channelSize
        ds 2*channelSize-2
position
        db 0
image
        ds 14
envelopeHeard                   ;R11 as the AY has it: written with a shape alone (output)
        ds 1
stateSize       equ $-state
imageOut
        ds 14

