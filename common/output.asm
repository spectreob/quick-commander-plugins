; SPDX-License-Identifier: MIT (see LICENSE)
;
; The AY's output of the music plugins: a player's image of the AY's registers (14 bytes, R0..R13 as the AY numbers
; them, Ay*'s places) written to the AY, the channels in the order setup's bits 2-3 tell (view.asm's c: 0 ABC, 1 ACB,
; 2 BAC), R13 alone when its bit 7 is clear (a new envelope's shape). Bulba's PTSPlay's writeAyChip, shared by the
; players.

AyToneA         equ 0
AyToneB         equ 2
AyToneC         equ 4
AyNoise         equ 6
AyMixer         equ 7
AyVolumeA       equ 8
AyVolumeB       equ 9
AyVolumeC       equ 10
AyEnvelope      equ 11
AyEnvelopeShape equ 13

; OutputChip writes the image at IX to the AY chosen (its channels swapped in it first for ACB and BAC: Setup's bits
; 2-3). Out: D #FF, BC #FFFD (the AY's register port: PTSPlay's second AY chosen with it). Spoils AF, E, HL.
OutputChip
        ld a,(Setup)
        and 12
        jr z,channelsSwapped
        add a,low channelTable
        ld e,a
        adc a,high channelTable
        sub e
        ld d,a
        ld b,0
        push ix
        pop hl
        ld a,(de)
        inc de
        ld c,a
        add hl,bc
        ld a,(ix+AyToneB)
        ld c,(hl)
        ld (ix+AyToneB),c
        ld (hl),a
        inc hl
        ld a,(ix+AyToneB+1)
        ld c,(hl)
        ld (ix+AyToneB+1),c
        ld (hl),a
        ld a,(de)
        inc de
        ld c,a
        add hl,bc
        ld a,(ix+AyVolumeB)
        ld c,(hl)
        ld (ix+AyVolumeB),c
        ld (hl),a
        ld a,(de)
        inc de
        ld (mixerSwap1),a
        xor 8
        ld (mixerSwap2),a
        ld a,(de)
        and (ix+AyMixer)
        ld e,a
        ld a,(ix+AyMixer)
mixerSwap1
        rrca                    ;patched: RRCA (ACB), RLCA (BAC): channelTable's
        and %010010
        or e
        ld e,a
        ld a,(ix+AyMixer)
        and %010010
mixerSwap2
        rlca                    ;patched: RLCA (ACB), RRCA (BAC)
        or e
        ld (ix+AyMixer),a
channelsSwapped

        xor a
        ld de,#FFBF

        ld bc,#FFFD
        push ix
        pop hl

writeAyRegister
        out (c),a
        ld b,e
        outi
        ld b,d
        inc a
        cp 13
        jr nz,writeAyRegister
        out (c),a
        ld a,(hl)
        and a
        ret m
        ld b,e
        out (c),a
        ret

channelTable equ $-4            ;ACB, BAC: the tone's and the volume's offsets, RRCA/RLCA, the mixer's bits kept: the
        db 4,5,15,%11001001,0,7,7,%11100100 ;channel in place and the I/O ports' (Mute's #FF; e6395bc)


