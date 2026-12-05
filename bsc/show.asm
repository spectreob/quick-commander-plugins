; SPDX-License-Identifier: MIT (see LICENSE)
;
; Showing the border. This part stays in memory while the border is drawn: the frame code from border.asm is moved
; to runCode, right after it, over the rest of the plugin.

sledLength      equ 200         ;NOPs in sled: a CALL into it waits 8..8+sledLength quads
intProbes       equ 5           ;alignInt's probes at most (4 are enough from any phase)
intIncs         equ 8           ;INC Ls in a probe

; ShowBorder moves the frame code into place and draws the border until a key is pressed.
ShowBorder
        call slideInit
        call borderMove
borderShown
        call borderLoop
        jr c,slideNext
        call slideshow.DecodeKey
        cp "l"
        jr nz,Back
        call toggleSlide
        jr borderShown
; WaitKey waits for a key (once the Enter that started us is released), then leaves.
WaitKey
        call slideInit
waitFrame
        ei
        halt
        call slideshow.RawKey
        jr z,waitNone
        cp "l"
        jr nz,Back
        call toggleSlide
        jr waitFrame
waitNone
        call slideshow.Expired
        jr nc,waitFrame
slideNext
        ld a,13
; Back leaves: Enter (or 0, the Cursor joystick's fire) goes on to the next file, as in QC's viewers, another key back
; to QC.
Back                            ;the border in the picture's most common colour: QC makes it black once its own screen
        push af
exitColour equ $+1              ;is back, so the picture doesn't stand there with a black border meanwhile
        ld a,0
        out (ULA),a
        pop af
        jp slideshow.ExitKey

slideInit
        call slideshow.Start
        call slideshow.Once
        ret z
        jr swapSlideIcon
toggleSlide
        call slideshow.Toggle
swapSlideIcon
        ld hl,originalCell
        ld de,slidecell.Main
        jp slidecell.Swap

; borderMove copies the frame code from borderCode to runCode. The code has one absolute address, the CALL into sled,
; and sled doesn't move; its loops use JR. codeAt is read first: the copy may cover it. Spoils AF, BC, DE, HL.
borderMove
        ld hl,(codeAt)
        ld de,borderCode
        or a
        sbc hl,de
        ld c,l
        ld b,h
        ex de,hl
        ld de,runCode
        ldir
        ret

; borderLoop runs the frame code every frame until a key is pressed (once all keys were released). IM 2 with a
; handler that only returns gives the frame's start without the ROM's work. Every round takes the same T-states up
; to CALL runCode: the HALT's phase (1..4 T-states), 19 for the interrupt and the handler's RET, then 129 and the
; CALL's 17, so the frame code starts at T-state 175 plus the phase (codeT0 = 177 with the phase 2; codeT0Even = 185
; with the Scorpion's even M1). alignInt sets the phase 2 for the first frame and the frame code keeps it.
; The slideshow count occupies the 37 T-states previously spent on a masked input. Out: IM 1, I = romI,
; interrupts on, CF if the timer ended. Spoils all but IX, IY.
borderLoop
        push ix
        call slideshow.Once
        ld a,#0B                ;DEC BC' when looping: keep the time but leave HL' alone
        jr z,borderCounterSet
        ld a,#2B                ;DEC HL' for the timed view
borderCounterSet
        ld (borderCount),a
        exx
        ld hl,slideshow.Duration
        exx
        ld a,high borderTable
        ld i,a
        im 2
        xor a
        ld (borderArmed),a
        call alignInt
borderFrame
        ei
        halt                    ;the frame's start; the handler returns with interrupts off
        xor a
        in a,(ULA)              ;all half-rows of the keyboard
        cpl
        and %00011111
        ld e,a
        exx
borderCount
        dec hl
        ld a,h
        or l
        exx
        jr z,borderElapsed
        ld a,e
        nop
        neg                     ;CF: a key is pressed
        sbc a,a
        ld e,a
borderArmed equ $+1
        and 0                   ;#FF once all keys were up
        jr nz,borderKeyDown
        ld a,e
        cpl
        ld hl,borderArmed
        or (hl)
        ld (hl),a
        call runCode
        jr borderFrame
borderKeyDown
        or a                    ;NC: a key, not the timer
        jr borderRestore
borderElapsed
        scf
borderRestore
        pop ix
        im 1
        ld a,romI
        ld i,a
        ei
        ret

; alignInt brings the HALT's phase to 2 for borderLoop's first frame. Each probe runs a row of INC Ls placed so that
; the next interrupt comes in the middle of them, one T-state earlier in the phase each time (4 after 1). With the
; phase 1 one more INC L gets through (intCount), and that is the phase we want: from that interrupt to borderFrame's
; HALT it's 102 T-states, which gives the HALT the phase 2. So the probes go on until that happens, 4 at most. With
; the Scorpion's even M1 the phase is 0 or 2 and each probe flips it; we stop at the phase 0, 106 T-states before the
; HALT. If no interrupt falls among the INC Ls (a frame of another length), we give up after intProbes. Spoils AF,
; BC, HL.
alignInt
        ld hl,intTaken
        ld (borderHandler+1),hl ;the address first, then the JP: an interrupt in between must not jump to measured
        ld a,opJp
        ld (borderHandler),a
        ld hl,(intProbes+1)*256 ;H: the probes left, L: INC Ls seen
        ei
        halt
intTaken                        ;the interrupt: 19 T-states, then the handler's JP 10
        pop bc                  ;drop its return address
        ld a,(intCount)
        cp l
        jr z,intAligned         ;the phase was 1
        dec h
        jr z,intAligned         ;no luck: leave the phase as it is
        ld bc,(intRounds)
intWait                         ;24 T-states a round
        dec bc
        ld a,b
        or c
        jp nz,intWait
        ret c                   ;(NC) the T-states up to the INC Ls make intFixed, 3 mod 4
        ret c
        ld l,0
        ei
        dup intIncs
        inc l
        edup
        halt                    ;the interrupt didn't come among them
intAligned
        ld a,opRet
        ld (borderHandler),a
        ret

; sled holds the frame code's long waits (here, in memory that is never contended): a CALL into it takes 32+4m
; T-states for m NOPs, the RET C included; with the even M1 40+4m, retOp being one more RET C.
sled
        ds sledLength
sledEnd
        ret c
sledLast
        ret
        ret

        define SLIDESHOW_LOCAL_FRAMES
        include "../common/slideshow.asm"
originalCell
        slideGlyph

; runCode: the frame code while the border is drawn, up to the generator's variables (border.asm's borderCodeLimit
; keeps it within that room).
runCode
