; SPDX-License-Identifier: MIT (see LICENSE)
;
; The picture viewers' 500-frame delay and the Tunes setting.
        include "slidecell.asm"
        module slideshow

Frames          equ #5C78       ;the ROM's frame count, low word
Duration        equ 500
Keyboard        equ #FE

Start
        ld a,plugin.ValMusic
        call plugin.Get
        jr nc,modeKnown
        ld l,0
modeKnown
        ld a,l
        ld (music),a
        xor a
        ld (armed),a
        jr restart

Toggle
        ld a,(music)
        xor plugin.MusicNoLoop
        ld (music),a
        ld l,a
        ld h,0
        ld a,plugin.ValMusic
        call plugin.Put
restart
        ifdef SLIDESHOW_LOCAL_FRAMES
        ld hl,Duration
        else
        ld hl,(Frames)
        endif
        ld (timer),hl
        ret

; Expired returns CF at the end of the delay in once mode. Keeps DE.
Expired
        call Once
        ret z
        ifdef SLIDESHOW_LOCAL_FRAMES
        ld hl,(timer)
        dec hl
        ld (timer),hl
        ld a,h
        or l
        ret nz
        scf
        else
        ld hl,(Frames)
        ld bc,(timer)
        sbc hl,bc               ;CF was cleared by AND
        ld bc,-Duration
        add hl,bc
        endif
        ret

; Once returns NZ in the timed mode and clears CF.
Once
        ld a,(music)
        and plugin.MusicNoLoop
        ret

; RawKey waits for all keys up before accepting another. A is 0 for none, Enter, "0", "l", or 1 for another key.
RawKey
        xor a
        in a,(Keyboard)
        cpl
        and %00011111
        jr z,keysUp
        ld a,(armed)
        or a
        ret z
; DecodeKey is also used after the border viewer has already accepted the raw key.
DecodeKey
        ld a,#BF               ;Enter, L, K, J, H
        in a,(Keyboard)
        ld c,a
        rra
        ld a,13
        ret nc
        ld a,#EF               ;0, 9, 8, 7, 6
        in a,(Keyboard)
        rra
        ld a,"0"
        ret nc
        bit 1,c
        ld a,1
        ret nz
        xor a
        ld (armed),a
        ld a,"l"
        or a
        ret
keysUp
        ld a,1
        ld (armed),a
        xor a
        ret

ExitKey
        cp 13
        jr z,nextFile
        cp "0"
        ld a,plugin.ReasonEnd
        jr nz,leave
nextFile
        ld a,plugin.ReasonNext
leave
        jp plugin.Exit

music   db 0
timer   dw 0
armed   db 0

        endmodule
