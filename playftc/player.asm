; SPDX-License-Identifier: MIT (see LICENSE)
;
; Fast Tracker's player for the FTC plugin, written for QC from the format's description and Sergey Bulba's Ay_Emul
; (Players.pas, FTC_Get_Registers; his disassembly of Fast Tracker's player), and checked against the compiled modules'
; own player (1.00) frame by frame (ftc_test.go), whose work it keeps: the first rows in the first quark, a row's skip
; for that row alone, the delay's change at once, a channel's ornament at its start its table's word (no header
; skipped), a sample off still sliding its tone, the note's index in a byte (x2: past the periods 24 zeroes, then the
; volumes' table), the noise's register and the tone unmasked, the mixer's bits 6-7 set, the envelope's shape written
; when it changes or a row sets it, a glide's end by the slide's sign. A module of 1.07 or later (1.1x too) takes the
; classic periods or, its name's byte 50 being 2, the second table (as Ay_Emul and Fast Tracker 1.15's player). 1.08's
; retrigger (#EF #FE) writes the envelope's shape again while the channel's tone is 0 within the frame (the tone's
; retrigger: some AYs and the emulators start the tone again, others don't) and keeps the noise, as Fast Tracker 1.15's
; player does (checked against it, ftc_test.go). The names are the ones the music view (../common/) wants: Init (the
; module at #C000), Play, Mute; setup's bit 7 set at the loop point.

; The module: "Module: ", the name (42), ";Fast Tracker v1.0x" (the ";" 1.07's table, 1 or 2), the delay, the loop's
; position, the patterns' table's offset (3 words a pattern, the channels' rows, #FFFF past them), 32 samples' and 33
; ornaments' words, the positions (the pattern, the transposition; #FF past the last). The words are the offsets from
; the module's start (the samples' first high byte under #40) or the addresses where it was (Fast Tracker's player
; moves them in place). A sample: a byte, its loop's place, its length less 1, 5 bytes a row (b0: bits 0-5 the
; noise's addition, 6 no noise, 7 the addition summed; b1-b2 the tone's addition, b2's 6 no tone, 7 summed; b3: bits
; 0-3 the volume, 4 down, 5 the volume's slide, 6 the envelope, 7 its addition summed; b4 the envelope's addition); an
; ornament: a byte, its loop's place, its length less 1, 2 bytes a row (b0 the noise's addition, 6 the note's summed,
; 7 the noise's summed; b1 the note's addition).
Module          equ #C000
HeaderName      equ 8
headerTable     equ #32
headerVersion   equ #43
headerDelay     equ #45
headerLoop      equ #46
headerPatterns  equ #4B
headerSamples   equ #52
headerOrnaments equ #92
headerPositions equ #D4

; A channel's state (IX): its row's place, the rows to skip; the ornament's rows, length (+1), loop's place, place;
; the sample's rows, length (+1), loop's place, place, on (1); the envelope on (1) and its period; the note and the
; one before; the sums: the ornament's note and noise, the sample's noise, tone and envelope; the volume's slide; the
; noise (#EF); the volume (x16); the sample's tone addition; the slide, its step and its end (slideAlways,
; slideNegative: while negative, slidePositive: while not); the glide's step (#EE).
chRow           equ 0
chSkip          equ 2
chOrnament      equ 3
chOrnamentLength equ 5
chOrnamentLoop  equ 6
chOrnamentPlace equ 7
chSample        equ 8
chSampleLength  equ 10
chSampleLoop    equ 11
chSamplePlace   equ 12
chSampleOn      equ 13
chEnvelopeOn    equ 14
chEnvelope      equ 15
chNote          equ 17
chPrevious      equ 18
chNoteSum       equ 19
chNoiseSum      equ 20
chSampleNoise   equ 21
chToneSum       equ 22
chEnvelopeSum   equ 24
chVolumeSlide   equ 26
chNoise         equ 27
chVolume        equ 28
chAddition      equ 29
chSlide         equ 31
chSlideStep     equ 33
chSlideEnd      equ 35
chGlide         equ 36
channelSize     equ 37
slideAlways     equ 0
slideNegative   equ 1
slidePositive   equ 2

; TablesMake makes NoteTable, the periods of the module's version: 1.00-1.06 Sound Tracker's with two of Fast
; Tracker's own, 1.07 and later Sound Tracker's or, byte 50 being 2, the second table; the 24 zeroes past them and
; VolumeTable (../common/volumes.asm). Spoils AF, BC, DE, HL.
TablesMake
        ld hl,(Module+headerVersion) ;the version's two digits: "0x", "1x"
        ld a,h
        cp "7"
        ld a,l
        sbc a,"0"               ;the tens less 1 with the ones under 7: 0-9 from 1.07 on
        cp 10
        jr nc,tablesOld
        ld a,(Module+headerTable)
        cp 2
        ld hl,secondBase
        jr z,tablesFrom
        call NotesMake
        jr tablesRest
tablesFrom
        call NotesMakeFrom
        jr tablesRest
tablesOld
        call NotesMake
        ld hl,#03FD
        ld (NoteTable+23*2),hl
        ld hl,#010A
        ld (NoteTable+46*2),hl
tablesRest
        ld hl,NoteTable+96*2
        ld b,24
tablesZero
        ld (hl),0
        inc hl
        djnz tablesZero
        jp VolumesMake          ;HL VolumeTable
; The second table's first octave.
secondBase
        dw #0D10,#0C58,#0BA0,#0B00,#0A60,#09C8,#0940,#08B8,#0840,#07C0,#0750,#06F0

; Init starts the module at #C000: its words' displacement (offsets: the module's place; addresses: from the lowest
; of the positions' patterns' words, right past the table), the state cleared, the channels at a pattern's end (the
; first position in the first quark), sample off, the sample's table as its rows, ornament 0's word as its rows (its
; length 1), volume 15; the AY's registers written (R0-R13 0).
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,#FF
        ld (lastShape),a
        ld hl,Module
        ld a,(Module+headerSamples+1)
        cp #40
        jr c,displacementSet
        ld hl,#FFFF
        ld (lowest),hl
        ld hl,Module+headerPositions ;the patterns' count: the positions' highest +1; their patterns' lowest word
        ld bc,0
