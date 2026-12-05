; SPDX-License-Identifier: MIT (see LICENSE)
;
; _HR, a QC plugin unpacking Hrust's files transparently: the link P_ (hru/LINKS) sends it every file of an extension
; p_ and a type (QC 3.11's h packed a file of type Y into one of type p, start "_Y"; on FAT SONG.P_M): a Hrust 2 block
; ("hr2", packed or stored) or a Hrust 1 one ("HR") unpacked into the plugin's pages from #C000 of page 0 on and given
; to QC as a file of type Y (common/unpacker.asm: ReasonAs; a PT3 module packed as p_m: _MZ, then _PT). Short files
; are buffered from the window. A larger block is read in portions through FnRead, bounded by its header. A broken
; stream or data past the pages (64K less a byte at most) are left to QC with the window restored.
; The depacker is QC's (src/pack/hrust/unpack.asm: Hrumer's Hrust 1 and Alone Coder's Hrust 2 in one; the blocks:
; src/pack/hrust/block.asm): from the buffer to the pages (common/unpacker.asm's output: a page's end at outNext, a
; match from a page before or to its page's end by places, matchFar); each copy checked (from within the data, within
; the pages), with the length from the header and the input bounded at ReadByte. FnPage keeps the alternate set
; and IX; the input refill saves the decoder's alternate set across FnRead.
; Hrust 2's block: "hr2", flags (bit 7: 1 = stored, not packed), unpacked length, packed length (counted from the next
; byte), the last 6 bytes of the data, the bit stream: bit 1 = a literal byte, bit 0 = a match, a length code
; (lengthGroup) and an offset back from the output (setLength); the bits come MSB first, with whole bytes (literals,
; offsets) between them. Registers: HL = stream, C = bit buffer, D = 16, E = 3; alternate set: DE = output, HL =
; match, BC = length.
; Hrust 1's block: "HR", unpacked length, packed length (the whole block's), the last 6 bytes of the data, then the
; stream: a word of bits, the data's first byte, and on as Hrust 2's (1 a literal, 0 a match by the same tree of
; lengths), its offsets and special codes its own (unpack1). The bits come 16 a word, MSB first of the word's second
; byte, then the first's; the next word is read as soon as the bits of one are used up.
;
; Build: just build in the plugins' folder, or sjasmplus hru/hru.asm (writes the file _HR).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module hru

StackRoom       equ 96          ;our calls (a match from a page before: matchFar, Forward, FnPage), QC's Exit, the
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

groupMore       equ 3           ;a 2-bit length group of 3 means: add 3 and read one more group
groupEnd        equ 16          ;...until the groups add up to 16
wholeHighByte   equ #FF-30      ;this high byte of a long offset means: the real one follows as a whole byte

; Read a byte at HL; only the last page of this portion can need a refill. Keeps BC and DE.
        macro takeByte
        ld a,(inputEnd+1)
        cp h
        call z,inputEdge
        ld a,(hl)
        inc hl
        endm

        org plugin.At
        pluginHeader Size
Start
        assert Start == plugin.Entry
        call WithType
        jp c,NotMine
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
        jp c,NotMine
        call withinFile
        jp c,NotMine
        ld (blockLength),hl
        ld hl,(Window+BlockUnpacked)
        ld a,(Window+BlockFlags)
        rla
        jr c,stored
        ld a,BlockHeader+lastBytes+1
        call packedSize
        ld de,BlockHeader
        ld bc,copyDone
        call packed
        ld bc,BlockHeader+lastBytes
        add hl,bc
        ld de,groupEnd*256+groupMore
        ld c,%10000000          ;empty bit buffer: only the marker bit
        jp copyLiteral

hrust1
        ld a,(hl)
        cp "i"                  ;"HRi" and "H" at +8: a Hrip archive (QC's hrustOf: its length at +4 the archive's)
        jr nz,hrust1Length
        ld a,(Window+hripBlock)
        cp "H"
        jp z,NotMine
