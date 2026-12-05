; SPDX-License-Identifier: MIT (see LICENSE)
;
; Pro Sound Creator's player for the PSC plugin, written for QC from Sergey Bulba's Ay_Emul (Players.pas,
; PSC_Get_Registers) and his disassembly of KVA's player (PSC V1.20), and checked against KVA's own players of the
; compiled modules, 1.20's and 1.00's, frame by frame (psc_test.go), whose work it keeps: the first rows 3 quarks on;
; a sample and an ornament taken at a note only; the ornament's additions summed in the note; the noise, the tone and
; the envelope's shape unmasked. Its channels' rows come in one quark (the originals read A's and B's in the two
; before and put them in with C's: the same with a delay of 3 or more; with 1 or 2 they never read C's). Modules
; 1.00-1.03 have their samples' and ornaments' words from the module's start, the later ones from their tables', and
; are played as 1.00's player plays them: a note's volume's change counting from #37 (its player's slip: the opcode
; SCF's value), the volume 15 with the envelope (#57) the envelope's last shape again, a glissando's end the slide 0.
; The names are the ones the music view (../common/) wants: Init (the module at #C000), Play, Mute; setup's bit 7 set
; at the loop point.

; The module: its text (69: "PSC V1.0x COMPILATION OF ", the name, " BY ", the author), a word, the positions'
; offset, the delay, the ornaments' table's offset, the samples' table (words). A position: a byte, the rows' count,
; the channels' rows' offsets (#FF for the count: the loop's offset next). A row: commands, then #C0-#FF (the rows to
; skip, less #BF). A sample row: 6 bytes (the tone's addition, the noise's or the envelope's period's, the volume, the
; flags: bit 0 no tone, 1 louder, 2 quieter, 3 no noise, 4 no envelope, 5 on past it, 6 the next row, 7 not the
; loop's); an ornament row: 2 (the flags (bits 5-7 as a sample's) with the noise's addition, the note's addition).
Module          equ PscHeaderModule
headerVersion   equ 8                   ;"PSC V1.0x": x
headerPositions equ PscHeaderPositions
headerDelay     equ #49
headerOrnaments equ #4A
headerSamples   equ #4C
startQuarks     equ 3                   ;the quarks before the first rows (the original's delay count at its start)

; A channel's state (IX): its number (0 A), its row's place, the count to its next row, the row's flags (bits 7 a
; note, 6 a volume, 5 a slide, 4 a glissando, 3 a volume's change, 2 the sound off, 1 no ornament) and its loops'
; breaks (bits 0 the ornament's, 3 the sample's); the row's note, volume, envelope (#10 on), sample, ornament, slide
; (its step, down: 1), glissando's step, volume's change; the channel: its flags (bits 0 the ornament's loop's break,
; 1 the ornament on, 2 the sound on, 3 the sample's loop's break, 4 the slide on), the note, the noise, the ornament's
; row and loop's row, the sample's and its loop's, the tone's sum, the slide and its step, the glissando's end (1: on
; a carry, 2: on none), the volume's change's count, its start and its step, the volume, the envelope.
chNumber        equ 0
chRow           equ 1
chSkip          equ 3
chRowFlags      equ 4
chRowBreaks     equ 5
chRowNote       equ 6
chRowVolume     equ 7
chRowEnvelope   equ 8
chRowSample     equ 9
chRowOrnament   equ 11
chRowSlide      equ 13
chRowSlideDown  equ 14
chRowGlissando  equ 15
chRowChange     equ 16
chFlags         equ 17
chNote          equ 18
chNoise         equ 19
chOrnament      equ 20
chOrnamentLoop  equ 22
chSample        equ 24
chSampleLoop    equ 26
chTone          equ 28
chSlide         equ 30
chSlideStep     equ 32
chGlissando     equ 34
chChange        equ 35
chChangeStart   equ 36
chChangeStep    equ 37
chVolume        equ 38
chEnvelope      equ 39
channelSize     equ 40

