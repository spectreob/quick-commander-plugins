; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sound Tracker's note table for the music plugins that play its modules and Sound Tracker Pro's (STC, STP): the
; periods of the compiled modules' players, byte for byte; Global Tracker's (GTR) with two periods of its own.

; NotesMake makes NoteTable (the plugin's, 192 bytes in a page: the analyzer's search's), Sound Tracker's periods (its
; and Sound Tracker Pro's): 8 octaves from A, its first one's (noteBase) shifted down an octave each; NotesMakeFrom
; makes them from the first octave's 12 periods at HL. Spoils AF, BC, DE, HL.
NotesMake
        ld hl,noteBase
NotesMakeFrom
        ld (notesBase),hl
        ld de,NoteTable
        ld c,0                  ;the octave
notesOctave
notesBase equ $+1
        ld hl,noteBase
        ld b,12
notesNote
        push bc
        ld a,(hl)
        inc hl
        push hl
        ld h,(hl)
        ld l,a
        ld b,c
        inc b
        jr notesShifts
notesShift
        srl h
        rr l
notesShifts
        djnz notesShift
        ex de,hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ex de,hl
        pop hl
        inc hl
        pop bc
        djnz notesNote
        inc c
        bit 3,c
        jr z,notesOctave
        ret
noteBase
        dw 3832,3600,3424,3200,3032,2856,2696,2544,2400,2272,2136,2016

