; SPDX-License-Identifier: MIT (see LICENSE)
;
; TurboSound for the music plugins: a file of two modules (Vortex Tracker's pair of PT3 modules, Ay_Emul's of the
; other formats') and the second AY (NedoPC's TurboSound: #FF and #FE to the AY's register port choose the first and
; the second AY). The plugin's module gives ports.AyRegister and ports.AyData and Bounce (256 bytes of its memory:
; ../common/move.asm's) and includes ../common/pages.asm and ../common/move.asm.

; PairTail tells if the file is a TurboSound pair: its last 16 bytes give the format's sign, size1, the sign,
; size2 and "02TS", with both modules right before them. If both fit in the window, SecondPage stays 0. For a
; pair that needs another page, the first module must fit in the window and the second must fit in page 1 from
; its block's start. The tail and then the second module are read into page 1 (SecondPage 1). With one page,
; PlayPT3 reads the tail into Bounce to determine FirstSize. SQT needs page 1 for the second module. For a file already
; in the pages (ReasonAs, BlockEsx InPages), Fetch gets the tail and Backward moves the second module into page 1.
; A read error ends the plugin with QC's text. In: DE the sign ("PT3!" or "SQT!"), IX the file's block. Out: Z,
; HL the second module's address (#C000 + size1 in page 0, or #C000 + size1's low byte in page 1); NZ, no pair.
; FirstSize is size1 from the pair's tail or the file length (#FFFF past 64K). Page 0 in. Spoils AF, BC, DE.
PairTail
        ld (pairSign),de
        ld hl,#FFFF
        ld (FirstSize),hl
        xor a
        ld (SecondPage),a
        or (ix+plugin.BlockLength+2)
        ret nz                  ;past 64K
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (pairLength),hl
        ld (FirstSize),hl
        ld de,-#4001
        add hl,de
        jr c,pairPages          ;past the window
        ld hl,(pairLength)
        ld de,#C000-16
        add hl,de               ;its tail in the window
        ld a,h
        cp #C0
        jp c,pairNone           ;shorter than its tail
        call pairSizes
        ret nz
        ld de,#C000
        add hl,de
        ret                     ;(Z)
pairPages                       ;the tail read into page 1
        ld a,2
        call HasPages
        ifdef PairFirstOnOnePage
        jp c,pairOver
        else
        jr c,pairNone
        endif