patternsCount
        ld a,(hl)
        inc hl
        inc hl
        inc a
        jr z,patternsCounted
        push hl
        push af
        dec a
        call patternLowest
        pop af
        pop hl
        cp c
        jr c,patternsCount
        ld c,a
        jr patternsCount
patternsCounted
        ld a,c
        call patternEntry
        inc hl
        inc hl                  ;the first pattern's place: past the table and its #FFFF
        ld de,(lowest)
        or a
        sbc hl,de               ;the place less the word (an unused pattern's words the module's place then: offset 0)
displacementSet
        ld (displacement),hl
        ld a,(Module+headerDelay)
        ld (delay),a
        ld a,1
        ld (delayCount),a
        ld hl,Module+headerPositions
        ld (positionAt),hl
        ld a,(Module+headerLoop)
        add a,a
        ld e,a
        ld d,0
        add hl,de
        ld (loopAt),hl
        ld hl,(Module+headerPatterns)
        ld de,Module
        add hl,de
        ld (patterns),hl
        ld ix,stateA
        ld b,3
channelInit
        push bc
        ld hl,patternEnd
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld hl,Module+headerSamples
        ld (ix+chSample),l
        ld (ix+chSample+1),h
        xor a
        ld hl,headerOrnaments
        call tableWord
        ld (ix+chOrnament),l
        ld (ix+chOrnament+1),h
        ld (ix+chOrnamentLength),1
        ld (ix+chVolume),15*16
        ld de,channelSize
        add ix,de
        pop bc
        djnz channelInit
        jp shapeOut
patternEnd
        db #FF

; patternEntry: HL pattern A's place in the table (its 3 words; A x6 in a word: the table's end). Spoils AF, DE.
patternEntry
        ld l,a
        ld h,0
        add hl,hl
        ld d,h
        ld e,l
        add hl,hl
        add hl,de               ;x6
        ld de,(Module+headerPatterns)
        add hl,de
        ld de,Module
        add hl,de
        ret
