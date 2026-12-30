; SPDX-License-Identifier: MIT (see LICENSE)
;
; A viewer that shows a picture from the top down while it is read, the part its builds share. A key ends it at any
; time: Enter and 0 go to the next file, L switches the slideshow, another key goes back to QC.
;
; The build jumps to PictureView from its start and gives, besides shrink.asm's sizes:
;   Prepare         Out: CF not this kind of file. The machine's driver keeps the picture's screen on while QC reads,
;                   QC shows the Spectrum's for a question on a disk error alone
;   PictureDecode   the picture, with the memory for it (MemoryIn). Out: CF it isn't whole: HL the text for the user, 0
;                   when PicturePoll has told to stop
;   MemoryIn        the interrupts off, the memory for the picture in place; MemoryBack: as QC had it, the interrupts
;                   on. In pairs, they keep nothing
;   ScreenOn        the picture's screen shown, ScreenOff the Spectrum's, with QC's memory in place. The build calls
;                   ScreenOn first when it has something to show and sets PictureOn
;   PictureLine     the line, 3 bytes a pixel
PictureView
        call Prepare
        jr c,viewNotMine
        call slideshow.Start
        call MemoryIn
        call PictureDecode
        push af
        push hl
        call MemoryBack
        pop hl
        pop af
        jr nc,viewShown
        ld a,h
        or l
        jr nz,viewRefused
        ld a,(viewStopKey)
        jr viewLeave
viewShown
        ld a,(viewToggled)
        or a
        call nz,slideshow.Toggle
        call slideshow.Start    ;the delay from now on
PictureWait
        ei
        halt
        call slideshow.RawKey
        jr z,viewNoKey
        cp "l"
        jr nz,viewLeave
        call slideshow.Toggle
        jr PictureWait
viewNoKey
        call slideshow.Expired
        jr nc,PictureWait
        ld a,13
viewLeave
        push af
        call viewHide
        pop af
        jp slideshow.ExitKey
viewHide
        ld a,(PictureOn)
        or a
        ret z
        jp ScreenOff
viewNotMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
viewRefused
        push hl
        call viewHide
        pop hl
        ld a,(readError)
        cp plugin.ErrRead       ;QC's own text for that
        jr z,refusedRead
        ld a,plugin.ValError
        call plugin.Put
refusedRead
        ld a,plugin.ReasonError
        jp plugin.Exit

; PictureRead: BC of the file's bytes from the block HL to the page D on, the picture stays on the screen. Out: BC, HL as plugin.FnRead; CF an error. Spoils all, called with the picture's memory
PictureRead
        push hl
        push de
        push bc
        call MemoryBack
        ld a,(PictureOn)
        or a
        call nz,blackZx         ;a question on a disk error stands on black
        pop bc
        pop de
        pop hl
        ld a,plugin.FnRead
        call plugin.Call
        jr nc,readTaken
        ld (readError),a
readTaken
        push af
        push bc
        push hl
        call readShown
        call MemoryIn
        pop hl
        pop bc
        pop af
        ret

; readShown: the picture's screen again after a question
readShown
        ld a,(PictureOn)
        or a
        ret z
        ld a,(#5AE0)            ;it colours line 23
        or a
        ret z
        call blackZx
        jp ScreenOn
blackZx
        ld hl,#5800
        ld de,#5801
        ld bc,#2FF
        ld (hl),0
        ldir
        ret

; PicturePoll: a key while the picture is made, looked at after each line: four take longer than a short press. Out: CF
; to stop, from then on at each call. Spoils AF, BC, HL
PicturePoll
        ld a,(viewStopKey)
        or a
        scf
        ret nz
        call slideshow.RawKey
        ret z
        cp "l"
        jr z,pollToggle
        ld (viewStopKey),a
        scf
        ret
pollToggle
        ld hl,viewToggled
        ld a,(hl)
        xor 1
        ld (hl),a
        ret

; PicturePlace, at the first line: the picture's place on the screen, PictureLeft (even) and PictureTop, and the line's
; pixels after the picture black to a group of 4. Spoils AF, BC, DE, HL
PicturePlace
        ld hl,ScreenWide
        ld de,(PictureWide)
        or a
        sbc hl,de
        srl h
        rr l
        res 0,l
        ld (PictureLeft),hl
        ld hl,ScreenHigh
        ld de,(PictureHigh)
        or a
        sbc hl,de
        srl l
        ld a,l
        ld (PictureTop),a
        ld hl,(PictureWide)
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,PictureLine
        add hl,de
        ld a,(PictureWide)
        neg
        and 3
        ret z
        ld b,a
        add a,a
        add a,b
        ld b,a
placeBlack
        ld (hl),0
        inc hl
        djnz placeBlack
        ret

PictureOn       db 0            ;1: the picture's screen is shown
PictureLeft     dw 0
PictureTop      db 0
viewToggled     db 0            ;L pressed an odd number of times
viewStopKey     db 0
readError       db 0
