; SPDX-License-Identifier: MIT (see LICENSE)
;
; UnHrust, a QC plugin unpacking Hrust's files transparently: the link P_ (MENU.INI) sends it every file of an extension
; p_ and a type (QC 3.11's h packed a file of type Y into one of type p, start "_Y"; on FAT SONG.P_M), the link P! the
; files of type p alone (some disks' packed texts and pictures; before FindTune's P: a module of type p is FindTune's):
; a Hrust 2 block ("hr2", packed or stored) or a Hrust 1 one ("HR") unpacked into the plugin's pages from #C000 of page
; 0 on and given to QC as a file of type Y, of type p alone as code, C (common/unpacker.asm: ReasonAs; a PT3 module
; packed as p_m: FindTune, then PlayPT3; a text of type p: FindType, then the text viewer). Short files
; are buffered from the window. A larger block is read in portions through FnRead, bounded by its header. A broken
; stream or data past the pages (64K less a byte at most) are left to QC with the window restored.
; The depacker is QC's own (common/hrust-decode.asm, common/hrust-bits.asm: Hrumer's Hrust 1 and Alone Coder's Hrust 2
; in one; the blocks below): from the buffer to the pages (common/unpacker.asm's output: a page's end at OutNext, a
; match from a page before or to its page's end by places, MatchFar); each copy checked (from within the data, within
; the pages), with the length from the header and the input bounded at ReadByte. FnPage keeps the alternate set and IX;
; the input Refill saves the decoder's alternate set across FnRead.
; Hrust 2's block: "hr2", flags (bit 7: 1 = stored, not packed), unpacked length, packed length (counted from the next
; byte), the last 6 bytes of the data, the bit stream: bit 1 = a literal byte, bit 0 = a match, a length code
; (lengthGroup) and an offset back from the output (setLength); the bits come MSB first, with whole bytes (literals,
; offsets) between them. Registers: HL = stream, C = bit buffer, D = 16, E = 3; alternate set: DE = output, HL =
; match, BC = length.
; Hrust 1's block: "HR", unpacked length, packed length (the whole block's), the last 6 bytes of the data, then the
; stream: a word of bits, the data's first byte, and on as Hrust 2's (1 a literal, 0 a match by the same tree of
; lengths), its offsets and special codes its own (Unpack1). The bits come 16 a word, MSB first of the word's second
; byte, then the first's; the next word is read as soon as the bits of one are used up.
;
; Build: just build in the plugins' folder, or sjasmplus unhrust/unhrust.asm (writes the file UNHRUST).
        ifndef HRUST_WRITER
        device ZXSPECTRUM128
        include "../plugin.asm"
        endif
        module hru

StackRoom       equ 96          ;our calls (a match from a page before: MatchFar, Forward, FnPage), QC's Exit, the
                                ;ROM's interrupt