; Init starts the module at #C000: the state cleared (the channels off), the tables' places, sample 0 and ornament 0
; for the channels' first notes, the positions counted, the first rows startQuarks quarks on, the AY's registers
; written (R0-R12 0).
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,startQuarks
        ld (delayCount),a
        ld a,1
        ld (lines),a
        ld (stateB+chNumber),a
        inc a
        ld (stateC+chNumber),a
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        ld a,(Module+headerDelay)
        ld (delay),a
        ld hl,(Module+headerPositions)
        ld de,Module
        add hl,de
        ld (positions),hl
        ld (positionNext),hl
        ld bc,8
        ld e,b
positionsCount
        inc hl
        ld a,(hl)
        dec hl
        inc a
        jr z,positionsCounted
        add hl,bc
        inc e
        jr nz,positionsCount
        dec e
positionsCounted
        ld a,e
        ld (PositionCount),a
        ld hl,(Module+headerOrnaments)
        ld de,Module
        add hl,de
        ld (ornaments),hl
        ld a,(Module+headerVersion)
        cp "4"
        jr nc,basesSet
        ld hl,Module            ;1.00-1.03: the words from the module's start
        ld (sampleBase),hl
        ld (ornamentBase),hl
        ld a,#37
        ld (noteChange),a
        ld (older),a
        jr samplesFirst
basesSet
        ld (ornamentBase),hl
        xor a
        ld (noteChange),a
        ld hl,Module+headerSamples
        ld (sampleBase),hl
samplesFirst
        xor a
        call sampleAt
        push hl
        xor a
        call ornamentAt
        pop de
        ld ix,stateA
        ld b,3
channelInit
        ld (ix+chRowSample),e
        ld (ix+chRowSample+1),d
        ld (ix+chRowOrnament),l
        ld (ix+chRowOrnament+1),h
        ld (ix+chChangeStep),#FF
        push de
        ld de,channelSize
        add ix,de
        pop de
        djnz channelInit
        jp output

; sampleAt: HL sample A's rows. ornamentAt: HL ornament A's rows. Spoil AF, DE.
sampleAt
        ld hl,Module+headerSamples
        ld de,(sampleBase)
        jr tableWord
ornamentAt
        ld hl,(ornaments)
        ld de,(ornamentBase)
; tableWord: HL the word A (its index x2 in a byte) of the table at HL plus DE.
tableWord
        add a,a
        push de
        ld e,a
        ld d,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        add hl,de
        ret

; Play plays a quark: at the delay's end the rows (the next position as the rows' count runs out) and their work in
; the channels, the envelope's and the noise's base's; then the channels' ornaments and samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jp nz,playChannels
        ld hl,lines
        dec (hl)
        call z,nextPosition
        ld ix,stateA
        call rowDue
        ld ix,stateB
        call rowDue
        ld ix,stateC
        call rowDue
        ld ix,stateA
        call rowWork
        ld ix,stateB
        call rowWork
        ld ix,stateC
        call rowWork
        ld hl,envelopeNew
        ld a,(hl)
        or a
        jr z,noiseBaseAdd
        ld (hl),0
        ld hl,(envelopePeriod)
        ld (image+AyEnvelope),hl
        ld a,(envelopeShape)
        ld (image+AyEnvelopeShape),a
noiseBaseAdd
        ld a,(noiseBase)
        ld b,a
        ld hl,stateA+chNoise
        ld de,channelSize
        ld c,3
noiseBaseNext
        ld a,(hl)
        add a,b
        ld (hl),a
        add hl,de
        dec c
        jr nz,noiseBaseNext
        ld a,(delay)
        ld (delayCount),a
playChannels
        xor a
        ld (image+AyMixer),a
        ld ix,stateA
        call channelOut
        ld (image+AyVolumeA),a
        ld ix,stateB
        call channelOut
        ld (image+AyVolumeB),a
        ld ix,stateC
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

