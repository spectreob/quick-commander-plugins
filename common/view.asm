; SPDX-License-Identifier: MIT (see LICENSE)
;
; A music plugin's view. It clears lines 22 and 23 (QC's drive buttons, clock and key bar) and shows there the module:
; line 22 its format and name, line 23 its author and the modes' icons (fast or the pause, TurboSound, the looping, the
; order of the channels); the AY analyzer and the position bar on lines 19..21 (analyzer.asm). The keys: p or the
; mouse's right button the pause, l the looping, f fast (3 quarks a frame), b from the beginning, c the order of the
; channels (ABC, ACB, BAC), Enter or 0 the next file (plugin.ReasonNext; the song's end with the looping off too: its
; loop point, or 5 s of silence after a sound, which with the looping starts it again), 5, 8 and Space nothing (keys.asm:
; the players' one set), any other key back to QC; a capital letter (Caps Shift) as its small one. l, c and f are QC's settings (plugin.ValMusic): the plugin starts with them and puts them back as they
; change.
;
; The player gives Init (setup's bits 1 PT2, 4-5 TurboSound as Kind tells), Mute, setup (bit 0 no looping, bits 2-3 the
; order of the channels) and the analyzer's names; the plugin's format part sets Kind and TurboMark and gives
; ShowFormat (lines 22 and 23's texts through print, the position bar's PositionListAt and positionCountAt). The
; files of common/ have no module of their own: each plugin includes them in its module (pts, stc, asc).

; The screen (the Spectrum's): the pixel lines' places, the attributes, the colours.
Line19          equ #5060
Line20          equ #5080
Line21          equ #50A0
Line22          equ #50C0
Line23          equ #50E0
PixelLine       equ #100
Attributes      equ #5800
Columns         equ 32
Bright          equ #40
Paper           equ 8
Red             equ 2
Green           equ 4
Cyan            equ 5
Yellow          equ 6
White           equ 7
CharWidth       equ 5               ;QC's font's (plugin.FnPrint)

; View plays the module, its format part done (Kind, TurboMark). Never comes back: plugin.Exit.
View
        call requireAy
        ld a,plugin.ValMusic
        call plugin.Get
        jr nc,musicTaken
        ld l,0                  ;(an earlier QC's: looping, ABC, not fast)
musicTaken
        ld a,l
        ld (music),a
        call quarksSet
        call screenSet
        call ShowFormat
restart
        xor a
        ld (Heard),a            ;a quiet start again
        ld hl,Bars              ;the analyzer's bars cleared
clearBars
        ld (hl),0
        inc l
        jp p,clearBars
        call ClearDots
        ld a,(Kind)             ;setup's bit 1: PT2; bits 4-5: TurboSound
        ld (Setup),a
        call Init
setLooping
        ld a,(music)            ;the order of the channels (c) to setup's bits 2-3, no looping (l) to bit 0
        and plugin.MusicOrder
        rrca
        rrca
        ld c,a
        ld a,(music)
        rlca
        rlca
        and 1
        or c
        ld (Setup),a
playUntilKey
        call showMode
pauseMode equ $+1
        ld a,0                  ;1: l, f or c in the pause, the pause goes on
        or a
        jp nz,pauseAgain
playWait
        call WaitPageIn
playFrame
        ei
        halt
        call WaitPageOut         ;the frame reads the module in the working page
        call Frame
        jr nc,frameKey
        ld a,(Setup)            ;the song's end: the next file, with the looping from the beginning
        rrca
        jp c,nextFile
        jp restart
frameKey
        call KeyRead
        jr z,playWait
; keyPlaying: f and c change a mode as the music plays on (the AY not muted: no gap in the sound), l so too but with
; the AY muted (QC may write the looping into its CMOS as it is put, a pause of a few frames; the next Frame writes
; the AY again), each in the pause as it stays; 5, 8 and Space (keys.asm's, an AY file's songs) are no key; the other
; keys (keyMuted) mute it first: p or the right button the pause till one of them again, b from the beginning, Enter or
; 0 the next file, another key back to QC.
keyPlaying
        cp "l"
        jr nz,keyFast
        call Mute               ;(in the pause: muted again, still silent)
        ld a,plugin.MusicNoLoop
; musicChanged flips the bits A of music and puts it to QC (ValMusic), then plays on with it.
musicChanged
        ld hl,music
        xor (hl)
        ld (hl),a
        ld l,a
        ld h,0
        ld a,plugin.ValMusic
        call plugin.Put
        call quarksSet
        jr setLooping
keyFast
        cp "f"
        jr nz,keyChannels
        ld a,plugin.MusicFast
        jr musicChanged
keyChannels                     ;c: ABC, ACB, BAC in turn
        cp "c"
        jr nz,keyNone
        ld a,(music)
        and plugin.MusicOrder
        ld c,a
        add a,plugin.MusicOrder&-plugin.MusicOrder ;the next one
        cp plugin.MusicOrder    ;past BAC: ABC
        jr c,channelsNext
        xor a
channelsNext
        xor c                   ;the bits to flip
        jr musicChanged
keyNone
        call KeyOthers
        jp z,playUntilKey       ;(in the pause: the pause goes on)
keyMuted
        push af
        call Mute
        xor a
        ld (pauseMode),a
        pop af
        cp plugin.KeyMouse|plugin.MouseRight ;the right button: the pause too
        jr z,paused
        cp "p"
        jr nz,keyBegin
paused
        ld a,1
        ifdef CHECK_SOURCE_AFTER_PAUSE
        ld (checkSourceAfterPause),a
        endif
        ld (pauseMode),a
pauseAgain
        ld hl,iconPause
        ld e,low Line23+fastCell
        call drawIcon
pauseWait
        call WaitPageIn
pauseFrame
        ei
        halt
        call WaitPageOut
        call KeyRead
        jr z,pauseWait
        cp plugin.KeyMouse|plugin.MouseRight
        jr z,pauseEnd
        cp "p"
        jr nz,keyPlaying        ;(another key: as it plays; l, f, c the pause kept)
pauseEnd
        xor a
        ld (pauseMode),a
        jp playUntilKey
keyBegin
        cp "b"
        jp z,restart
        cp 13                   ;Enter
        jr z,nextFile
        cp "0"                  ;(the Cursor joystick's fire)
        jr z,nextFile
        ld a,plugin.ReasonEnd
        jp plugin.Exit
nextFile
        call Mute
        ld a,plugin.ReasonNext
        jp plugin.Exit

; quarksSet: quarksPerFrame by music's fast (1, or 3).
quarksSet
        ld a,(music)
        and plugin.MusicFast
        inc a
        ld (quarksPerFrame),a
        ret

; screenSet clears lines 22 and 23 (the panels' drive buttons, the clock, the key bar), line 22 bright white, line 23
; grey under the composer name, with the mode cells drawn in their configured colours (modeColours).
screenSet
        ld hl,Line22
        ld b,Columns
        call ClearRows
        ld hl,Line23
        ld b,Columns
        call ClearRows
        ld hl,Attributes+22*Columns
        ld b,Columns
line22Colour
        ld (hl),Bright|White
        inc l
        djnz line22Colour
        ld b,modeCell           ;(HL line 23's attributes)
line23Colour
        ld (hl),White
        inc l
        djnz line23Colour
        ex de,hl                ;its modes' cells
        ld hl,modeColours
        ld bc,Columns-modeCell
        ldir
        ret

        ifdef CHECK_SOURCE_AFTER_PAUSE
; The card may change during a pause. Check it before the next streamed read.
RecheckSource
        ld a,(checkSourceAfterPause)
        or a
        ret z
        xor a
        ld (checkSourceAfterPause),a
        ld hl,checkingSource
        ld bc,checkingSourceEnd-checkingSource
        ld e,plugin.PromptLine
        ld a,plugin.FnPrompt
        call plugin.Call
        call screenSet
        call ShowFormat
        endif
; showMode shows the modes as icons: fast playing, the looping, TurboSound (TurboMark) and the order of the channels.
showMode
        ld a,(quarksPerFrame)
        cp 3
        ld hl,iconFast
        jr z,showFast
        ld hl,iconNone
showFast
        ld e,low Line23+fastCell
        call drawIcon
        ld a,(Setup)
        rrca                    ;bit 0: no looping
        ld hl,iconNone
        jr c,showLoop
        ld hl,iconLoop
showLoop
        ld e,low Line23+loopCell
        call drawIcon
        ld a,(TurboMark)        ;TurboSound: "2" both modules play, "1" the first alone; 0: none
        or a
        jr z,showChannels
        ld (turboCount),a
        ld e,Bright|Green
        cp "2"
        jr z,turboColour
        ld e,Bright|White|Red*Paper ;the first module alone: a warning
turboColour
        ld hl,Attributes+23*Columns+turboCell
        ld (hl),e
        inc l
        ld (hl),e
        ld hl,turboText
        ld de,23*256+turboCell*8
        ld b,3
        call Print
showChannels                    ;the order of the channels (c)
        ld a,(music)
        and plugin.MusicOrder
        rrca
        rrca                    ;the order's 4 bytes
        ld c,a
        ld b,0
        ld hl,channelNames
        add hl,bc
        ld de,23*256+channelsAt
        ld b,3
; Print prints B characters from HL at D (the line), E (x) in QC's font (plugin.FnPrint). Out: HL past them.
Print
        ld a,plugin.FnPrint
        jp plugin.Call

channelNames                    ;4 bytes each
        db "ABC ACB BAC"

; The modes at the right of line 23 (the panels' clock's place, #D4..#FB), each in its cells and colours (modeColours,
; from modeCell): to the right those always shown, the order of the channels (from channelsAt, in the white cells
; 29..31) and the looping (loopCell, an icon, or none); to their left those shown at times, TurboSound (turboCell, two
; cells: "TS2" green both modules, "TS1" white on red the first alone: one AY) and fast playing or the pause
; (fastCell, icons).
modeCell        equ 25
fastCell        equ 25
turboCell       equ 26
loopCell        equ 28
channelsAt      equ #D5+5*CharWidth ;"ABC" to the panels' clock's end (its 8 characters from #D5)
        assert channelsAt >= 29*8
modeColours
        db Bright|Yellow
        db Bright|Green, Bright|Green
        db Bright|Cyan
        db Bright|White, Bright|White, Bright|White

        ifdef CHECK_SOURCE_AFTER_PAUSE
checkingSource
        db "Loading..."
checkingSourceEnd
checkSourceAfterPause
        db 0
        endif

turboText
        db "TS"
turboCount
        db "2"

; drawIcon draws the 8x8 icon at HL in line 23's column E - low Line23.
drawIcon
        ld d,high Line23
        ld b,8
drawIconRow
        ld a,(hl)
        ld (de),a
        inc hl
        inc d
        djnz drawIconRow
        ret

iconNone
        dg ........
        dg ........
        dg ........
        dg ........
        dg ........
        dg ........
        dg ........
        dg ........
iconFast                        ;>>, strokes 2 dots thick as the pause's
        dg ........
        dg ##.##...
        dg .##.##..
        dg ..##.##.
        dg .##.##..
        dg ##.##...
        dg ........
        dg ........
iconLoop                        ;a circle with an arrow, 6 dots wide at the right: 4 dots from "TS2", 5 to "ABC"
        dg ....##.#
        dg ...#..##
        dg ..#..###
        dg ..#.....
        dg ..#....#
        dg ...#..#.
        dg ....##..
        dg ........
iconPause                       ;||
        dg ........
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg .##..##.
        dg ........
        dg ........

; The view's state: music QC's settings (plugin.Music*), quarksPerFrame its frame's quarks; Kind and TurboMark the
; format part's (Kind setup's bits 1, 4-5 for Init; TurboMark "2", "1" or 0).
music
        db 0
quarksPerFrame
        db 1
Kind
        db 0
TurboMark
        db 0

        include "keys.asm"

; A Spectrum with one screen can have an external AY. Verify reversible register writes before playing.
requireAy
        call SingleSpectrum
        ret c
        ret nz
        xor a
        ld bc,ports.AyRegister
        out (c),a
        in d,(c)
        ld b,high ports.AyData
        ld a,#55
        out (c),a
        ld b,high ports.AyRegister
        in e,(c)
        ld b,high ports.AyData
        ld a,#AA
        out (c),a
        ld b,high ports.AyRegister
        in h,(c)
        ld b,high ports.AyData
        out (c),d
        ld a,e
        cp #55
        jr nz,noAy
        ld a,h
        cp #AA
        ret z
noAy
        ld hl,noAyText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
noAyText
        db "No AY","."+#80

        include "../common/single-screen.asm"
        include "../common/wait-page.asm"
