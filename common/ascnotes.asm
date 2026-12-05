; SPDX-License-Identifier: MIT (see LICENSE)
;
; ASC Sound Master's note table for the music plugins that play its modules and Pro Sound Creator's (ASC, PSC): the
; periods of the compiled modules' players, byte for byte.

; NotesMake copies ASC Sound Master's tones (86 notes) and 10 more an octave up (the analyzer's 96) to NoteTable
; (the plugin's: a page's start). Spoils BC, DE, HL.
NotesMake
        ld hl,notes
        ld de,NoteTable
        ld bc,96*2
        ldir
        ret
notes
        dw #EDC,#E07,#D3E,#C80,#BCC,#B22,#A82,#9EC,#95C,#8D6,#858,#7E0
        dw #76E,#704,#69F,#640,#5E6,#591,#541,#4F6,#4AE,#46B,#42C,#3F0
        dw #3B7,#382,#34F,#320,#2F3,#2C8,#2A1,#27B,#257,#236,#216,#1F8
        dw #1DC,#1C1,#1A8,#190,#179,#164,#150,#13D,#12C,#11B,#10B,#0FC
        dw #0EE,#0E0,#0D4,#0C8,#0BD,#0B2,#0A8,#09F,#096,#08D,#085,#07E
        dw #077,#070,#06A,#064,#05E,#059,#054,#050,#04B,#047,#043,#03F
        dw #03C,#038,#035,#032,#02F,#02D,#02A,#028,#026,#024,#022,#020
        dw #01E,#01C
        dw #01B,#019,#018,#017,#015,#014,#013,#012,#011,#010
