; PTSPlay, Sergey Bulba's universal PT2 and PT3 player with TurboSound (release 0, 2004-2007, "Specially for AlCo"; his
; "PT2 and PT3 Tools", PTSPlay.asm, the same as ZXAYHOBETA/PTSPlay.asm of Vortex Tracker II), the note and volume
; tables' makers by Ivan Roshin: the PlayPT3 plugin's player, its bytes Bulba's with these options: the loop checked, IY
; given back at ERR_NR, the channels in the order of setup's bits 2-3 (../common/view.asm's c), no identifier and no
; position counter, the second AY's channels made at the start as a copy of the first's; the entries Init, Play, Mute.
; It plays PT3 modules of each version (the note and volume tables made for the module's), the two ways of PT3's
; portamento (3xxx: up to 3.5, from 3.6), 3.7's special commands 1.xx and 2.xx, any delay (1 and 2 too), TurboSound
; (two PT3 modules; 3.7's TurboSound of one) and PT2 modules (their positions' list ending with #FF). The code changes
; itself: it runs in RAM (Init patches in PT2's or PT3's instructions, "patched": assembled as PT3's). The variables
; lie past the code, from Bars+#100 (../common/analyzer.asm): each AY's (chipVars: vars1, vars2), the volume and note
; tables; the note table (NoteTable) is the analyzer's too.
; The entry points: Init starts the module at ModuleAddress (QC patches it) with the second at SecondModule for
; TurboSound (bits 4-5 of setup %01), initModule the ones at HL and DE: a PT3 module, or a PT2 one with setup's bit 1
; set (pts.asm's Kind, through the view); Play plays one quark (call it 50 times a second) and Mute silences the AYs.
; In TurboSound the analyzer reads the first AY. A single module uses the selected AY. Setup: bit 0 = 1 to play
; without looping; at each loop point bit 7
; is set (bit 6 for the second module of TurboSound; with bit 0 the AY muted, checkLoop); CurrentPosition points to the
; current position in the module (the first AY's). PTSPlay works through IY (vars1+indexBias, vars2+indexBias): Init and
; Play disable the interrupts meanwhile (the ROM's IM 1 handler needs IY at ERR_NR) and enable them after.
Init
ModuleAddress equ $+1
        ld hl,DefaultModule
SecondModule equ $+1
        ld de,0
initModule
        di
        call initPlayer
        jr enable
Play
        di
        call playQuark
        call writeAy
enable
        ei
        jr firstAy
Mute
        call muteAy
firstAy
        ld a,(IsTurboSound)
        or a
        ret z
        ld bc,ports.AyRegister
        ld a,#FF                ;the first AY
        out (c),a
        ret
Setup
        db 0

; The variables of a channel (offsets; IX at them in channelRegisters, decodeIx past them in decodeChannel); a note
; resets the first 12 (resetChannel).
indexBias           equ 100     ;IX and IY point 100 bytes into the module's header and a chip's variables (their
                                ;displacements -128..127)
decodeIx            equ 12      ;IX's place in a channel's variables while its pattern is decoded
chOrnamentPos       equ 0
chSamplePos         equ 1
chAmplitudeSlide    equ 2
chNoiseSlide        equ 3
chEnvelopeSlide     equ 4
chToneSlideCount    equ 5
chToneSlide         equ 6
chToneAcc           equ 8
chOnOffCount        equ 10
chOnTime            equ 11
chOffTime           equ 12
chOrnament          equ 13
chSample            equ 15
chNoteSkip          equ 17
chNote              equ 18
chSlideToNote       equ 19
chEnvelopeOn        equ 20
chFlags             equ 21
                        ;bit 0: enabled, bit 2: simple glissando
chToneSlideDelay    equ 22
chToneSlideStep     equ 23
chToneDelta         equ 25
chNoteSkipCount     equ 27
chVolume            equ 28
chSize              equ 29

; The AY's registers (offsets in ayRegisters): ../common/output.asm's Ay*.

; The PT3 module's header (IX at pt3Delay while Init reads it) and the PT2 one's.
pt3Version          equ 13      ;"ProTracker 3.x"'s digit
pt3TurboMark        equ 98      ;3.7's TurboSound: the second module's mark
pt3NoteTable        equ 99
pt3Delay            equ 100
pt3Loop             equ 102
pt3Patterns         equ 103
pt3Samples          equ 105
pt3Ornaments        equ 169
pt2Ornaments        equ 67
pt2Patterns         equ 99
pt2Positions        equ 131

checkLoop
        ld hl,Setup
        bit 0,(iy-indexBias+chipVars.chipNumber)
        jr z,loopFirst
        set 6,(hl)
        jr loopCheck
loopFirst
        set 7,(hl)
loopCheck
        bit 0,(hl)
        ret z
        pop hl
        inc (iy-indexBias+chipVars.delayCount)
        inc (iy-indexBias+chipVars.channelA+chNoteSkipCount)
        xor a
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeA),a
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeB),a
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeC),a
        ret

muteAy
        ld hl,#00FF             ;the mixers #FF, the volumes 0, the I/O ports outputs (the 128 ROM's
        ld de,0                 ;RS232 and keypad write R14, R7 as its reset and PLAY leave it); playChip
        ld (vars1+chipVars.ayRegisters+AyMixer),hl ;builds the mixer anew
        ld (vars1+chipVars.ayRegisters+AyVolumeB),de
        ld a,(IsTurboSound)     ;the second AY's only with it: else its registers are the volume table's row 0
        and a                   ;(volumeTable), all 0 (a PT2 channel's volume 0)
        jr z,muteWrite
        ld (vars2+chipVars.ayRegisters+AyMixer),hl
        ld (vars2+chipVars.ayRegisters+AyVolumeB),de
muteWrite
        jp writeAy

; initPlayer starts the module at HL (TurboSound's second at DE).
initPlayer
        push de
        push hl
        ld hl,vars
        ld (hl),0
        ld de,vars+1
        ld bc,varsZeroEnd-vars-1
        ldir
        inc hl
        ld (vars1+chipVars.patternA),hl ;a pointer to a zero
        ld (vars2+chipVars.patternA),hl

        pop hl
        ld iy,vars1+indexBias
        ld a,(Setup)
        and 2
        jp nz,initPt2Chips

        call initPt3
        ld hl,(sampleConverted-sampleConvert-2)*256+#18
        ld (sampleConvert),hl
        ld a,#BA
        ld (ornamentCp),a
        ld (sampleCp),a
        ld a,#7B
        ld (ornamentLd),a
        ld (sampleLd),a
        ld a,#87
        ld (sampleStep),a
        pop hl
        ;the version and the note table: the first module's
        ld a,(ix+pt3Version-pt3Delay) ;the version's digit
        sub #30
        jr c,unknownVersion
        cp 10
        jr c,setVersion
unknownVersion
        ld a,6
setVersion
        ld (Version),a
        push af                 ;the volume table's version
        cp 4
        ld a,(ix+pt3NoteTable-pt3Delay) ;the note table's number
        rla
        and 7
        push af                 ;the note table's number

        ld iy,vars2+indexBias
        ld a,(Setup)
        and 48
        jr z,initPt3Tables
        cp 16
        jr z,twoPt3
        ld a,(ix+pt3TurboMark-pt3Delay) ;3.7's TurboSound mark (not a space: pts.asm's aloneTurbo checked it before
        ld hl,vars1                     ;it set the mode)
        ld de,vars2
        ld bc,chipVars
        ldir
        set 1,(iy-indexBias+chipVars.chipNumber)
        ld c,a
        add a,a
        add a,c
        sub 2
        ld (alCoSub),a
        jr alCoTs
twoPt3
        call secondIn
        call initPt3
        call firstIn
alCoTs
        set 0,(iy-indexBias+chipVars.chipNumber)
        ld a,(TurboMark)
        cp "1"                  ;decode both parts on one AY, so either can set the tempo
        jr z,initPt3Tables
        ld a,1
        ld (IsTurboSound),a

initPt3Tables
        ld bc,decodePt3
        ld hl,0
        ld de,pt3EmptyOrnament
        jr initTables

initPt2Chips
        call initPt2
        ld hl,#51CB
        ld (sampleConvert),hl
        ld a,#BB
        ld (ornamentCp),a
        ld (sampleCp),a
        ld a,#7A
        ld (ornamentLd),a
        ld (sampleLd),a
        ld a,#80
        ld (sampleStep),a
        pop hl
        ld a,5
        ld (Version),a
        push af
        ld a,2
        push af
                         ;(PTSPlay's TurboSound of two PT2s gone: pts.asm sets no TurboSound for PT2)
initPt2Tables
        ld bc,decodePt2
        ld hl,#8687
        ld de,pt2EmptyOrnament

initTables

        ld iy,sysvars.ERR_NR

        ld (decoder),bc
        ld (positionCalc),hl
        push de

        ;the tone tables unpacked (Ivan Roshin's)
        ld de,packedToneTables
        ld bc,toneTables+(2*49)-1
unpackTone
        ld a,(de)
        inc de
        cp 15*2
        jr nc,toneDelta
        ld h,a
        ld a,(de)
        ld l,a
        inc de
        jr storeTone
toneDelta
        push de
        ld d,0
        ld e,a
        add hl,de
        add hl,de
        pop de
storeTone
        ld a,h
        ld (bc),a
        dec bc
        ld a,l
        ld (bc),a
        dec bc
        sub #F8*2
        jr nz,unpackTone

        inc a
        ld (vars1+chipVars.delayCount),a
        ld (vars2+chipVars.delayCount),a
        ld hl,#F001             ;H the volume, L the rows' skip count
        ld (vars1+chipVars.channelA+chNoteSkipCount),hl
        ld (vars1+chipVars.channelB+chNoteSkipCount),hl
        ld (vars1+chipVars.channelC+chNoteSkipCount),hl
        pop hl
        ld (vars1+chipVars.channelA+chOrnament),hl
        ld (vars1+chipVars.channelB+chOrnament),hl
        ld (vars1+chipVars.channelC+chOrnament),hl
        ld hl,vars1+chipVars.channelA ;the second AY's channels as the first's (zeros in both till here; QC's: Bulba's
        ld de,vars2+chipVars.channelA ;stores them as the first's)
        ld bc,chipVars.moduleBase-chipVars.channelA
        ldir

        pop af

        ;the note table (Ivan Roshin's maker): A the table's number*2 and the version's bit (1: 3.xx..3.4r; 0:
        ;3.4x..3.6x, Vortex Tracker II 1.0)

        ld hl,noteTableData
        ld d,0
        add a,a
        ld e,a
        add hl,de
        ld e,(hl)
        inc hl
        srl e
        sbc a,a
        and #A7                 ;#00 (nop) or #A7 (and a)
        ld (noteRound),a
        ex de,hl
        ld bc,toneTables
        add hl,bc

        ld a,(de)
        add a,toneCorrections
        ld c,a
        adc a,toneCorrections/256
        sub c
        ld b,a
        push bc
        ld de,NoteTable
        push de

        ld b,12
noteLoop
        push bc
        ld c,(hl)
        inc hl
        push hl
        ld b,(hl)

        push de
        ex de,hl
        ld de,23
        ld ixh,8

octaveLoop
        srl b
        rr c
noteRound
        db #19                  ;and a or nop (patched)
        ld a,c
        adc a,d                 ;adc a,0
        ld (hl),a
        inc hl
        ld a,b
        adc a,d
        ld (hl),a
        add hl,de
        dec ixh
        jr nz,octaveLoop

        pop de
        inc de
        inc de
        pop hl
        inc hl
        pop bc
        djnz noteLoop

        pop hl
        pop de

        ld a,e
        cp tcOld1
        jr nz,correctNotes
        ld a,#FD
        ld (NoteTable+#2E),a

correctNotes
        ld a,(de)
        and a
        jr z,notesDone
        rra
        push af
        add a,a
        ld c,a
        add hl,bc
        pop af
        jr nc,correctNote
        dec (hl)
        dec (hl)
correctNote
        inc (hl)
        and a
        sbc hl,bc
        inc de
        jr correctNotes

notesDone

        pop af

        ;the volume table (Ivan Roshin's maker): A the version (0..4: 3.xx..3.4x; 5 and on: 2.x, 3.5x..3.6x,
        ;Vortex Tracker II 1.0)

        cp 5
        ld hl,#11
        ld d,h
        ld e,h
        ld a,#17
        jr nc,setVolumeRound
        dec l
        ld e,l
        xor a
setVolumeRound
        ld (volumeRound),a

        ld ix,volumeTable+16

        ld c,#F
volumeRow
        push hl

        add hl,de
        ex de,hl
        sbc hl,hl

        ld b,#10
volumeStep
        ld a,l
volumeRound
        db #7D
        ld a,h
        adc a,0
        ld (ix),a
        inc ix
        add hl,de
        djnz volumeStep

        pop hl
        ld a,e
        cp #77
        jr nz,nextVolumeRow
        inc e
nextVolumeRow
        dec c
        jr nz,volumeRow

        jp writeAy

initPt3
        call setModuleBase
        push hl
        ld de,pt3Delay
        add hl,de
        ld a,(hl)
        ld (iy-indexBias+chipVars.delay),a
        push hl
        pop ix
        add hl,de               ;+200: the positions' list less 1
        call setPositionPointer
        ld e,(ix+pt3Loop-pt3Delay)
        inc hl

        add hl,de
        call setLoopPosition
        pop de
        ld l,(ix+pt3Patterns-pt3Delay)
        ld h,(ix+pt3Patterns+1-pt3Delay)
        add hl,de
        call setPatterns
        ld hl,pt3Ornaments
        add hl,de
        call setOrnamentPointers
        ld hl,pt3Samples
        add hl,de

setSamplePointers
        ld (iy-indexBias+chipVars.samplePointers),l
        ld (iy-indexBias+chipVars.samplePointers+1),h
        ret

initPt2
        ld a,(hl)
        ld (iy-indexBias+chipVars.delay),a
        push hl
        push hl
        push hl
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        call setSamplePointers
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        and a
        sbc hl,de
        call setModuleBase
        pop hl
        ld de,pt2Ornaments
        add hl,de
        call setOrnamentPointers
        ld e,pt2Patterns-pt2Ornaments
        add hl,de
        ld c,(hl)
        inc hl
        ld b,(hl)
        ld e,pt2Positions-1-(pt2Patterns+1)
        add hl,de
        call setPositionPointer
        ld e,a
        inc hl

        add hl,de
        call setLoopPosition
        pop hl
        add hl,bc

setPatterns
        ld (iy-indexBias+chipVars.patterns),l
        ld (iy-indexBias+chipVars.patterns+1),h
        ret

setModuleBase
        ld (iy-indexBias+chipVars.moduleBase),l
        ld (iy-indexBias+chipVars.moduleBase+1),h
        ret

setOrnamentPointers
        ld (iy-indexBias+chipVars.ornamentPointers),l
        ld (iy-indexBias+chipVars.ornamentPointers+1),h
        ret

setPositionPointer
        ld (iy-indexBias+chipVars.positionPointer),l
        ld (iy-indexBias+chipVars.positionPointer+1),h
        ret

setLoopPosition
        ld (iy-indexBias+chipVars.loopPosition),l
        ld (iy-indexBias+chipVars.loopPosition+1),h
        ret

setEnvelopeBase
        ld (iy-indexBias+chipVars.envelopeBase),l
        ld (iy-indexBias+chipVars.envelopeBase+1),h
        ret

setEnvelopeSlide
        ld (iy-indexBias+chipVars.envelopeSlide),l
        ld (iy-indexBias+chipVars.envelopeSlide+1),h
        ret

channelIx
        push iy
        pop ix
        add ix,de
        ret

decodeChannel
        call channelIx
decoder equ $+1
        jp #C3C3

; The PT2 pattern's decoder.
decodePt2Sample
        call sampleAddress
        jr decodePt2Loop

decodePt2EnvelopeOff
        ld (ix-decodeIx+chEnvelopeOn),a
        jr decodePt2Loop

decodePt2Envelope
        ld (ix-decodeIx+chEnvelopeOn),16
        ld (iy-indexBias+chipVars.ayRegisters+AyEnvelopeShape),a
        ld a,(bc)
        inc bc
        ld l,a
        ld a,(bc)
        inc bc
        ld h,a
        call setEnvelopeBase
        jr decodePt2Loop

decodePt2Ornament
        call setOrnament
        jr decodePt2Loop

decodePt2Skip
        inc a
        ld (ix-decodeIx+chNoteSkip),a
        jr decodePt2Loop

decodePt2Volume
        rrca
        rrca
        rrca
        rrca
        ld (ix-decodeIx+chVolume),a
        jr decodePt2Loop

decodePt2Delay
        call cmdDelay
        jr decodePt2Loop

decodePt2Glissando
        set 2,(ix-decodeIx+chFlags)
        inc a
        ld (ix-decodeIx+chToneSlideDelay),a
        ld (ix-decodeIx+chToneSlideCount),a
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chToneSlideStep),a
        add a,a
        sbc a,a
        ld (ix-decodeIx+chToneSlideStep+1),a
        scf
        jr decodePt2Next

decodePt2
        and a

decodePt2Next
        ex af,af'

decodePt2Loop
        ld a,(bc)
        inc bc
        add a,#20
        jr z,decodePt2Release
        jr c,decodePt2Sample
        add a,96
        jr c,decodePt2Note
        inc a
        jr z,decodePt2EnvelopeOff
        add a,15
        jp z,decodeDone
        jr c,decodePt2Envelope
        add a,#10
        jr c,decodePt2Ornament
        add a,#40
        jr c,decodePt2Skip
        add a,#10
        jr c,decodePt2Volume
        inc a
        jr z,decodePt2Delay
        inc a
        jr z,decodePt2Glissando
        inc a
        jr z,decodePt2Portamento
        inc a
        jr z,decodePt2Stop
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chNoiseSlide),a
        jr decodePt2Loop

decodePt2Portamento
        res 2,(ix-decodeIx+chFlags)
        ld a,(bc)
        inc bc
        inc bc                  ;the module's delta skipped (the sound right)
        inc bc
        scf
        jr decodePt2Next

decodePt2Stop
        ld (ix-decodeIx+chToneSlideCount),a
        jr decodePt2Loop

decodePt2Release
        ld (ix-decodeIx+chFlags),a
        jr decodePt2Done

decodePt2Note
        ld l,a
        ld a,(ix-decodeIx+chNote)
        ld (prevNote),a
        ld (ix-decodeIx+chNote),l
        xor a
        ld (ix-decodeIx+chToneSlideCount),a
        set 0,(ix-decodeIx+chFlags)
        ex af,af'
        jr nc,pt2NoGlissando
        bit 2,(ix-decodeIx+chFlags)
        jr nz,pt2NoPortamento
        ld (portamentoStep),a
        add a,a
        sbc a,a
        ex af,af'
        ld h,a
        ld l,a
        inc a
        call setPortamento
        ld a,(portamentoStep)
        or a
        jr nz,pt2NoPortamento
        ld (ix-decodeIx+chToneDelta+1),#7F ;step 0: never there, the note before going on either way (PT2.TXT's
                                ;player takes the step off the distance till it is past; slideReached's slide >= delta,
                                ;the higher note's next quark, was PT3's alone)
pt2NoPortamento
        ld (ix-decodeIx+chToneSlideCount),1
pt2NoGlissando
        xor a

decodePt2Done
        ld (ix-decodeIx+chSamplePos),a
        ld (ix-decodeIx+chOrnamentPos),a
        ld (ix-decodeIx+chToneSlide),a
        ld (ix-decodeIx+chToneSlide+1),a
        jp decodeDone

; The PT3 pattern's decoder.
maxCommands equ 16              ;a line's commands put on the stack at most (a module's line has one or two)
decodeOrnamentSample
        ld (ix-decodeIx+chEnvelopeOn),0
        call setOrnament
setSample
        ld a,(bc)
        inc bc
        rrca

decodeSample
        call sampleAddress
        jr decodeLoop

decodeVolume
        rrca
        rrca
        rrca
        rrca
        ld (ix-decodeIx+chVolume),a
        jr decodeNext

decodeEnvelopeOff
        ld (ix-decodeIx+chEnvelopeOn),a
        ld (ix-decodeIx+chOrnamentPos),a
        jr decodeNext

decodeSkipOrEnvelope
        dec a
        jr nz,decodeEnvelope
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chNoteSkip),a
        jr decodeNext

decodeEnvelope
        call setEnvelope
        jr decodeNext

decodeOrnament
        call setOrnament
        jr decodeLoop

decodeEnvelopeSample
        ld (ix-decodeIx+chEnvelopeOn),a
        ld (ix-decodeIx+chOrnamentPos),a
        call nz,setEnvelope
        jr setSample

decodePt3
        ld hl,-2*maxCommands
        add hl,sp
        ld (commandsFloor),hl
        ld a,(ix-decodeIx+chNote)
        ld (prevNote),a
        ld l,(ix-decodeIx+chToneSlide)
        ld h,(ix-decodeIx+chToneSlide+1)
        ld (prevSlide),hl

decodeLoop
        ld de,#2010
decodeNext
        ld a,(bc)
        inc bc
        add a,e
        jr c,decodeOrnamentSample
        add a,d
        jr z,decodeDone
        jr c,decodeSample
        add a,e
        jr z,decodeRelease
        jr c,decodeVolume
        add a,e
        jr z,decodeEnvelopeOff
        jr c,decodeSkipOrEnvelope
        add a,96
        jr c,decodeNote
        add a,e
        jr c,decodeOrnament
        add a,d
        jr c,decodeNoise
        add a,e
        jr c,decodeEnvelopeSample
        add a,a
        ld e,a
        ld hl,commands+#FF20-#2000
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
commandsFloor equ $+1
        ld hl,#3131
        or a
        sbc hl,sp
        jr nc,decodeLoop        ;maxCommands put already: the rest of a spoilt module's run of them not done
        push de                 ;(a cut module, zeros after its end: the stack went down over the loader and PAGES)
        jr decodeLoop

decodeNoise
        ld (iy-indexBias+chipVars.noiseBase),a
        jr decodeNext

decodeRelease
        res 0,(ix-decodeIx+chFlags)
        jr resetChannel

decodeNote
        ld (ix-decodeIx+chNote),a
        set 0,(ix-decodeIx+chFlags)
        xor a

resetChannel
        ld (resetSp),sp
        ld sp,ix
        ld h,a
        ld l,a
        push hl
        push hl
        push hl
        push hl
        push hl
        push hl
resetSp equ $+1
        ld sp,#3131

decodeDone
        ld a,(ix-decodeIx+chNoteSkip)
        ld (ix-decodeIx+chNoteSkipCount),a
        ret

cmdPortamento
        ld a,(bc)
        inc bc
        ;the module's tone delta skipped (it can't be right after PT3's compiling)
        inc bc
        inc bc
        ex af,af'
        ld a,(bc)               ;the tone's step, signed
        inc bc
        ld (portamentoStep),a
        ld a,(bc)
        inc bc
        and a
        ex af,af'
        ld l,(ix-decodeIx+chToneSlide)
        ld h,(ix-decodeIx+chToneSlide+1)

; setPortamento sets the portamento: A the delay, A' the step's high byte (ZF': it is 0), HL the tone's slide so far.

setPortamento
        res 2,(ix-decodeIx+chFlags)
        ld (ix-decodeIx+chToneSlideDelay),a
        ld (ix-decodeIx+chToneSlideCount),a
        push hl
        ld de,NoteTable
        ld a,(ix-decodeIx+chNote)
        ld (ix-decodeIx+chSlideToNote),a
        add a,a
        ld l,a
        ld h,0
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        push hl
prevNote equ $+1
        ld a,#3E
        ld (ix-decodeIx+chNote),a
        add a,a
        ld l,a
        ld h,0
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        pop hl
        sbc hl,de
        ld (ix-decodeIx+chToneDelta),l
        ld (ix-decodeIx+chToneDelta+1),h
        pop de
Version equ $+1
        ld a,#3E
        cp 6
        jr c,oldPortamento      ;3.5 and before: the old 3xxx
prevSlide equ $+1
        ld de,#1111
        ld (ix-decodeIx+chToneSlide),e
        ld (ix-decodeIx+chToneSlide+1),d
portamentoStep equ $+1
oldPortamento
        ld a,#3E
        ex af,af'
        jr z,portamentoSign
        ex de,hl
portamentoSign
        sbc hl,de
        jp p,setToneStep
        cpl
        ex af,af'
        neg
        jr nz,stepNegated
        ex af,af'
        inc a                   ;the low byte 0: the high one's -, not its CPL (else step 0 is #FF00, 256 a quark;
        ex af,af'               ;Vortex Tracker II's -step, a PT3's 3x00 up the new note a quark on)
stepNegated
        ex af,af'
setToneStep
        ld (ix-decodeIx+chToneSlideStep+1),a
        ex af,af'
        ld (ix-decodeIx+chToneSlideStep),a
        ld (ix-decodeIx+chOnOffCount),0
        ret

cmdGlissando
        set 2,(ix-decodeIx+chFlags)
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chToneSlideDelay),a
        and a
        jr nz,glissandoCount
        ld a,(Version)          ;3.7 and on
        cp 7
        sbc a,a
        inc a
glissandoCount
        ld (ix-decodeIx+chToneSlideCount),a
        ld a,(bc)
        inc bc
        ex af,af'
        ld a,(bc)
        inc bc
        jr setToneStep

cmdSamplePos
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chSamplePos),a
        ret

cmdOrnamentPos
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chOrnamentPos),a
        ret

