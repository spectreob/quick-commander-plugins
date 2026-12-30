; SPDX-License-Identifier: MIT (see LICENSE)
;
; ZX-Art's Screen Animation Format (https://github.com/moroz1999/sca).
; Play full SCR frames or attributes over a fixed bitmap. A 16K file window and a sector of staging
; memory let the next frame be assembled on the hidden screen, including across windows. A single-screen Spectrum
; holds the old frame for its delay, then draws the next one in place. Keys: p (or the mouse's right
; button) the pause, f fast (a third of each delay), l the looping (off: the next file past the last frame's delay), b
; from the first frame, Enter or 0 the next file, c, 5, 8 and Space nothing (the players' one set, keys.asm), any
; other key back to QC; f and l are QC's settings (plugin.ValMusic), the music players' too.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module sca

File            equ #C000
Screen          equ #4000
ScreenSize      equ 6912
AttributeSize   equ 768
PatternSize     equ 8
WindowSize      equ #4000
StageSize       equ 512
StackRoom       equ 128
Frames          equ #5C78       ;the ROM's frame counter (low word)
Ula             equ #FE
HeaderSize      equ 14
Version         equ 3
Width           equ 4
Height          equ 6
Border          equ 8
Count           equ 9
PayloadType     equ 11
PayloadOffset   equ 12

        org plugin.At
        pluginHeader Size,plugin.KindPlay,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockLength+2)
        or (ix+plugin.BlockLength+1)
        jr nz,signature
        ld a,(ix+plugin.BlockLength)
        cp 3
        jp c,notMine
signature
        ld hl,File
        ld a,(hl)
        cp "S"
        jp nz,notMine
        inc hl
        ld a,(hl)
        cp "C"
        jp nz,notMine
        inc hl
        ld a,(hl)
        cp "A"
        jp nz,notMine
        ld a,(ix+plugin.BlockLength+2)
        or (ix+plugin.BlockLength+1)
        jr nz,versionCheck
        ld a,(ix+plugin.BlockLength)
        cp HeaderSize
        jp c,badFile
versionCheck
        ld a,(File+Version)
        cp 2
        jp nc,unsupported
        ld hl,(File+Width)
        dec hl
        ld a,h
        or a                    ;1..256
        jp nz,unsupported
        ld hl,(File+Height)
        dec hl
        ld a,h
        or a
        jp nz,unsupported
        ld a,l
        cp 192
        jp nc,unsupported
        ld a,(File+Border)
        and 7
        ld (border),a
        ld a,(ix+plugin.BlockEsx)
        ld (fileSource),a
        ld a,(File+PayloadType)
        cp 2
        jp nc,unsupported
        ld (kind),a
        ld bc,ScreenSize
        or a
        jr z,dimensionsSet
        ld bc,AttributeSize
        assert ScreenSize == 27*256 && AttributeSize == 3*256
dimensionsSet
        ld (frameBytes),bc
        ld de,(File+Count)
        ld a,d
        or e
        jp z,badFile
        ld (frameCount),de
        ld hl,(File+PayloadOffset)
        ld a,h
        or a
        jr nz,offsetSet
        ld a,l
        cp HeaderSize
        jp c,badFile
offsetSet
        ld (firstDelay),hl      ;the delay table is the first part of the payload
        add hl,de
        ld a,0
        adc a,0
        ld (position),hl
        ld (position+2),a       ;the fill pattern, or the first frame for type 0
        ld a,(kind)
        or a
        ld a,(position+2)
        jr z,firstFrameSet
        ld de,PatternSize
        add hl,de
        adc a,0
firstFrameSet
        ld (firstFrame),hl
        ld (firstFrame+2),a
        ld hl,(frameCount)
        call timesThree         ;the data's size in whole blocks of 256 bytes
        jp c,badFile
        ld a,(kind)
        or a
        jr nz,sizeBlocks
        call timesThree
        jp c,badFile
        call timesThree
        jp c,badFile
sizeBlocks
        ld de,(firstFrame+1)
        add hl,de
        jp c,badFile
        ex de,hl
        ld l,(ix+plugin.BlockLength+1)
        ld h,(ix+plugin.BlockLength+2)
        or a
        sbc hl,de
        jp c,badFile
        jr nz,sizeOk
        ld a,(firstFrame)
        cp (ix+plugin.BlockLength)
        jr z,sizeOk
        jp nc,badFile
sizeOk
        call SingleSpectrum
        jr c,screenReady
        jr nz,screenReady
        ld (target),a           ;screen 0 is the only destination
        inc a
        ld (single),a
        ld (fillLimit),a
screenReady
        ld (stackBase),sp       ;(b: from the start, whatever the calls past it)
        ld a,plugin.ValMusic
        call plugin.Get
        ld a,l
        ld (music),a
        ld a,(kind)
        or a
        jr z,restart
        ld de,Pattern
        ld bc,PatternSize
        call copyFile           ;read the fill pattern without using either screen as a buffer
        jp c,readError
restart
        ld hl,(firstDelay)
        ld (delayAt),hl
        ld a,(firstDelay+2)
        ld (delayAt+2),a
        ld hl,(firstFrame)
        ld (position),hl
        ld a,(firstFrame+2)
        ld (position+2),a
        ld hl,(frameCount)
        ld (framesLeft),hl
prepare
        call pollKey
        call getDelay
        jp c,readError
        ld (nextDelay),a
        ld hl,delayAt
        ld de,1
        call advance            ;the next frame's delay byte
        ld a,(single)
        or a
        call nz,waitHeld
        ld a,(target)
        ld d,high Screen
        or a
        jr z,targetSet
        ld d,high File
targetSet
        ld e,0
        ld a,(kind)
        or a
        jr z,copyFrame
        ld a,(bitmapsFilled)
fillLimit equ $+1
        cp 2
        jr nc,frameAttributes
        inc a
        ld (bitmapsFilled),a
        push de
        ld a,d
        cp high File
        jr nz,bitmapPage
        ld a,plugin.FnPage7
        call plugin.Call
bitmapPage
        ex de,hl
        call fillBitmap
        pop de
frameAttributes
        ld a,d
        add a,high (ScreenSize-AttributeSize)
        ld d,a
copyFrame
        ld bc,(frameBytes)
        call copyFile
        jp c,readError
        ld a,(single)
        or a
        call z,waitHeld
        ld a,(target)
        add a,plugin.FnScreenMain
        call plugin.Call
        ld a,(border)
        out (Ula),a
frameShown
        ld hl,(Frames)
        ld (shownAt),hl
        ld a,(nextDelay)
        ld (heldFor),a
        ld a,(single)
        or a
        jr nz,frameCounted
        ld hl,target
        ld a,(hl)
        xor 1
        ld (hl),a
frameCounted
        ld hl,(framesLeft)
        dec hl
        ld (framesLeft),hl
        ld a,h
        or l
        jp nz,prepare
        ld a,(music)
        and plugin.MusicNoLoop
        jp z,restart
        call waitHeld           ;the last frame its time
        jp nextFile

; waitHeld waits, the keys taken, till the frame shown has had its delay (heldFor; fast: a third, rounded up).
waitHeld
        ei
        halt
        call pollKey
        ld a,(heldFor)
        ld c,a
        ld a,(music)
        and plugin.MusicFast
        jr z,heldTimed
        ld a,c
        ld c,0                  ;C: the delay's third
heldThird
        inc c
        sub 3
        jr z,heldTimed
        jr nc,heldThird
heldTimed
        ld hl,(Frames)
        ld de,(shownAt)
        or a
        sbc hl,de
        ld a,h
        or a
        ret nz
        ld a,l
        cp c
        jr c,waitHeld
        ret

timesThree
        ld d,h
        ld e,l
        add hl,hl
        ret c
        add hl,de
        ret

; pollKey takes a key. The pause keeps the displayed frame and its remaining delay; f, l, c, 5, 8 and Space in it
; leave it on. All exits restore the main display.
pollKey
        call KeyRead
        ret z
        cp "p"
        jr z,pause
        cp plugin.KeyMouse|plugin.MouseRight
        jr nz,keyModes
pause
        ld a,1
        ld (checkSourceAfterPause),a
        ld hl,(Frames)
        push hl
pauseFrame
        halt
        call KeyRead
        jr z,pauseFrame
        cp "p"
        jr z,resume
        cp plugin.KeyMouse|plugin.MouseRight
        jr z,resume
        call keyModes
        jr pauseFrame
resume
        pop de
        ld hl,(Frames)
        or a
        sbc hl,de
        ld de,(shownAt)
        add hl,de
        ld (shownAt),hl
        ret
keyModes
        ld c,plugin.MusicFast
        cp "f"
        jr z,modeFlip
        ld c,plugin.MusicNoLoop
        cp "l"
        jr z,modeFlip
        cp "b"
        jr z,fromStart
        call KeyOthers
        ret z
leaveKey
        cp 13                   ;Enter, or the Cursor joystick's fire: next file
        jr z,nextFile
        cp "0"
        ld a,plugin.ReasonEnd
        jr nz,leave
nextFile
        ld a,plugin.ReasonNext
leave
        push af
        ld a,plugin.FnScreenMain
        call plugin.Call
        pop af
        jp plugin.Exit
; modeFlip flips music's bits C and puts it to QC.
modeFlip
        ld a,(music)
        xor c
        ld (music),a
        ld l,a
        ld h,0
        ld a,plugin.ValMusic
        jp plugin.Put
fromStart
        ld sp,(stackBase)
        jp restart
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
unsupported
        ld hl,unsupportedText
        jr showError
badFile
        ld hl,badFileText
        jr showError
readError
        ld hl,0                 ;show QC's error from the read or page call
showError
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jr leave

; Map the 16K containing file block HL. On disk, refill page 0 only when its block range changes.
; An unpacked file already has each window in its own page (ReasonAs).
mapBlock
        ld a,(fileSource)
        cp plugin.InPages
        jr nz,mapFile
        add hl,hl
        add hl,hl
        ld l,h                  ;the window's number (block >> 6); ReasonAs holds at most 64K
        jr mapPage
mapFile
        push hl
        ld de,(cachedWindow)
        or a
        sbc hl,de
        pop hl
        jr nz,readWindow
        ld l,0
        jr mapPage
readWindow
        push hl
        ld a,(checkSourceAfterPause)
        or a
        call nz,refreshSource
        pop hl
        push hl
        ld bc,WindowSize
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        ret c
        ld (cachedWindow),hl
        ld a,(checkSourceAfterPause)
        or a
        ret z
        xor a
        ld (checkSourceAfterPause),a
        ld a,(single)
        or a
        ret nz
        ld a,(target)
        or a
        ret nz
        ld a,plugin.FnScreenSecond       ;the pending frame targets the main screen
        jp plugin.Call
mapPage
        ld a,plugin.FnPage
        jp plugin.Call

; Let QC recheck the card before streaming after a pause. A refused read must
; show its message on the main screen. Keep the image under the temporary notice.
refreshSource
        ld a,plugin.FnScreenMain
        call plugin.Call
        ld a,1
        call copyPromptLine
        ld hl,checkingSource
        ld bc,checkingSourceEnd-checkingSource
        ld e,plugin.PromptLine
        ld a,plugin.FnPrompt
        call plugin.Call
        xor a
copyPromptLine
        ld hl,Stage
        ld de,Screen+#10E0
        ld b,8
promptPixelRow
        push bc
        push de
        call promptRow
        pop de
        inc d
        pop bc
        djnz promptPixelRow
        ld de,Screen+#1AE0
promptRow
        ld bc,32
        or a
        jr z,restorePromptRow
        ex de,hl
        ldir
        ex de,hl
        ret
restorePromptRow
        ldir
        ret
checkingSource
        db "Loading..."
checkingSourceEnd
checkSourceAfterPause
        db 0

; Read the next delay through a private copy of its block. Delay zero still displays for at least one frame.
getDelay
        ld hl,(delayAt+1)
        ld de,(cachedDelay)
        or a
        sbc hl,de
        jr z,delayByte
        ld hl,(delayAt+1)
        call windowAt
        ret c
        ld bc,256
        ld de,DelayBuffer
        ldir
        ld hl,(delayAt+1)
        ld (cachedDelay),hl
delayByte
        ld a,(delayAt)
        ld l,a
        ld h,high DelayBuffer
        ld a,(hl)
        or a
        ret nz
        inc a
        ret

; WindowAt returns the address within the current page of file block HL. Spoils AF, BC, DE.
windowAt
        push hl
        ld a,l
        and #C0
        ld l,a
        call mapBlock
        pop hl
        ret c
        ld a,l
        and #3F
        or high File
        ld h,a
        ld l,0
        ret

; Copy BC bytes at position to DE and advance the file pointer. Use 512-byte chunks for the shadow screen,
; because it and the source page both need #C000. Main-memory destinations copy directly from the window.
copyFile
        ld (destination),de
        ld (copyLeft),bc
copyPart
        ld hl,(position+1)
        call windowAt
        ret c
        ld a,(position)
        ld l,a
        push hl
        ex de,hl
        ld hl,0
        or a
        sbc hl,de               ;bytes left in the 16K mapped at the top of memory
        ld de,(copyLeft)
        or a
        sbc hl,de
        jr nc,partLimit
        add hl,de
        ex de,hl
partLimit
        ld hl,(destination)
        bit 7,h
        jr z,copyDirect
        bit 6,h
        jr z,copyDirect         ;a buffer in the plugin's own memory
        ld hl,StageSize
        or a
        sbc hl,de
        jr nc,stageSizeSet
        ld de,StageSize
stageSizeSet
        pop hl
        push de
        ld b,d
        ld c,e
        ld de,Stage
        call copyBytes
        ld a,plugin.FnPage7
        call plugin.Call
        pop bc
        ld hl,Stage
        jr copyToScreen
copyDirect
        pop hl
        ld b,d
        ld c,e
copyToScreen
        push bc
        ld de,(destination)
        call copyBytes
        ld (destination),de
        pop de
        ld hl,position
        call advance
        ld hl,(copyLeft)
        or a
        sbc hl,de
        ld (copyLeft),hl
        ld a,h
        or l
        jr nz,copyPart
        ret

; Copy BC bytes, first the short tail, then eight bytes per loop. BC is nonzero on entry.
copyBytes
        ld a,c
        and 7
        jr z,copyEight
copyTail
        ldi
        dec a
        jr nz,copyTail
        ld a,b
        or c
        ret z
copyEight
        dup 8
        ldi
        edup
        jp pe,copyEight
        ret

; Advance a 24-bit file pointer at HL by DE. The validated payload fits in 24 bits.
advance
        ld c,(hl)
        inc hl
        ld b,(hl)
        push hl
        ld h,b
        ld l,c
        add hl,de
        ld b,h
        ld c,l
        pop hl
        ld (hl),b
        dec hl
        ld (hl),c
        ret nc
        inc hl
        inc hl
        inc (hl)
        ret

; The screen is laid out in 24 blocks of 256 bytes, one block per line of a cell in each third.
fillBitmap
        ld de,Pattern
        ld b,24
fillLine
        push bc
        push de
        ld a,(de)
        ld (hl),a
        ld d,h
        ld e,1
        ld bc,255
        ldir
        inc hl
        pop de
        inc e
        ld a,e
        and 7
        ld e,a
        pop bc
        djnz fillLine
        ret

        include "../common/keys.asm"
        include "../common/single-screen.asm"

unsupportedText db "Unsupported SCA format.",0
badFileText     db "Incomplete or invalid SCA file.",0
fileSource      db 0
music           db 0            ;QC's settings (plugin.Music*): fast, no looping
stackBase       dw 0
kind            db 0
bitmapsFilled   db 0
border          db 0
single          db 0
target          db 1            ;start with the main screen displayed, render into page 7
frameBytes      dw 0
frameCount      dw 0
framesLeft      dw 0
firstDelay      dw 0
                db 0
firstFrame      dw 0
                db 0
position        dw 0
                db 0
delayAt         dw 0
                db 0
cachedDelay     dw #FFFF
cachedWindow    dw 0            ;QC gives the first 16K as page 0
destination     dw 0
copyLeft        dw 0
nextDelay       db 0
heldFor         db 0
shownAt         dw 0
Image
DelayBuffer     equ (Image+#FF)&~#FF
Stage           equ DelayBuffer+#100
Pattern         equ Stage+StageSize
Size            equ Pattern+PatternSize+StackRoom-plugin.At
        assert Size <= plugin.SizeMost && low Pattern == 0 && StageSize >= 9*32
        savebin "PLAYSCA",plugin.At,Image-plugin.At
        endmodule