; patternLowest: lowest the lower of it and position A's pattern's words (its place in the table x6 in bytes, as
; nextPosition's). Spoils AF, DE, HL.
patternLowest
        add a,a
        ld l,a
        ld h,0
        add a,a
        add a,l
        ld l,a
        jr nc,lowestPlace
        inc h
lowestPlace
        ld de,(Module+headerPatterns)
        add hl,de
        ld de,Module
        add hl,de
        push bc
        ld b,3
lowestWord
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
lowest equ $+1
        ld hl,#FFFF
        or a
        sbc hl,de
        jr c,lowestKept
        ld (lowest),de
lowestKept
        pop hl
        djnz lowestWord
        pop bc
        ret

; Play plays a quark: at the delay's end (the delay counted again) each channel's row as its skip runs out (channel
; A's pattern's end: the next position first), then the channels' ornaments and samples to the AY.
Play
        ld hl,delayCount
        dec (hl)
        jr nz,playChannels
        ld a,(delay)
        ld (hl),a
        ld ix,stateA
        dec (ix+chSkip)
        jp p,rowB
        inc (ix+chSkip)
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
playChannels
        ld a,#FF
        ld (image+AyMixer),a
        ld ix,stateA
        ld bc,#0801             ;the channel's mixer bits: noise, tone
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
; shapeOut writes the envelope's shape when it changed or a row set it, then the image.
shapeOut
        ld a,(shape)
        ld hl,lastShape
        cp (hl)
        ld (hl),a
        jr nz,shapeSet
        ld a,#FF                ;not written
shapeSet
        ld (image+AyEnvelopeShape),a
; output writes the image to the AY through a copy (OutputChip swaps the channels in place). A retrigger's quark writes
; it twice: first with the channel's tone 0, then with no shape, so the envelope starts again while the tone is 0
; and the tone after it, as Fast Tracker 1.15's player does.
output
        ld hl,retrigger
        ld a,(hl)
        ld (hl),0
outputPass                      ;A the retrigger's tone's place +1, 0 none (kept by the copy)
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld ix,imageOut
        or a
        jp z,OutputChip
        ld hl,imageOut-1
        ld c,a
        add hl,bc               ;B 0 after LDIR
        ld (hl),b
        inc hl
        ld (hl),b               ;the channel's tone 0
        call OutputChip
        ld a,#FF
        ld (image+AyEnvelopeShape),a ;the shape written
        xor a
        jr outputPass

; nextPosition starts the next position (past the last the loop's: setup's bit 7, the loop point): CurrentPosition
; its number, the transposition, the channels' rows its pattern's. Spoils AF, BC, DE, HL.
nextPosition
        ld hl,(positionAt)
        ld a,(hl)
        add a,a
        jr nc,positionSet
        ld hl,Setup
        set 7,(hl)
        ld hl,(loopAt)
        ld a,(hl)
        add a,a
positionSet
        inc hl
        ld c,(hl)
        inc hl
        ld (positionAt),hl
        push af
        ld a,c
        ld (transposition),a
        ld de,-Module-headerPositions-2
        add hl,de
        srl h
        rr l
        ld (CurrentPosition),hl
        pop af
        ld l,a                  ;the pattern's place in its table: x6 in bytes, as the original
        ld h,0
        add a,a
        add a,l
        ld l,a
        jr nc,positionPlace
        inc h
positionPlace
        ld de,(patterns)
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
        ret

; rowNoise takes a row's noise (#EF's byte, rowRead's); #FE, 1.08's retrigger, is no noise but the envelope's shape
; written again (lastShape #FE: none written) and the channel's tone's retrigger (retrigger: its tone's place in the
; image +1, the channel by its state's place; output's). Here, as rowRead's JRs past it reach rowNext no further.
rowNoise
        cp #FE
        jr z,rowRetrigger
        ld (ix+chNoise),a
        jr rowNext
rowRetrigger
        ld (lastShape),a
        ld a,ixl
        sub low stateA          ;0, channelSize, 2*channelSize
        rrca
        rrca
        rrca
        rrca
        and 6                   ;their bits 5-6: 0, 2, 4
        inc a
        ld (retrigger),a
        jr rowNext
        assert (channelSize & #60) == #20 && (2*channelSize & #60) == #40

; rowDue reads the channel's (IX) row when its skip runs out.
rowDue
        dec (ix+chSkip)
        ret p
        inc (ix+chSkip)
; rowRead reads the channel's (IX) row: #00-#1F a sample, #20-#2F the volume, #30 the sample off (the end), #31-#3E
; the envelope's shape (1-14) and its period's base (the next word), #3F no envelope, #40-#5F the rows to skip (the
; end), #60-#CB a note (the end), #CC-#EC an ornament, #ED the slide's step (the next word), #EE the glide's (the next
; byte), #EF the noise or with #FE the retrigger (the next byte: rowNoise), #F0-#FF the delay (the next byte). A note
; or the sample off: the sums from 0, the slide from 0 (its end none; its step 0 but with #ED), with #EE the glide from
; the note before to this one.
rowRead
        ld a,2
        ld (slideKind),a
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
rowNext
        ld a,(hl)
        inc hl
        cp #20
        jp c,rowSample
        cp #30
        jr c,rowVolume
        jp z,rowOff
        cp #3F
        jr c,rowEnvelope
        jr z,rowEnvelopeOff
        cp #60
        jr c,rowSkip
        cp #CC
        jp c,rowNote
        cp #ED
        jp c,rowOrnament
        jr z,rowSlide
        cp #EF
        jr c,rowGlide
        ld a,(hl)
        inc hl
        jr z,rowNoise
        ld (delay),a
        ld (delayCount),a
        jr rowNext
rowGlide
        ld a,(hl)
        inc hl
        ld (ix+chGlide),a
        xor a
        ld (slideKind),a
        jr rowNext
rowSlide
        ld a,(hl)
        inc hl
        ld (ix+chSlideStep),a
        ld a,(hl)
        inc hl
        ld (ix+chSlideStep+1),a
        ld a,1
        ld (slideKind),a
        jr rowNext
rowVolume
        sub #20
        add a,a
        add a,a
        add a,a
        add a,a
        ld (ix+chVolume),a
        jr rowNext
rowEnvelope
        sub #30
        ld (shape),a
        ld a,#FF
        ld (lastShape),a        ;written again
        ld (ix+chEnvelopeOn),a
        ld a,(hl)
        inc hl
        ld (ix+chEnvelope),a
        ld a,(hl)
        inc hl
        ld (ix+chEnvelope+1),a
        jr rowNext
rowEnvelopeOff
        ld (ix+chEnvelopeOn),0
        jr rowNext
rowSkip
        sub #40
        ld (ix+chSkip),a
        jp rowDone
rowSample
        push hl
        ld hl,headerSamples
        call tableWord
        ld de,chSample
        jr partSet
rowOrnament
        sub #CC
        push hl
        ld hl,headerOrnaments
        call tableWord
        xor a
        ld (ix+chOrnamentPlace),a
        ld (ix+chNoiseSum),a
        ld (ix+chNoteSum),a
        ld de,chOrnament
; partSet sets the channel's (IX) ornament or sample (DE its field) from its header at HL: its loop's place, its
; length (+1), its rows. HL the row's place on the stack.
partSet
        push ix
        ex (sp),hl
        add hl,de
        ex de,hl                ;DE the rows' field
        pop hl
        inc hl
        ld a,(hl)
        inc hl
        ld b,(hl)
        inc b
        inc hl
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),b
        inc hl
        ld (hl),a
        pop hl
        jp rowNext