cmdVibrato
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chOnTime),a
        ld (ix-decodeIx+chOnOffCount),a
        ld a,(bc)
        inc bc
        ld (ix-decodeIx+chOffTime),a
        xor a
        ld (ix-decodeIx+chToneSlideCount),a
        ld (ix-decodeIx+chToneSlide),a
        ld (ix-decodeIx+chToneSlide+1),a
        ret

cmdEnvelopeSlide
        ld a,(bc)
        inc bc
        ld (iy-indexBias+chipVars.envelopeDelay),a
        ld (iy-indexBias+chipVars.envelopeDelayCount),a
        ld a,(bc)
        inc bc
        ld l,a
        ld a,(bc)
        inc bc
        ld h,a
        ld (iy-indexBias+chipVars.envelopeSlideAdd),l
        ld (iy-indexBias+chipVars.envelopeSlideAdd+1),h
        ret

cmdDelay
        ld a,(bc)
        inc bc
        ld (iy-indexBias+chipVars.delay),a
        ld hl,vars2+chipVars.chipNumber ;3.7's TurboSound: both AYs'
        bit 1,(hl)
        ret z
        ld (vars1+chipVars.delay),a
        ld (vars1+chipVars.delayCount),a
        ld (vars2+chipVars.delay),a
        ret