pairTailRead
        ld hl,(pairLength)
        ld de,-16
        add hl,de
        ld bc,16
        ld a,(FileEsx)          ;(HasPages')
        cp plugin.InPages
        jr nz,pairTailFile
        ld de,Bounce
        call Fetch              ;the tail from the pages
        ld hl,Bounce
        jr pairTailGot
pairTailFile
        ld d,1
        call ReadFrom           ;(page 1 in)
        jp c,pairReadFailed
pairTailGot
        call pairSizes
        jr nz,pairFirst
        ld (FirstSize),hl
        ld a,h                  ;size1 in the window: #4000 at most
        cp #40
        jr c,pairFirstFits
        jr nz,pairFirst
        ld a,l
        or a
        jr nz,pairFirst
pairFirstFits
        push hl
        ld a,l                  ;size2 from size1's low byte: #4000 at most
        add a,c
        ld a,b
        adc a,0
        cp #40
        jr c,pairSecondFits
        jr nz,pairFirstPop
        ld a,l
        add a,c
        jr nz,pairFirstPop
pairSecondFits
        pop hl
        ld a,(FileEsx)
        cp plugin.InPages
        jr nz,pairSecondFile
        push hl
        ld e,l
        ld d,#40                ;page 1 from #C000 plus size1's low byte
        call Backward           ;the second module from the pages (up: over its own bytes there)
        pop hl
        ld h,#C0
        jr pairSecondGot
pairSecondFile
        ld d,1
        call ReadFrom           ;the second module: page 1
        jp c,pairReadFailed
pairSecondGot
        ld a,1
        ld (SecondPage),a
        xor a
        call PageIn
        cp a                    ;(Z)
        ret
pairFirstPop
        pop hl
        ld a,"1"                ;the pair is known, but its second module will not fit
        ld (TurboMark),a
pairFirst                       ;page 0 back
        xor a
        call PageIn
pairNone
        or 1                    ;(NZ)
        ret
        ifdef PairFirstOnOnePage
pairOver                        ;one page: the tail goes straight into Bounce (one or two blocks)
        ld a,(FileEsx)
        cp plugin.InPages
        jr z,pairNone           ;a file in one page has no tail beyond the window
        ld hl,(pairLength)
        ld de,-16
        add hl,de
        ld a,l
        push af
        add a,16
        ld c,a
        ld a,0
        adc a,a
        ld b,a                  ;the bytes read over: from the block's start
        ld l,h
        ld h,0
        ld d,high Bounce
        ld a,plugin.FnRead
        call plugin.Call
        pop hl                  ;H: offset in the block
        jr c,pairReadFailed
        ld l,h
        ld h,high Bounce
        call pairSizes
        jr nz,pairNone
        ld (FirstSize),hl
        ld a,"1"                ;the footer identifies a pair even without a second page
        ld (TurboMark),a
        jr pairNone
        endif

pairReadFailed                  ;a read failed: QC's text of its error
        ld hl,0
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit

; pairSizes tells if the tail at HL is a pair's of the file's length (pairLength). Out: Z, HL size1, BC size2; NZ:
; none. Spoils AF, DE.
pairSizes
        push hl
        ld de,12
        add hl,de
        ld de,signTs
        call sameSign
        pop hl
        ret nz
        ld de,(pairSign)
        call sameSign
        ret nz
        ld c,(hl)
        inc hl
        ld b,(hl)               ;size1
        inc hl
        push bc
        ld de,(pairSign)
        call sameSign
        ld c,(hl)
        inc hl
        ld b,(hl)               ;size2
        pop hl                  ;size1
        ret nz
        push hl
        add hl,bc
        ld de,16
        add hl,de               ;the pair and the tail
        ld de,(pairLength)
        or a
        sbc hl,de
        pop hl
        ret                     ;Z: the pair the whole file

; SecondIn pages the second module's page in (SecondPage: none to do with it in the window), FirstIn the window back.
; Keep BC, DE, HL; spoil AF.
SecondIn
        ld a,(SecondPage)
        or a
        ret z
        jp PageIn
FirstIn
        ld a,(SecondPage)
        or a
        ret z
        xor a
        jp PageIn

; sameSign: Z if the 4 bytes at HL are those at DE; HL past them. Spoils AF, DE.
sameSign
        push bc
        ld b,4
sameByte
        ld a,(de)
        cp (hl)
        inc hl
        inc de
        jr nz,sameEnd
        djnz sameByte
sameEnd
        pop bc
        ret

pairSign
        dw 0
pairLength
        dw 0
SecondPage                      ;the second module's page: 0 the window, 1 read there by PairTail
        db 0
FirstSize                       ;PairTail's: the first module's length (a pair's size1, else the file's)
        dw 0
signTs
        db "02TS"

; TwoAys tells if a second AY answers: the first AY's register 0 written, then the second's, the first's read back
; (one AY: #FE chooses none, 0 the same register; an AY that isn't read gives #FF). Out: Z = two AYs; the first AY
; chosen. Keeps HL.
TwoAys
        ld bc,ports.AyRegister
        ld de,#FF00             ;D: the first AY, E: register 0
        out (c),d
        out (c),e
        ld b,high ports.AyData
        ld a,#55
        out (c),a
        ld b,d                  ;(high ports.AyRegister)
        dec d                   ;#FE: the second AY
        out (c),d
        out (c),e
        ld b,high ports.AyData
        out (c),e               ;0
        inc d
        ld b,d
        out (c),d
        out (c),e
        in a,(c)
        cp #55
        ret
        assert high ports.AyRegister == #FF
