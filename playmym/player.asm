; SPDX-License-Identifier: MIT (see LICENSE)
;
; The MYM tunes' player for the MYM plugin, written for QC from the format's description (Marq/Lieves!Tuore & Fit's
; YM2MYM and MYM2YM converters, 2000) and checked against MYMPlay 0.4 for the ZX Spectrum (Zack's port of Marq's)
; frame by frame (mym_test.go), whose work it keeps: each quark a row (R0-R12 written, R13 unless #FF), the tune's
; last fragment played whole (its 128 rows past the tune's end too), then the tune from its start with the registers'
; values as they were (a first fragment's references into the one before: zeroes at the start, the last one's at a
; loop). A file past 16K is read whole at the start into the plugin's pages when it has them, else 16K at a time as
; the reading comes to it (Load); the next fragment is unpacked while one plays, 32 rows a quark.
; The names are the ones the music view (../common/) wants: Init, Play, Mute; setup's bit 7 set at the loop point.

; The file: its rows' count (a word), then the rows packed bit by bit (from each byte's bit 7) in fragments of 128
; rows, a fragment register by register (R0-R13): 0 the register unchanged all through, or 1 and for each row: 0
; unchanged; 1 1 its value (the register's bits: 8,4,8,4,8,4,5,8,5,5,5,8,8,8); 1 0 an offset (7 bits) and a count
; less 1 (7 bits): the rows from that offset in the 128 before this one taken again.
File            equ #C000
Registers       equ 14
fragment        equ 128
quarkRows       equ 32              ;the rows unpacked a quark at most (but a reference's)

; Init starts the tune: its first 16K in, the registers' rows and values 0, its first fragment unpacked, the next
; started; the AY's registers written (R0-R12 0).
Init
        ld hl,Rows
        ld de,Rows+1
        ld bc,Registers*256-1
        ld (hl),0
        ldir
        ld hl,state
        ld de,state+1
        ld bc,stateSize-1
        ld (hl),0
        ldir
        ld a,#FF
        ld (image+AyEnvelopeShape),a
        call readerStart
initUnpack
        call unpackStep
        ld a,(unpackRegister)
        cp Registers
        jr nz,initUnpack
        ld a,fragment           ;the next fragment into the rows' second half
        call unpackFrom
        jr output

; Play plays a quark: the row at the playing place to the image, the place on; at a fragment's end the next one
; playing (the loop point's: setup's bit 7) and the one past it unpacked from then on, else the next's rows unpacked.
Play
        ld a,(playing)
        ld l,a
        ld h,high Rows
        ld de,image
        ld b,Registers
playRegisters
        ld a,(hl)
        ld (de),a
        inc de
        inc h
        djnz playRegisters
        ld hl,(played)          ;the rows played, their high byte the position
        inc hl
        ld (played),hl
        ld a,h
        ld (CurrentPosition),a
        ld hl,playing
        inc (hl)
        ld a,(hl)
        and fragment-1
        jr nz,playUnpack
        ld a,(playing)          ;the next fragment unpacked by now: its 127 quarks' steps are enough
        assert Registers*fragment/quarkRows < fragment-1 ;(a register's 4 steps at most: unpackStep)
        ld hl,loopHalves
        rlca
        jr nc,loopHalf
        inc hl
loopHalf
        ld a,(hl)
        or a
        jr z,playLooped         ;not the tune's start
        ld (hl),0
        ld hl,Setup
        set 7,(hl)
        ld hl,0
        ld (played),hl
        ld (CurrentPosition),hl
playLooped
        ld a,(playing)
        xor fragment
        call unpackFrom
        jr output
playUnpack
        call unpackStep
; output writes the image to the AY through a copy (OutputChip swaps the channels in place), R13 unless #FF (bit 7
; cleared: OutputChip's #80 on is none, a YM dump's #8C a shape).
output
        ld hl,image
        ld de,imageOut
        ld bc,14
        ldir
        ex de,hl
        dec hl                  ;R13's
        ld a,(hl)
        inc a
        jr z,outputShape
        res 7,(hl)
outputShape
        ld ix,imageOut
        jp OutputChip

; unpackFrom starts unpacking a fragment at the rows' place A (0 or 128).
unpackFrom
        ld (unpackAt),a
        xor a
        ld (unpackRegister),a
        ld (unpackRow),a
        ld (unpackStarted),a
        ret

; unpackStep unpacks up to quarkRows rows of the fragment's register (unchanged all through: all 128): at its end the
; next register; at the fragment's end the rows counted, past the tune's the tune from its start (the loop point: the
; next fragment's place).
unpackStep
        ld a,(unpackRegister)
        cp Registers
        ret z
        ld e,a
        ld d,0
        ld hl,current
        add hl,de
        ld (currentAt),hl
        ld hl,bits
        add hl,de
        ld a,(hl)
        ld (valueBits),a
        ld a,high Rows
        add a,e
        ld (rowsAt+1),a
        ld a,(unpackStarted)
        or a
        jr nz,unpackRows
        inc a
        ld (unpackStarted),a
        call readBit
        jr nz,unpackRows        ;packed
        ld b,fragment           ;unchanged all through
unpackSame
        call rowSame
        djnz unpackSame
        jr unpackDone
unpackRows
        ld a,(unpackRow)
        add a,quarkRows
        and -quarkRows          ;the next 32 rows' end
        ld (unpackEnd),a
unpackRow1
        call readBit
        jr nz,unpackChanged
        call rowSame
        jr unpackNext
unpackChanged
        call readBit
        jr z,unpackAgain
valueBits equ $+1
        ld b,8
        call readBits
        call rowValue
        jr unpackNext
unpackAgain                     ;rows from the 128 before taken again
        ld b,7
        call readBits           ;the offset
        ld hl,unpackAt
        add a,(hl)
        ld hl,unpackRow
        add a,(hl)
        sub fragment
        ld (againFrom),a        ;its row: the offset from this row's 128 before
        ld b,7
        call readBits
        inc a
        ld b,a                  ;the count
unpackCopy
        ld a,(rowsAt+1)
        ld h,a
againFrom equ $+1
        ld l,0
        ld a,(hl)
        ld hl,againFrom
        inc (hl)
        call rowValue
        djnz unpackCopy
unpackNext
        ld a,(unpackRow)
        cp fragment
        jr nc,unpackDone
unpackEnd equ $+1
        cp 0
        jr c,unpackRow1
        ret
unpackDone
        xor a
        ld (unpackRow),a
        ld (unpackStarted),a
        ld hl,unpackRegister
        inc (hl)
        ld a,(hl)
        cp Registers
        ret nz
        ld hl,(unpacked)        ;the fragment's rows counted
        ld de,fragment
        add hl,de
        ld (unpacked),hl
        jr c,pastTune           ;past 65535: past any count of rows (65409 and more end there)
        ld de,(rows)
        or a
        sbc hl,de
        ret c
pastTune
        ld a,(unpackAt)         ;past the tune: from its start, the next fragment the loop point (a mark a half: with
        ld hl,loopHalves+1      ;one fragment, the next unpack's mark set before this one's is played)
        rlca
        jr nc,loopMark
        dec hl
loopMark
        ld (hl),1
        ld hl,0
        ld (unpacked),hl
; readerStart starts reading the rows at the file's +2 (its first piece's start).
readerStart
        ld a,1
        ld (readMask),a
        xor a
        jp pieceAt

; rowSame writes the register's value as its next row; rowValue writes A (the register's value from now on). Spoils
; AF, HL.
rowSame
currentAt equ $+1
        ld a,(0)
rowValue
        ld hl,(currentAt)
        ld (hl),a
        push af
        ld a,(unpackAt)
        ld hl,unpackRow
        add a,(hl)
        inc (hl)
rowsAt  equ $+1
        ld hl,Rows
        ld l,a
        pop af
        ld (hl),a
        ret

; readBit: the next bit, NZ for 1. readBits: the next B bits in A (the first the highest). Spoils BC.
readBit
        ld b,1
        call readBits
        or a
        ret
readBits
        ld c,0
readBitsNext
        sla c
readMask equ $+1
        ld a,1
        rrca
        ld (readMask),a
        jr nc,readBitSame
        push hl
        ld hl,(readAt)
pieceEnd equ $+1
        ld a,0                  ;the piece's end's high byte (its low byte 0)
        cp h
        call z,pieceNext
        ld a,(hl)
        ld (readByte),a
        inc hl
        ld (readAt),hl
        pop hl
        ld a,(readMask)
readBitSame
readByte equ $+1
        and 0
        jr z,readBitZero
        inc c
readBitZero
        djnz readBitsNext
        ld a,c
        ret

; pieceNext goes on reading at the next piece of the file (the last's end never reached: lastEnd); pieceAt at piece
; A: its page in at #C000, readAt its start, pieceEnd its end's high byte (a piece but the last ends at a 256 bytes'
; end). Out: HL its start. Spoils AF.
pieceNext
        ld a,(piece)
        inc a
pieceAt
        push bc
        push de
        ld hl,pieces
        ld (piece),a
        add a,a
        add a,a                 ;4 bytes a piece: its page, its start, its end's high byte
        inc a
        ld e,a
        ld d,0
        add hl,de
        ld b,(hl)
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        ld (pieceEnd),a
        ld a,b
        call pageIn
        ex de,hl
        ld (readAt),hl
        pop de
        pop bc
        ret
; pieceSet sets piece A: page B, start DE, end's high byte C. Spoils AF, HL.
pieceSet
        add a,a
        add a,a
        add a,low (pieces+1)
        ld l,a
        ld h,high (pieces+1)
        ld (hl),b
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),c
        ret
        assert high (pieces+1) == high (pieces+1+4*4)
; pageIn pages piece's page A in at #C000: 0-3 the plugin's pages (FnPage), stream+k the file's 16K k read into
; page 0 (FnRead: slow; the AY silent meanwhile, the next quark writes it again; a failure: the plugin's end, QC's
; text) unless it is there (streamHeld). Spoils AF.
pageIn
        push bc
        push de
        push hl
        or a
        jp p,pagePlugin
        ld hl,streamHeld
        cp (hl)
        ld (hl),a
        ld a,0
        jr z,pagePlugin         ;in page 0 already
        ld a,(hl)
        push af
        call Mute
        call RecheckSource
        pop af
        and 3
        rrca
        rrca
        ld h,a
        ld l,0                  ;its byte: 16K k
        ld bc,#4000
        ld d,l
        call ReadFrom           ;(../common/pages.asm)
        jr nc,pageDone
        ld hl,0                 ;QC's text of its error
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
pagePlugin
        call PageIn
pageDone
        pop hl
        pop de
        pop bc
        ret
stream          equ #80
streamHeld                      ;the 16K in page 0 (stream+k), Load's last read: the first
        db stream
lastEnd         equ #BF             ;a last piece's end: never reached (#C000 on: its high byte past #BF)

; Load lists the file's 16Ks as pieces (piece 0 from the file's +2): its rest read into the plugin's pages 1-3 now when
; it has them, else (a 128K) each 16K read into page 0 as the reading comes to it (stream: the second 16K and the first
; read now, a check). In: IX the file's block. Out: CF the file past 64K (A 0) or not read (A its error).
Load
        ld l,(ix+11)
        ld h,(ix+12)
        ld a,(ix+13)
        or a
        jp nz,loadLong          ;past 64K: no MYM
        dec hl                  ;the 16Ks: (its length less 1)/16K +1
        ld a,h
        rlca
        rlca
        and 3
        inc a
        ld (pieces),a
        dec a
        jr z,loadList           ;16K at most: in, page 0 (A 0)
        inc a
        call HasPages
        ld a,0                  ;the plugin's pages: enough
        jr nc,loadList
        ld a,stream
loadList
        ld (loadMode),a
        ld a,(pieces)
        ld b,a
loadPiece                       ;the pieces from the last: piece B-1
        dec b
        ld de,File
        ld a,b
        or a
        jr nz,loadStart
        ld de,File+2
loadStart
        ld a,(pieces)
        dec a
        cp b
        ld c,0                  ;to #FFFF
        jr nz,loadEnd
        ld c,lastEnd
loadEnd
        ld a,(loadMode)
        or b
        ld h,a                  ;its page
        ld a,b
        push bc
        ld b,h
        call pieceSet
        pop bc
        ld a,b
        or a
        jr nz,loadPiece
        ld a,(pieces)
        dec a
        ret z                   ;one: in
        ld a,(loadMode)
        or a
        jr nz,loadCheck
        ld a,(pieces)
        ld b,a
loadPage                        ;pages 1-3: the 16Ks past the first
        dec b
        ret z
        push bc
        ld a,b
        rrca
        rrca
        ld h,a
        ld l,0                  ;its byte: 16K B
        ld d,b
        ld bc,#4000
        call ReadFrom
        pop bc
        ret c
        jr loadPage
loadCheck                       ;stream: the second 16K read, then the first back
        ld hl,#4000
        ld bc,#4000
        ld d,0
        call ReadFrom
        ret c
        ld hl,0
        ld bc,#4000
        ld d,h
        jp ReadFrom
loadLong
        xor a
        scf
        ret

; The registers' bits in the rows.
bits
        db 8,4,8,4,8,4,5,8,5,5,5,8,8,8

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

; The player's variables: the tune's rows (Start's), the file's 16K at #C000 (Start's 0; kept across Init), the
; position bar's count (Start's), the position played (CurrentPosition the rows played's high byte: the position
; bar's list at 0), IsTurboSound (none), setup (view.asm's: bit 0 no looping, bits 2-3 the channels' order; bit 7 the
; loop point); the state Init clears (the reading, the unpacking, the playing, the registers' values, the image of the
; AY's registers) and output's copy.
rows
        dw 0
piece
        db 0
        if high ($+1) != high ($+1+4*4) ;the pieces within a page (pieceSet's), wherever the common files put them
        ds #100-low $
        endif
pieces                          ;the file's pieces: their count, then 4 bytes each: the page (pageIn's), start, end
        ds 1+4*4                ;(its high byte)
loadMode
        db 0
PositionCount
        db 0
CurrentPosition
        dw 0
IsTurboSound
        db 0
Setup
        db 0
state
readAt
        dw 0
unpackAt
        db 0
unpackRegister
        db 0
unpackRow
        db 0
unpackStarted
        db 0
unpacked
        dw 0
playing
        db 0
played
        dw 0
loopHalves                      ;the rows' halves (0, 128) starting the tune again: the loop point
        db 0,0
current
        ds Registers
image
        ds 14
stateSize       equ $-state
imageOut
        ds 14