setEnvelope
        ld (ix-decodeIx+chEnvelopeOn),e
        ld (iy-indexBias+chipVars.ayRegisters+AyEnvelopeShape),a
        ld a,(bc)
        inc bc
        ld h,a
        ld a,(bc)
        inc bc
        ld l,a
        call setEnvelopeBase
        xor a
        ld (ix-decodeIx+chOrnamentPos),a
        ld (iy-indexBias+chipVars.envelopeDelayCount),a
        ld h,a
        ld l,a
        jp setEnvelopeSlide

setOrnament
        add a,a
        ld e,a
        ld d,0
        ld (ix-decodeIx+chOrnamentPos),d
        ld l,(iy-indexBias+chipVars.ornamentPointers)
        ld h,(iy-indexBias+chipVars.ornamentPointers+1)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld l,(iy-indexBias+chipVars.moduleBase)
        ld h,(iy-indexBias+chipVars.moduleBase+1)
        add hl,de
        ld (ix-decodeIx+chOrnament),l
        ld (ix-decodeIx+chOrnament+1),h
cmdNop
        ret

sampleAddress
        add a,a
        ld e,a
        ld d,0
        ld l,(iy-indexBias+chipVars.samplePointers)
        ld h,(iy-indexBias+chipVars.samplePointers+1)
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld l,(iy-indexBias+chipVars.moduleBase)
        ld h,(iy-indexBias+chipVars.moduleBase+1)
        add hl,de
        ld (ix-decodeIx+chSample),l
        ld (ix-decodeIx+chSample+1),h
        ret

