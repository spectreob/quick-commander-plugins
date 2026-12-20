; SPDX-License-Identifier: MIT (see LICENSE)
;
; ASC Sound Master's player for the ASC plugin, written for QC from the format's description in Sergey Bulba's
; Ay_Emul (Players.pas, ASC_Get_Registers: "use freely, reference the author") and checked against the player of ASC
; Sound Master's compiled modules frame by frame (asc_test.go), whose arithmetic it keeps: the next position when all
; three channels have reached their patterns' ends, a silent channel's mixer bits kept, the slides' tones shifted
; down (not divided), command F4 setting the delay's count too. The names are the ones the music view (../common/)
; wants: Init (the module at #C000), Play (a quark: the rows due, the channels' samples and ornaments, the AY's
; registers in the image, then written through OutputChip: ../common/output.asm, the channels in setup's order), Mute;
; setup's bit 7 set at the loop point.

; The module: ASC1 (Sound Master 1.x) the delay, the loop's position, the offsets of the patterns', samples' and
; ornaments' tables, the positions' count and the positions (the patterns' numbers), "ASM COMPILATION OF " and the
; title (63 characters) or not; ASC0 (0.x) the same without the loop's position (the first). A table's offsets are its
; own place's: a pattern's three (the channels' rows), a sample's and an ornament's one each (32 of them).
Module          equ #C000

; A channel's state (IX): the flags; the sample's mixer bits (0 no tone, 3 no noise); the note and the ornament's
; addition to it; the sample's tone deviation; the slide (its tone x16), its step and count (#FF: endless); the noise
; (its start for the notes, then the samples' and ornaments' additions); the volume out, the sample's addition to it,
; the channel's volume (0..15); the fade's count and its period; the rows to skip and their count; the row's place;
; the sample's start, place and loop; the ornament's start, place and loop.
chFlags         equ 0           ;bit 0 the pattern goes on, 1 the sample ended, 2 the sound on, 3 the sample's loop
                                ;broken, 4 the envelope, 5 the sample's row on the envelope, 6 and 7 the note keeps the
                                ;sample, the ornament
chMixer         equ 1
chNote          equ 2
chNoteAdd       equ 3
chTone          equ 4
chSlide         equ 6
chSlideStep     equ 8
chSlideCount    equ 10
chNoiseStart    equ 11
chNoise         equ 12
chVolumeOut     equ 13
chVolumeAdd     equ 14
chVolume        equ 15
chFadeCount     equ 16
chFade          equ 17
chSkip          equ 18
chSkipCount     equ 19
chRow           equ 20
chSampleStart   equ 22
chSample        equ 24
chSampleLoop    equ 26
chOrnamentStart equ 28
chOrnament      equ 30
chOrnamentLoop  equ 32
channelSize     equ 34

; Init starts the module at #C000 (Version: 1 ASC1, 0 ASC0): its tables' places, the state cleared, the first
; position next, the AY's registers written (the mixer #FF, R13 0).
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        xor a
        ld (position),a
        ld l,a
        ld h,a
        ld (CurrentPosition),hl
        inc a
        ld (delayCount),a
        ld hl,Module
        ld a,(hl)
        ld (delay),a
        inc hl
        ld a,(Version)
        or a
        jr z,loopSet            ;ASC0: the first
        ld a,(hl)
        inc hl
loopSet
        ld (loopPosition),a
        ld bc,Module
        call offsetAt
        ld (patterns),de
        call offsetAt
        ld (samples),de
        call offsetAt
        ld (ornaments),de
        ld a,(hl)
        inc hl
        ld (PositionCount),a
        ld (positions),hl
        ld a,#FF
        ld (image+AyMixer),a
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

; Play plays a quark: at the delay's end the next position if all the channels' patterns ended, each channel's row
; when its skip's count runs out; then the channels' samples and ornaments to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
delay equ $+1
        ld (hl),0
        ld a,(stateA+chFlags)
        ld hl,stateB+chFlags
        or (hl)
        ld hl,stateC+chFlags
        or (hl)
        rrca
        call nc,nextPosition
        ld ix,stateA
        call nextRow
        ld ix,stateB
        call nextRow
        ld ix,stateC
        call nextRow
playChannels
        ld ix,stateA
        ld bc,(image+AyToneA)
        call channelOut
        ld (image+AyToneA),bc
        ld (image+AyVolumeA),a
        ld ix,stateB
        ld bc,(image+AyToneB)
        call channelOut
        ld (image+AyToneB),bc
        ld (image+AyVolumeB),a
        ld ix,stateC
        ld bc,(image+AyToneC)
        call channelOut
        ld (image+AyToneC),bc
        ld (image+AyVolumeC),a
        ld a,(stateC+chMixer)
        rlca
        ld hl,stateB+chMixer
        or (hl)
        rlca
        ld hl,stateA+chMixer
        or (hl)
        ld (image+AyMixer),a
; output writes the image to the AY through a copy (OutputChip swaps the channels in place: the image's tones are the
; silent channels' next ones), R13 when a shape was set (then #FF: not written again).
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        ld ix,imageOut
        jp OutputChip

; nextPosition starts the next position (past the last the loop's: setup's bit 7, the loop point), CurrentPosition
; its number (the music view's position bar): its pattern's rows for the channels, their noise's start 0.
nextPosition
position equ $+1
        ld a,0
PositionCount equ $+1
        cp 0
        jr c,positionSet
        ld hl,Setup
        set 7,(hl)
loopPosition equ $+1
        ld a,0
positionSet
        ld e,a
        ld d,0
        ld (CurrentPosition),de
        inc a
        ld (position),a
        ld hl,(positions)
        add hl,de
        ld a,(hl)               ;the pattern: its 6 bytes' offset in a byte, as the original's
        ld c,a
        add a,a
        add a,c
        add a,a
        ld l,a
        ld h,d
        ld bc,(patterns)
        add hl,bc
        call offsetAt
        ld (stateA+chRow),de
        call offsetAt
        ld (stateB+chRow),de
        call offsetAt
        ld (stateC+chRow),de
        ld hl,stateA+chFlags
        set 0,(hl)
        ld hl,stateB+chFlags
        set 0,(hl)
        ld hl,stateC+chFlags
        set 0,(hl)
        xor a
        ld (stateA+chNoiseStart),a
        ld (stateB+chNoiseStart),a
        ld (stateC+chNoiseStart),a
        ret

; nextRow reads the channel's (IX) row when its skip's count runs out: commands up to a note (#00-#55), a pause
; (#56-#5D), the sample's loop broken (#5E) or the sound off (#5F); #60-#9F the rows to skip, #A0-#BF a sample,
; #C0-#DF an ornament, #E0 the envelope (the volume 15), #E1-#EF the volume, #F0-#FF the commands (commands).
nextRow
        dec (ix+chSkipCount)
        ret p
        ld a,(ix+chFlags)
        and %00111111
        ld (ix+chFlags),a
        xor a
        ld (ix+chSlideCount),a
        ld (ix+chFadeCount),a
        ld e,(ix+chRow)
        ld d,(ix+chRow+1)
rowByte
        ld a,(de)
        inc de
        cp #60
        jr c,rowEnd
        ld hl,rowByte
        push hl
        cp #A0
        jr c,rowSkip
        cp #C0
        jr c,rowSample
        cp #E0
        jr c,rowOrnament
        cp #F0
        jr c,rowVolume
        sub #F0
        ld c,a
        add a,a
        add a,low commands
        ld l,a
        adc a,high commands
        sub l
        ld h,a
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld a,c
        jp (hl)
rowSkip
        sub #60
        ld (ix+chSkip),a
        ret
rowSample
        sub #A0
        ld hl,(samples)
        call itemAt
        ld (ix+chSampleStart),l
        ld (ix+chSampleStart+1),h
        ret
rowOrnament
        sub #C0
        ld hl,(ornaments)
        call itemAt
        ld (ix+chOrnamentStart),l
        ld (ix+chOrnamentStart+1),h
        ret
rowVolume
        sub #E0
        res 4,(ix+chFlags)
        ld (ix+chVolume),a
        ret nz
        set 4,(ix+chFlags)
        ld (ix+chVolume),15
        ret
; itemAt: HL the place of the table's (HL) item A (its offset plus the table's place). Spoils AF, BC.
itemAt
        ld c,l
        ld b,h
        add a,a
        ld l,a
        ld h,0
        add hl,bc
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        add hl,bc
        ret

; rowEnd ends the row with its last byte A: a note starts the sample (unless F1/F3 kept it), the ornament (unless
; F2/F3), the noise's start, the slide's end (unless the row slides), the envelope's period (the next byte, the
; envelope on); a pause, the loop broken, the sound off; the rows to skip counted, the pattern's end (#FF) marked.
rowEnd
        cp #56
        jr c,rowNote
        cp #5E
        jr c,rowDone
        jr z,rowBreak
        res 2,(ix+chFlags)
        jr rowDone
rowBreak
        set 3,(ix+chFlags)
        jr rowDone
rowNote
        ld (ix+chNote),a
        ld a,(ix+chNoiseStart)
        ld (ix+chNoise),a
        ld a,(ix+chSlideCount)
        dec a
        jp p,noteSlides
        xor a
        ld (ix+chSlide),a
        ld (ix+chSlide+1),a
noteSlides
        bit 6,(ix+chFlags)
        jr nz,noteSample
        xor a
        ld (ix+chVolumeAdd),a
        ld (ix+chTone),a
        ld (ix+chTone+1),a
        ld a,(ix+chSampleStart)
        ld (ix+chSample),a
        ld a,(ix+chSampleStart+1)
        ld (ix+chSample+1),a
        ld a,(ix+chFlags)
        or %00000100
        and %11110101
        ld (ix+chFlags),a
noteSample
        bit 7,(ix+chFlags)
        jr nz,noteOrnament
        ld a,(ix+chOrnamentStart)
        ld (ix+chOrnament),a
        ld a,(ix+chOrnamentStart+1)
        ld (ix+chOrnament+1),a
        ld (ix+chNoteAdd),0
noteOrnament
        bit 4,(ix+chFlags)
        jr z,rowDone
        ld a,(de)
        inc de
        ld (image+AyEnvelope),a
rowDone
        ld a,(ix+chSkip)
        ld (ix+chSkipCount),a
        ld (ix+chRow),e
        ld (ix+chRow+1),d
        ld a,(de)
        inc a
        ret nz
        res 0,(ix+chFlags)
        ret

; The commands #F0-#FF (A the command less #F0, DE past it): the noise's start; the note keeping the sample, the
; ornament, both; the delay; the slide down or up (a byte: its step /16, endless); the glide to the next row's note in
; a byte's quarks keeping the sample, or not; the envelope's shapes 8, 10, 12, 14; the fade (its period); none.
commands
        dw cmdNoise,cmdKeepSample,cmdKeepOrnament,cmdKeepBoth,cmdDelay,cmdSlideDown,cmdSlideUp,cmdGlideKeep
        dw cmdShape,cmdGlide,cmdShape,cmdFade,cmdShape,cmdNone,cmdShape,cmdNone
cmdNoise
        ld a,(de)
        inc de
        ld (ix+chNoiseStart),a
        ret
cmdKeepBoth
        set 7,(ix+chFlags)
cmdKeepSample
        set 6,(ix+chFlags)
        ret
cmdKeepOrnament
        set 7,(ix+chFlags)
        ret
cmdDelay
        ld a,(de)
        inc de
        ld (delayCount),a
        ld (delay),a
        ret
cmdSlideDown
        ld a,(de)
        neg
        jr slideSet
cmdSlideUp
        ld a,(de)
slideSet
        inc de
        ld l,a
        rla
        sbc a,a
        ld h,a
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,#FF
        ld (ix+chSlideStep),l
        ld (ix+chSlideStep+1),h
        ld (ix+chSlideCount),a
        ret
cmdShape
        ld (image+AyEnvelopeShape),a
cmdNone
        ret
cmdFade
        ld a,(de)               ;bits 0-4 the period /8, bit 5 its sign
        inc de
        add a,a
        add a,a
        rlca
        jr nc,fadeSet
        xor #F8
        add a,8
fadeSet
        ld (ix+chFade),a
        ld (ix+chFadeCount),a
        ret
; The glide: the slide (its tone x16) set to the distance from the note (with the slide so far: F7) to the next row's
; note (none: the slide so far alone), the step its quotient by the quarks (the remainder left in the slide).
cmdGlideKeep
        set 6,(ix+chFlags)
        ld c,(ix+chSlide)
        ld b,(ix+chSlide+1)
        jr glide
cmdGlide
        ld bc,0
glide
        ld a,(de)               ;the quarks
        inc de
        ld (glideQuarks),a
        push de
        ld a,(de)
        cp #56
        jr c,glideTarget
        ld c,(ix+chSlide)
        ld b,(ix+chSlide+1)
        ld a,(ix+chNote)
glideTarget
        call toneOf
        push de
        ld a,(ix+chNote)
        call toneOf
        ex de,hl
        call shift4
        add hl,bc
        pop de
        or a
        sbc hl,de
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ;CF: down (the original's sign)
        push af
        push hl
        jr nc,glideDivide
        ex de,hl
        xor a
        ld h,a
        ld l,a
        sbc hl,de
glideDivide
        ld a,(glideQuarks)
        ld c,a
        xor a
        ld b,16
divideBit
        add hl,hl
        rla
        jr c,divideSub
        cp c
        jr c,divideNext
divideSub
        sub c
        inc l
divideNext
        djnz divideBit
        ex de,hl                ;DE the step, BC the remainder
        ld c,a
        pop hl
        pop af
        jr c,glideSet
        xor a
        sub e
        ld e,a
        sbc a,a
        sub d
        ld d,a
        xor a
        sub c
        ld c,a
        sbc a,a
        ld b,a
glideSet
        add hl,bc
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        ld a,(glideQuarks)
        ld (ix+chSlideStep),e
        ld (ix+chSlideStep+1),d
        ld (ix+chSlideCount),a
        pop de
        ret

; toneOf: DE the note A's tone (NoteTable's, a page's start). Spoils HL.
toneOf
        add a,a
        ld l,a
        ld h,high NoteTable
        ld e,(hl)
        inc l
        ld d,(hl)
        ret
; shift4: BC shifted 4 bits down, its sign kept. Spoils A.
shift4
        ld a,c
        sra b
        rra
        sra b
        rra
        sra b
        rra
        sra b
        rra
        ld c,a
        ret

; channelOut: the channel's (IX) quark: its sample's and ornament's rows, its noise (R6; the noise on), the tone of
; its note and ornament, the sample's deviation and the slide (the slide stepped). In: BC its tone so far (kept when
; the channel is silent). Out: A the volume (bit 4 the envelope), BC the tone.
channelOut
        xor a
        bit 1,(ix+chFlags)
        ret nz
        bit 2,(ix+chFlags)
        ret z
        call sampleStep
        call ornamentStep
        bit 3,(ix+chMixer)
        jr nz,noiseOff
        ld a,(ix+chSlide+1)
        add a,(ix+chNoise)
        ld (image+AyNoise),a
noiseOff
        ld a,(ix+chNote)
        add a,(ix+chNoteAdd)
        cp #56
        jr c,noteIn
        rla                     ;below 0: 0; past #55: #55
        sbc a,a
        cpl
        and #55
noteIn
        call toneOf
        ld l,(ix+chTone)
        ld h,(ix+chTone+1)
        add hl,de
        ld c,(ix+chSlide)
        ld b,(ix+chSlide+1)
        call shift4
        add hl,bc
        ld b,h
        ld c,l
        ld a,(ix+chSlideCount)
        or a
        jr z,slideDone
        jp m,slideStep
        dec (ix+chSlideCount)
slideStep
        ld l,(ix+chSlide)
        ld h,(ix+chSlide+1)
        ld e,(ix+chSlideStep)
        ld d,(ix+chSlideStep+1)
        add hl,de
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
slideDone
        ld a,(ix+chFlags)
        cpl
        and %00110000
        ld a,(ix+chVolumeOut)
        ret nz
        or #10
        ret

; sampleStep: the fade's step, the sample's row (byte 0: bit 7 the loop's place, 6 the loop, 5 the end, 0-4 the
; noise's or the envelope's addition; byte 1 the tone deviation's; byte 2: bits 4-7 the volume, 1-2 the envelope or
; the volume's addition down, up, 0 and 3 the mixer's), the volume out by the channel's volume.
sampleStep
        ld a,(ix+chFadeCount)
        ld c,0
        or a
        jr z,fadeDone
        sub 8
        cp 8
        jr nc,fadeCount
        rra                     ;the period's end: the volume's addition up (bit 0 0) or down
        sbc a,a
        scf
        rla
        ld c,a
        ld a,(ix+chFade)
fadeCount
        ld (ix+chFadeCount),a
        ld a,c
        call volumeAdd
fadeDone
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld e,l
        ld d,h
        ld a,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        cp #20
        jr c,sampleNext
        bit 7,a
        jr z,sampleLoop
        ld (ix+chSampleLoop),e
        ld (ix+chSampleLoop+1),d
sampleLoop
        bit 6,a
        jr z,sampleEnd
        bit 3,(ix+chFlags)
        jr nz,sampleEnd
        ld l,(ix+chSampleLoop)
        ld h,(ix+chSampleLoop+1)
        jr sampleNext
sampleEnd
        bit 5,a
        jr z,sampleNext
        set 1,(ix+chFlags)
sampleNext
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        ld e,c
        ld c,a
        ld a,e
        rla
        sbc a,a
        ld d,a
        ld l,(ix+chTone)
        ld h,(ix+chTone+1)
        add hl,de
        ld (ix+chTone),l
        ld (ix+chTone+1),h
        ld a,b
        and 9
        ld (ix+chMixer),a
        ld a,b
        and 6
        cp 2
        set 5,(ix+chFlags)
        jr z,sampleVolume
        res 5,(ix+chFlags)
        jr c,sampleVolume
        sub 5                   ;4: -1, 6: +1
        call volumeAdd
sampleVolume
        ld a,b
        rrca
        rrca
        rrca
        rrca
        and #0F
        add a,(ix+chVolumeAdd)
        jp p,volumeLow
        xor a
volumeLow
        cp 16
        jr c,volumeHigh
        ld a,15
volumeHigh
        ld d,a
        ld b,(ix+chVolume)
        inc b
        xor a
volumeTimes
        add a,d
        djnz volumeTimes
        rrca
        rrca
        rrca
        rrca
        and #0F
        ld (ix+chVolumeOut),a
        bit 5,(ix+chFlags)
        jr z,noiseAdd
        bit 3,(ix+chMixer)
        jr z,noiseAdd
        ld a,c                  ;the envelope's period: bits 0-4 added
        add a,a
        add a,a
        add a,a
        sra a
        sra a
        sra a
        ld hl,image+AyEnvelope
        add a,(hl)
        ld (hl),a
        ret
; noiseAdd: the noise plus C's bits 0-4 (bit 4 the sign: its bits up set) and C's bits 5-7.
noiseAdd
        ld a,c
        and #10
        neg
        or c
        add a,(ix+chNoise)
        ld (ix+chNoise),a
        ret
; volumeAdd: the volume's addition plus A, back by 1 toward -15..15 when past it.
volumeAdd
        add a,(ix+chVolumeAdd)
        jp p,volumeAddUp
        cp #F1
        adc a,0
        jr volumeAddSet
volumeAddUp
        cp 16
        adc a,#FF
volumeAddSet
        ld (ix+chVolumeAdd),a
        ret

; ornamentStep: the ornament's row (byte 0: bit 7 the loop's place, 6 the loop, 0-4 the noise's addition; byte 1 the
; note's addition).
ornamentStep
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld e,l
        ld d,h
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc hl
        cp #20
        jr c,ornamentNext
        bit 7,a
        jr z,ornamentLoop
        ld (ix+chOrnamentLoop),e
        ld (ix+chOrnamentLoop+1),d
ornamentLoop
        bit 6,a
        jr z,ornamentNext
        ld l,(ix+chOrnamentLoop)
        ld h,(ix+chOrnamentLoop+1)
ornamentNext
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
        ld c,a
        ld a,b
        add a,(ix+chNoteAdd)
        ld (ix+chNoteAdd),a
        jr noiseAdd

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

        include "../common/ascnotes.asm"

; The player's variables: the tables' places, the delay's count, CurrentPosition the position played (its number:
; the position bar's list at 0), IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels'
; order; bit 7 the loop point), Version (asc.asm's: 1 ASC1, 0 ASC0), the glide's quarks; the state Init clears (the
; channels, the image of the AY's registers) and output's copy.
positions
        dw 0
patterns
        dw 0
samples
        dw 0
ornaments
        dw 0
delayCount
        db 1
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
Version
        db 1
glideQuarks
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

