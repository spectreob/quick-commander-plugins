; SPDX-License-Identifier: MIT (see LICENSE)
;
; MYM, a QC plugin playing MYM tunes (.mym: PSG register dumps packed by Marq/Lieves!Tuore's YM2MYM): the player
; player.asm, the view ../common/ (as PlayPT3's). The file is its rows' count and the packed rows (past 16K read by
; FnRead: player.asm's Load); a file of no rows, or too short for its rows' fragments, is QC's (plugin.ReasonNotMine),
; one past 64K an error.
; Line 22 shows the format and the file's name (the tune has none); line 23 the modes.
;
; Build: just build in the plugins' folder, or sjasmplus playmym/playmym.asm (writes the file MYM).
        device ZXSPECTRUM128
        include "../plugin.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
        endmodule

StackRoom       equ 96          ;the view's calls, QC's fast and slow functions, the ROM's interrupt

        org plugin.At
        pluginHeader Size,plugin.KindPlay,0,0,0,0
        module mym
Start
        assert Start == plugin.Entry
        ld hl,(File)            ;its rows
        ld a,h
        or l
        jr z,notMine
        ld (rows),hl
        call rowsIn
        jr nc,notMine           ;too short for them
        ld hl,(rows)
        dec hl                  ;the position bar's 256-row steps: (rows+255)/256
        ld a,h
        inc a
        ld (PositionCount),a
        call Load
        jr c,notLoaded
        xor a                   ;no kinds, no TurboSound
        ld (Kind),a
        ld (TurboMark),a
        call NotesMake
        jp View
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
notLoaded                       ;past 64K (A 0: its text) or not read (QC's text)
        ld hl,0
        or a
        jr nz,errorText
        ld hl,longText
errorText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
longText
        db "Too long for an MYM tun","e"+#80

; rowsIn: CF if the file can hold its rows' fragments, 14 bits each at least (a register unchanged all through a bit;
; the last fragment's rows fewer than 128 too): 2+(14*fragments+7)/8 bytes. QC loads the file alone, the window past it
; as it was. A file of 64K and more Load refuses. Spoils AF, DE, HL.
rowsIn
        ld a,(ix+plugin.BlockLength+2)
        or a
        scf
        ret nz
        ld hl,(rows)
        dec hl
        add hl,hl               ;(rows-1)/128 in CF and H
        ld l,h
        ld h,0
        rl h
        inc hl                  ;the fragments
        ld d,h
        ld e,l
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de               ;7 for each
        inc hl
        inc hl
        inc hl
        srl h
        rr l
        srl h
        rr l                    ;their bytes: (14*fragments+7)/8
        inc hl
        inc hl                  ;and the rows' word
        ld e,(ix+plugin.BlockLength)
        ld d,(ix+plugin.BlockLength+1)
        ex de,hl
        or a
        sbc hl,de
        ccf
        ret

; ShowFormat (the view's): line 22 "MYM   : " and the file's name (../common/name.asm: the tune has none); the
; position bar's places: CurrentPosition's 256-row steps from 0, their count PositionCount.
ShowFormat
        ld hl,formatText
        ld de,22*256
        ld b,8
        call Print
        call ShowFileName
        ld hl,0
        ld (PositionListAt),hl
        ld hl,PositionCount
        ld (PositionCountAt),hl
        ret

formatText
        db "MYM   : "

        define CHECK_SOURCE_AFTER_PAUSE
        include "../common/view.asm"
        include "../common/analyzer.asm"
        include "../common/output.asm"
        include "../common/name.asm"
        include "../common/stnotes.asm"
        include "../common/pages.asm"
        include "player.asm"
        endmodule

CodeEnd                         ;the file's end: the bars, the note table, the name's buffer and the rows past it
        module mym
        align 256
Bars                            ;the analyzer's bars (analyzer.asm), the AY's registers from +#90
        ds #100
NoteTable                       ;Sound Tracker's periods (../common/stnotes.asm's NotesMake: the analyzer's), a page
        ds 96*2
        align 256
Rows                            ;each register's 256 rows: two fragments (player.asm), a page's each
        ds Registers*256
NameText                        ;plugin.ValLongName's 256 bytes
        ds #100
        endmodule
        assert low mym.Bars == 0 && low mym.NoteTable == 0 && low mym.Rows == 0

Size            equ mym.NameText+#100+StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "PLAYMYM",plugin.At,CodeEnd-plugin.At