hrust1Length
        ld hl,(Window+Block1Packed)
        call withinFile
        jp c,NotMine
        jp nz,NotMine           ;256 bytes or more short of the file (a text in "HR" rarely so: QC's rule)
        ld (blockLength),hl
        ld a,Block1Stream+3     ;the initial word and the first literal
        call packedSize
        ld hl,(Window+Block1Unpacked)
        ld de,Block1Last
        ld bc,copyBack
        call packed
        ld bc,Block1Stream
        add hl,bc
        jp unpack1

stored                          ;Hrust 2's flags bit 7 = 1: the data copied (HL their length, within the block's)
        call dataLength
        ld de,(Window+BlockPacked)
        ex de,hl
        sbc hl,de               ;(CF 0: dataLength's)
        jp c,NotMine            ;past the block
        call prepareInput
        ld bc,BlockHeader
        add hl,bc
        ld de,Window
        ld bc,(unpacked)
        call putStored
        ld bc,(unpacked)
        jp Given

; withinFile: CF if HL (a block's length) is past the 24-bit file length (IX and its low word BC); else Z if the
; block is at most 255 bytes shorter. Keeps BC and HL.
withinFile
        ld a,c
        sub l
        ld a,b
        sbc a,h
        ld e,a
        ld a,(ix+plugin.BlockLength+2)
        sbc a,0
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
        jp nc,NotMine           ;past the pages
        or a
        ret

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
        ld hl,BufferSize
        ld de,(blockLength)
        or a
        sbc hl,de
        jp nc,NotMine           ;a small block with more padding than the window backup can hold
        ex de,hl
        ld de,ChunkSize
        or a
        sbc hl,de
        ld (bytesLeft),hl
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
        ld (inputEnd),hl
        pop hl
        ret

; ReadByte returns A = the next stream byte. Only read within the declared block, even if FnRead filled its final
; sector with padding or bytes from another block.
ReadByte
        takeByte
        ret
inputEdge
        ld a,(inputEnd)
        cp l
        ret nz
        ; fall through to refill

; refill starts the next portion, preserving both sets of decoder pairs and IX (FnRead keeps IX).
refill
        push bc
        push de
        exx
        push bc
        push de
        push hl
        exx
        ld hl,(bytesLeft)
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
        ld (bytesLeft),hl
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
        call plugin.Call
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

; putStored copies BC bytes into the output pages, reading another portion only when the current one is spent.
putStored
        push de
        push hl
        ex de,hl
        ld hl,(inputEnd)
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
        call refill
        ld bc,(storedLeft)
        jr putStored
storedLast
        pop hl
        pop de
        jp Put

; A large block has produced its implicit literal (or copied stored bytes) by the time its first refill is needed.
; A small block's window is saved in Buffer. Restore a large block's window from the medium before passing it on.
Broken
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

; packed makes the depacker ready for a packed block of the data's length HL, their last bytes at DE in it, BC
; copyMatch's way on (Hrust 2's next token or Hrust 1's): the length checked (dataLength; the last bytes 6 of it), the
; stream's end of data (limitPlace, its page and address limitPage and limit) and last six bytes from the header.
; Out: HL = the initial input buffer; alternate DE = the output at #C000, alternate B = 0.
packed
        ld (copyTarget),bc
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

copyLiteral
        takeByte
        exx
        ld (de),a
        inc e
        call z,outNext
copyDone
        exx
nextToken
        sla c                   ;the next bit
        jr nz,tokenBit
        call readBits2
tokenBit
        jr c,copyLiteral

        ld b,1                  ;B = base of the current group: 1, 4, 7, 10, 13, 16
lengthGroup
        ld a,%01000000          ;marker: read 2 bits
lengthBit
        sla c
        jr nz,lengthBitGot
        call readBits2
lengthBitGot
        rla
        jr nc,lengthBit
        cp e                    ;groupMore
        jr c,lengthCode
        add a,b                 ;next group: B + 3
        ld b,a
        xor d                   ;groupEnd
        jr nz,lengthGroup
lengthCode ;code 1..3, 5..16 = length 1..3, 4..15; code 4 (B = 4): runOrLongLength
        add a,b
        cp 4
        jr z,runOrLongLength
        adc a,#FF               ;above 4: one less

checkLength
        cp 2
setLength
        exx
        ld c,a                  ;alternate BC = length (B is 0 or set by runOrLongLength)
        ld h,#FF                ;offset high byte, unless a long offset sets it
        exx
        jr c,oneByteMatch       ;length 1 (B = 1): offset in 3 bits
        jr z,readOffsetLow      ;length 2: offset -256..-1 in one byte
        call getBit
        jr c,readOffsetLow      ;bit 1: the same one-byte offset
        ld a,%01111111          ;bit 0: long offset, its high byte starts with 2 bits
        ld b,2
        jr getBits

runOrLongLength ;B = 4. Bit 0: a literal run; bit 1: a length byte (0 = end, 1..15 = high byte of a longer length)
        call getBit
        ld a,d                  ;%00010000: read 4 bits
        jr nc,getBits
        call ReadByte
        cp d                    ;16..255: the length itself
        jr nc,checkLength
        or a
        jp z,finish
        exx
        ld b,a
        exx
        call ReadByte           ;its low byte: a length of 256 and more
        or a                    ;setLength's long path needs NC
        inc b                   ;NZ (B: 4), NC (OR A): on as a length of 3 and more
        jr setLength

oneByteMatch
        ld a,%00111111          ;read 3 bits: offset %11111xxx = -8..-1
getBits ;shift bits into A until the marker falls out; then by B: 1 = oneByteMatch, 2 = longOffset, 4 = literalRun
        sla c
        jr nz,getBitsGot
        call readBits2
getBitsGot
        rla
        jr nc,getBits
        djnz longOffset
        jr copyMatch

longOffset
        djnz literalRun         ;B was 4: we came from runOrLongLength
        ld b,a                  ;-4..-1: the number of bits that follow
        sbc a,a                 ;A = #FF (CF is set)
offsetHighBit
        sla c
        jr nz,offsetBitGot
        call readBits2
offsetBitGot
        rla
        dec a
        inc b
        jr nz,offsetHighBit
        cp wholeHighByte
        jr nz,setOffsetHigh
        call ReadByte
setOffsetHigh
        exx
        ld h,a
        exx
readOffsetLow
        call ReadByte
copyMatch
        exx
copyAlt                         ;the same, the alternate set in already
        ld l,a
        add hl,de               ;HL = output + offset (negative)
        jr nc,copyFar           ;before the page
        ld a,h
        cp high Window
        jr c,copyFar            ;before the page
        ld a,e
        add a,c
        ld a,d
        adc a,b
        jr c,copyFar            ;to the page's end or past it (past the data's end: finish, outNext)
        ldir
copyEnd
copyTarget equ $+1
        jp copyDone             ;Hrust 1: copyBack

copyFar                         ;a match from a page before or to its page's end: by places
        or a
        sbc hl,de               ;the offset again
        call matchFar
        jr copyEnd

literalRun                      ;A = 4 bits n (both formats'): 2*(n+6) = 12..42 bytes
        add a,6
        rla
        push bc
        push de
        ld c,a
        ld a,(inputEnd+1)
        cp h
        jr z,literalTail
        ld a,l
        add a,c
        jr c,literalTail        ;stay within the current input page
        ld a,c
        exx
        ld b,a
        add a,e
        jr c,literalTailAlt     ;stay within the current output page (outNext checks its end)
        push de
        ld a,b
        ld b,0
        exx
        pop de
        ld b,0
        ld c,a
        ldir
        push de
        exx
        pop de
        exx
        pop de
        pop bc
        exx
        jp copyEnd
literalTailAlt
        exx
literalTail
        ld a,c
        pop de
        pop bc
        exx
        ld b,a                  ;alternate B: 0 again at the end
literalRunByte
        exx
        takeByte
        exx
        ld (de),a
        inc e
        call z,outNext
        djnz literalRunByte
        jr copyEnd

; Hrust 1's offsets (unpack1 below): A = the length's low byte (its high one in the alternate B); CF: length 1, Z: 2,
; NC NZ: 3 and more. Then: length 1, an offset in 3 bits; 2, 2 bits: %00 high byte #FD, %01 #FE, %10 #FF, %11 5 bits;
; 3 and more, 2 bits: %00 #FE, %01 #FF, %10 5 bits, %11 a long one (D's bits under ones). The offsets in bits are
; %111xxxxx (-32..-1) and %11111xxx (-8..-1); after a high byte, the low one from the stream.
length1
        ld c,a                  ;C and the alternate C = the length's low byte
        exx
        ld c,a
        exx
        ld a,%10111111          ;2 bits (bits1, A = %111111xx; RRCA: 3 bits)
        jr c,short1
        call bits1              ;(keeps Z)
        jr z,kind2
        inc a                   ;3 and more: %11 to 0, the rest to length 2's for the next one
        add a,d
        jr nc,long1             ;%11: D's bits
        sub d
kind2
        inc a                   ;%11 to 0
        jr nz,offsetHigh
        ld a,%11101111          ;RRCA: 5 bits
short1
        rrca
        cp a                    ;Z: A = the offset (its high byte #FF)
long1
        call bits1
offsetHigh                      ;Z: A = the offset's low byte, its high #FF; NZ: A = the high byte
        exx
        ld h,#FF
        jp z,copyAlt
        ld h,a
        exx
        add a,1                 ;CF: #FF, where a low byte from #E0 up isn't one (a pair, pair1, or widen)
        jp nc,readOffsetLow
        call ReadByte
        cp #E0
        jp c,copyMatch
        rlca                    ;RLCA, XOR the length's low byte, +1 (Hrumer's): 0 widens, else less 16 the low byte
        xor c                   ;of a pair's offset
        inc a
        jr nz,pairOffset
        rrc d                   ;the long offsets' high parts a bit more
        jr next1

; unpack1 unpacks Hrust 1's block (HL = its stream, the first word of bits; alternate DE = the output, B = 0), as
; Hrumer's DEHRUST does. Registers: HL = stream, IX = the word of bits (ADD IX,IX), B = its bits left (word), D = how
; many bits a long offset's high part takes: its zero's place (bits1; 2 bits at first, RRC D one more), C and E counts;
; the alternate set as Hrust 2's.
unpack1
        call word
        ld d,%10111111
literal1
        takeByte
        exx
        ld (de),a
        inc e
        call z,outNext
copyBack                        ;copyMatch's way on to Hrust 1's next token
        exx
next1
        add ix,ix               ;the next bit: 1 a literal (here as often as they come: no CALL but at a word's end)
        djnz bitGot1
        call word
bitGot1
        jr c,literal1
        ld e,1                  ;the tree of lengths, Hrust 2's (lengthGroup): E = the group's base
group1
        ld a,%10000000          ;2 bits
        call bits1
        cp groupMore
        jr c,code1
        add a,e
        ld e,a
        xor groupEnd
        jr nz,group1
code1                           ;code 1..3, 5..16 = length 1..3, 4..15; code 4: special1
        add a,e
        cp 4
        jr z,special1
        adc a,#FF               ;above 4: one less
        cp 2
toLength1
        jr length1

special1                        ;code 4 (E = 4, Z): %1 a pair by 4 bits, %01 a run of literals by 4 bits, %00 7 bits
        ld a,%01111111          ;1 bit (A = %1111111x), twice at most
special1Bit
        call bits1
        rra                     ;A = %01111111 again
        jr c,fourBits           ;the first bit Z: a pair; the second NZ: a run
        dec e
        bit 0,e
        jr nz,special1Bit       ;E = 3: the second bit
        ld a,%11111100          ;7 bits: 15 the end, 16..127 the length, 0..14 its high byte, the low one follows
        call bits1
        cp 15
        jr z,finish
        jr nc,toLength1
        exx
        ld b,a
        exx
        call ReadByte
        ld c,a
        exx
        or b                    ;NC
        exx
        jr z,finish             ;length 0, a broken block's (zeros): the end (the data's length then not the header's)
        ld a,c
        dec e                   ;NZ: a length of 3 and more
        jr toLength1

fourBits
        ld a,%11100000          ;4 bits n
        call bits1
        jp nz,literalRun
pairOffset
        sub 16                  ;a pair's offset: -16..-1
pair1                           ;A = the low byte of an offset (high #FF): a byte from there, one from the stream, one
        ld e,a                  ;from there again (2 bytes on)
        ld c,2
pairByte
        ld a,e
        exx
        ld h,#FF
        ld l,a
        add hl,de
        ld a,h
        cp high Window
        jr c,pairFar            ;a page before
        ld a,(hl)
        ld (de),a
        inc e
        call z,outNext
pairWritten
        exx
        dec c
        jr z,next1
        call ReadByte
        exx
        ld (de),a
        inc e
        call z,outNext
        exx
        jr pairByte

pairFar                         ;the pair's byte from a page before: by places
        or a
        sbc hl,de               ;its offset
        ld bc,1
        call matchFar
        jr pairWritten

; matchFar copies a match of BC bytes from HL back (HL the offset, negative) by places (CopyFar), the alternate set in:
; past the stream's data's end (limitPlace) Broken. Out: the output past it, alternate BC 0. Spoils AF, HL.
matchFar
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

finish                          ;the stream's end: its data the header's length less the last bytes, then those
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

; bits1 shifts the stream's bits into A till a 0 falls out of its top: as many as the place of A's highest zero bit.
; Keeps Z.
bits1
        add ix,ix
        djnz bitsGot1
        call word
bitsGot1
        rla
        jr c,bits1
        ret

; word: IX = the stream's next word of bits, B = 16. Keeps AF.
word
        push af
        ld a,(inputEnd+1)
        cp h
        jr z,wordNear
        ld a,l
        inc a
        jr z,wordNear
        ld a,(hl)
        inc hl
        ld ixl,a
        ld a,(hl)
        inc hl
        jr wordReady
wordNear
        call wordByte
        ld ixl,a
        call wordByte
wordReady
        ld ixh,a
        ld b,16
        pop af
        ret

; Hrust 1 fetches its next bit word eagerly. Its end code can consume the last bit of the last word, with no
; next word in the block. Return that bit without the speculative read; a subsequent request for bits fails.
wordByte
        ld a,(inputEnd+1)
        cp h
        jr nz,wordRead
        ld a,(inputEnd)
        cp l
        jr nz,wordRead
        push hl
        ld hl,(bytesLeft)
        ld a,h
        or l
        pop hl
        jr nz,wordRefill
        ld a,(wordTail)
        or a
        jp nz,Broken
        inc a
        ld (wordTail),a
        ld b,a                  ;the next bit request calls word again, and fails
        ld ix,0
        pop af                  ;discard wordByte's return address
        pop af                  ;return the flags from the bit already read
        ret
wordRefill
        call refill
wordRead
        ld a,(hl)
        inc hl
        ret

; getBit returns the next bit of the stream in CF (the places the bits are read in less often).
getBit
        sla c
        ret nz
readBits2
        push af
        call ReadByte
        ld c,a
        pop af                  ;the sentinel bit from SLA C
        rl c                    ;its first bit to CF, the marker bit in
        ret

; outNext: the output past a block of 256 bytes (INC E gave 0): INC D, at a page's end the next page (not past the
; data's end's: limitPage); past the data's last block (limit's) the stream broken. Spoils AF.
outNext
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
inputEnd        dw 0
bytesLeft       dw 0
nextBlock       dw 0
storedLeft      dw 0
streamed        db 0
wordTail        db 0

        define StreamInput
        include "../common/unpacker.asm"
        include "../common/pages.asm"
        include "../common/move.asm"

Bounce                          ;past the code (the file's end): a match's 256 bytes from a page to another
Buffer          equ Bounce+256  ;a short file whole (common/unpacker.asm), below the stack
BufferSize      equ plugin.At+Size-StackRoom-Buffer
Portion         equ (Buffer+255)&#FF00 ;the streaming buffer, aligned for FnRead
ChunkSize       equ (Buffer+BufferSize-Portion)&#FE00 ;a whole number of FAT sectors
ChunkBlocks     equ ChunkSize/256
        assert ChunkSize < WindowSize && ChunkSize <= BufferSize
        endmodule

Size            equ plugin.SizeMost ;the buffer as long as it can be: two chunks, QC's screen not kept

        savebin "_HR",plugin.At,hru.Bounce-plugin.At