; The commands' routines, all 16 (a broken PT3 module's unknown ones do nothing).
commands
        dw cmdNop
        dw cmdGlissando
        dw cmdPortamento
        dw cmdSamplePos
        dw cmdOrnamentPos
        dw cmdVibrato
        dw cmdNop
        dw cmdNop
        dw cmdEnvelopeSlide
        dw cmdDelay
        dw cmdNop
        dw cmdNop
        dw cmdNop
        dw cmdNop
        dw cmdNop
        dw cmdNop

channelRegisters
        call channelIx
        xor a
        ld (channelVolume),a
        bit 0,(ix+chFlags)
        push hl
        jp z,channelDone
        ld (channelSp),sp
        ld l,(ix+chOrnament)
        ld h,(ix+chOrnament+1)
        ld sp,hl
        pop de
        ld h,a
        ld a,(ix+chOrnamentPos)
        ld l,a
        add hl,sp
        inc a
ornamentCp
        cp d                    ;patched: cp e (PT2)
        jr c,ornamentPosSet
ornamentLd
        ld a,e                  ;patched: ld a,d (PT2)
ornamentPosSet
        ld (ix+chOrnamentPos),a
        ld a,(ix+chNote)
        add a,(hl)
        jp p,notePositive
        xor a
notePositive
        cp 96
        jr c,noteInRange
        ld a,95