; nextPosition starts the next position (a loop's mark: the loop's, setup's bit 7, the loop point): CurrentPosition
; its number, the rows' count, the channels' rows (each due now).
nextPosition
        ld hl,(positionNext)
positionRead
        inc hl
        ld a,(hl)               ;the rows' count
        inc hl
        cp #FF
        jr nz,positionFound
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld hl,Module
        add hl,de
        ld de,Setup
        ex de,hl
        set 7,(hl)
        ex de,hl
        jr positionRead
positionFound
        ld (lines),a
        push hl
        dec hl
        dec hl
        ld de,(positions)
        or a
        sbc hl,de
        ld b,3
positionNumber
        srl h
        rr l
        djnz positionNumber
        ld (CurrentPosition),hl
        pop hl
        ld de,stateA+chRow
        ld b,3
positionRows
        push bc
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        push hl
        ld hl,Module
        add hl,bc
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),1               ;chSkip
        ld bc,channelSize-chSkip+chRow
        add hl,bc
        ex de,hl
        pop hl
        pop bc
        djnz positionRows
        ld (positionNext),hl
        ret

; rowDue reads the channel's (IX) row as its count runs out: its flags (B) and breaks (C) to rowWork, its note,
; volume, sample, ornament, slides and volume's change kept for it. #00-#56 a note, #57 the volume 15 with the
; envelope, #58-#66 the volume 1-15, #67-#7B a command and its byte (#6B the slide up, #6C down, #6D a glissando, #6E
; the delay, #6F no ornament, #70 the volume's change, #71 the ornament's loop's break; channel B's #7A the envelope:
; its shape and period, #7B the noise's base), #7C the sound off (the row's flags but this one gone), #7D the sample's
; loop's break, #7E-#9F a sample, #A0-#BF an ornament, #C0-#FF the rows to skip (the row's end).
rowDue
        dec (ix+chSkip)
        ret nz
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
        ld bc,0
rowByte
        ld a,(hl)
        inc hl
        cp #7C
        jr c,rowBelow7C
        cp #A0
        jr c,rowSampleBreakOff
        cp #C0
        jr c,rowOrnament
        sub #BF
        ld (ix+chSkip),a
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld (ix+chRowFlags),b
        ld (ix+chRowBreaks),c
        ret
rowSampleBreakOff
        cp #7E
        jr nc,rowSample
        cp #7D
        jr z,rowSampleBreak
        ld b,#04
        jr rowByte
rowSampleBreak
        set 3,c
        jr rowByte
rowSample
        sub #80
        push hl
        call sampleAt
        ld (ix+chRowSample),l
        ld (ix+chRowSample+1),h
        pop hl
        jr rowByte
rowOrnament
        sub #A0
        push hl
        call ornamentAt
        ld (ix+chRowOrnament),l
        ld (ix+chRowOrnament+1),h
        pop hl
        jr rowByte
rowBelow7C
        cp #67
        jr nc,rowCommand
        cp #57
        jr c,rowNote
        sub #57
        jr nz,rowVolume
        ld a,#0F
rowVolume
        ld (ix+chRowVolume),a
        ld a,#10
        jr z,rowEnvelope
        xor a
rowEnvelope
        ld (ix+chRowEnvelope),a
        set 6,b
        jr rowByte
rowNote
        ld (ix+chRowNote),a
        ld a,b
        or #C0
        ld b,a
        jr rowByte
rowCommand
        ld e,a
        ld a,(ix+chNumber)
        dec a
        ld a,e
        jr nz,rowCommandAC
        cp #7A
        jr z,rowEnvelopeSet
        cp #7B
        jr z,rowNoiseBase
rowCommandAC
        sub #6B
        jr z,rowSlideUp
        dec a
        jr z,rowSlideDown
        dec a
        jr z,rowGlissando
        dec a
        jr z,rowDelay
        dec a
        jr z,rowOrnamentOff
        dec a
        jr z,rowChange
        dec a
        jr z,rowOrnamentBreak
        inc hl                  ;the others: their byte
        jp rowByte
