; SPDX-License-Identifier: MIT (see LICENSE)
;
; A text-mode pointer borrows its cells' characters. The video backend maps
; the cells for writing and restores its page afterwards. Colours stay in place.
MousePointer
        ld hl,(mouseCellAt)
        ld a,h
        or a
        jr nz,mouseCellRestore
        ld hl,(MouseHeld)       ;a held button scrolls: the pointer stays off the screen till its release
        dec h                   ;MouseVisible
        ld a,h
        or l
        ret nz
        ld hl,(MousePlace)
        ld a,h
        or l
        ret z
        call WideMouseCoords
        call MouseCellAddress
        ld (mouseCellAt),hl
        ld a,(hl)
        ld (mouseCellCode),a
        ld (hl),MouseCellGlyph
        ifdef MOUSE_TEXT_PAIR
        ld a,l
        cp MouseCellColumns-1
        jp z,MouseCellEnd
        inc l
        ld a,(hl)
        ld (mouseCellSecondCode),a
        ld (hl),MouseCellGlyph+1
        endif
        jp MouseCellEnd

mouseCellRestore
        push hl
        call MouseCellMap
        pop hl
mouseCellCode equ $+1
        ld (hl),0
        ifdef MOUSE_TEXT_PAIR
        ld a,l
        cp MouseCellColumns-1
        jr z,mouseCellRestored
        inc l
mouseCellSecondCode equ $+1
        ld (hl),0
mouseCellRestored
        endif
        ld hl,0
        ld (mouseCellAt),hl
        jp MouseCellEnd

mouseCellAt     dw 0