noteInRange
        add a,a
        ex af,af'
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld sp,hl
        pop de
        ld h,0
        ld a,(ix+chSamplePos)
        ld b,a
        add a,a
sampleStep
        add a,a                 ;patched: add a,b (PT2)
        ld l,a
        add hl,sp
        ld sp,hl
        ld a,b
        inc a
sampleCp
        cp d                    ;patched: cp e (PT2)
        jr c,samplePosSet
sampleLd
        ld a,e                  ;patched: ld a,d (PT2)
samplePosSet
        ld (ix+chSamplePos),a
        pop bc
        pop hl

; A PT2 sample's row made a PT3 one's (PT3: jumped over).
sampleConvert
        jr sampleConverted      ;patched: bit 2,c (PT2)
        ld h,b
        jr nz,pt2ToneUp
        ex de,hl
        and a
        sbc hl,hl
        sbc hl,de
pt2ToneUp
        ld d,c
        rr c
        sbc a,a
        cpl
        and #3E
        rr c
        rr b
        and c
        ld c,a
        ld a,b
        rra
        rra
        rr d
        rra
        and #9F
        ld b,a

sampleConverted
        ld e,(ix+chToneAcc)
        ld d,(ix+chToneAcc+1)
        add hl,de
        bit 6,b
        jr z,toneAccDone
        ld (ix+chToneAcc),l
        ld (ix+chToneAcc+1),h