rowSlideUp
        xor a
        jr rowSlideSet
rowSlideDown
        ld a,1
rowSlideSet
        ld (ix+chRowSlideDown),a
        ld a,(hl)
        inc hl
        ld (ix+chRowSlide),a
        set 5,b
        jp rowByte
rowGlissando
        set 4,b
        ld a,(hl)
        inc hl
        ld (ix+chRowGlissando),a
        jp rowByte
rowDelay
        ld a,(hl)
        inc hl
        ld (delay),a
        jp rowByte
rowOrnamentOff
        set 1,b
        inc hl
        jp rowByte
rowChange
        set 3,b
        ld a,(hl)
        inc hl
        ld (ix+chRowChange),a
        jp rowByte
rowOrnamentBreak
        set 0,c
        inc hl
        jp rowByte
rowEnvelopeSet
        ld a,(hl)
        inc hl
        ld (envelopeShape),a
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (envelopePeriod),de
        ld a,1
        ld (envelopeNew),a
        jp rowByte
rowNoiseBase
        ld a,(hl)
        inc hl
        ld (noiseBase),a
        jp rowByte

; rowWork puts the channel's (IX) row's flags and breaks to work: a note (the channel on with its ornament, the
; sums and the slide 0, the row's note, sample and ornament from their starts), the volume and the envelope, a slide
; (no glissando), a glissando (the slide from the tone to the note's: its step against it, its end as it crosses 0),
; the volume's change (bit 6 of its byte set: down, its count the byte's negative), the sound off, no ornament.
rowWork
        ld b,(ix+chRowFlags)
        ld a,(ix+chFlags)
        or (ix+chRowBreaks)
        ld c,a
        xor a
        ld (ix+chRowFlags),a
        ld (ix+chRowBreaks),a
        rl b
        jr nc,workVolume
        ld c,6
        ld (ix+chTone),a
        ld (ix+chTone+1),a
        ld (ix+chSlide),a
        ld (ix+chSlide+1),a
        ld (ix+chNoise),a
noteChange equ $+3
        ld (ix+chChange),0      ;1.00: #37 (its player's)
        ld a,(ix+chRowNote)
        ld (ix+chNote),a
        ld a,(ix+chRowSample)
        ld (ix+chSample),a
        ld a,(ix+chRowSample+1)
        ld (ix+chSample+1),a
        ld a,(ix+chRowOrnament)
        ld (ix+chOrnament),a
        ld a,(ix+chRowOrnament+1)
        ld (ix+chOrnament+1),a
workVolume
        rl b
        jr nc,workSlide
        ld a,(ix+chRowVolume)
        ld (ix+chVolume),a
        ld a,(ix+chRowEnvelope)
        ld (ix+chEnvelope),a
        or a
        jr z,workSlide
        ld a,(older)
        or a
        jr z,workSlide
        ld a,(envelopeShape)    ;1.00: the envelope's last shape again
        ld (image+AyEnvelopeShape),a
workSlide
        rl b
        jr nc,workGlissando
        ld l,(ix+chRowSlide)
        ld h,0
        bit 0,(ix+chRowSlideDown)
        call nz,negated
        ld (ix+chSlideStep),l
        ld (ix+chSlideStep+1),h
        ld (ix+chGlissando),0
        set 4,c
workGlissando
        rl b
        jr nc,workChange
        push bc
        ld a,(ix+chNote)
        call period
        call toneAt
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        or a
        sbc hl,bc
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        ld e,1                  ;the slide below 0: its step up, its end on a carry
        ld a,h
        ld l,(ix+chRowGlissando)
        ld h,0
        rla
        jr c,glissandoSet
        call negated
        inc e                   ;else down, its end on none
glissandoSet
        ld (ix+chSlideStep),l
        ld (ix+chSlideStep+1),h
        ld (ix+chGlissando),e
        pop bc
        set 4,c
workChange
        rl b
        jr nc,workOff
        ld a,(ix+chRowChange)
        ld e,1
        bit 6,a
        jr z,changeSet
        ld e,#FF
        or #80
        neg
changeSet
        ld (ix+chChange),a
        ld (ix+chChangeStart),a
        ld (ix+chChangeStep),e
workOff
        rl b
        jr nc,workOrnamentOff
        ld c,0
workOrnamentOff
        rl b
        jr nc,workDone
        res 1,c
workDone
        ld (ix+chFlags),c
        ret
; negated: HL -HL. Spoils AF.
negated
        xor a
        sub l
        ld l,a
        sbc a,a
        sub h
        ld h,a
        ret
; period: BC note A's period (its index's low 7 bits; past the table: 0, the original's volumes' first bytes).
; Spoils AF.
period
        and #7F
        cp #56
        ld bc,0
        ret nc
        add a,a
        ld c,a
        ld b,high NoteTable
        ld a,(bc)
        inc c
        push af
        ld a,(bc)
        ld b,a
        pop af
        ld c,a
        ret
