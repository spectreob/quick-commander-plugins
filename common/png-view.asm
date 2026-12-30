; SPDX-License-Identifier: MIT (see LICENSE)
;
; A PNG viewer, the part the builds share (pna: BaseConf's EGA, pns: TS-Conf's 256 colours, png: GMX's 640x200): the
; picture is shown from the top down while it is unpacked (png.asm, which the build includes too). A key ends it at any
; time: Enter and 0 go to the next file, L switches the slideshow, another key goes back to QC.
;
; The build jumps to PngView from its start and gives, besides png.asm's names:
;   Prepare         Out: CF not this machine. The machine's driver keeps the picture's screen on while QC reads, QC
;                   shows the Spectrum's for a question on a disk error alone
;   MemoryIn        the interrupts off, the memory for the unpacking in place; MemoryBack: as QC had it, the interrupts
;                   on. In pairs, they keep nothing
;   Ready           after the first MemoryIn, before the file is read
;   Finish          after the last line
;   ScreenOn        the picture's screen shown, ScreenOff the Spectrum's, with QC's memory in place. The build calls
;                   ScreenOn first when it has something to show and sets PngOn
; Ready and Finish are called with the memory for the unpacking.
PngView
        call Prepare
        jr c,viewNotMine
        call slideshow.Start
        call MemoryIn
        call Ready
        call PngDecode
        push af
        call nc,Finish
        call MemoryBack
        pop af
        jr nc,viewShown
        cp PngStopped
        jr nz,viewRefused
        ld a,(viewStopKey)
        jr viewLeave
viewShown
        ld a,(viewToggled)
        or a
        call nz,slideshow.Toggle
        call slideshow.Start    ;the delay from now on
PngWait
        ei
        halt
        call slideshow.RawKey
        jr z,viewNoKey
        cp "l"
        jr nz,viewLeave
        call slideshow.Toggle
        jr PngWait
viewNoKey
        call slideshow.Expired
        jr nc,PngWait
        ld a,13
viewLeave
        push af
        call viewHide
        pop af
        jp slideshow.ExitKey
viewHide
        ld a,(PngOn)
        or a
        ret z
        jp ScreenOff
viewNotMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
viewRefused
        push af
        call viewHide
        pop af
        ld hl,textDamaged
        assert PngDamaged == 0 && PngUnknown == 1 && PngWideRow == 2
        or a
        jr z,refusedDamaged
        ld hl,textUnknown
        dec a
        jr z,refusedText
        ld hl,textWide
        jr refusedText
refusedDamaged
        ld a,(loadError)
        cp plugin.ErrRead       ;QC's own text for that
        jr z,refusedRead
refusedText
        ld a,plugin.ValError
        call plugin.Put
refusedRead
        ld a,plugin.ReasonError
        jp plugin.Exit
textDamaged     db "The picture is damaged.",0
textUnknown     db "Interlaced or 16-bit PNG: not shown.",0
textWide        db "The picture is too wide.",0

; PngLoad: the file's next bytes to the pages from 0 on, the first 16K by QC before
PngLoad
        ld hl,loadStarted
        ld a,(hl)
        or a
        jr nz,loadMore
        inc a
        ld (hl),a
        ret
loadMore
        call MemoryBack
        ld a,(PngOn)
        or a
        call nz,blackZx         ;a question on a disk error stands on black
        ld hl,(loadBlock)
        ld bc,PngInPages*#4000
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        push af
        push bc
        push hl
        call loadShown
        pop hl
        pop bc
        pop af
        jr c,loadFails
        ld (loadBlock),hl
        ld hl,#3FFF             ;the pages with something
        add hl,bc
        ld a,0
        rla
        rl h
        rla
        rl h
        rla
        push af
        call MemoryIn
        pop af
        or a
        ret
loadFails
        ld (loadError),a
        call MemoryIn
        scf
        ret

; loadShown: the picture's screen again after a question
loadShown
        ld a,(PngOn)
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

; PngPoll: a key while the picture is unpacked. Out: CF to stop
PngPoll
        ld hl,pollTurn
        or a
        dec (hl)
        ret nz
        ld (hl),4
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

; PngPlace, at the first line: the picture's place on the screen, PngLeft (even) and PngTop, and the line's pixels
; after the picture black to a group of 4. Spoils AF, BC, DE, HL
PngPlace
        ld hl,PngScreenWide
        ld de,(PngWide)
        or a
        sbc hl,de
        srl h
        rr l
        res 0,l
        ld (PngLeft),hl
        ld hl,PngScreenHigh
        ld de,(PngHigh)
        or a
        sbc hl,de
        srl l
        ld a,l
        ld (PngTop),a
        ld hl,(PngWide)
        ld d,h
        ld e,l
        add hl,hl
        add hl,de
        ld de,PngLineAt
        add hl,de
        ld a,(PngWide)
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

PngOn           db 0            ;1: the picture's screen is shown
PngLeft         dw 0
PngTop          db 0
viewToggled     db 0            ;L pressed an odd number of times
viewStopKey     db 0
pollTurn        db 1
loadStarted     db 0
loadError       db 0
loadBlock       dw #4000/256