toneAccDone
        ex de,hl
        ex af,af'
        add a,NoteTable
        ld l,a
        adc a,NoteTable/256
        sub l
        ld h,a
        ld sp,hl
        pop hl
        add hl,de
        ld e,(ix+chToneSlide)
        ld d,(ix+chToneSlide+1)
        add hl,de
channelSp equ $+1
        ld sp,#3131
        ex (sp),hl
        xor a
        or (ix+chToneSlideCount)
        jr z,amplitudeSlide
        dec (ix+chToneSlideCount)
        jr nz,amplitudeSlide
        ld a,(ix+chToneSlideDelay)
        ld (ix+chToneSlideCount),a
        ld l,(ix+chToneSlideStep)
        ld h,(ix+chToneSlideStep+1)
        ld a,h
        add hl,de
        ld (ix+chToneSlide),l
        ld (ix+chToneSlide+1),h
        bit 2,(ix+chFlags)
        jr nz,amplitudeSlide
        ld e,(ix+chToneDelta)
        ld d,(ix+chToneDelta+1)
        and a
        jr z,slideReached
        ex de,hl
slideReached
        sbc hl,de
        jp m,amplitudeSlide
        ld a,(ix+chSlideToNote)
        ld (ix+chNote),a
        xor a
        ld (ix+chToneSlideCount),a
        ld (ix+chToneSlide),a
        ld (ix+chToneSlide+1),a
amplitudeSlide
        ld a,(ix+chAmplitudeSlide)
        bit 7,c
        jr z,amplitudeKeep
        bit 6,c
        jr z,amplitudeDown
        cp 15
        jr z,amplitudeKeep
        inc a
        jr amplitudeSave
amplitudeDown
        cp -15
        jr z,amplitudeKeep
        dec a
amplitudeSave
        ld (ix+chAmplitudeSlide),a
amplitudeKeep
        ld l,a
        ld a,b
        and 15
        add a,l
        jp p,amplitudePositive
        xor a
amplitudePositive
        cp 16
        jr c,volumeLookup
        ld a,15
volumeLookup
        or (ix+chVolume)
        add a,volumeTable
        ld l,a
        adc a,volumeTable/256
        sub l
        ld h,a
        ld a,(hl)
envelopeFlag
        bit 0,c
        jr nz,noEnvelope
        or (ix+chEnvelopeOn)
noEnvelope
        ld (channelVolume),a
        bit 7,b
        ld a,c
        jr z,noiseSlide
        rla
        rla
        sra a
        sra a
        sra a
        add a,(ix+chEnvelopeSlide) ;(the bug below)
        bit 5,b
        jr z,envelopeAccDone
        ld (ix+chEnvelopeSlide),a
envelopeAccDone
        add a,(iy-indexBias+chipVars.envelopeAdd) ;PT3's bug kept: a byte where a word is due
        ld (iy-indexBias+chipVars.envelopeAdd),a
        jr mixer
noiseSlide
        rra
        add a,(ix+chNoiseSlide)
        ld (iy-indexBias+chipVars.noiseAdd),a
        bit 5,b
        jr z,mixer
        ld (ix+chNoiseSlide),a
mixer
        ld a,b
        rra
        and #48
channelDone
        or (iy-indexBias+chipVars.ayRegisters+AyMixer)
        rrca
        ld (iy-indexBias+chipVars.ayRegisters+AyMixer),a
        pop hl
        xor a
        or (ix+chOnOffCount)
        ret z
        dec (ix+chOnOffCount)
        ret nz
        xor (ix+chFlags)
        ld (ix+chFlags),a
        rra
        ld a,(ix+chOnTime)
        jr c,setOnOffCount
        ld a,(ix+chOffTime)
setOnOffCount
        ld (ix+chOnOffCount),a
        ret

playChip
        xor a
        ld (iy-indexBias+chipVars.envelopeAdd),a
        ld (iy-indexBias+chipVars.ayRegisters+AyMixer),a
        dec a
        ld (iy-indexBias+chipVars.ayRegisters+AyEnvelopeShape),a
        dec (iy-indexBias+chipVars.delayCount)
        jp nz,channelsToAy
        dec (iy-indexBias+chipVars.channelA+chNoteSkipCount)
        jr nz,decodeB
        ld c,(iy-indexBias+chipVars.patternA)
        ld b,(iy-indexBias+chipVars.patternA+1)
        ld a,(bc)
        and a
        jr nz,decodeA
        ld d,a
        ld (iy-indexBias+chipVars.noiseBase),a
        ld l,(iy-indexBias+chipVars.positionPointer)
        ld h,(iy-indexBias+chipVars.positionPointer+1)
        inc hl
        ld a,(hl)
        inc a
        jr nz,setPosition

        call checkLoop

        ld l,(iy-indexBias+chipVars.loopPosition)
        ld h,(iy-indexBias+chipVars.loopPosition+1)
        ld a,(hl)
        inc a