rowNote
        sub #60
        ld c,a
        ld a,(ix+chNote)
        ld (ix+chPrevious),a
transposition equ $+1
        ld a,0
        add a,c
        ld (ix+chNote),a
        ld a,1
        jr rowSound
rowOff
        xor a
rowSound
        ld (ix+chSampleOn),a
        xor a
        ld (ix+chSamplePlace),a
        ld (ix+chSampleNoise),a
        ld (ix+chVolumeSlide),a
        ld (ix+chNoiseSum),a
        ld (ix+chNoteSum),a
        ld (ix+chOrnamentPlace),a
        ld (ix+chToneSum),a
        ld (ix+chToneSum+1),a
        ld (ix+chEnvelopeSum),a
        ld (ix+chEnvelopeSum+1),a
slideKind equ $+1
        ld a,0
        or a
        jr z,glideSet
        xor a
        ld (ix+chSlide),a
        ld (ix+chSlide+1),a
        ld (ix+chSlideEnd),a    ;slideAlways
        ld a,(slideKind)
        dec a
        jr z,rowDone            ;#ED: its step
        xor a
        ld (ix+chSlideStep),a
        ld (ix+chSlideStep+1),a
rowDone
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ret
glideSet                        ;the slide from the note before's period to this one's, its step the glide's
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld a,(ix+chPrevious)
        call periodOf
        push hl
        ld a,(ix+chNote)
        call periodOf
        ex de,hl
        pop hl
        or a
        sbc hl,de
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        ld e,(ix+chGlide)
        ld d,0
        ld a,slideNegative
        jr c,glideStep
        ld hl,0
        sbc hl,de
        ex de,hl
        ld a,slidePositive
