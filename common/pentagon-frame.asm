; SPDX-License-Identifier: MIT (see LICENSE)
;
; A Pentagon's frame for the exact pictures: its length measured, IM 2's table for the frame's code (the beam's
; time from the interrupt). The plugin's page 0 at #C000 holds the table and its handler (#F000-#F100, #F1F1-#F1F3)
; while the interrupts come.

ExactTable      equ #F000       ;IM 2's table, 257 bytes of high ExactHandler
ExactHandler    equ #F1F1       ;RET, a JP while the frame is measured
ExactRomI       equ #3F         ;I as the ROM has it
ExactPaperT     equ 17988       ;a Pentagon's first paper pixel, T-states after the interrupt
ExactLineT      equ 224

; ExactTableSet puts the table and its handler (RET) in place. Spoils AF, BC, DE, HL.
ExactTableSet
        ld hl,ExactTable
        ld (hl),high ExactHandler
        ld de,ExactTable+1
        ld bc,256
        ldir
        ld a,#C9                ;RET
        ld (ExactHandler),a
        ret

; ExactIm2 sets IM 2 with the table. Spoils AF.
ExactIm2
        ld a,high ExactTable
        ld i,a
        im 2
        ret

; ExactOff gives IM 1 back, before QC is called. Spoils AF.
ExactOff
        im 1
        ld a,ExactRomI
        ld i,a
        ret

; ExactMeasure counts the rounds of a 27 T-state loop from one interrupt to the next. Out: NC for a Pentagon's frame
; (2637..2669 rounds: 71 680 T-states), IM 2 and I set, the interrupts off. Spoils AF, BC, DE, HL.
ExactMeasure
        di
        call ExactTableSet
        call ExactIm2
        ei
        halt                    ;a pending interrupt may end the first HALT at once,
        ei                      ;so the second one is the frame's start (the handler leaves the interrupts off)
        halt
        ld hl,exactCounted
        ld (ExactHandler+1),hl
        ld a,#C3                ;JP
        ld (ExactHandler),a
        ld hl,0
        ei
exactCount
        inc hl
        ld a,h
        cp high 6144
        jp c,exactCount
        di                      ;no interrupt at all
        push hl
exactCounted
        pop af                  ;the interrupt's return address
        ld a,#C9
        ld (ExactHandler),a
        ld de,-2637
        add hl,de
        ccf
        ret c                   ;fewer
        ld de,2637-2670
        add hl,de               ;CF: more
        ret