setPosition
        call setPositionPointer
        dec a
        bit 1,(iy-indexBias+chipVars.chipNumber)
        jr z,notAlCo
alCoSub equ $+1
        sub #D6
        cpl
notAlCo
positionCalc
        nop                     ;patched: add a,a (PT2)
        nop                     ;patched: add a,(hl) (PT2)
        add a,a
        ld e,a
        rl d

        ld l,(iy-indexBias+chipVars.patterns)
        ld h,(iy-indexBias+chipVars.patterns+1)
        add hl,de
        ld e,(iy-indexBias+chipVars.moduleBase)
        ld d,(iy-indexBias+chipVars.moduleBase+1)
        ld (playSp),sp
        ld sp,hl
        pop hl
        add hl,de
        ld b,h
        ld c,l
        pop hl
        add hl,de
        ld (iy-indexBias+chipVars.patternB),l
        ld (iy-indexBias+chipVars.patternB+1),h
        pop hl
        add hl,de
        ld (iy-indexBias+chipVars.patternC),l
        ld (iy-indexBias+chipVars.patternC+1),h
playSp equ $+1
        ld sp,#3131
decodeA
        ld de,chipVars.channelA+decodeIx-indexBias
        call decodeChannel
        ld (iy-indexBias+chipVars.patternA),c
        ld (iy-indexBias+chipVars.patternA+1),b

decodeB
        dec (iy-indexBias+chipVars.channelB+chNoteSkipCount)
        jr nz,decodeC
        ld de,chipVars.channelB+decodeIx-indexBias
        ld c,(iy-indexBias+chipVars.patternB)
        ld b,(iy-indexBias+chipVars.patternB+1)
        call decodeChannel
        ld (iy-indexBias+chipVars.patternB),c
        ld (iy-indexBias+chipVars.patternB+1),b

decodeC
        dec (iy-indexBias+chipVars.channelC+chNoteSkipCount)
        jr nz,setDelayCount
        ld de,chipVars.channelC+decodeIx-indexBias
        ld c,(iy-indexBias+chipVars.patternC)
        ld b,(iy-indexBias+chipVars.patternC+1)
        call decodeChannel
        ld (iy-indexBias+chipVars.patternC),c
        ld (iy-indexBias+chipVars.patternC+1),b

setDelayCount
        ld a,(iy-indexBias+chipVars.delay)
        ld (iy-indexBias+chipVars.delayCount),a

channelsToAy
        ld de,chipVars.channelA-indexBias
        ld l,(iy-indexBias+chipVars.ayRegisters+AyToneA)
        ld h,(iy-indexBias+chipVars.ayRegisters+AyToneA+1)
        call channelRegisters
        ld (iy-indexBias+chipVars.ayRegisters+AyToneA),l
        ld (iy-indexBias+chipVars.ayRegisters+AyToneA+1),h
channelVolume equ $+1
        ld a,#3E
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeA),a
        ld de,chipVars.channelB-indexBias
        ld l,(iy-indexBias+chipVars.ayRegisters+AyToneB)
        ld h,(iy-indexBias+chipVars.ayRegisters+AyToneB+1)
        call channelRegisters
        ld (iy-indexBias+chipVars.ayRegisters+AyToneB),l
        ld (iy-indexBias+chipVars.ayRegisters+AyToneB+1),h
        ld a,(channelVolume)
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeB),a
        ld de,chipVars.channelC-indexBias
        ld l,(iy-indexBias+chipVars.ayRegisters+AyToneC)
        ld h,(iy-indexBias+chipVars.ayRegisters+AyToneC+1)
        call channelRegisters
        ld (iy-indexBias+chipVars.ayRegisters+AyToneC),l
        ld (iy-indexBias+chipVars.ayRegisters+AyToneC+1),h
        ld a,(channelVolume)
        ld (iy-indexBias+chipVars.ayRegisters+AyVolumeC),a

        ld a,(iy-indexBias+chipVars.noiseBase)
        add (iy-indexBias+chipVars.noiseAdd)
        ld (iy-indexBias+chipVars.ayRegisters+AyNoise),a

        ld a,(iy-indexBias+chipVars.envelopeAdd)
        ld e,a
        add a,a
        sbc a,a
        ld d,a
        ld l,(iy-indexBias+chipVars.envelopeBase)
        ld h,(iy-indexBias+chipVars.envelopeBase+1)
        add hl,de
        ld e,(iy-indexBias+chipVars.envelopeSlide)
        ld d,(iy-indexBias+chipVars.envelopeSlide+1)
        add hl,de
        ld (iy-indexBias+chipVars.ayRegisters+AyEnvelope),l
        ld (iy-indexBias+chipVars.ayRegisters+AyEnvelope+1),h

        xor a
        or (iy-indexBias+chipVars.envelopeDelayCount)
        ret z
        dec (iy-indexBias+chipVars.envelopeDelayCount)
        ret nz
        ld a,(iy-indexBias+chipVars.envelopeDelay)
        ld (iy-indexBias+chipVars.envelopeDelayCount),a
        ld l,(iy-indexBias+chipVars.envelopeSlideAdd)
        ld h,(iy-indexBias+chipVars.envelopeSlideAdd+1)
        add hl,de
        jp setEnvelopeSlide

playQuark
        ld iy,vars1+indexBias
        call playChip
        ld a,(vars2+chipVars.chipNumber) ;set if there is a second part to decode
        and a
        jr z,playDone
        call secondIn
        ld iy,vars2+indexBias
        call playChip
        call firstIn
playDone
        ld iy,sysvars.ERR_NR
        ret

; secondIn pages the second module's page in for the second AY's work (a TurboSound pair past the window: its
; second module read into page 1, ../common/turbo.asm), firstIn the window back: QC's FnPage with IY at ERR_NR, the
; interrupts off again after it. Keep HL, IY.
secondIn
        push hl
        ld hl,SecondIn
        jr pageCall
firstIn
        push hl
        ld hl,FirstIn
pageCall
        push iy
        ld iy,sysvars.ERR_NR
        call jumpHl
        pop iy
        pop hl
        di
        ret
jumpHl
        jp (hl)

