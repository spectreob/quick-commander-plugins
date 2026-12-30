; SPDX-License-Identifier: MIT (see LICENSE)
;
; The AY analyzer and the position bar of a music plugin's view: Frame
; plays the frame's quarks and draws the analyzer's 23 bars on lines 19 and 20 and the position's mark on line 21
; (the info panel's bottom). The player gives Play, setup (bit 7 set at each loop point),
; CurrentPosition, noteTable and isTurboSound; the view sets PositionListAt and positionCountAt (its format part's
; ShowFormat) and quarksPerFrame.

; Frame: the frame's quarks played at once after the frame's interrupt (playQuarks: computed and written in the same
; frame), then the analyzer and the position bar (drawAnalyzer). Out: CF the song's end: the loop point passed with the
; looping off, or SilenceFrames with every channel's volume 0 after a sound since the start (the view: the next file,
; with the looping from the beginning).
Frame
        call playQuarks
        push af
        xor a
        ld (frameLoud),a
        call drawAnalyzer
        pop af
        ret c
        ld a,(frameLoud)
        or a
        jr z,frameQuiet
        ld (Heard),a
        ld hl,0
        ld (silentFrames),hl
        ret
frameQuiet
        ld a,(Heard)
        or a
        ret z                   ;no sound yet: a quiet start isn't the end
        ld hl,(silentFrames)
        inc hl
        ld (silentFrames),hl
        ld de,-SilenceFrames
        add hl,de
        ret
SilenceFrames   equ 250         ;5 s

drawAnalyzer
        call readAyRegisters
        jr readAyDone

; readAyRegisters reads the AY chosen (PTSPlay: the first, or the second for TurboSound) to analyzerTones: its
; registers 0..10, the tones, the noise and the mixer, the volumes (analyzerVolumes).
readAyRegisters
        ld hl,analyzerTones
        xor a
readAyRegister
        ld bc,ports.AyRegister
        out (c),a
        ini
        inc a
        cp AyVolumeC+1
        jr c,readAyRegister
        ret
readAyDone
        call ClearDots          ;the analyzer cleared

PositionPattern equ $+1
        ld a,#AA                ;the position bar (0: none, FXM's)
        call PositionBorder
        ld hl,(CurrentPosition)
PositionListAt equ $+1
        ld de,0                 ;(ShowFormat's: the format part's)
        or a
        sbc hl,de               ;HL = the position number
        jr c,positionDrawn      ;before the list (Init's; never once played): no mark
PositionCountAt equ $+1
        ld a,(0)                ;(ShowFormat's)
        dec a                   ;the positions less 1, 1 for 1 or 2; 0: #FF (no division by 0)
        jr nz,positionCounted
        inc a
positionCounted
        include "../common/position.asm"
positionDrawn
        di
        call calcAnalyzer
        ld a,(IsTurboSound)     ;TurboSound: the second AY's channels on the same bars
        or a
        jr z,analyzed
        ld bc,ports.AyRegister
        ld a,#FE                ;the second AY
        out (c),a
        call readAyRegisters
        call calcAnalyzer
        ld bc,ports.AyRegister
        ld a,#FF                ;the first again
        out (c),a
analyzed
        ei
        include "../common/analyzer-bars.asm"

; playQuarks plays the frame's quarks (quarksPerFrame: 3 fast, f). Out: CF the loop point passed with looping off
; (Bulba's players set setup's bit 7 at each loop point; bit 0 no looping).
playQuarks
        ld a,(quarksPerFrame)
        ld b,a
nextQuark
        push bc
        call Play
        pop bc
        djnz nextQuark
        ld a,(Setup)
        cpl
        and #81                 ;(NC)
        ret nz
        scf
        ret

        include "../common/position-border.asm"

; calcAnalyzer puts the notes of channels A, B, C (tones and volumes at analyzerTones, analyzerVolumes, read from the AY
; by readAyRegisters: two AYs for TurboSound) on the bars: bar g (0..22) for the notes 4g..4g+3 of the note table, the
; top one for E-8..B-8 too, a tone's high byte taken as the AY takes it, 4 bits (analyzeChannel).
analyzerTones equ Bars+#90
analyzerVolumes equ analyzerTones+AyVolumeA
calcAnalyzer
        ld hl,analyzerVolumes   ;a channel's volume or envelope: the frame not quiet (Frame's frameLoud)
        ld a,(hl)
        inc l
        or (hl)
        inc l
        or (hl)
        and #1F
        assert high analyzerVolumes == high (analyzerVolumes+2)
        ld hl,frameLoud
        or (hl)
        ld (hl),a
        ld bc,(analyzerTones)
        ld a,(analyzerVolumes)
        call analyzeChannel
        ld bc,(analyzerTones+2)
        ld a,(analyzerVolumes+1)
        call analyzeChannel
        ld bc,(analyzerTones+4)
        ld a,(analyzerVolumes+2)
analyzeChannel
        and #F
        ret z
        dec a
        ret z                   ;volume 0 or 1: nothing to show
        push af
        ld a,b
        and #F                  ;the tone's high byte as the AY takes it: PTSPlay writes PT2's with more bits, which a
        ld b,a                  ;YM2149 reads back
        ld hl,(NoteTable-2+8*7) ;A = pos: the bars whose last note is lower than BC's (22 at most): 7 of them or none,
        scf                     ;then halves of 8, 4, 2, 1 bars (D)
        sbc hl,bc
        sbc a,a                 ;0: T[6] > BC, a lower note
        cpl
        and 7
        assert BarsShown == 7+15+1
        ld d,8
searchHalf                      ;T[g], the last of bar g's 4 notes, at noteTable+8g+6: T[pos+D-1] at
        ld e,a                  ;noteTable-2+8(pos+D), in one page (pos+D 1..22)
        add a,d
        add a,a
        add a,a
        add a,a
        add a,low (NoteTable-2)
        ld l,a
        ld h,high (NoteTable-2+8)
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        scf
        sbc hl,bc               ;NC: T[pos+D-1] > BC, a lower note
        ld a,e
        jr c,searchedHalf
        add a,d
searchedHalf
        srl d
        jr nz,searchHalf
        assert high (NoteTable-2+8) == high (NoteTable-2+8*22+1)
        pop bc                  ;B = volume - 1
        add a,a
        add a,a
        ld h,high Bars
        ld l,a
        ld a,(hl)
        cp b
        jr nc,barHeight
        ld (hl),b               ;the loudest channel on this bar wins, including the other AY
barHeight
        inc l
        ld a,(hl)
        cp b
        ret nc
        inc b
        inc b
        ld (hl),b               ;a new peak
        inc l
        ld (hl),PeakHold
        ret

frameLoud                       ;the frame's AYs: a volume not 0
        db 0
Heard                           ;a sound since the start (the view's restart clears it)
        db 0
silentFrames                    ;the frames quiet since the last sound
        dw 0