; toneAt: HL the channel's (IX) tone in the image. Spoils AF, DE.
toneAt
        ld a,(ix+chNumber)
        add a,a
        ld e,a
        ld d,0
        ld hl,image+AyToneA
        add hl,de
        ret

; channelOut: the channel's (IX) quark, its sound on: its ornament's row (its noise's addition, its note's to the
; note: past #55 back by #56; bit 7 clear: the loop's row; bit 6 clear: the loop's, or past it once on a break; bit 5
; clear: the ornament off), the tone (the note's period, the samples' additions' sum, the slide: its step, its end as
; a glissando's), its sample's row: the mixer's bits, the volume (its changes, 0-15),
; with the row's to the AY's (V+1)*S/16, the envelope's bit unless the row's flag; on the envelope with no noise the
; row's addition to the envelope's period, else to the noise (R6 with the noise on); the next row as the ornament's.
; Out: A the volume (0 with the sound off).
channelOut
        bit 2,(ix+chFlags)
        jr nz,channelOn
        xor a
        ret
channelOn
        ld a,(ix+chNoise)
        ld (noise),a
        ld d,(ix+chNote)
        bit 1,(ix+chFlags)
        jr z,ornamentDone
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld c,(hl)
        inc hl
        ld b,(hl)
        inc hl
        ld a,(noise)
        add a,c
        ld (noise),a
        ld a,d
        add a,b
        jp p,ornamentNote
        sub #AA
ornamentNote
        ld d,a
        sub #56
        jr c,ornamentNoteIn
        ld d,a
ornamentNoteIn
        ld a,c
        rla
        jr c,ornamentLoopKept
        dec hl
        dec hl
        ld (ix+chOrnamentLoop),l
        ld (ix+chOrnamentLoop+1),h
        inc hl
        inc hl
ornamentLoopKept
        rla
        jr c,ornamentNext
        bit 0,(ix+chFlags)
        jr nz,ornamentBreak
        ld l,(ix+chOrnamentLoop)
        ld h,(ix+chOrnamentLoop+1)
        jr ornamentSet
ornamentBreak
        res 0,(ix+chFlags)
ornamentNext
        rla
        jr c,ornamentSet
        res 1,(ix+chFlags)
ornamentSet
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
ornamentDone
        ld (ix+chNote),d
        ld a,d
        call period
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld l,(ix+chTone)
        ld h,(ix+chTone+1)
        add hl,de
        ld (ix+chTone),l
        ld (ix+chTone+1),h
        add hl,bc
        bit 4,(ix+chFlags)
        jr z,toneSet
        ex de,hl
        ld l,(ix+chSlide)
        ld h,(ix+chSlide+1)
        ld c,(ix+chSlideStep)
        ld b,(ix+chSlideStep+1)
        add hl,bc
        ld a,(ix+chGlissando)
        jr c,slideCarry
        cp 2
        jr nz,slideKept
        jr slideEnd
slideCarry
        dec a
        jr nz,slideKept
slideEnd
        res 4,(ix+chFlags)
        ld a,(older)
        or a
        jr z,slideKept
        ld hl,0                 ;1.00: the slide 0 at its end
slideKept
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        add hl,de
toneSet
        push hl
        call toneAt
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        pop hl
        ld c,(hl)               ;the addition
        inc hl
        ld b,(hl)               ;the volume
        inc hl
        ld e,(hl)               ;the flags
        inc hl
        inc hl
        push hl                 ;the next row
        push bc
        ld a,e
        and %1001
        ld b,(ix+chNumber)
        inc b
        jr mixerShifts
mixerShift
        rlca
mixerShifts
        djnz mixerShift
        ld hl,image+AyMixer
        or (hl)
        ld (hl),a
        ld b,0
        bit 1,e
        jr z,volumeQuieter
        inc b
volumeQuieter
        bit 2,e
        jr z,volumeChange
        dec b
volumeChange
        ld a,(ix+chChange)
        dec a
        jp m,volumeStep
        jr nz,changeCount
        ld a,b
        add a,(ix+chChangeStep)
        ld b,a
        ld a,(ix+chChangeStart)
changeCount
        ld (ix+chChange),a
volumeStep
        ld a,(ix+chVolume)
        add a,b
        jp p,volumeUp
        xor a
volumeUp
        cp #10
        jr c,volumeIn
        ld a,#0F
volumeIn
        ld (ix+chVolume),a
        pop bc
        rlca
        rlca
        rlca
        rlca
        add a,b                 ;the original's table's index: V*16+S in a byte
        ld l,a
        and #0F
        ld h,a
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and #0F
        inc a
        ld l,a
        xor a
volumeTimes
        add a,h
        dec l
        jr nz,volumeTimes
        rrca
        rrca
        rrca
        rrca
        and #0F
        bit 4,e
        jr nz,volumeSet
        or (ix+chEnvelope)
volumeSet
        ld (volume),a
        bit 4,a
        jr z,noiseAdd
        bit 3,e
        jr z,noiseAdd
        ld l,c
        ld a,c
        rla
        sbc a,a
        ld h,a
        ld bc,(image+AyEnvelope)
        add hl,bc
        ld (image+AyEnvelope),hl
        jr sampleLoop
noiseAdd
        ld a,(noise)
        add a,c
        ld (noise),a
        bit 3,e
        jr nz,sampleLoop
        ld (image+AyNoise),a
sampleLoop
        pop hl
        bit 7,e
        jr nz,sampleLoopKept
        ld bc,-6
        add hl,bc
        ld (ix+chSampleLoop),l
        ld (ix+chSampleLoop+1),h
        ld bc,6
        add hl,bc
sampleLoopKept
        bit 6,e
        jr nz,sampleNext
        bit 3,(ix+chFlags)
        jr nz,sampleBreak
        ld l,(ix+chSampleLoop)
        ld h,(ix+chSampleLoop+1)
        jr sampleSet
sampleBreak
        res 3,(ix+chFlags)
sampleNext
        bit 5,e
        jr nz,sampleSet
        res 2,(ix+chFlags)
sampleSet
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        ld a,(noise)
        ld (ix+chNoise),a
        ld a,(volume)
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

; The player's variables: the positions' place and the next one's, their count, the tables' places and their words'
; bases, the delay and its count, the rows' count, the noise's base, a new envelope (its shape, period), channelOut's
; noise and volume, the position played (CurrentPosition its number: the position bar's list at 0), IsTurboSound
; (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the loop point); the state Init
; clears (the channels, the image of the AY's registers) and output's copy.
positions
        dw 0
positionNext
        dw 0
PositionCount
        db 0
ornaments
        dw 0
sampleBase
        dw 0
ornamentBase
        dw 0
delay
        db 0
delayCount
        db 0
lines
        db 0
noise
        db 0
volume
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
state
older
        db 0
noiseBase
        db 0
envelopeNew
        db 0
envelopeShape
        db 0
envelopePeriod
        dw 0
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
