; SPDX-License-Identifier: MIT (see LICENSE)
;
; The WAV view follows the nominal playback rate of the note given to the card, at 50 frames/s.

; Samples per tenth of a second, rounded to the nearest whole sample.
waveRate
        ld a,(note)
        ld b,5
waveOctave
        sub 12
        jr c,waveSemitone
        dec b
        jr waveOctave
waveSemitone
        add a,12
        add a,a
        ld e,a
        ld d,0
        ld hl,waveRates
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        ld a,b
        or a
        jr z,waveFrameRate
        jp m,waveRateUp
waveRateDown
        inc hl
        srl h
        rr l
        djnz waveRateDown
        jr waveFrameRate
waveRateUp
        add hl,hl
        inc b
        jr nz,waveRateUp

; One frame adds PositionSteps/5 of a tenth's samples to the mark's phase: 8 times the samples.
; Every total samples in the phase move the mark one pixel.
        assert PositionSteps == 8*5
waveFrameRate
        push hl
        dec hl
        inc h
        inc l
        ld (waveBinCounter),hl  ;first E samples (0 is 256), then D-1 groups of 256
        pop hl
        xor a
        dup 3
        add hl,hl
        adc a,a
        edup
        ld (waveStep),hl
        ld (waveStep+2),a
        ret

waveStart
        ld hl,0
        ld (wavePhase),hl
        ld (wavePhase+2),hl     ;the phase's high byte and the mark
        ld hl,(total)
        ld a,(total+2)
        or h
        or l
        ret z
        ld a,1
        ld (waveMark),a
        ld (positionShown),a
        call drawFraction
        call waveTapeStart
        or a
        ret

waveFrame
        ld a,(waveMark)
        dec a
        cp PositionSteps
        ret nc                  ;at the right edge, or no samples
        ld hl,(wavePhase)
        ld de,(waveStep)
        add hl,de
        ld a,(waveStep+2)
        ld c,a
        ld a,(wavePhase+2)
        adc a,c
        ld c,a
        ld a,(total+2)
        ld b,a
        ld de,(total)
waveAdvance
        or a
        sbc hl,de
        ld a,c
        sbc a,b
        jr c,waveAdvanced
        ld c,a
        ld a,(waveMark)
        inc a
        ld (waveMark),a
        cp PositionSteps+1
        jr c,waveAdvance
        jr wavePaint
waveAdvanced
        add hl,de
        ld (wavePhase),hl
        ld a,c
        ld (wavePhase+2),a
        ld a,(waveMark)
wavePaint
        push af
        call drawFraction
        pop af
        ld hl,waveOverflow
        bit 0,(hl)
        ret nz
        cp PositionSteps+1
        jp z,waveDrawNext       ;the last, possibly partial tenth
        ld hl,waveFrames
        dec (hl)
        ret nz
        ld (hl),5
        jp waveDrawNext

; The recorder sees exactly the PCM byte given to the card, in either mono or mixed stereo.
; Its shadow registers are saved where a print or a file read can change them.
waveRecord
        ld a,(sendOut)
        cp #18                  ;a stereo frame already goes to waveOutput after mixing
        jr z,waveRecordStart
        ld hl,(waveOutput-sendOut-2)*256+#18
        ld (sendOut),hl
waveRecordStart
        exx
        ld bc,0                 ;B the nibble to write, C the peak
        ld hl,WaveLevels
        ld de,(waveBinCounter)
        exx
        ret

waveWriteBin
        ld a,h
        cp high WaveWindow
        jr nc,waveTableFull
        ld a,c
        rrca
        rrca
        rrca
        rrca
        and 15                  ;height in screen pixels
        bit 0,b
        jr nz,waveWriteHigh
        ld (hl),a
        inc b
        jr waveBinWritten
waveWriteHigh
        rlca
        rlca
        rlca
        rlca
        or (hl)
        ld (hl),a
        inc hl
        dec b
waveBinWritten
        ld c,0
        ld de,(waveBinCounter)
        ret
waveTableFull
        ld a,1
        ld (waveOverflow),a
        ld a,#C3                ;play anything longer with the time mark alone
        ld (waveCapture),a
        ld de,sendSent
        ld (waveCapture+1),de
        ret

waveRecorded
        ld a,(waveOverflow)
        or a
        ret nz
        exx
        push hl
        ld hl,(waveBinCounter)
        or a
        sbc hl,de
        pop hl
        call nz,waveWriteBin
        ld (waveEnd),hl
        ld a,b
        ld (waveEndHalf),a
        exx
        ret

waveTapeStart
        ld a,(waveOverflow)
        or a
        ret nz
        ld hl,WaveLevels
        ld (waveRead),hl
        xor a
        ld (waveReadHalf),a
        ld hl,WaveWindow
        ld (hl),a
        ld de,WaveWindow+1
        ld bc,BarsShown-1
        ldir
        ld a,5
        ld (waveFrames),a
        ld a,(analyzerShown)
        or a
        jp z,showAnalyzer
        jp ClearDots

waveDrawNext
        ld hl,(waveRead)
        ld de,(waveEnd)
        or a
        sbc hl,de
        jr c,waveReadLevel
        ld a,(waveReadHalf)
        ld hl,waveEndHalf
        cp (hl)
        ret nc                  ;the tape reached the last saved half-byte
        ld hl,0
waveReadLevel
        add hl,de
        ld a,(waveReadHalf)
        xor 1
        ld (waveReadHalf),a
        ld a,(hl)
        jr nz,waveLevelLow
        inc hl
        ld (waveRead),hl
        rrca
        rrca
        rrca
        rrca
waveLevelLow
        and 15
        ld hl,WaveWindow+1
        ld de,WaveWindow
        ld bc,BarsShown-1
        ldir
        ld (de),a
        ld hl,WaveWindow
        ld de,Bars
        ld b,BarsShown
waveTapeBand
        ld a,(hl)
        ld (de),a
        inc hl
        inc e
        inc e
        inc e
        inc e
        djnz waveTapeBand
        jp animateAnalyzer

; Amiga's C-5..B-5 periods (214..113) converted at the nominal PAL clock of 3 546 895 Hz.
waveRates       dw 1657, 1756, 1857, 1970, 2086, 2217, 2349, 2480, 2627, 2793, 2956, 3139
waveBinCounter  dw 0
waveStep        ds 3
wavePhase       ds 3
waveMark        db 0
waveOverflow    db 0
waveEnd         dw 0
waveEndHalf     db 0
waveRead        dw 0
waveReadHalf    db 0
waveFrames      db 0
