; SPDX-License-Identifier: MIT (see LICENSE)
;
; The players' keys, one set for all of them: p (or the mouse's right button) the pause, f fast, l the looping, c the
; order of the channels, b from the beginning, 5 and 8 (cursor left and right) and Space the songs of an AY file, Enter
; or 0 the next file, any other key back to QC. A player takes a key of the set it has no use for as no key, so the
; same key never leaves one player and changes a mode in another.

; KeyRead: plugin.FnKey's key, a capital letter (Caps Shift held) as its small one. Out: A the key, NZ; none: Z,
; A = 0. Spoils BC, DE, HL.
KeyRead
        ld a,plugin.FnKey
        call plugin.Call
        ret z
        sub "A"
        cp "Z"+1-"A"
        jr nc,keyCase
        add a,"a"-"A"
keyCase
        add a,"A"               ;(NZ: no key is 0)
        ret

; KeyShared: Z if the key A is one of the set's but Enter and 0; KeyOthers: the same but p, the right button and b.
; Keeps A. Spoils HL.
KeyShared
        ld hl,sharedKeys
        jr keyIn
KeyOthers
        ld hl,otherKeys
keyIn
        cp (hl)
        ret z
        inc hl
        inc (hl)
        dec (hl)
        jr nz,keyIn
        or a                    ;NZ (A, a key, isn't 0)
        ret
sharedKeys
        db "pb",plugin.KeyMouse|plugin.MouseRight
otherKeys
        db "flc58 ",8,9,0       ;8, 9: Caps Shift's 5 and 8