glideStep
        ld (ix+chSlideEnd),a
        ld (ix+chSlideStep),e
        ld (ix+chSlideStep+1),d
        ret

; tableWord: HL the word A of the module's table at the offset HL, with the displacement. Spoils AF, DE.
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
        ld de,(displacement)
        add hl,de
        ret
; periodOf: HL note A's period (the index in a byte, as the original). Spoils AF.
periodOf
        add a,a
        ld l,a
        ld h,high NoteTable
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        ret

; channelOut: the channel's (IX) quark: its ornament's row (the place on, at the length the loop's: the note's and
; the noise's additions, summed as its bits say), its sample's when on (the noise: R6 the sample's addition, the
; channel's noise and the ornament's, unmasked, its bit cleared; the tone's addition, its bit cleared; the volume:
; the sample's with its slide, through the volumes' table at the channel's, the envelope's bit with its period less
; the envelope's addition to R11-R12; off: volume 0), the tone (the note with the ornament's addition, the sample's
; addition, the slide till its end; 16 bits). In: B the channel's mixer noise bit, C its tone bit, DE its tone in the
; image. Out: A the volume.
channelOut
        ld (toneAt),de
        ld (mixerBits),bc
        ld a,(ix+chOrnamentPlace)
        cp (ix+chOrnamentLength)
        jr nz,ornamentNext
        ld a,(ix+chOrnamentLoop)
ornamentNext
        ld e,a
        inc a
        ld (ix+chOrnamentPlace),a
        ld a,e
        add a,a                 ;x2 in a byte, as the original
        ld e,a
        ld d,0
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        add hl,de
        ld c,(hl)               ;b0
        inc hl
        ld a,(hl)               ;b1
        add a,(ix+chNoteSum)
        bit 6,c
        jr z,noteSummed
        ld (ix+chNoteSum),a
noteSummed
        ld (ornamentNote),a
        ld a,c
        add a,(ix+chNoiseSum)
        bit 7,c
        jr z,noiseSummed
        ld (ix+chNoiseSum),a
noiseSummed
        ld (ornamentNoise),a
        xor a
        ld (volume),a
        ld a,(ix+chSampleOn)
        or a
        jp z,toneOut
        ld a,(ix+chSamplePlace)
        cp (ix+chSampleLength)
        jr nz,sampleNext
        ld a,(ix+chSampleLoop)
sampleNext
        ld e,a
        inc a
        ld (ix+chSamplePlace),a
        ld l,e
        ld h,0
        ld d,h
        add hl,hl
        add hl,hl
        add hl,de               ;x5
        ld e,(ix+chSample)
        ld d,(ix+chSample+1)
        add hl,de
        ld c,(hl)               ;b0: the noise
        inc hl
        ld a,c
        add a,(ix+chSampleNoise)
        bit 7,c
        jr z,sampleNoiseSummed
        ld (ix+chSampleNoise),a
sampleNoiseSummed
        bit 6,c
        jr nz,noiseOff
        add a,(ix+chNoise)
ornamentNoise equ $+1
        add a,0
        ld (image+AyNoise),a
        ld a,(mixerBits+1)
        call mixerClear
noiseOff
        ld e,(hl)               ;b1-b2: the tone's addition
        inc hl
        ld d,(hl)
        inc hl
        push hl
        ld l,(ix+chToneSum)
        ld h,(ix+chToneSum+1)
        add hl,de
        bit 7,d
        jr z,toneSummed
        ld (ix+chToneSum),l
        ld (ix+chToneSum+1),h
toneSummed
        ld (ix+chAddition),l
        ld (ix+chAddition+1),h
        bit 6,d
        jr nz,toneOff
        ld a,(mixerBits)
        call mixerClear
toneOff
        pop hl
        ld c,(hl)               ;b3: the volume
        inc hl
        ld b,(hl)               ;b4: the envelope's addition
        ld d,(ix+chVolumeSlide)
        bit 5,c
        jr z,volumeSlid
        ld a,1
        bit 4,c
        jr z,slideUp
        ld a,-1
slideUp
        add a,d
        cp 16
        jr nz,slideLow
        dec a
slideLow
        cp -16
        jr nz,slideSet
        inc a
slideSet
        ld (ix+chVolumeSlide),a
        ld d,a
volumeSlid
        ld a,c
        and #0F
        add a,d
        jp p,volumeLow
        xor a
volumeLow
        cp 16
        jr c,volumeIn
        ld a,15
volumeIn
        add a,(ix+chVolume)
        ld e,a
        ld d,0
        ld hl,VolumeTable
        add hl,de
        ld a,(hl)
        ld (volume),a
        ld l,(ix+chEnvelopeSum)
        ld h,(ix+chEnvelopeSum+1)
        ld e,b
        ld a,b
        rla
        sbc a,a
        ld d,a
        add hl,de
        bit 7,c
        jr z,envelopeSummed
        ld (ix+chEnvelopeSum),l
        ld (ix+chEnvelopeSum+1),h
envelopeSummed
        bit 6,c
        jr z,toneOut
        ld a,(ix+chEnvelopeOn)
        or a
        jr z,toneOut
        ex de,hl
        ld l,(ix+chEnvelope)
        ld h,(ix+chEnvelope+1)
        or a
        sbc hl,de
        ld (image+AyEnvelope),hl
        ld hl,volume
        set 4,(hl)
toneOut
ornamentNote equ $+1
        ld a,0
        add a,(ix+chNote)
        call periodOf
        ld e,(ix+chAddition)
        ld d,(ix+chAddition+1)
        add hl,de
        ex de,hl                ;DE the tone
        ld l,(ix+chSlide)
        ld h,(ix+chSlide+1)
        ld c,(ix+chSlideStep)
        ld b,(ix+chSlideStep+1)
        add hl,bc
        ld (ix+chSlide),l
        ld (ix+chSlide+1),h
        ld a,(ix+chSlideEnd)
        or a
        jr z,slideOn            ;slideAlways
        dec a
        ld a,h
        jr z,slideWhileNegative
        cpl
slideWhileNegative
        rla
        jr c,slideOn
        xor a                   ;its end: the slide and its step 0
        ld (ix+chSlide),a
        ld (ix+chSlide+1),a
        ld (ix+chSlideStep),a
        ld (ix+chSlideStep+1),a
        ld h,a
        ld l,a
slideOn
        add hl,de
        ex de,hl
toneAt equ $+1
        ld hl,0
        ld (hl),e
        inc hl
        ld (hl),d
volume equ $+1
        ld a,0
        ret
; mixerClear clears the bit A of the image's mixer. Spoils AF.
mixerClear
        cpl
        push hl
        ld hl,image+AyMixer
        and (hl)
        ld (hl),a
        pop hl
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

; The player's variables: the words' displacement, the patterns' table, the next position's place and the loop's,
; the delay and its count, the positions' count (Start's: the position bar's), the position played (CurrentPosition
; its number: the position bar's list at 0), IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the
; channels' order; bit 7 the loop point), channelOut's mixer bits; the state Init clears (the envelope's shape and the
; one last written, the retrigger's tone, the channels, the image of the AY's registers) and output's copy.
displacement
        dw 0
patterns
        dw 0
positionAt
        dw 0
loopAt
        dw 0
delay
        db 0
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
mixerBits
        dw 0
state
shape
        db 0
lastShape
        db 0
retrigger
        db 0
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
