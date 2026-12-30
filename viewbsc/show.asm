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
        and #E0
        jr nz,borderMouse
        call slideshow.DecodeKey
        cp "l"
        jr nz,Back
        call toggleSlide
        jr borderShown
borderMouse
        rlca
        rlca
        rlca
        call picture.Left
        jr nz,backMouse
        call changeColours
        jr borderShown
; WaitKey waits for a key (once the Enter that started us is released), then leaves.
WaitKey
        call slideInit
waitIn
        call slideshow.WaitPageIn
waitFrame
        ei
        halt
        call slideshow.RawKey
        jr z,waitNone
        call slideshow.WaitPageOut
        cp "l"
        jr nz,Back
        call toggleSlide
        jr waitIn
waitNone
        call picture.MouseKey
        jr z,waitTimed
        call slideshow.WaitPageOut
        call picture.Left
        jr nz,backMouse
        call changeColours
        jr waitIn
waitTimed
        call slideshow.Expired
        jr nc,waitIn
slideNext
        ld a,13
; Back leaves: Enter (or 0, the Cursor joystick's fire) goes on to the next file, as in QC's viewers, another key back
; to QC.
Back
        call borderColourBack
        jp slideshow.ExitKey
backMouse
        call borderColourBack
        jp picture.EndClick
borderColourBack
        push af
exitColour equ $+1              ;keep the picture's border colour until QC restores its screen
        ld a,0
        out (ULA),a
        pop af
        ret

slideInit
        call picture.FindMouse
        ld (borderMouseMask),a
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

; Change the screen attributes while preserving the slideshow icon.
changeColours
        call slideshow.Once
        call nz,swapSlideIcon
        call picture.NextColour
originalAttributes equ $+1
        ld hl,Window+ScreenSize-768
        ld de,Attributes
        call picture.Apply
        ld a,(warning)
        or a
        jr z,coloursReady
        ld a,#47
        ld (Attributes+AttributesSize-1),a
coloursReady
        call slideshow.Once
        ret z
        jr swapSlideIcon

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
; to CALL runCode: the HALT's phase, the interrupt, the fixed keyboard and mouse poll, then the CALL itself.
; alignInt sets the phase of the first frame. The generated code's final waits preserve it.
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
        jr z,borderTimerSet
        ld hl,(slideshow.Timer)
borderTimerSet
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
        pictureMouse borderMouseMask
        rrca
        rrca
        rrca
        ld e,a                  ;mouse buttons in bits 5–7
        xor a
        in a,(ULA)              ;all half-rows of the keyboard
        cpl
        and %00011111
        or e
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
        ld d,a
borderArmed equ $+1
        and 0                   ;#FF once all keys were up
        jr nz,borderKeyDown
        ld a,d
        cpl
        ld hl,borderArmed
        or (hl)
        ld (hl),a
        call runCode
        jr borderFrame
borderKeyDown
        ld a,e
        or a                    ;NC: a key or button, not the timer
        jr borderRestore
borderElapsed
        scf
borderRestore
        exx
        ld (slideshow.Timer),hl
        exx
        push af
        im 1
        ld a,romI
        ld i,a
        pop af
        pop ix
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
        include "../common/picture-controls.asm"
warning db 0
originalCell
        slideGlyph

; runCode: the frame code while the border is drawn, up to the generator's variables (border.asm's borderCodeLimit
; keeps it within that room).
runCode