writeAy
        ld bc,#FFFD
        ld a,(IsTurboSound)
        and a
        jr z,writeAyFirst       ;one AY: none chosen (the old standard)
        out (c),b
writeAyFirst
        ex af,af'

        ld ix,vars1+chipVars.ayRegisters

        call OutputChip
        ex af,af'
        ret z
        ld b,d
        cpl
        out (c),a

        ld ix,vars2+chipVars.ayRegisters
        jp OutputChip           ;(../common/output.asm: PTSPlay's writeAyChip, shared)

noteTableData
        db (toneNew0-toneTables)*2
        db tcNew0-toneCorrections
        db (toneOld0-toneTables)*2+1
        db tcOld0-toneCorrections
        db (toneNew1-toneTables)*2+1
        db tcNew1-toneCorrections
        db (toneOld1-toneTables)*2+1
        db tcOld1-toneCorrections
        db (toneNew2-toneTables)*2
        db tcNew2-toneCorrections
        db (toneOld2-toneTables)*2
        db tcOld2-toneCorrections
        db (toneNew3-toneTables)*2
        db tcNew3-toneCorrections
        db (toneOld3-toneTables)*2
        db tcOld3-toneCorrections

toneCorrections

tcOld0
        db #00+1,#04+1,#08+1,#0A+1,#0C+1,#0E+1,#12+1,#14+1
        db #18+1,#24+1,#3C+1,0
tcOld1
        db #5C+1,0
tcOld2
        db #30+1,#36+1,#4C+1,#52+1,#5E+1,#70+1,#82,#8C,#9C
        db #9E,#A0,#A6,#A8,#AA,#AC,#AE,#AE,0
tcNew3
        db #56+1
tcOld3
        db #1E+1,#22+1,#24+1,#28+1,#2C+1,#2E+1,#32+1,#BE+1,0
tcNew0
        db #1C+1,#20+1,#22+1,#26+1,#2A+1,#2C+1,#30+1,#54+1
        db #BC+1,#BE+1,0
tcNew1 equ tcOld1
tcNew2
        db #1A+1,#20+1,#24+1,#28+1,#2A+1,#3A+1,#4C+1,#5E+1
        db #BA+1,#BC+1,#BE+1,0

pt3EmptyOrnament equ $-1
        db 1,0

; The tone tables' first 12 values, packed.

packedToneTables
        db #06EC*2/256,#06EC*2
        db #0755-#06EC
        db #07C5-#0755
        db #083B-#07C5
        db #08B8-#083B
        db #093D-#08B8
        db #09CA-#093D
        db #0A5F-#09CA
        db #0AFC-#0A5F
        db #0BA4-#0AFC
        db #0C55-#0BA4
        db #0D10-#0C55
        db #066D*2/256,#066D*2
        db #06CF-#066D
        db #0737-#06CF
        db #07A4-#0737
        db #0819-#07A4
        db #0894-#0819
        db #0917-#0894
        db #09A1-#0917
        db #0A33-#09A1
        db #0ACF-#0A33
        db #0B73-#0ACF
        db #0C22-#0B73
        db #0CDA-#0C22
        db #0704*2/256,#0704*2
        db #076E-#0704
        db #07E0-#076E
        db #0858-#07E0
        db #08D6-#0858
        db #095C-#08D6
        db #09EC-#095C
        db #0A82-#09EC
        db #0B22-#0A82
        db #0BCC-#0B22
        db #0C80-#0BCC
        db #0D3E-#0C80
        db #07E0*2/256,#07E0*2
        db #0858-#07E0
        db #08E0-#0858
        db #0960-#08E0
        db #09F0-#0960
        db #0A88-#09F0
        db #0B28-#0A88
        db #0BD8-#0B28
        db #0C80-#0BD8
        db #0D60-#0C80
        db #0E10-#0D60
        db #0EF8-#0E10

; The variables lie from Bars+#100, past the plugin's code, labels alone.
vars            equ Bars+#100
IsTurboSound    equ vars            ;1 byte: two AYs in use for output and analysis


        struct chipVars

positionNumber                  ;the position counter's (Bulba's option, off: the room kept)
        db 0
positionSub
        db 0

chipNumber
        db 0                    ;bit 0 the AY's number, bit 1 the patterns' order reversed (3.7's TurboSound)

channelA
        ds chSize
channelB
        ds chSize
channelC
        ds chSize

                                ;the module's
moduleBase
        dw 0
ornamentPointers
        dw 0
samplePointers
        dw 0
patterns
        dw 0
patternA
        dw 0
patternB
        dw 0
patternC
        dw 0
positionPointer
        dw 0
loopPosition
        dw 0
delay
        db 0
delayCount
        db 0
envelopeSlideAdd
        dw 0
envelopeSlide
        dw 0
envelopeDelay
        db 0
envelopeDelayCount
        db 0
noiseBase
        db 0
noiseAdd
        db 0
envelopeAdd
        db 0
envelopeBase
        dw 0
ayRegisters
        ds 14
        ends

vars1           equ IsTurboSound+1  ;chipVars
vars2           equ vars1+chipVars  ;chipVars

volumeTable equ vars2+chipVars-16   ;256-16 bytes from vars2's end

toneTables equ volumeTable+16 ;the tone tables unpacked here

toneOld1 equ toneTables
toneOld2 equ toneOld1+24
toneOld3 equ toneOld2+24
toneOld0 equ toneOld3+2
toneNew0 equ toneOld0
toneNew1 equ toneOld1
toneNew2 equ toneNew0+24
toneNew3 equ toneOld3

pt2EmptyOrnament equ volumeTable+31 ;1,0,0 (the volume table's)

NoteTable       equ volumeTable+256 ;192 bytes

varsZeroEnd equ volumeTable+16 ;initPlayer zeroes from vars to varsZeroEnd-1

varsEnd         equ NoteTable+192

CurrentPosition equ vars1+chipVars.positionPointer
DefaultModule equ #C000          ;the file's first 16K: the module at its start
ModulePositions equ #65         ;a PT3 module: the number of positions,
ModulePositionList equ #C9      ;the positions

        assert $ <= Bars                ;the code's end: the variables above