BlockFlags      equ 3           ;Hrust 2's block: "hr2", the flags,
BlockUnpacked   equ 4           ;the unpacked length,
BlockPacked     equ 6           ;the packed length, counted from
BlockHeader     equ 8           ;here
Block1Unpacked  equ 2           ;Hrust 1's block: "HR", the unpacked length,
Block1Packed    equ 4           ;the packed length (the whole block's),
Block1Last      equ 6           ;the data's last 6 bytes,
Block1Stream    equ 12          ;the stream: its first word of bits, the data's first byte
hripBlock       equ 8           ;a Hrip archive: "HRi", the files, its length, 2 bytes, then its first block's "Hrst2"
lastBytes       equ 6           ;the data's last bytes, the header's: written at the end

GroupMore       equ 3           ;a 2-bit length group of 3 means: add 3 and read one more group
GroupEnd        equ 16          ;...until the groups add up to 16
WholeHighByte   equ #FF-30      ;this high byte of a long offset means: the real one follows as a whole byte

; Read a byte at HL; only the last page of this portion can need a Refill. Keeps BC and DE.
        macro takeByte
        ld a,(InputEnd+1)
        cp h
        call z,inputEdge
        ld a,(hl)
        inc hl
        endm

        ifndef HRUST_WRITER
        org plugin.At
        pluginHeader Size,plugin.KindConvert,0,0,0,0
        endif
Start
        ifndef HRUST_WRITER
        assert Start == plugin.Entry
        call WithType
        jp c,NotMine
        endif
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or b
        jr nz,fileSized
        ld a,c
        cp BlockHeader+1        ;a block must have at least one byte after the header
        jp c,NotMine
fileSized
        ld (FileLength),bc
        call WithPages
        ld hl,Window
        ld a,(hl)
        inc hl
        xor (hl)
        cp "h"^"r"              ;"hr" or "HR" ("H"^"R" the same), told by the second
        jp nz,NotMine
        assert "h"^"r" == "H"^"R"
        ld a,(hl)
        inc hl
        cp "R"
        jr z,hrust1
        cp "r"
        jp nz,NotMine
        ld a,(hl)
        cp "2"
        jp nz,NotMine
        ld hl,(Window+BlockPacked)
        ld de,BlockHeader
        add hl,de               ;the block's length
        ld a,0
        adc a,a                 ;a full stored block and its header can reach 64K
        call withinFileLong
        jp c,NotMine
        ld (blockLength),hl
        ld hl,(Window+BlockUnpacked)
        ld a,(Window+BlockFlags)
        rla
        jr c,stored
        ld a,BlockHeader+lastBytes+1
        call packedSize
        ld de,BlockHeader
        ld bc,CopyDone
        call packed
        ld bc,BlockHeader+lastBytes
        add hl,bc
        ld de,GroupEnd*256+GroupMore
        ld c,%10000000          ;empty bit buffer: only the marker bit
        jp CopyLiteral

hrust1
        ld a,(hl)
        cp "i"                  ;"HRi" and "H" at +8: a Hrip archive (QC's hrustOf: its length at +4 the archive's)
        jr nz,hrust1Length
        ld a,(Window+hripBlock)
        cp "H"
        jp z,NotMine
hrust1Length
        ld hl,(Window+Block1Packed)
        call WithinFile
        jp c,NotMine
        jp nz,NotMine           ;256 bytes or more short of the file (a text in "HR" rarely so: QC's rule)
        ld (blockLength),hl
        ld a,Block1Stream+3     ;the initial word and the first literal
        call packedSize
        ld hl,(Window+Block1Unpacked)
        ld de,Block1Last
        ld bc,CopyBack
        call packed
        ld bc,Block1Stream
        add hl,bc
        jp Unpack1

stored                          ;Hrust 2's flags bit 7 = 1: the data copied (HL their length, within the block's)
        ld de,(Window+BlockPacked)
        ex de,hl
        or a
        sbc hl,de
        jp c,NotMine            ;past the block
        ex de,hl
        ifdef HRUST_WRITER
        jp un.WriteStored
        else
        call dataLength
        call prepareInput
        ld bc,BlockHeader
        add hl,bc
        ld de,Window
        ld bc,(unpacked)
        call putStored
        ld bc,(unpacked)
        jp Given
        endif

; WithinFile: CF if HL (a block's length) is past the 24-bit file length (IX and its low word BC); else Z if the
; block is at most 255 bytes shorter. withinFileLong includes A as the block length's high byte. Keeps BC and HL.
WithinFile
        xor a
withinFileLong
        ld (blockLengthHigh),a
        ld d,a
        ld a,c
        sub l
        ld a,b
        sbc a,h
        ld e,a
        ld a,(ix+plugin.BlockLength+2)
        sbc a,d
        ret c
        or e
        ret

; packedSize checks the minimum header and stream size A before a packed block starts decoding.
packedSize
        ld de,(blockLength)
        inc d
        dec d
        ret nz
        ld d,a
        ld a,(blockLengthHigh)
        or a
        ret nz
        ld a,e
        cp d
        jp c,NotMine
        ret

; dataLength: the data's length HL (1..65535, within the pages: PagesMost) to unpacked; else the file QC's. Out: CF
; 0. Keeps BC, DE, HL.
dataLength
        ld (unpacked),hl
        ld a,h
        or l
        jp z,NotMine
        dec hl
        ld a,h
        inc hl
        rlca
        rlca
        and 3                   ;the last byte's page
        push hl
        ld hl,PagesMost
        cp (hl)
        pop hl
        jr nc,outputTooLong
        or a
        ret
outputTooLong
        ifdef HRUST_WRITER
        jp un.TooLong
        else
        ld a,plugin.ValLaunchKey
        call plugin.Get
        jp c,NotMine
        ld a,l
        cp "/"
        jp nz,NotMine
        ld hl,tooLongText
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
tooLongText
        db "Too long","."+#80
        endif

; prepareInput leaves HL at the input and sets its end, using the whole window's file for small blocks. Before
; writing output from a large block, probe its first block past the initial portion. A tape, an image on a card,
; or another source without FnRead can then fall through with the original window still in place.
prepareInput
        xor a
        ld (streamed),a
        or (ix+plugin.BlockLength+2)
        jr nz,prepareStream
        ld hl,BufferSize
        ld de,(FileLength)
        sbc hl,de
        jr c,prepareStream
        call Kept
        ld hl,Buffer
        ld de,(blockLength)
        jr setInputEnd
prepareStream
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jp z,NotMine
        ld de,(blockLength)
        ld a,(blockLengthHigh)
        or a
        jr nz,streamLength
        ld hl,BufferSize
        sbc hl,de
        jp nc,NotMine           ;a small block with more padding than the window backup can hold
streamLength
        ex de,hl
        ld de,ChunkSize
        or a
        sbc hl,de               ;after the initial portion the remainder fits in 16 bits
        ld (BytesLeft),hl
        ld hl,ChunkBlocks
        ld (nextBlock),hl
        ld bc,1
        call ReadPortion
        jp c,NotMine
        ld a,1
        ld (streamed),a
        ld hl,Window
        ld de,Portion
        ld bc,ChunkSize
        ldir
        ld hl,Portion
        ld de,ChunkSize
setInputEnd
        push hl
        add hl,de
        ld (InputEnd),hl
        pop hl
        ret

; ReadByte returns A = the next stream byte. Only read within the declared block, even if FnRead filled its final
; sector with padding or bytes from another block.
ReadByte
        takeByte
        ret
inputEdge
        ld a,(InputEnd)
        cp l
        ret nz
        ; fall through to Refill

; Refill starts the next portion, preserving both sets of decoder pairs and IX (FnRead keeps IX).
Refill
        push bc
        push de
        exx
        push bc
        push de
        push hl
        exx
        ld hl,(BytesLeft)
        ld a,h
        or l
        jp z,Broken
        ld bc,ChunkSize
        sbc hl,bc               ;(CF 0: OR's)
        jr nc,refillCount
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
refillCount
        ld (BytesLeft),hl
        ld hl,(nextBlock)
        call ReadPortion
        jp c,Broken
        ld (nextBlock),hl
        ld d,b
        ld e,c
        ld hl,Portion
        call setInputEnd
        exx
        pop hl
        pop de
        pop bc
        exx
        pop de
        pop bc
        ret

; ReadPortion asks for whole 512-byte sectors from block HL. Returns the requested BC and next block HL on
; success, CF on error or a shorter file. The current output page remains selected.
ReadPortion
        push bc
        dec bc
        ld a,b
        or 1
        inc a
        ld b,a
        ld c,0
        ld d,high Portion
        ld a,plugin.FnRead
        ifdef HRUST_WRITER
        call un.GuardCall
        else
        call plugin.Call
        endif
        pop de
        ret c
        ex de,hl
        push hl
        sbc hl,bc
        pop bc
        ex de,hl
        ret z
        ccf
        ret

        ifndef HRUST_WRITER
; putStored copies BC bytes into the output pages, reading another portion only when the current one is spent.
putStored
        push de
        push hl
        ex de,hl
        ld hl,(InputEnd)
        or a
        sbc hl,de               ;the bytes available
        sbc hl,bc
        jr nc,storedLast
        add hl,bc
        ex de,hl
        ld h,b
        ld l,c
        or a
        sbc hl,de
        ld (storedLeft),hl
        ld b,d
        ld c,e
        pop hl
        pop de
        call Put
        call Refill
        ld bc,(storedLeft)
        jr putStored
storedLast
        pop hl
        pop de
        jp Put
        endif

; A large block has produced its implicit literal (or copied stored bytes) by the time its first Refill is needed.
; A small block's window is saved in Buffer. Restore a large block's window from the medium before passing it on.
Broken
        ifdef HRUST_WRITER
        jp un.NotPacked
        else
        ld a,(streamed)
        or a
        jp z,RestoreKept
        ld hl,0
        ld bc,WindowSize
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        jp nc,NotMine
        ld a,plugin.ReasonError
        jp plugin.Exit
        endif

; packed makes the depacker ready for a packed block of the data's length HL, their last bytes at DE in it, BC
; copyMatch's way on (Hrust 2's next token or Hrust 1's): the length checked (dataLength; the last bytes 6 of it), the
; stream's end of data (limitPlace, its page and address limitPage and limit) and last six bytes from the header.
; Out: HL = the initial input buffer; alternate DE = the output at #C000, alternate B = 0.
packed
        ld (CopyTarget),bc
        call dataLength
        ex de,hl
        ld bc,Window
        add hl,bc
        push de
        ld de,lastData
        ld bc,lastBytes
        ldir
        pop de
        ld hl,-lastBytes
        add hl,de
        jp nc,NotMine           ;under the last bytes
        ld (limitPlace),hl
        ld a,h
        rlca
        rlca
        and 3
        ld (limitPage),a
        ld a,h
        or high Window
        ld h,a
        ld (limit),hl
        call prepareInput
        exx
        ld de,Window            ;alternate DE = output
        ld b,0                  ;alternate B: a length's high byte, 0 but for the long ones (runOrLongLength)
        exx
        ret

        include "../common/hrust-decode.asm"

; MatchFar copies a match of BC bytes from HL back (HL the offset, negative) by places (CopyFar), the alternate set in:
; past the stream's data's end (limitPlace) Broken. Out: the output past it, alternate BC 0. Spoils AF, HL.
MatchFar
        push hl
        call OutAt
        add hl,bc               ;past the match
        jp c,Broken
        push de
        ex de,hl
        ld hl,(limitPlace)
        sbc hl,de               ;(CF 0: ADD's)
        pop de
        jp c,Broken             ;past the data's end
        pop hl
        call CopyFar
        ld bc,0
        ret

Finish                          ;the stream's end: its data the header's length less the last bytes, then those
        exx
        ld hl,(limit)
        or a
        sbc hl,de
        jp nz,Broken
        ld a,(OutPage)
        ld hl,limitPage
        cp (hl)
        jp nz,Broken
        ld hl,lastData
        ld bc,lastBytes
        call Put
        ld bc,(unpacked)
        jp Given

        include "../common/hrust-bits.asm"

; OutNext: the output past a block of 256 bytes (INC E gave 0): INC D, at a page's end the next page (not past the
; data's end's: limitPage); past the data's last block (limit's) the stream broken. Spoils AF.
OutNext
        inc d
        jr nz,outLimit
        ld a,(OutPage)
        push hl
        ld hl,limitPage
        cp (hl)
        pop hl
        jp nc,Broken            ;the page the data's end's
        call OutPageNext
outLimit
        ld a,(OutPage)
        push hl
        ld hl,limitPage
        cp (hl)
        pop hl
        ret c                   ;a page before the data's end's
        jp nz,Broken
        ld a,(limit+1)
        cp d
        ret nc
        jp Broken

unpacked                        ;the data's length (the header's)
        dw 0
limitPlace                      ;the stream's data's end, its place: the data's last bytes there
        dw 0
limit                           ;its address in its page
        dw 0
limitPage                       ;its page
        db 0
lastData        ds lastBytes
blockLength     dw 0
blockLengthHigh db 0
InputEnd        dw 0
BytesLeft       dw 0
nextBlock       dw 0
        ifndef HRUST_WRITER
storedLeft      dw 0
        endif
streamed        db 0
WordTail        db 0

        define StreamInput
        include "../common/unpacker.asm"
        include "../common/pages.asm"
        include "../common/move.asm"

        ifdef HRUST_WRITER
Bounce          equ un.ZxCopy
Buffer          equ un.ZxInput
BufferSize      equ un.InputSize
Portion         equ Buffer
ChunkSize       equ BufferSize
        else
Bounce                          ;past the code (the file's end): a match's 256 bytes from a page to another
Buffer          equ Bounce+256  ;a short file whole (common/unpacker.asm), below the stack
BufferSize      equ plugin.At+Size-StackRoom-Buffer
Portion         equ (Buffer+255)&#FF00 ;the streaming buffer, aligned for FnRead
ChunkSize       equ (Buffer+BufferSize-Portion)&#FE00 ;a whole number of FAT sectors
        endif
ChunkBlocks     equ ChunkSize/256
        assert ChunkSize < WindowSize && ChunkSize <= BufferSize
        endmodule

        ifndef HRUST_WRITER
Size            equ plugin.SizeMost ;the buffer as long as it can be: two chunks, QC's screen not kept

        savebin "UNHRUST",plugin.At,hru.Bounce-plugin.At
        endif
