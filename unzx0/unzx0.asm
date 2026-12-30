; SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE and unzx0/LICENSE)
;
; UnZX0, a QC plugin unpacking QC's packed files transparently: the link Z_ (MENU.INI) sends it every file of an
; extension z_ and a type (QC's P packs a file of type Y into one of type z, start "_Y"; on FAT SONG.Z_M), a ZX0 stream
; (ZX0 v2, forward: dzx0_standard's) unpacked into the plugin's pages from #C000 of page 0 on and given to QC as a
; file of type Y (common/unpacker.asm: ReasonAs; a PT3 module packed as z_m: FindTune, then PlayPT3). Small files are
; copied from the window whole, larger ones read in portions with FnRead. Data past the pages (64K less a byte at most),
; or a broken stream: the file is QC's (ReasonNotMine, the window put back).
; A stream is told as QC's own ZX0 check tells it (checkMarker, then unpack): first by its end marker (a new offset's
; high part of 256: the last byte but one #55 or #AA, the last greater), then by unpacking it: every copy from within
; the data so far, the data within the pages, the end at the file's last byte.
; The depacker is the "standard" one of ZX0 v2 by Einar Saukas and Urusergi (github.com/einar-saukas/ZX0,
; z80/dzx0_standard.asm; BSD 3-clause licence, (c) 2021 Einar Saukas: its text in unzx0/LICENSE), as QC unpacks, its
; copies checked. The stream: bits taken from the top down, whole bytes between them; literals (a length, the bytes), a
; copy from the last offset (a length), a copy from a new offset (its high part, its low 7 bits in a byte whose bit 0 is
; the length's first bit, a length); the lengths in interlaced Elias gamma code;
; the end is a new offset of 256.
;
; Build: just build in the plugins' folder, or sjasmplus unzx0/unzx0.asm (writes the file UNZX0).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module zx0

StackRoom       equ 96          ;our calls (a match from a page before: CopyFar, Forward, FnPage), QC's Exit, the
                                ;ROM's interrupt
endFirst        equ #55         ;the end marker's bits in the last byte but one: 0 1 eight times, from one place or
endSecond       equ #AA         ;the next (QC's zx0.Check)

; Read one byte and advance HL, refilling only at the input boundary. Keeps BC and DE.
        macro takeByte
        ld a,(inputEnd+1)
        cp h
        jr nz,.ready
        ld a,(inputEnd)
        cp l
        call z,Refill
.ready
        ld a,(hl)
        inc hl
        endm

        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0,0
Start
        assert Start == plugin.Entry
        call inputType
        jp c,NotMine
        call WithPages
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        ld (FileLength),bc
        xor a
        ld (streamState),a
        ld hl,0
        ld (bytesLeft),hl
        ld (bytesLeft+2),a
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,streamStart
        ld hl,BufferSize
        sbc hl,bc
        jr c,streamStart
        ld hl,Window-1
        add hl,bc
        ld a,b
        or a
        jr nz,markerAt
        ld a,c
        cp 2
        jp c,NotMine            ;a byte: no end marker
markerAt
        call HasMarker
        jp nz,NotMine
        call Kept
        ex de,hl
        ld de,Buffer
        jr inputSet

; HasMarker checks the last two bytes (HL on the last). Z when the marker's possible.
HasMarker
        ld d,(hl)
        dec hl
        ld a,(hl)
        cp d
        jr nc,unmarked          ;the last not greater: no end marker
        cp endFirst
        ret z
        cp endSecond
        ret
unmarked
        or 1
        ret

streamStart
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jp z,NotMine            ;FnRead has no backing file for ReasonAs's pages
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,readMarker
        ld hl,WindowSize
        sbc hl,bc
        jr c,readMarker
        ld hl,Window-1          ;the end marker is still in the initial window
        add hl,bc
        jr checkMarker
readMarker
        ld l,(ix+plugin.BlockLength+1)
        ld h,(ix+plugin.BlockLength+2)
        ld a,(ix+plugin.BlockLength)
        sub 2
        jr nc,markerBlock
        dec hl                  ;the block of the byte before the last
markerBlock
        ld b,0
        ld c,a
        inc bc
        inc bc                  ;through the last byte (at most 257, across a block)
        call ReadPortion
        jp c,NotMine            ;unsupported medium or a read error, with the window as given
        ld hl,Portion-1
        add hl,bc
checkMarker
        call HasMarker
        jp nz,NotMine
        ld hl,(FileLength)
        ld de,ChunkSize
        or a
        sbc hl,de
        ld (bytesLeft),hl
        ld a,(ix+plugin.BlockLength+2)
        sbc a,0
        ld (bytesLeft+2),a
        ld hl,ChunkBlocks
        ld (nextBlock),hl
        ld a,1
        ld (streamState),a
        ld hl,Window           ;QC supplied the first portion
        ld de,Portion
        ld bc,ChunkSize
        ldir
        ex de,hl
        ld de,Portion
inputSet                       ;HL just past the buffered input
        ld (inputEnd),hl
        ld a,(PagesMost)
        rrca
        rrca
        and #C0                 ;the room's high byte (4 pages: 0, 64K less a byte)
        ld ix,0
        or a
        jr z,roomSet
        cpl
        ld ixh,a
        ld ixl,#FF              ;the room less 1, negative: ADD IX,BC carries past it
roomSet
        ex de,hl                ;the start of the first input in DE
        ld de,Window
        call unpack
        ld bc,(inputEnd)
        or a
        sbc hl,bc
        jp nz,Broken            ;the end before this portion's last byte
        call BytesLeft
        jp nz,Broken            ;the end in an earlier portion
        call OutAt              ;the data's length
        ld b,h
        ld c,l
        ld a,(rcsSuffix)
        or a
        jr z,giveData
        ld ix,(BlockAt)
        ld (ix+plugin.BlockExtension+2),"r"
giveData
        jp Given

; A native .zx0 file carries the original extension in its long name, e.g. Cobra.scr.rcs.zx0.
; Accept .rcs.zx0 here and pass it as R, like the TR-DOS type z_r. The buffer is free until unpacking starts.
inputType
        xor a
        ld (rcsSuffix),a
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "Z"
        jr nz,typedInput
        ld a,(ix+plugin.BlockExtension+1)
        and #DF
        cp "X"
        jr nz,typedInput
        ld a,(ix+plugin.BlockExtension+2)
        cp "0"
        jr nz,typedInput
        push ix
        ld hl,Buffer
        ld a,plugin.ValLongName
        call plugin.Get
        pop ix
        ret c
        ld de,-(rcsNameEnd-rcsName)
        add hl,de
        ccf
        ret c                   ;shorter than the suffix
        ld de,Buffer
        add hl,de
        ld de,rcsName
        ld b,rcsNameEnd-rcsName
matchRcs
        ld a,(de)
        xor (hl)
        and #DF
        scf
        ret nz
        inc hl
        inc de
        djnz matchRcs
        ld hl,rcsSuffix
        inc (hl)
typedInput
        jp WithType
rcsName
        db ".rcs.zx0"
rcsNameEnd

; unpack unpacks a ZX0 stream forward (QC's zx0.Unpack, each copy checked: within the data and the pages) into the
; pages (common/unpacker.asm's output). In: HL = the stream, DE = the destination (Window, page 0), IX the room less
; 1, negative. Out: HL after the stream, the output after the data. Uses AF, BC, DE, IX.
unpack
        ld bc,#FFFF             ;the last offset: 1 to start with
        push bc
        inc bc
        ld a,#80
literals
        call elias              ;the length
        add ix,bc
        jp c,Broken             ;past the pages
        call PutLiterals
        add a,a                 ;from the last offset or a new one?
        jr c,newOffset
        call elias              ;the length
copy
        add ix,bc
        jp c,Broken             ;past the pages
        ex (sp),hl              ;the offset, the stream kept
        push hl
        add hl,de               ;the destination less the offset (DE from #C000, 32K at most back: CF)
        bit 7,h
        jr z,copyFar
        bit 6,h
        jr z,copyFar            ;in a page before
        push hl
        ld h,d
        ld l,e
        dec hl
        add hl,bc
        pop hl
        jr c,copyFar            ;past the page's end
        ldir
        inc d
        dec d
        call z,pageNext         ;at the page's end
copied
        pop hl
        ex (sp),hl              ;the offset kept, the stream
        add a,a                 ;literals or a new offset?
        jr nc,literals
newOffset
        pop bc                  ;the last offset dropped
        ld bc,#00FE             ;its high part, negative (B 0: eliasBacktrack's check)
        call eliasLoop
        inc c
        ret z                   ;the end
        bit 7,b
        jp nz,Broken            ;the offset's high part past 256
        ld b,c
        push af                 ;the bits already buffered
        takeByte
        ld c,a                  ;the offset's low byte
        pop af
        scf
        rr b                    ;its last bit: the length's first
        rr c
        push bc                 ;the new offset
        ld bc,1                 ;the length
        call nc,eliasBacktrack
        inc c
        jr nz,copy
        inc b
        jp z,Broken             ;a length of 64K would wrap to zero
        jr copy

copyFar                         ;the match from a page before or past the page's end: by places
        pop hl
        push hl                 ;the offset
        call CopyFar
        ld bc,0                 ;(elias's start, as LDIR's)
        jr copied

pageNext                        ;the output's next page (keeps A: the bits)
        push af
        call OutPageNext
        pop af
        ret

elias                           ;BC = a length (B = 0, C = 0 or #FE: its start)
        inc c
eliasLoop
        add a,a                 ;the bits, interlaced: a data bit after each 0
        jr nz,eliasSkip
        takeByte                ;the next 8 bits
        scf                     ;put the new sentinel at bit 0
        rla
eliasSkip
        ret c
eliasBacktrack
        add a,a
        rl c
        rl b
        jp c,Broken             ;64K and more (no stream's: past the pages; BC 0 else, an LDIR of 64K)
        jr eliasLoop

; PutLiterals gives Put only the literals in the current portion, refilling for the rest.
PutLiterals
        push af
        ld a,(streamState)
        cp 1
        jr nz,literalPart
        inc a
        ld (streamState),a     ;from here a decline must put back the first window
literalPart
        push de
        push hl
        ex de,hl
        ld hl,(inputEnd)
        or a
        sbc hl,de               ;HL the bytes left in this portion
        sbc hl,bc
        jr nc,literalAll
        add hl,bc
        ex de,hl                ;DE the literals available
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld (literalLeft),hl
        ld b,d
        ld c,e
        pop hl
        pop de
        ld a,b
        or c
        call nz,Put
        ld bc,(literalLeft)
        call Refill
        jr literalPart
literalAll
        pop hl
        pop de
        ld a,d
        add a,b
        jr c,literalAcross
        inc a                   ;the lows' carry can cross a page only if D+B was #FF
        jr z,literalAcross
        ldir
        pop af
        ret
literalAcross
        pop af
        jp Put

; Refill advances to the next portion. Out: HL = Portion, output page in. Keeps BC and DE.
Refill
        push bc
        push de
        call BytesLeft
        jp z,Broken             ;a read past the declared end
        ld bc,ChunkSize
        or a
        sbc hl,bc
        ld a,(bytesLeft+2)
        sbc a,0
        jr nc,portionCount
        add hl,bc
        ld b,h
        ld c,l                  ;the final portion's actual length
        xor a
        ld h,a
        ld l,a
portionCount
        ld (bytesLeft),hl
        ld (bytesLeft+2),a
        ld hl,(nextBlock)
        call ReadPortion
        jp c,Broken
        ld (nextBlock),hl
        ld hl,Portion
        add hl,bc
        ld (inputEnd),hl
        ld hl,Portion
        pop de
        pop bc
        ret

; BytesLeft gives the low word in HL and Z for no unread portions. Keeps BC and DE.
BytesLeft
        ld hl,(bytesLeft)
        ld a,(bytesLeft+2)
        or h
        or l
        ret

; ReadPortion reads BC bytes at block HL into Portion and returns the next block in HL. The output page stays in.
; CF on failure or a short read.
ReadPortion
        push bc
        ld d,high Portion
        ld a,plugin.FnRead
        call plugin.Call
        pop de
        ret c
        ex de,hl
        sbc hl,bc
        ex de,hl
        ret z
        scf
        ret

Broken
        ld a,(streamState)
        or a
        jp z,RestoreKept
        dec a
        jp z,NotMine            ;no output written yet
        ld hl,0
        ld bc,WindowSize
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        jp nc,NotMine           ;the original window read again
        ld a,plugin.ReasonError ;the window could not be restored: show QC's read error
        jp plugin.Exit

rcsSuffix       db 0            ;a .rcs.zx0 long name
inputEnd        dw 0            ;the address after the last buffered byte
bytesLeft       db 0,0,0        ;file bytes past the buffered portion
nextBlock       dw 0            ;its successor's 256-byte block number
literalLeft     dw 0            ;literals still to write after a portion
streamState     db 0            ;0 whole file buffered, 1 streaming before output, 2 streaming with output

        define StreamInput
        include "../common/unpacker.asm"
        include "../common/pages.asm"
        include "../common/move.asm"

CodeEnd
Bounce          equ CodeEnd     ;a match's 256 bytes from a page to another
Buffer          equ Bounce+256  ;a small file whole
BufferSize      equ plugin.At+Size-StackRoom-Buffer
Portion         equ (Buffer+255)&#FF00 ;a streaming portion, aligned for FnRead
ChunkSize       equ (Buffer+BufferSize-Portion)&#FF00
ChunkBlocks     equ ChunkSize/256
        assert ChunkSize < WindowSize
        endmodule

Size            equ plugin.SizeMost ;the buffer as long as it can be: two chunks, QC's screen not kept

        savebin "UNZX0",plugin.At,zx0.CodeEnd-plugin.At
