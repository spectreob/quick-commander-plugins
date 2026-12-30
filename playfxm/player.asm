; SPDX-License-Identifier: MIT (see LICENSE)
;
; Fuxoft AY Language's player for the FXM plugin, written for QC from the format's description (Sergey Bulba's: his
; Ay_Emul's Players.pas, FXM_Get_Registers, and his disassembly of Fuxoft's player of "Ala Turca") and checked against
; that player (its copy in the disks' boots and games: Fuxoft's code, the #8D noise's mask his #1F) frame by frame
; (fxm_test.go), whose work it keeps: a note's first quark its sample's start alone (no ornament, no tick: both from the
; next), the ornament's note steps from the note as summed, the volume and the tone and the noise as the module gives
; them (unmasked; a channel's volume 0 while its tone is), the mixer's bytes rotated to their places, R13 0 written each
; quark (its envelope's shape 0 again each quark; R11-R12 0). A note past the periods takes the last (the original
; reads its own code there); #8C (the original calls the code at the address) is skipped. The names are the ones the
; music view (../common/) wants: Init (the module at its file's +6), Play, Mute.

; The file: "FXSM", the address the module was at, the module: its channels' rows' addresses, then rows, samples and
; ornaments anywhere, by their addresses. A row: a note (1-#7F; 0 a rest) and its quarks; #80 a jump, #81 a call, #82
; a loop's count (#83 its end), #84 the noise, #85 the mixer's byte, #86 the ornament, #87 the sample, #88 the
; transposition, #89 the call's return, #8A the sample going on across notes, #8B from its start at each, #8C a code's
; address, #8D the noise added (#1F), #8E the transposition added. A sample: a volume (0-#1D) and its quarks, or a
; volume +#32 for one quark, #80 a jump. An ornament: a byte a quark, the tone's addition or (#82 on, #83 off) the
; note's, #84 the mixer's tone and noise bits flipped, #80 a jump.
File            equ #C000
Module          equ File+6

; A channel's state (IX): its row's place, the quarks left, the mixer's byte, the sample's place, its quark's quarks
; left, the tone, the volume, the sample, the ornament's place, the flags (bit 0 the sample going on, 1 going on now, 2
; a note in this quark, 3 the ornament's note steps), the transposition, the ornament, the note, the stack's top.
chRow           equ 0
chSkip          equ 2
chMixer         equ 3
chPlace         equ 4
chTick          equ 6
chTone          equ 7
chVolume        equ 9
chSample        equ 10
chOrnamentPlace equ 12
chFlags         equ 14
chTransposition equ 15
chOrnament      equ 16
chNote          equ 18
chStack         equ 19
channelSize     equ 21
stackSize       equ 32

; NotesMake makes NoteTable: Fuxoft's 84 periods, then 12 more, each half the one an octave down (the analyzer's 96).
; Spoils AF, BC, DE, HL.
NotesMake
        ld hl,periods
        ld de,NoteTable
        ld bc,84*2
        ldir
        ld hl,NoteTable+72*2
        ld b,12
notesHalf
        ld a,(hl)
        inc hl
        push hl
        ld h,(hl)
        ld l,a
        srl h
        rr l
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        pop hl
        inc hl
        djnz notesHalf
        ret
periods
        dw #FBF,#EDC,#E07,#D3D,#C7F,#BCC,#B22,#A82,#9EB,#95D,#8D6,#857
        dw #7DF,#76E,#703,#69F,#640,#5E6,#591,#541,#4F6,#4AE,#46B,#42C
        dw #3F0,#3B7,#382,#34F,#320,#2F3,#2C8,#2A1,#27B,#257,#236,#216
        dw #1F8,#1DC,#1C1,#1A8,#190,#179,#164,#150,#13D,#12C,#11B,#10B
        dw #0FC,#0EE,#0E0,#0D4,#0C8,#0BD,#0B2,#0A8,#09F,#096,#08D,#085
        dw #07E,#077,#070,#06A,#064,#05E,#059,#054,#04F,#04B,#047,#043
        dw #03F,#03B,#038,#035,#032,#02F,#02D,#02A,#028,#025,#023,#021

; Init starts the module: the state cleared, the noise 0 (as the original), each channel at its rows, its first row
; read in the first quark, the mixer's byte 8 (no noise), no ornament (address 0, as the original), its stack empty;
; the AY's registers written.
Init
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        xor a
        ld (noise),a
        ld hl,Module
        ld ix,stateA
        ld de,stacks+stackSize
        ld b,3
channelInit
        push bc
        ld (ix+chStack),e
        ld (ix+chStack+1),d
        push de
        call wordAt
        ld (ix+chRow),e
        ld (ix+chRow+1),d
        pop de
        ld (ix+chSkip),1
        ld (ix+chMixer),8
        push hl
        ld hl,stackSize
        add hl,de
        ex de,hl
        ld bc,channelSize
        add ix,bc
        pop hl
        pop bc
        djnz channelInit
        jr output

; Play plays a quark: each channel's (its row when its quarks run out, its sample, its ornament), then the mixer
; (A's byte, B's rotated once, C's twice) and the image to the AY.
Play
        ld ix,stateA
        ld hl,image+AyToneA
        ld (toneAt),hl
        call channelPlay
        ld (image+AyVolumeA),a
        ld ix,stateB
        ld hl,image+AyToneB
        ld (toneAt),hl
        call channelPlay
        ld (image+AyVolumeB),a
        ld ix,stateC
        ld hl,image+AyToneC
        ld (toneAt),hl
        call channelPlay
        ld (image+AyVolumeC),a
        ld a,(stateC+chMixer)
        rlca
        ld b,a
        ld a,(stateB+chMixer)
        or b
        rlca
        ld b,a
        ld a,(stateA+chMixer)
        or b
        ld (image+AyMixer),a
; output writes the image to the AY through a copy (OutputChip swaps the channels in place), R13 (0) each time.
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ld ix,imageOut
        jp OutputChip

; channelPlay plays the channel's (IX) quark: its row when its quarks run out; else its sample's quark (the next
; volume when its quarks run out) and its ornament's; then its tone to the image (toneAt), the noise to R6. Out: A
; the volume (0 while the tone is). A damaged module's jumps can lead round with no note: past 256 commands and jumps
; the quark goes on without them (jumpCounted).
channelPlay
        ld hl,jumps
        ld (hl),0
        dec (ix+chSkip)
        jp z,rowRead
sampleStep
        dec (ix+chTick)
        jr nz,ornamentStep
        ld l,(ix+chPlace)
        ld h,(ix+chPlace+1)
sampleNext
        ld a,(hl)
        cp #80
        jr nz,sampleRow
        call jumpCounted
        jr z,sampleRow
        inc hl
        call wordAt
        ex de,hl
        jr sampleNext
sampleRow
        inc hl
        cp #1E
        jr c,sampleVolume
        sub #32
        ld (ix+chVolume),a
        ld (ix+chTick),1
        jr samplePlaced
sampleVolume
        ld (ix+chVolume),a
        ld a,(hl)
        inc hl
        ld (ix+chTick),a
samplePlaced
        ld (ix+chPlace),l
        ld (ix+chPlace+1),h
ornamentStep
        ld a,(ix+chTone)
        or (ix+chTone+1)
        jr z,channelOut
        bit 2,(ix+chFlags)
        jr nz,channelOut
        ld l,(ix+chOrnamentPlace)
        ld h,(ix+chOrnamentPlace+1)
ornamentNext
        ld a,(hl)
        inc hl
        ld (ix+chOrnamentPlace),l
        ld (ix+chOrnamentPlace+1),h
        cp #80
        jr nz,ornamentNotes
        call jumpCounted
        jr z,channelOut
        call wordAt
        ex de,hl
        jr ornamentNext
ornamentNotes
        cp #82
        jr nz,ornamentTones
        set 3,(ix+chFlags)
        jr ornamentNext
ornamentTones
        cp #83
        jr nz,ornamentMixer
        res 3,(ix+chFlags)
        jr ornamentNext
ornamentMixer
        cp #84
        jr nz,ornamentStepped
        ld a,9
        xor (ix+chMixer)
        ld (ix+chMixer),a
        jr ornamentNext
ornamentStepped
        bit 3,(ix+chFlags)
        jr z,ornamentTone
        add a,(ix+chNote)
        ld (ix+chNote),a
        call periodOf
        jr toneSet
ornamentTone
        ld e,a
        rla
        sbc a,a
        ld d,a
        ld l,(ix+chTone)
        ld h,(ix+chTone+1)
        add hl,de
        ex de,hl
toneSet
        ld (ix+chTone),e
        ld (ix+chTone+1),d
channelOut
noise equ $+1
        ld a,0
        ld (image+AyNoise),a
        res 2,(ix+chFlags)
        ld e,(ix+chTone)
        ld d,(ix+chTone+1)
toneAt equ $+1
        ld hl,0
        ld (hl),e
        inc hl
        ld (hl),d
        ld a,d
        or e
        ret z
        ld a,(ix+chVolume)
        ret

; rowRead reads the channel's (IX) row: its commands, then a note (with the transposition; 0 a rest: the tone 0) and
; its quarks: the ornament from its start, the sample from its start (but with #8A after this note's first: its
; quark goes on).
rowRead
        ld l,(ix+chRow)
        ld h,(ix+chRow+1)
rowNext
        ld a,(hl)
        inc hl
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        or a
        jp m,rowCommand
        ld de,0
        jr z,rowRest
        add a,(ix+chTransposition)
        ld (ix+chNote),a
        res 3,(ix+chFlags)
        call periodOf
rowRest
        ld a,(hl)
        inc hl
        ld (ix+chRow),l
        ld (ix+chRow+1),h
        ld (ix+chSkip),a
        ld (ix+chTone),e
        ld (ix+chTone+1),d
        ld a,(ix+chOrnament)
        ld (ix+chOrnamentPlace),a
        ld a,(ix+chOrnament+1)
        ld (ix+chOrnamentPlace+1),a
        set 2,(ix+chFlags)
        bit 1,(ix+chFlags)
        jp nz,sampleStep
        bit 0,(ix+chFlags)
        jr z,sampleStart
        set 1,(ix+chFlags)
sampleStart
        ld l,(ix+chSample)
        ld h,(ix+chSample+1)
        ld a,(hl)
        inc hl
        ld (ix+chVolume),a
        ld a,(hl)
        inc hl
        ld (ix+chTick),a
        ld (ix+chPlace),l
        ld (ix+chPlace+1),h
        jp channelOut

; rowCommand runs the command A (#80-#8E; past them nothing) at HL (its operands'), then reads the row on.
rowCommand
        call jumpCounted
        ld de,0
        jp z,rowRest
        and #7F
        cp commandsCount
        jp nc,rowNext
        add a,a
        ld e,a
        ld d,0
        push hl
        ld hl,commands
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ex (sp),hl
        ret
commands
        dw commandJump,commandCall,commandLoop,commandLoopEnd,commandNoise,commandMixer,commandOrnament
        dw commandSample,commandTransposition,commandReturn,commandOn,commandOff,commandCode,commandNoiseAdd
        dw commandTranspositionAdd
commandsCount   equ ($-commands)/2
commandCall
        call wordAt
        push de
        ld d,h
        ld e,l
        call stackPush          ;the return: past the address
        pop hl
        jp rowNext
commandJump
        call wordAt
        ex de,hl
        jp rowNext
commandLoop
        ld d,(hl)               ;the count
        inc hl
        call stackPush
        ld d,h
        ld e,l
        call stackPush          ;the loop's start
        jp rowNext
commandLoopEnd
        push hl
        call stackPop
        push de
        call stackPop
        dec d
        jr z,loopDone
        call stackPush
        pop de
        call stackPush
        pop hl
        ex de,hl
        jp rowNext
loopDone
        pop de
        pop hl
        jp rowNext
commandNoise
        ld a,(hl)
        inc hl
        ld (noise),a
        jp rowNext
commandMixer
        ld a,(hl)
        inc hl
        ld (ix+chMixer),a
        jp rowNext
commandOrnament
        call wordAt
        ld (ix+chOrnament),e
        ld (ix+chOrnament+1),d
        jp rowNext
commandSample
        call wordAt
        ld (ix+chSample),e
        ld (ix+chSample+1),d
        jp rowNext
commandTransposition
        ld a,(hl)
        inc hl
        ld (ix+chTransposition),a
        jp rowNext
commandReturn
        call stackPop
        ex de,hl
        jp rowNext
commandOn
        set 0,(ix+chFlags)
        res 1,(ix+chFlags)
        jp rowNext
commandOff
        res 0,(ix+chFlags)
        res 1,(ix+chFlags)
        jp rowNext
commandCode
        inc hl
        inc hl
        jp rowNext
commandNoiseAdd
        ld a,(noise)
        add a,(hl)
        inc hl
        and #1F
        ld (noise),a
        jp rowNext
commandTranspositionAdd
        ld a,(hl)
        inc hl
        add a,(ix+chTransposition)
        ld (ix+chTransposition),a
        jp rowNext

; wordAt: DE the module's address at HL moved to its place (the displacement), HL past it. Spoils AF.
wordAt
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        push hl
displacement equ $+1
        ld hl,0
        add hl,de
        ex de,hl
        pop hl
        ret
; jumpCounted: Z when the channel's quark has had 256 commands and jumps. Keeps A.
jumpCounted
        push hl
        ld hl,jumps
        dec (hl)
        pop hl
        ret
; stackPush pushes DE on the channel's (IX) stack; a damaged module's calls with no return stop at the stacks' start,
; its returns with no call at their end. Spoils AF.
stackPush
        push hl
        ld l,(ix+chStack)
        ld h,(ix+chStack+1)
        ld a,l
        cp low stacks
        jr z,stackKept
        dec hl
        ld (hl),d
        dec hl
        ld (hl),e
        jr stackSet
; stackPop pops DE from the channel's (IX) stack. Spoils AF.
stackPop
        push hl
        ld l,(ix+chStack)
        ld h,(ix+chStack+1)
        ld a,l
        cp low (stacks+3*stackSize)
        jr z,stackKept
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
stackSet
        ld (ix+chStack),l
        ld (ix+chStack+1),h
stackKept
        pop hl
        ret
; periodOf: DE note A's period (its index A-1 in a byte, as the original, past the periods the last). Spoils AF.
periodOf
        dec a
        and #7F
        cp 84
        jr c,periodIn
        ld a,83
periodIn
        add a,a
        push hl
        ld l,a
        ld h,high NoteTable
        ld e,(hl)
        inc l
        ld d,(hl)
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

; The player's variables: the positions' count (none: the position bar's), the position played (CurrentPosition 0:
; no mark), IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the loop
; point, never: the module loops by its jumps); the state Init clears (the channels, their stacks, the image of the
; AY's registers) and output's copy.
PositionCount
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
state
stateA
        ds channelSize
stateB
        ds channelSize
stateC
        ds channelSize
stacks
        ds 3*stackSize
        assert 3*stackSize < 256 && (stackSize & 1) == 0 ;the stacks' ends told by the low byte
jumps
        db 0
image
        ds 14
stateSize       equ $-state
imageOut
        ds 14
