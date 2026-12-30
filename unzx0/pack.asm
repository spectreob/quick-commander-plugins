; ZX0 packer for files up to #FFFF00 bytes. PackRead supplies sectors in groups of up to eight, and PackWrite writes
; the stream in groups of up to OutSectors. Both callbacks and the buffer page mapping are supplied by the caller.
; The 16K input ring holds a 13952-byte search window and read-ahead. Literal runs that have left it are read again.
; For long files, frameShift subtracts #8000 from positions and hash entries while preserving their ring slots.
; The ring and the tables use one page each. The chunk's input and output buffers remain visible across page changes.
;
; The search indexes three-byte hashes, following up to packDepth previous hits, and keeps a separate index for
; two-byte matches. A chain slot can be reused after hopSlots positions. The search tests the last candidate but
; stops before following a slot that has been reused. In each chunk of up to 255 positions, the parser tracks the
; cheapest route in bits, including the last offset and pending literals. Its steps are literals, repeated-offset
; copies, new-offset copies, or a copy followed by one literal and another copy at the same offset. A long copy can
; end the chunk or let the search skip the positions inside it.
        macro packBank
        ifdef PACK_PLUGIN
        call pk.Map
        else
        exx
        out (c),a
        exx
        endif
        endm

; Calculate the gamma code costs and clear the hash heads.
        macro packInitTables
        ld hl,zx0.gammaBits+1
        ld a,1
        ld c,1                  ;the next power of 2 less 1
gammaBitsNext
        ld (hl),a
        ld b,a
        ld a,l
        and c
        cp c
        ld a,b
        jr nz,gammaBitsSame
        add a,2                 ;from the next power of 2 on, 2 more
        scf
        rl c
gammaBitsSame
        inc l
        jr nz,gammaBitsNext
        call zx0.tablesIn           ;the head tables cleared
        ld (clearStack),sp
        ld sp,zx0.hashTablesEnd
        ld hl,0
        ld de,(zx0.hashTablesEnd-zx0.head3Table)/32
clearTables
        dup 16
        push hl
        edup
        dec de
        ld a,d
        or e
        jr nz,clearTables
clearStack equ $+1
        ld sp,0
        endm

        module zx0

packWindow      equ 13952       ;the farthest offset: the ring (16K) less a block read ahead (2K) and a chunk (109*128)
PackReadSectors       equ 8           ;the sectors read at a time
        ifndef PACK_DEPTH       ;allow callers to tune the match search
PACK_DEPTH = 20
        endif
        ifndef PACK_NICE
PACK_NICE = 20
        endif
        ifndef PACK_SKIP
PACK_SKIP = 12
        endif
packDepth       equ PACK_DEPTH  ;the candidates of a search
packChunk       equ 255         ;the positions of a chunk (no more: a node in a register's byte, chunkLoop)
packNice        equ PACK_NICE   ;a copy this long ends the chunk
hopSlots        equ 4096        ;a chain slot is indexed by position & #0FFF
packNear2       equ 896         ;a copy of 2 from a new offset saves bits only this near (7*128)
packSkip        equ PACK_SKIP   ;a copy this long from a new offset: no search inside it (0: always)
DotsAt          equ screen.Line19+5*screen.PixelLine+plugin.InfoCell ;input progress above the output progress
streamDotsAt    equ screen.Line20+screen.PixelLine+plugin.InfoCell

head3Table      equ #C000       ;the three-byte hash heads in the tables page
        ifdef PACK_PLUGIN
near2Table      equ #D800       ;512 tags and positions, four bytes a slot
hashTablesEnd   equ #E000
        else
near2Table      equ #D000
hashTablesEnd   equ #D400
        endif
        ifdef PACK_PLUGIN
nodeFields      equ high pk.Nodes ;stay visible while the ring or the hash tables are selected
OutSectors      equ 18           ;fill the first exchange chunk to avoid repeated media checks
        else
nodeFields      equ high hashTablesEnd
OutSectors      equ 4           ;output sectors buffered before a write
        endif
chainTable      equ #E000       ;one two-byte chain slot per position modulo hopSlots
        ifdef PACK_PLUGIN
headMask        equ #1F
        else
headMask        equ #0F
        endif
near2Mask       equ 1
        assert hashTablesEnd <= chainTable
        assert chainTable+2*hopSlots == #10000 && (chainTable & (2*hopSlots-1)) == 0
        ifdef PACK_PLUGIN
        assert near2Table == head3Table+#1800 && hashTablesEnd == near2Table+4*256*(near2Mask+1)
        else
        assert near2Table == head3Table+2*128*(headMask+1)
        assert hashTablesEnd == near2Table+2*256*(near2Mask+1)
        endif
nodeCostLo      equ nodeFields  ;the nodes: a field of 256 bytes each (H), the node in L: the cheapest cost found to
nodeCostHi      equ nodeFields+1 ;it, in bits (#FFFF: none yet),
nodeLength      equ nodeFields+2 ;the step to it: its length,
nodeKind        equ nodeFields+3 ;its kind,
nodeLastLo      equ nodeFields+4 ;the last offset after it,
nodeLastHi      equ nodeFields+5
nodeRun         equ nodeFields+6 ;the literals before the node (0: a copy; up to 255),
nodeTail        equ nodeFields+7 ;not 0: a literal and a copy of this many bytes from the last offset after the step

kindLiteral     equ 0
kindNew         equ 1           ;a copy from a new offset
kindLast        equ 2           ;from the last offset

PackStopped     equ 0           ;Pack's A with CF = 1: A or Break pressed
PackNoSpace     equ 1           ;the stream longer than PackSpace,
PackFailed      equ 3           ;the caller's PackRead or PackWrite failed: its jump to PackAbort with E so

; Pack packs the file of PackLengthHigh:HL bytes (1..#FFFF00), its sectors read by PackRead, into a ZX0 stream written
; by PackWrite (PackSpace sectors at most, 16 bits). PackPorts has the #7FFD values of the 2 pages it takes (the ring,
; the tables'). Out: CF = 0, A:HL = the stream's length; or CF = 1 and A: PackStopped or PackNoSpace. The
; ring's page in. Interrupts off while it works; the progress dots drawn. Spoils all registers but IY.
; PackRead reads B sectors from DE into HL with the ring paged in. PackWrite writes B sectors (1..OutSectors)
; from HL to output sector DE, at most to the end of the written stream. PackLast gives the last sector's valid
; byte count (0 means 256). Both callbacks preserve IX, the alternate registers and the page at #C000. PackRead
; receives the selected page's port value in A. With PACK_CALLER the caller provides the entry labels directly.
Pack
        di
        ld (packStack),sp
        ex de,hl                ;DE = the length (its low 16 bits)
        exx
        ld bc,ports.Memory      ;BC' = the paging port all the time
        exx
        ld hl,packZeroed        ;(the sectors read, frameBias, the stream's, the literals')
        ld b,packZeroedEnd-packZeroed
zeroNext
        ld (hl),0
        inc hl
        djnz zeroNext
        ld hl,255
        add hl,de
        ld a,(PackLengthHigh)
        adc a,b                 ;(B 0)
        ld l,h
        ld h,a
        ld (fileSectors),hl
        ld (frameShifts),a      ;not 0: past 255 sectors (65 280 bytes)
        or a
        jr nz,placeLong
        sub l                   ;its place: from a 256-byte boundary, ending at #FFFF or before (0 is no position)
        ld h,a
        ld l,b
        ld (fileBase),hl
        add hl,de
        ld (fileTop),hl         ;(0: #10000)
        ex de,hl                ;the length
        jr placeKnown
placeLong                       ;from #100 (0 is no position) in a frame that goes #8000 down (frameShift); fileTop,
        ld hl,#100              ;its end past the frame, #FF00: the farthest a copy is extended to in it
        ld (fileBase),hl
        add hl,de
        ld (frameTop),hl
        ld a,(PackLengthHigh)
        adc a,b
        ld (frameTop+2),a
        ld hl,#FF00
        ld (fileTop),hl
        ld hl,(fileSectors)     ;the dots by its sectors
placeKnown
        ld de,15                ;round each sixteenth up, avoiding a zero progress total
        add hl,de
        ld b,4
divideBy16
        srl h
        rr l
        djnz divideBy16
        ld (panel.ProgressTotal),hl ;a dot for each 16th of the file
        xor a
        ld (dotsDrawn),a
        ld (streamDrawn),a
        ifdef PACK_PLUGIN
        call primeRing
        endif
makeTables                      ;fill gamma code costs and patch page values into the switching loops
        ifdef PACK_PLUGIN
        call initTables
        else
        ld hl,PackPorts
        ld a,(hl)
        ld (ringPortB),a
        inc hl
        ld a,(hl)
        ld (tablesPortA),a
        ld (tablesPortB),a
        ld (chainPortA),a       ;the chains share the tables page
        packInitTables
        endif
        ld hl,packOut
        ld (outPointer),hl
        xor a
        exx
        ld e,a                  ;no byte of bits open
        exx
        inc a
        ld (gammaSkip),a        ;the first literals' bit: none (zx0's backtrack at the start)
        ld (stateRun),a
        ld hl,(fileBase)
        ld de,3
        add hl,de
        call fillRing           ;the first byte's 3
        ld hl,1
        ld (stateLast),hl
        ld (literalCount),hl
        ld b,h
        ld c,l
        ld hl,(fileBase)        ;the first byte a literal
        ld (literalStart),hl
        call insertPositions
        inc hl
        ld (chunkStart),hl

; chunkLoop: a chunk from chunkStart; stateRun, stateLast: the state before it.
chunkLoop
frameShifts equ $+1
        ld a,0                  ;not 0: a file past 65 280 bytes
        or a
        jr z,frameKept
        ld a,(chunkStart+1)
        cp #C0
        call nc,frameShift      ;its chunk from #C000 on (to #FF00 at most: a copy's end, fileTop)
frameKept
        ld hl,(chunkStart)
        ex de,hl
        ld hl,(fileTop)
        or a
        sbc hl,de
        jp z,packEnd            ;all done
        ld (packLeft),hl
        ld a,h                  ;the chunk's length: packChunk, or to the file's end
        or a
        ld a,l
        jr z,chunkLengthKnown
        ld a,packChunk
chunkLengthKnown
        ld (chunkLength),a
        jr nz,lastNodeKnown     ;the file's last byte's node, no search from it (none after it; 255: not in the
        dec a                   ;chunk, as packChunk)
lastNodeKnown
        assert packChunk == 255
        ld (lastNode),a
        ld a,ports.RowAG
        in a,(ports.ULA)
        rrca
        ld e,PackStopped
        jp nc,PackAbort         ;the a key: stop
        call input.BreakKey     ;NZ after Break is released
        ld e,PackStopped
        jp nz,PackAbort
        ld hl,(chunkStart)
        ld de,(fileBase)
        or a
        sbc hl,de
        ld a,(frameShifts)
        or a
        jr z,doneKnown
        ld e,h                  ;past 65 280 bytes: the sectors done (ProgressTotal by its sectors too)
        ld d,0
        ld hl,(frameBias)
        add hl,de
doneKnown
        ld ix,DotsAt
dotsDrawn equ $+1
        ld a,0
        call panel.ProgressOf
        ld (dotsDrawn),a
        call streamDots
        ld a,(chunkLength)      ;the chunk's bytes and packNice+1 after them into packAhead (a copy found as long as
        add a,packNice+1        ;that is packNice or longer: extendCopy takes it on)
        ld c,a
        ld a,0
        adc a,a
        ld b,a
        ld hl,(packLeft)
        or a
        sbc hl,bc
        add hl,bc
        jr nc,aheadLengthKnown
        ld b,h
        ld c,l
aheadLengthKnown
        ld (limitBase),bc
        ld hl,(chunkStart)      ;the ring has them
        add hl,bc
        push bc
        call fillRing
        pop bc
        ld de,(chunkStart)
        ld hl,packAhead
        call readVirtual
        ; The nodes: node 0 the state, the others none yet (a cost's high byte #FF).
        ifndef PACK_PLUGIN
        call tablesIn
        endif
        ld (nodeStack),sp
        ld sp,(nodeCostHi+1)*256
        ld hl,#FFFF
        ld b,256/16
nodeClear
        dup 8
        push hl
        edup
        djnz nodeClear
nodeStack equ $+1
        ld sp,0
        ld l,0
        ld h,nodeCostLo
        ld (hl),l
        inc h
        ld (hl),l
        ld h,nodeLastLo
        ld de,(stateLast)
        ld (hl),e
        inc h
        ld (hl),d
        inc h
        ld a,(stateRun)
        ld (hl),a
        xor a
        ld (nodeIndex),a
        ifdef PACK_PLUGIN
        ld (gatherEnd),a
        endif
        ld hl,(chunkStart)
        ld (position),hl
        if packSkip
        ld (skipTo),hl
        endif
        ld a,(chunkLength)      ;the window's start for all the chunk: its last position's (less the window, or
        dec a                   ;the file's start if higher)
        add a,l
        ld l,a
        jr nc,lowLastAt
        inc h
lowLastAt                       ;HL = the chunk's last position: the links of the candidates from hopSlots before it
        ld a,h                  ;on alone (hopHi: the high byte hopSlots before it, plus 1; 0 below hopSlots)
        sub high hopSlots-1
        jr nc,hopKnown
        xor a
hopKnown
        assert low hopSlots == 0
        ifdef PACK_PLUGIN
        ld b,a
        ld a,(fileBase+1)
        cp b
        jr nc,hopBoundKnown
        ld a,b
hopBoundKnown
        endif
        ld (hopHi),a
        ld bc,packWindow
        or a
        sbc hl,bc
        jr c,lowIsFixed
        ld bc,(fileBase)
        sbc hl,bc
        add hl,bc
        jr nc,lowKnown
lowIsFixed
        ld hl,(fileBase)
lowKnown
        ld a,l
        ld (searchLowLo),a
        ld a,h
        ld (searchLowHi),a

; positionLoop: the steps from the node nodeIndex, at position.
positionLoop
        ifndef PACK_PLUGIN
tablesPortA equ $+1
        ld a,0
        packBank
        endif
        ld a,(nodeIndex)
        ld l,a
        ld h,nodeLastLo
        ld c,(hl)
        inc h
        ld b,(hl)
        ld (nodeLast),bc
        ld a,c                  ;the steps' from it: a literal's, a copy's from the last offset (relax)
        ld (relaxLastLo),a
        ld a,b
        ld (relaxLastHi),a
        inc h
        ld a,(hl)
        ld (nodeRunNow),a
        ld h,nodeCostLo
        ld e,(hl)
        inc h
        ld d,(hl)
        ld (nodeCost),de
        ld c,a                  ;the literal to the next node: its bits after C literals (literalCost)
        ld b,10
        or a
        jr z,literalCostKnown
        inc a
        ld b,8
        jr z,literalCostKnown   ;255: counted no further
        and c
        jr nz,literalCostKnown
        ld b,10                 ;the run's length a power of 2: 2 bits more
literalCostKnown
        inc c
        jr nz,literalRunKnown
        dec c                   ;255 at most
literalRunKnown
        ld a,e
        add a,b
        ld e,a
        jr nc,literalCostAdded
        inc d
literalCostAdded
        inc l
        ld h,nodeCostHi
        ld a,d
        cp (hl)
        jr c,literalTake
        jr nz,literalDone
        dec h
        ld a,(hl)
        cp e
        jr c,literalDone        ;as cheap: the literal (it keeps the last offset for a copy from it)
        inc h
literalTake                     ;H = nodeCostHi: the literal after C (relaxLastLo, relaxLastHi: the last offset)
        ifdef PACK_PLUGIN
        call takeLiteral
        else
        ld a,c
        ld (relaxRun),a
        ld a,1
        ld (relaxLength),a
        assert kindLiteral == 0
        xor a
        ld (relaxKind),a
        call relaxTake
        endif
literalDone
        dec l
        ld e,l
        ld d,0
limitBase equ $+1
        ld hl,0                 ;the most a copy is found long: to the file's or packAhead's end
        or a
        sbc hl,de
        ld (limit),hl
        call search
        if packSkip
        ld a,(searchSkips)
        or a
        jr nz,skipKept
        ld hl,(searchLongest)
        ld a,l
        cp packSkip
        jr c,skipKept
        ld de,(position)
        add hl,de
        ld (skipTo),hl          ;the positions of this copy: no search
skipKept
        endif
        call repeatLength
niceFound equ $+1
        ld a,0                  ;a copy of packNice or longer: the chunk ends with it
        or a
        jr nz,niceStep
        call relaxAll
        ld hl,(position)
        inc hl
        ld (position),hl
        ld hl,nodeIndex
        inc (hl)
        ld a,(chunkLength)
        cp (hl)
        jp nz,positionLoop

chunkDone
        call emitChunk          ;A = the chunk's last node
        ifndef PACK_PLUGIN
        call tablesIn
        endif
        ld a,(chunkLength)
        ld l,a
        ld h,nodeLastLo
        ld e,(hl)
        inc h
        ld d,(hl)
        ld (stateLast),de
        inc h
        ld a,(hl)
        ld (stateRun),a
        ld hl,(position)        ;the chunk's end (positionLoop's)
        ld (chunkStart),hl
        jp chunkLoop

; niceStep: the chunk ends at the node with a copy from a new offset (niceLength; 0: none) or from the last
; (repeatFound), the longer (the last offset's if as long), each to its whole length.
niceStep
        ld hl,(repeatFound)
        ld de,(limit)
        or a
        sbc hl,de
        jr nz,repeatWhole
        ld hl,(position)        ;to packAhead's end: on
        ld de,(nodeLast)
        sbc hl,de               ;(CF = 0)
        ld bc,(repeatFound)
        call extendCopy
        ld (repeatFound),hl
repeatWhole
        ld hl,(niceLength)
        ld de,(limit)
        or a
        sbc hl,de
        jr nz,newWhole
        ld hl,(position)
        ld de,(niceOffset)
        sbc hl,de               ;(CF = 0)
        ld bc,(niceLength)
        call extendCopy
        ld (niceLength),hl
newWhole
        ld a,(nodeIndex)
        call emitChunk
        ld hl,(repeatFound)
        ld de,(niceLength)
        or a
        sbc hl,de
        add hl,de
        ld de,(nodeLast)
        ld a,kindLast
        jr nc,niceKnown         ;the last offset's as long or longer
        ld hl,(niceLength)
        ld de,(niceOffset)
        ld a,kindNew
niceKnown
        ld (stateLast),de
        ld (niceLength),hl
        ld (emitOffset),de
        call emitWrite
        ld hl,(position)        ;its positions after the first into the tables too: the last window's (those
        ld bc,(niceLength)      ;before can't be found again, nor are in the ring)
        add hl,bc
        ld (chunkStart),hl      ;the next chunk from the copy's end
        ifdef PACK_PLUGIN
        ; Following the final copy there is no later search to use these chains.
        ld de,(fileTop)
        ld a,(frameShifts)
        or a
        jr z,copyEndCheck
        ld a,(frameTop+2)
        or a
        jr nz,copyHasNext
        ld de,(frameTop)
copyEndCheck
        sbc hl,de
        jp z,packEnd
        add hl,de
copyHasNext
        endif
        inc hl
        inc hl
        call fillRing
        ld hl,(niceLength)
        dec hl
        ld bc,packWindow
        or a
        sbc hl,bc
        jr c,niceInsertAll
        ld hl,(chunkStart)      ;from the copy's end less the window
        sbc hl,bc               ;(CF = 0)
        jr niceInsert

niceInsertAll
        add hl,bc
        ld b,h
        ld c,l
        ld hl,(position)
        inc hl
niceInsert
        ifdef PACK_PLUGIN
        call insertUngathered
        else
        call insertPositions
        endif
        xor a
        ld (stateRun),a
        jp chunkLoop


; candidateFull: the candidate (candidateNow) may be longer than the longest so far: its length; longer and 3 at
; least: a pair, or the nice one (the search ends); as long as it can be: the search ends too.
candidateFull
        ld hl,(candidateNow)
        ld a,(nodeIndex)
        ld e,a
        ld d,high packAhead
        ld bc,(limit)
        call compareAt          ;HL = its length
        ld de,(searchLongest)
        or a
        sbc hl,de
        ret c
        ret z                   ;not longer
        add hl,de
        ld a,h
        or a
        jr nz,candidateNice
        ld a,l
        cp packNice
        jr nc,candidateNice
        cp 3
        ret c
        call takeLongest
        push af
        call tailAfter
        ld c,a
        ld hl,(position)
        ld de,(candidateNow)
        or a
        sbc hl,de               ;HL = the offset
        pop af
        ld e,a
        call addPair
        ld hl,(searchLongest)
        ld de,(limit)
        or a
        sbc hl,de
        ret nz
        ld ixl,1                ;as long as it can be: the last
        ret

candidateNice
        ld (niceLength),hl
        ld hl,(position)
        ld bc,(candidateNow)
        or a
        sbc hl,bc
        ld (niceOffset),hl
        ld a,1
        ld (niceFound),a
        ld ixl,1
        ret

; takeLongest: searchLongest = HL (2 or more, below 256), the byte after it at packAhead the one a candidate must have
; there (searchCheck, searchByte). Out: A = L. Keeps all but F.
takeLongest
        ld (searchLongest),hl
        ld (searchCheck),hl
        push hl
        ld a,(nodeIndex)
        add a,l
        ld l,a
        ld h,high packAhead
        jr nc,longestByte
        inc h
longestByte
        ld a,(hl)
        ld (searchByte),a
        pop hl
        ld a,l
        ret

; near2 takes the nearest pair as a copy of 2 if within packNear2 and the file.
; The plugin has the pair's position in DE.
near2
        ld hl,(position)
        ifndef PACK_PLUGIN
        ld de,(near2Found)
        endif
        or a
        sbc hl,de               ;the offset
        ld bc,-packNear2-1
        add hl,bc
        ret c                   ;farther than packNear2
        sbc hl,bc               ;(CF = 0) the offset again
        ld (near2Offset),hl
        ex de,hl
        ld de,(fileBase)
        or a
        sbc hl,de
        ret c                   ;before the file's start or no match (0)
        add hl,de
        ifdef PACK_PLUGIN
        ; The tag and the hash slot already identify both bytes of the pair.
        inc hl
        else
        push hl
        call virtualIn
        ld a,(nodeIndex)
        ld e,a
        ld d,high packAhead
        ld a,(de)
        cp (hl)
        jr nz,near2None
        inc de
        inc hl
        ld a,h
        or l
        jr nz,near2SecondIn
        pop hl                  ;the second byte in the next page
        push hl
        inc hl
        call virtualIn
near2SecondIn
        ld a,(de)
        cp (hl)
near2None
        pop de
        ret nz                  ;its tail's source: 3 bytes on (past #FFFF: tailAfter's)
        endif
        inc hl
        inc hl
        ld (compareAfter),hl
        ld hl,2
        call takeLongest
        call tailAfter
        ld c,a
        ld hl,(near2Offset)
        ld e,2
; addPair adds a copy of E bytes from offset HL to pairs: its length, its offset, its tail (C), its cost but the
; length's bits (8 and the high part of the offset in Elias gamma).
addPair
        push hl
        dec hl                  ;its high part: (offset-1)/128+1
        ld a,l
        rla
        ld a,h
        rla
        inc a
        ld (pairGamma),a
pairGamma equ $+1
        ld a,(gammaBits)
        add a,8                 ;1, the high part, 7 bits of the low
        ld b,a
        ld hl,pairCount
        ld a,(hl)
        inc (hl)
        ld d,a
        add a,a
        add a,a
        add a,d                 ;5 bytes each
        add a,low pairs
        ld l,a
        ld h,high pairs
        ld (hl),e
        inc l
        pop de
        ld (hl),e
        inc l
        ld (hl),d
        inc l
        ld (hl),c
        inc l
        ld (hl),b
        ret

; repeatLength: repeatFound = the copy from the last offset at position (0: none: after a copy, or from before the
; window).
repeatLength
        ld hl,0
        ld (repeatFound),hl
        ifndef PACK_PLUGIN
        xor a
        ld (repeatTail),a
        endif
        ld a,(nodeRunNow)
        or a
        ret z
        ld hl,(position)
        ld de,(nodeLast)
        sbc hl,de               ;(CF = 0)
        ret c
        ifndef PACK_PLUGIN
        ld de,(fileBase)
        sbc hl,de
        ret c
        add hl,de
        endif
        ld a,(nodeIndex)
        ld e,a
        ld d,high packAhead
        push hl
        ifdef PACK_PLUGIN
        set 7,h
        set 6,h
        else
        call virtualIn
        endif
        ld a,(de)               ;position's first byte
        cp (hl)
        pop hl
        ret nz
        ifdef PACK_PLUGIN
        push de
        ld de,(fileBase)
        sbc hl,de               ;the equal comparison cleared carry
        add hl,de
        pop de
        ret c                   ;before the first real byte of the file
        endif
        ld bc,(limit)
        call compareAt
        ld (repeatFound),hl
        ld a,h
        or a
        jr nz,repeatNice
        ld a,l
        cp packNice
        jr nc,repeatNice
        call tailAfter          ;its tail
        ld (repeatTail),a
        ret

repeatNice
        ld a,1
        ld (niceFound),a
        ret

; gammaCost: A = the bits of A (1..255) in Elias gamma: 1, 3 from 2, 5 from 4... (gammaBits). Keeps all but AF.
gammaCost
        ld (gammaCostAt),a
gammaCostAt equ $+1
        ld a,(gammaBits)
        ret

; tailAfter returns in A the match length starting one byte past the mismatch after a copy of L bytes.
; compareAfter points to that starting byte in the ring. Spoils all but IX.
tailAfter
        ld a,(nodeIndex)
        add a,l
        jr c,noTail
        inc a                   ;the tail's node, after the literal
        jr z,noTail
        ld c,a
        ld a,(chunkLength)
        sub c
        jr c,noTail
        jr z,noTail
        ld b,a                  ;the most: to the chunk's end
        ld hl,(compareAfter)
        ld a,h
        or #C0
        ld h,a
        ld e,c
        ld d,high packAhead
        ld c,b
tailByte
        ld a,(de)
        cp (hl)
        jr nz,tailEnd
        inc de
        inc l
        jr z,tailPage
tailNext
        djnz tailByte
tailEnd
        ld a,c
        sub b
        ret

tailPage                        ;wrap from #FFFF to #C000 in the ring
        inc h
        jr nz,tailNext
        ld h,#C0
        jr tailNext

noTail
        xor a
        ret

; relaxAll: the steps from the node to the nodes after it, each kept by a node it is cheaper for: a literal, the
; copies from the last offset (and its tail), from each new offset of each length (and its tail).
relaxAll
        ld a,(repeatFound)      ;(shorter than packNice here)
        ld hl,pairCount
        or (hl)
        ret z                   ;no copy: the literal alone (positionLoop's)
        ifndef PACK_PLUGIN
tablesPortB equ $+1
        ld a,0
        packBank
        endif
        ld a,(chunkLength)
        ld hl,nodeIndex
        sub (hl)
        ld (relaxRoom),a        ;the nodes after this one
        xor a                   ;(relaxLastLo, relaxLastHi: positionLoop's, the last offset; relaxTail 0 but for a
        ld (relaxRun),a         ;tail's)
        ld a,kindLast
        ld (relaxKind),a
        ld a,(repeatFound)      ;from the last offset: each length to it or to the chunk's end
        or a
        jr z,relaxPairs
        ld b,a
        ld a,(relaxRoom)
        cp b
        jr nc,repeatCount
        ld b,a
repeatCount
        ld hl,(nodeCost)
        inc hl
        inc hl                  ;1 and 1 bit of the length 1
        ex de,hl
        ld c,1
        ld a,(nodeIndex)
        ld l,a
repeatLoop
        inc l
        ld a,c
        ld (relaxLength),a
        call relax
        inc c
        ld a,c
        dec a
        and c
        jr nz,repeatCostKnown
        inc de                  ;the next length a power of 2: 2 bits more
        inc de
repeatCostKnown
        djnz repeatLoop
        ld a,(repeatTail)
        or a
        jr z,relaxPairs
        ld (relaxTail),a
        ld a,(repeatFound)
        ld (relaxLength),a
        call gammaCost
        inc a                   ;the copy: 1 and its length
        ld hl,(nodeCost)
        call tailCost
        call relax
        xor a
        ld (relaxTail),a
relaxPairs
        ld a,(pairCount)
        or a
        ret z
        ld (pairsLeft),a
        ld a,1
        ld (pairPrevious),a
        ld a,kindNew            ;(relaxRun 0, relaxTail 0 but for a tail's)
        ld (relaxKind),a
        ld hl,pairs
relaxPair                       ;HL = the pair: its length, offset, tail, cost but the length's bits
        ld a,(hl)
        ld (pairLength),a
        inc l
        ld a,(hl)
        ld (relaxLastLo),a
        inc l
        ld a,(hl)
        ld (relaxLastHi),a
        inc l
        ld a,(hl)
        ld (pairTailNow),a
        inc l
        ld a,(hl)               ;the cost but the length's bits
        inc l
        push hl
        ld hl,(nodeCost)
        add a,l
        ld l,a
        jr nc,pairCostKnown
        inc h
pairCostKnown
        ld (pairCost),hl
pairPrevious equ $+1
        ld a,0                  ;the lengths from after the previous pair's
        ld c,a
        ld (pairGammaPrev),a
pairGammaPrev equ $+1
        ld a,(gammaBits)        ;the first's length less 1: the previous pair's
        add a,l
        ld e,a
        adc a,h
        sub e
        ld d,a                  ;DE = the cost of the first
        ld a,(relaxRoom)
        ld b,a
pairLength equ $+1
        ld a,0
        cp b
        jr c,pairLast
        ld a,b
pairLast
        sub c
        jr c,pairTailRelax
        jr z,pairTailRelax
        ld b,a
        ld a,(nodeIndex)
        add a,c
        ld l,a
pairLoop                        ;the node L+1 gets the copy C+1 long, DE its cost, if cheaper
        inc l
        inc c
        ld h,nodeCostHi
        ld a,d
        cp (hl)
        jr c,pairTake
        jr nz,pairNext
        dec h
        ld a,e
        cp (hl)
        jr nc,pairNext
        inc h
pairTake                        ;the step: the copy C long from the pair's offset (relaxKind, relaxLastLo, relaxLastHi)
        ld a,c
        ld (relaxLength),a
        call relaxTake
pairNext
        ld a,c
        dec a
        and c
        jr nz,pairNextCost
        inc de                  ;this length a power of 2: the next one's less 1 is, 2 bits more
        inc de
pairNextCost
        djnz pairLoop
pairTailRelax
pairTailNow equ $+1
        ld a,0
        or a
        jr z,pairDone
        ld (relaxTail),a
        ld a,(pairLength)
        ld (relaxLength),a
        dec a
        call gammaCost          ;the copy's length less 1
        ld hl,(pairCost)
        call tailCost
        call relax
        xor a
        ld (relaxTail),a
pairDone
        ld a,(pairLength)
        ld (pairPrevious),a
        pop hl
        ld a,(pairsLeft)
        dec a
        ld (pairsLeft),a
        jp nz,relaxPair
        ret

; tailCost: DE = HL + A (the copy's cost) + 11 (the literal: 0, 1 bit of 1, the byte; 0 for the copy) + the tail's
; length (relaxTail) in Elias gamma; L = the node it gets to (the copy relaxLength long). Spoils AF, BC.
tailCost
        add a,11
        add a,l
        ld l,a
        jr nc,tailCostOn
        inc h
tailCostOn
        ld a,(relaxTail)
        call gammaCost
        add a,l
        ld e,a
        adc a,h
        sub e
        ld d,a
        ld a,(nodeIndex)
        ld hl,relaxLength
        add a,(hl)
        inc a
        ld hl,relaxTail
        add a,(hl)
        ld l,a
        ret

; packEnd: the last literals, the end, the stream's last bytes into the pages.
packEnd
        call flushLiterals
        scf
        call putBit             ;a new offset of 256: the end
        ld hl,256
        ld e,#FF
        call putGamma
        exx
        ld a,e
        exx
        or a
        jr z,bitsClosed
bitsFill                        ;the open byte's last bits 0: the marker out
        or a
        call putBit
        exx
        ld a,e
        exx
        or a
        jr nz,bitsFill
bitsClosed
        call streamDots         ;the stream's whole (before its padding): its length's part of the file's
        ld de,(outSector)
        ld a,(outPointer)
        ld (PackLast),a         ;the last sector's bytes for the last write (0: 256)
        ld h,e
        ld l,a
        push hl                 ;the stream's length: D, then HL
        push de
        or a
        jr z,packPadded
        ld l,a
        ld h,high packOut       ;the last sector: zeros after the stream
packPad
        ld (hl),0
        inc l
        jr nz,packPad
        call flushOut
packPadded
        ld a,(BufferedSectors)
        or a
        call nz,flushBuffer
        ld ix,DotsAt
        ld a,(dotsDrawn)
        ld e,a
        ld a,panel.RowDots
        call panel.Dots         ;all the dots
        call ringIn
        pop af                  ;(A: the length's bits 16-23)
        pop hl
        or a
        ei
        ret

; PackAbort returns with CF set, A = E and the ring selected. E is PackStopped, PackNoSpace or PackFailed.
; PackRead and PackWrite may jump here with E = PackFailed from any stack depth.
PackAbort
packStack equ $+1
        ld sp,0
        call ringIn
        ld a,e
        scf
        ei
        ret

; relax: node L takes the step (relaxLength... relaxTail) if DE, its cost, is less than its own. Spoils AF, H.
relax
        ld h,nodeCostHi
        ld a,d
        cp (hl)
        jr c,relaxTake
        ret nz
        dec h
        ld a,e
        cp (hl)
        ret nc
        inc h
relaxTake                       ;H = nodeCostHi
        ld (hl),d
        dec h
        ld (hl),e
        ld h,nodeLength
relaxLength equ $+1
        ld (hl),0
        inc h
relaxKind equ $+1
        ld (hl),0
        inc h
relaxLastLo equ $+1
        ld (hl),0
        inc h
relaxLastHi equ $+1
        ld (hl),0
        inc h
relaxRun equ $+1
        ld (hl),0
        inc h
relaxTail equ $+1
        ld (hl),0
        ret

; Write the cheapest path to node A. The plugin links its steps in nodeCostLo,
; which is no longer needed for costs. A run of literals gets one link.
emitChunk
        ifdef PACK_PLUGIN
        ld (emitEndNode),a
        ld l,a
linkBack
        ld a,l
        or a
        jr z,linkedPath
        ld d,l
        ld h,nodeKind
        ld a,(hl)
        or a
        jr nz,linkCopy
linkLiterals
        dec l
        jr z,linkStep
        ld a,(hl)
        or a
        jr z,linkLiterals
        jr linkStep

linkCopy
        ld h,nodeTail
        ld a,(hl)
        or a
        jr z,linkLength
        inc a                   ;the tail's literal
linkLength
        ld h,nodeLength
        add a,(hl)
        neg
        add a,l
        ld l,a
linkStep
        ld h,nodeCostLo
        ld (hl),d
        jr linkBack

linkedPath
        ld a,l                  ;node zero
        ld (emitNode),a
        else
        ; Other builds keep the path on the temporary stack.
        ld c,a
        ld a,(tablesPortA)
        packBank
        ld l,c
        ld (emitStack),sp
        ld sp,packPathEnd
emitBack                        ;L = a node on the way
        ld a,l
        or a
        jr z,emitForward
        ld h,nodeKind
        ld a,(hl)
        or a
        jr nz,emitBackCopy
        ld b,a                  ;literals: as many as come in a row
emitBackLiteral
        inc b
        dec l
        jr z,emitBackRun
        ld a,(hl)
        or a
        jr z,emitBackLiteral
emitBackRun
        ld c,kindLiteral
        push bc
        jr emitBack

emitBackCopy
        ld c,a
        ld h,nodeLastLo
        ld e,(hl)
        inc h
        ld d,(hl)
        push de                 ;the offset
        ld h,nodeTail
        ld e,(hl)
        ld h,nodeLength
        ld d,(hl)
        push de                 ;the length (D) and the tail (E)
        push bc                 ;the kind (C)
        ld a,e
        or a
        jr z,emitBackStart
        inc a                   ;the tail's literal and copy
emitBackStart
        add a,d
        neg
        add a,l
        ld l,a
        jr emitBack

        endif

emitForward
        ld hl,(chunkStart)
        ld (emitAt),hl
emitStep
        ifdef PACK_PLUGIN
emitNode equ $+1
        ld a,0
emitEndNode equ $+1
        cp 0
emitReturn
        ret z
        ld l,a
        ld h,nodeCostLo
        sub (hl)
        neg
        ld b,a                  ;the number of literals if this is a literal run
        ld l,(hl)
        ld a,l
        ld (emitNode),a
        ld h,nodeKind
        ld a,(hl)
        or a
        jr nz,emitCopy
        else
        ld hl,-packPathEnd
        add hl,sp
        ld a,h
        or l
        jr z,emitDone
        pop bc
        ld a,c
        or a
        jr nz,emitCopy
        endif
        ld hl,(literalCount)    ;B literals: on in the run, or its start
        ld a,(literalCount+2)
        or h
        or l
        jr nz,literalsOn
        ld de,(emitAt)
        ld (literalStart),de
        ld (literalStart+2),a   ;(A 0; frameShift may have made it #FF)
literalsOn
        ld e,b
        ld d,0
        add hl,de
        ld (literalCount),hl
        jr nc,literalsCounted
        ld hl,literalCount+2
        inc (hl)
literalsCounted
        ld hl,(emitAt)
        add hl,de
        ld (emitAt),hl
        jr emitStep

emitCopy                        ;A = its kind
        ifdef PACK_PLUGIN
        ld h,nodeTail
        ld e,(hl)
        ld h,nodeLength
        ld d,(hl)
        ld (emitLengthTail),de
        ld h,nodeLastLo
        ld c,(hl)
        inc h
        ld h,(hl)
        ld l,c
        else
        pop de                  ;the length (D) and the tail (E)
        ld (emitLengthTail),de
        pop hl
        endif
        ld (emitOffset),hl
        ld l,d
        ld h,0
        call emitWrite
        ld a,(emitLengthTail)
        or a
        jr z,emitStep
        ld (literalStart),hl    ;the tail: a literal, then a copy from the last offset
        inc hl
        ld (emitAt),hl
        ld hl,1
        ld (literalCount),hl
        ld l,a
        xor a
        ld (literalStart+2),a
        ld a,kindLast
        call emitWrite
        jr emitStep

; emitWrite writes the literals gathered (flushLiterals), then a copy of HL bytes, A = its kind, from emitOffset
; (writeCopy); emitAt on by HL. Out: HL = emitAt. Spoils all.
emitWrite
        push hl
        push af
        call flushLiterals
        pop af
        pop hl
        push hl
        ld de,(emitOffset)
        call writeCopy
        pop de
        ld hl,(emitAt)
        add hl,de
        ld (emitAt),hl
        ret

        ifndef PACK_PLUGIN
emitDone
emitStack equ $+1
        ld sp,0
        ret
        endif

; writeCopy writes a copy of HL bytes (2 or more from a new offset), A = its kind, DE = its offset. Spoils all.
writeCopy
        cp kindLast
        jr nz,writeNew
        or a
        call putBit             ;0: from the last offset (after literals)
        ld e,0
        jr putGamma

writeNew
        scf
        call putBit             ;1: from a new offset
        push hl
        dec de
        ld a,e
        cpl
        add a,a
        ld c,a                  ;the byte: the low 7 bits of offset-1 inverted, shifted up
        ld a,e
        rla
        ld a,d
        rla
        inc a
        ld l,a
        ld h,0
        ld e,#FF
        call putGamma           ;the high part, (offset-1)/128+1, its bits inverted
        pop hl
        dec hl                  ;the length less 1, its first bit the byte's low bit
        ld a,l
        dec a
        or h
        jr nz,lengthBitKnown
        inc c                   ;1: the only bit, the last one
lengthBitKnown
        ld a,c
        call putByte
        ld a,1
        ld (gammaSkip),a
        ld e,0                  ;and on into putGamma
        assert $ == putGamma

; putGamma writes HL (not 0) in interlaced Elias gamma: below its top 1 each bit after a 0, then a 1; E = #FF inverts
; those bits (a new offset's high part), else 0. gammaSkip: its first bit not written (a length after an offset's byte
; that has it). Spoils AF, B, HL.
putGamma
        ld b,16
        ld a,h
        or a
        jr nz,gammaTop
        ld h,l                  ;below 256: 8 bits
        ld l,a
        ld b,8
gammaTop
        dec b
        add hl,hl
        jr nc,gammaTop
        ld a,(gammaSkip)
        or a
        jr nz,gammaSkipped
        inc b
        dec b
        jr z,gammaLast
gammaBit
        or a
        call putBit             ;0: a bit follows
gammaData
        add hl,hl
        sbc a,a
        xor e
        add a,a
        call putBit
        djnz gammaBit
gammaLast
        scf
        jr putBit

gammaSkipped                    ;the first bit not written: the 0 before the first data bit, or the last 1 alone
        xor a
        ld (gammaSkip),a
        inc b
        dec b
        ret z
        jr gammaData

; putGammaLong encodes C:HL with C nonzero for literal runs of 64K or more.
; Its caller clears gammaSkip before encoding.
putGammaLong
        ld b,8
longTop
        dec b
        sla c
        jr nc,longTop           ;B: C's bits below its top 1, at C's top now
        inc b
        dec b
        jr z,longLow
longBit
        or a
        call putBit             ;0: a bit follows
longData
        sla c
        sbc a,a
        xor e
        add a,a
        call putBit
        djnz longBit
longLow
        ld b,16                 ;HL's 16, then the 1
        jr gammaBit

; putBit writes CF: the bits gather in E' from the right after a marker 1 (E' = 0: no byte for them yet), the byte
; for them taken in the stream when the first comes (bitAt), put at its place when the marker is shifted out by the
; eighth. Keeps all but F (E' is the bits'; BC' the paging port).
putBit
        exx
        inc e
        dec e
        jr z,bitsOpen
bitIn
        rl e
        jr c,bitsFull
        exx
        ret

bitsOpen
        ld e,1                  ;open: the marker (flushOut keeps the sector the byte is in)
        exx
        push af
        push hl
        ld hl,(outSector)
        ld (bitSector),hl
        ld a,(outPointer)
        ld (bitLow),a
        xor a
        call putByte            ;their place
        pop hl
        pop af
        exx
        jr bitIn

bitsFull
        exx
        push af
        call storeBits
        pop af
        exx
        ld e,0
        exx
        ret

; flushLiterals writes literalCount bytes from literalStart, both 24-bit values. It reads sectors back from the
; file when they have left the ring. putGammaLong encodes runs longer than 64K.
flushLiterals
        ld hl,(literalCount)
        ld a,(literalCount+2)
        or h
        or l
        ret z
        ld a,(gammaSkip)        ;0: literals (the stream's first: no bit)
        or a
        jr z,literalsBit
        xor a
        ld (gammaSkip),a
        jr literalsLength
literalsBit
        call putBit             ;(CF = 0)
literalsLength
        ld hl,(literalCount)
        ld e,0
        ld a,(literalCount+2)
        ld c,a
        or a
        jr nz,literalsLong
        call putGamma
        jr literalsPlaced
literalsLong
        call putGammaLong
literalsPlaced
        ld hl,literalStart      ;literalAt, literalsLeft: their place and count
        ld de,literalAt
        ld bc,6
        ldir
        assert literalCount == literalStart+3 && literalsLeft == literalAt+3
literalPiece                    ;as many as packOut has room for
        ld a,(outPointer)
        neg
        ld l,a
        ld h,0
        jr nz,literalRoom
        inc h                   ;256
literalRoom
        ld a,(literalsLeft+2)
        or a
        jr nz,literalPieceKnown ;64K or more left
        ld bc,(literalsLeft)
        sbc hl,bc               ;(CF = 0)
        add hl,bc
        jr c,literalPieceKnown
        ld h,b
        ld l,c
literalPieceKnown               ;HL = the piece
        push hl
        ld hl,(loadedSectors)
        ld bc,-64
        add hl,bc
        jr nc,literalInRing     ;the ring has all read
        ld b,h
        ld c,l                  ;BC = the ring's first sector
        ld hl,(literalAt)
        ld de,(fileBase)
        or a
        sbc hl,de
        ld a,(literalAt+2)
        sbc a,0
        ld l,h
        ld h,a
        ld de,(frameBias)
        add hl,de               ;the literals' sector
        or a
        sbc hl,bc
        add hl,bc
        jr nc,literalInRing
        ex de,hl                ;gone from the ring: from the file, to the sector's end at most
        pop hl
        ld a,(literalAt)
        neg
        jr z,literalSectorCut   ;256
        inc h
        dec h
        jr nz,literalCutTo
        cp l
        jr nc,literalSectorCut
literalCutTo
        ld l,a
        ld h,0
literalSectorCut
        ld (pieceLength),hl
        call tablesIn
        ld b,1
        ld hl,packTemp
        call PackRead
        ld a,(literalAt)
        ld l,a
        ld h,high packTemp
        ld de,(outPointer)
        ld bc,(pieceLength)
        ldir
        jr literalCopied

literalInRing
        pop hl
        ld (pieceLength),hl
        ld b,h
        ld c,l
        ld de,(literalAt)
        ld hl,(outPointer)
        call readVirtual
literalCopied
        ld hl,(outPointer)
        ld a,(pieceLength)
        add a,l
        ld l,a
        ld (outPointer),hl
        call z,flushOut
        ld hl,(literalAt)       ;on by the piece
        ld bc,(pieceLength)
        add hl,bc
        ld (literalAt),hl
        jr nc,literalAtOn
        ld hl,literalAt+2
        inc (hl)
literalAtOn
        ld hl,(literalsLeft)
        or a
        sbc hl,bc
        ld (literalsLeft),hl
        ld a,(literalsLeft+2)
        sbc a,0
        ld (literalsLeft+2),a
        or h
        or l
        jp nz,literalPiece
        ld (literalCount),hl
        ld (literalCount+2),a
        ret

; storeBits puts E' at (bitSector, bitLow). The sector is in packOut or outBuffer, or was written and kept
; in PackHeld for another write. Keeps all but AF.
storeBits
        push bc
        push de
        push hl
        ld hl,(outSector)
        ld de,(bitSector)
        or a
        sbc hl,de               ;its sector's place back from packOut's: 0 packOut's
        ld a,(bitLow)
        ld e,a
        ld d,high packOut
        jr z,bitsAt
        ld d,high PackHeld
        inc h
        dec h
        jr nz,bitsHeld
        ld a,(BufferedSectors)
        sub l
        jr c,bitsHeld           ;before the buffer's
        add a,high outBuffer
        ld d,a
bitsAt
        exx
        ld a,e
        exx
        ld (de),a
        jr bitsStored

bitsHeld                        ;written already: the byte in PackHeld, the sector again
        call tablesIn
        exx
        ld a,e
        exx
        ld (de),a
        ld de,(bitSector)
        ld hl,PackHeld
        ld b,1
        call PackWrite
bitsStored
        pop hl
        pop de
        pop bc
        ret

; putByte puts A in the stream: in packOut, into the pages when it is full. Keeps all but F.
putByte
        push hl
outPointer equ $+1
        ld hl,packOut
        ld (hl),a
        inc l
        ld (outPointer),hl
        call z,flushOut
        pop hl
        ret

; streamDots draws output progress below the input, using output bytes or sectors in the shifted frame.
; Spoils AF, BC, DE, HL, IX.
streamDots
        ld hl,(outSector)
        ld a,(frameShifts)
        or a
        jr nz,streamDone        ;its sectors
        ld h,l
        ld a,(outPointer)
        ld l,a                  ;its bytes
streamDone
        ld ix,streamDotsAt
streamDrawn equ $+1
        ld a,0
        call panel.ProgressOf
        ld (streamDrawn),a
        ret
; flushOut moves the completed sector into outBuffer and writes the batch when full.
; The page at #C000 is preserved. PackSpace overflow returns PackNoSpace. Keeps all.
flushOut
        push af
        push bc
        push de
        push hl
        ld hl,(outSector)
PackSpace equ $+1
        ld de,0
        or a
        sbc hl,de
        ld e,PackNoSpace
        jp nc,PackAbort         ;past PackSpace, a sector kept too (so the sector's number never wraps)
        ld a,(BufferedSectors)
        ifdef PACK_PLUGIN
        call pk.CheckReadCache
        endif
        add a,high outBuffer
        ld d,a
        ld e,0
        ld hl,packOut
        ld bc,256
        ldir
        ld hl,(outSector)
        inc hl
        ld (outSector),hl
        ld hl,BufferedSectors
        inc (hl)
        ld a,(hl)
        cp OutSectors
        call z,flushBuffer
        pop hl
        pop de
        pop bc
        pop af
        ret

; flushBuffer writes through the sector preceding the open bit byte, and shifts the rest down.
; If the open byte is in the first sector, write the batch and keep that sector in PackHeld for rewriting.
; Spoils AF, BC, DE, HL.
flushBuffer
        ld a,(BufferedSectors)
        ld c,a                  ;C: those in it
        ld b,a                  ;B: those written, all
        exx
        ld a,e
        exx
        or a
        jr z,bufferWrite        ;no byte of bits open
        ld hl,(outSector)
        ld de,(bitSector)
        or a
        sbc hl,de               ;its sector back from packOut's (1 and on)
        inc h
        dec h
        jr nz,bufferWrite       ;written already
        ld a,c
        sub l
        jr c,bufferWrite        ;written already (PackHeld)
        ld b,a                  ;those before it
        jr nz,bufferWrite
        ld hl,outBuffer         ;the first: kept, all written
        ld de,PackHeld
        ld bc,256
        ldir
        ld a,(BufferedSectors)
        ld b,a
        ld c,a
bufferWrite                     ;B of the C sectors from the buffer's first, outSector-C
        call tablesIn           ;PackWrite runs with the tables page selected
        push bc
        ld hl,(outSector)
        ld e,c
        ld d,0
        or a
        sbc hl,de
        ex de,hl
        ld hl,outBuffer
        call PackWrite
        pop bc
        ld a,c
        sub b
        ld (BufferedSectors),a  ;those left: to the start
        ret z
        ld a,b
        add a,high outBuffer
        ld h,a
        ld l,0
        ld de,outBuffer
        ld a,(BufferedSectors)
        ld b,a
        ld c,l
        ldir
        ret

; extendCopy: HL = the whole length of the copy from HL to position, BC long at least, compared on in pieces of 256
; (the later bytes read into packAhead, the earlier compared in the ring). Spoils all but IX.
extendCopy
        ld (extendFrom),hl
        ld h,b
        ld l,c
extendOn                        ;HL = the length so far
        ld (extendLength),hl
        ex de,hl
        ld hl,(fileTop)
        ld bc,(position)
        or a
        sbc hl,bc
        or a
        sbc hl,de               ;the bytes left after it (fileTop 0: #10000)
        ex de,hl
        ld hl,(extendLength)
        ret z
        ex de,hl
        ld bc,256
        or a
        sbc hl,bc
        add hl,bc
        jr nc,extendPieceKnown
        ld b,h
        ld c,l
extendPieceKnown
        ld (extendPiece),bc
        ld hl,(position)        ;the ring has the piece
        ld de,(extendLength)
        add hl,de
        push hl
        add hl,bc
        call fillRing
        pop de
        ld bc,(extendPiece)
        ld hl,packAhead
        call readVirtual
        ld hl,(extendFrom)
        ld de,(extendLength)
        add hl,de
        ld de,packAhead
        ld bc,(extendPiece)
        call compareAt
        ld bc,(extendPiece)
        ld de,(extendLength)
        or a
        sbc hl,bc               ;Z: the whole piece the same, on
        add hl,bc
        add hl,de
        jr z,extendOn
        ret


; insertPositions puts BC positions (0: none) from HL in the tables. Keeps HL. Spoils packAhead.
insertPositions
        ld a,b
        or c
        ret z
        push hl
insertPiece                     ;HL = the next, BC = how many
        ld (insertAt),hl
        ld a,b
        or a
        ld a,254
        jr nz,insertCount
        ld a,c
        cp 254
        jr c,insertCount
        ld a,254
insertCount
        ld (insertsHere),a
        push bc
        ex de,hl
        ld c,a
        ld b,0
        inc bc
        inc bc                  ;its 2 bytes after the last too (past the file's end any: no search finds those
        ld hl,packAhead         ;positions)
        call readVirtual
        ld hl,packAhead
        ifdef PACK_PLUGIN
        call tablesIn           ;all positions in this piece update the same tables
        endif
insertOne                       ;HL = its bytes
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        dec hl
        push hl                 ;the next one's bytes
        ld e,a                  ;the slots as search's
        ld a,b
        rlca
        xor c
        xor e
        and headMask
        ifdef PACK_PLUGIN
        cp #18
        jr c,insertHashHigh
        and #0F
insertHashHigh
        endif
        or high head3Table
        ld d,a
        ld a,e
        rrca
        rrca
        rrca
        xor b
        xor c
        and #FE
        ld e,a
        ld a,c
        rrca
        rrca
        rrca
        rrca
        ld h,a
        and #F0
        xor b
        ld l,a
        ld a,h
        and near2Mask
        sla l
        rla
        ifdef PACK_PLUGIN
        sla l
        rla
        endif
        or high near2Table
        ld h,a
        ifndef PACK_PLUGIN
        ld a,(tablesPortA)
        packBank
        endif
        ifdef PACK_PLUGIN
        ld (hl),c               ;the second byte identifies the pair within its hash slot
        inc l
        endif
        ld bc,(insertAt)
        ld (hl),c               ;the pair's: the position
        inc l
        ld (hl),b
        ex de,hl
        ld e,(hl)               ;the 3 bytes': the position in, the old head out
        ld (hl),c
        inc l
        ld d,(hl)
        ld (hl),b
        ld h,b
        ld l,c
        add hl,hl               ;the chain's slot of the position ((HL & (hopSlots-1)) * 2 in the window; chainSlot,
        ld a,h
        or high chainTable
        ld h,a
        ld (hl),e               ;its chain: the old head
        inc l
        ld (hl),d
        pop hl
        ld de,(insertAt)
        inc de
        ld (insertAt),de
        ld a,(insertsHere)
        dec a
        ld (insertsHere),a
        jr nz,insertOne
        pop hl                  ;the positions left less the piece's 254 (fewer: none left)
        ld bc,-254
        add hl,bc
        jr nc,insertDone
        ld b,h
        ld c,l
        ld a,h
        or l
        ld hl,(insertAt)
        jp nz,insertPiece
insertDone
        pop hl
        ret

; fillRing reads the file on into the ring till it has the bytes before position HL (not past the file's end), a
; block of up to PackReadSectors sectors at a time, stopping each read at the end of the ring.
; Spoils all but IX.
fillRing
        ld de,(fileBase)
        or a
        sbc hl,de
        ld de,255
        add hl,de               ;(at most #FF00+255)
        ld e,h
        ld d,0
        ld hl,(frameBias)
        add hl,de
        ld (fillSectors),hl     ;the sectors to have
fillCheck
        ld de,(loadedSectors)
fillSectors equ $+1
        ld hl,0
        or a
        sbc hl,de
        ret c
        ret z
        ld hl,(fileSectors)
        sbc hl,de               ;(CF = 0)
        ret z                   ;all read
        inc h
        dec h
        ld a,l
        jr nz,fillBlock
        cp PackReadSectors
        jr c,fillCount
fillBlock
        ld a,PackReadSectors
fillCount
        ld c,a
        ld a,(fileBase+1)
        add a,e                 ;the block's first sector's place in the ring: its high byte (frameBias's low 6
        or #C0                  ;bits 0)
        ld h,a
        neg                     ;the sectors to the ring's end
        cp c
        jr nc,fillLength
        ld c,a
fillLength
        ld b,c
        ld l,0
        push hl
        ld l,b
        ld h,0
        add hl,de
        ld (loadedSectors),hl
        pop hl
        ld a,(PackPorts)        ;the ring's page
        packBank
        call PackRead           ;DE = the file's sector
        jr fillCheck

; frameShift puts a file's positions past 65 280 bytes #8000 down, as a chunk's from #C000 on: the head tables', the
; pairs', the chains' slots' (those below #8000, older than the window, none: 0), chunkStart, literalStart (24 bits:
; a run of literals may start before the frame), frameBias (the sectors before the frame's #0000) #80 more, frameTop
; and fileTop (frameTop past #FF00: #FF00). The ring's and the chains' slots stay (#8000 a multiple of theirs).
; fileBase, #0100, stays: the window's start is past it. Spoils AF, BC, DE, HL.
frameShift
        call tablesIn
        ld hl,head3Table+1
        ifdef PACK_PLUGIN
        ld bc,(near2Table-head3Table)/2
        call shiftSlots
        ld hl,near2Table+2
        ld bc,256*(near2Mask+1)
        call shiftPairs
        else
        ld bc,(hashTablesEnd-head3Table)/2
        call shiftSlots
        endif
        ld hl,chainTable+1      ;the chains in the tables page
        ld bc,hopSlots
        call shiftSlots
        ld hl,chunkStart+1
        ld a,(hl)
        sub #80
        ld (hl),a
        ld hl,(literalStart+1)
        ld de,-#80
        add hl,de
        ld (literalStart+1),hl
        ld hl,(frameBias)
        ld de,#80
        add hl,de
        ld (frameBias),hl
        ld hl,(frameTop+1)
        ld de,-#80
        add hl,de
        ld (frameTop+1),hl
        ld hl,(frameTop)
        ld a,(frameTop+2)
        or a
        jr nz,frameTopPast
        ld a,h
        cp #FF
        jr c,frameTopIn
frameTopPast
        ld hl,#FF00
frameTopIn
        ld (fileTop),hl
        ret

; shiftSlots: BC positions from HL-1 on (2 bytes each, HL at the high byte) #8000 down, those below #8000 none (0).
shiftSlots
        ld a,(hl)
        sub #80
        jr nc,slotShifted
        xor a
        dec hl
        ld (hl),a
        inc hl
slotShifted
        ld (hl),a
        inc hl
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,shiftSlots
        ret

; readVirtual copies BC bytes (not 0) from DE in the pages (a virtual address: page*#4000 + the place in it) to HL.
; Out: DE after them, HL after the copy. Spoils AF, BC.
readVirtual
        ex de,hl
readRun
        push hl
        call windowRun
        push bc
        ifdef PACK_PLUGIN
        ld a,c
        or a
        jr nz,readShort
        call pk.CopySectors
        jr readCopied

readShort
        endif
        ldir
        ifdef PACK_PLUGIN
readCopied
        endif
        pop bc
        pop hl
        add hl,bc
        ld bc,(runRest)
        ld a,b
        or c
        jr nz,readRun
        ex de,hl
        ret

; search finds the copies from new offsets at position (its bytes at packAhead) and puts position in the tables (the
; tables' page in): pairs (pairCount of them: the length, the offset, a byte for the tail), each longer than those
; before it, the nearest first; niceLength, niceOffset: the last one if packNice or longer (niceLength 0: none).
; With PACK_PLUGIN, search leaves the ring selected for repeatLength and its comparisons. In all builds a candidate can
; only be longer when its byte at searchCheck equals the next byte of the input (searchByte).
search
        xor a
        ld (pairCount),a
        ld (niceFound),a
        ld h,a
        ld l,a
        ld (niceLength),hl
        ld (searchLongest),hl
        ld l,2
        ld (searchCheck),hl     ;a candidate's 3rd byte must be the same (a copy is 3 long at least)
        if packSkip
        ld hl,(position)        ;inside a copy of packSkip or longer found before: the tables alone
skipTo equ $+1
        ld de,0
        sbc hl,de               ;(CF = 0)
        sbc a,a                 ;#FF: no search
        ld (searchSkips),a
        endif
        ifdef PACK_PLUGIN
        jp searchBatch

gatherOne
        ld a,(gatherNode)
        else
        ld a,(nodeIndex)
lastNode equ $+1
        cp 0
        ret z
        endif
        ld l,a
        ld h,high packAhead
        ld b,(hl)               ;the next 3 bytes: B, C, E (2 left: the 3rd any, a candidate's compare ends at limit)
        inc hl
        ld c,(hl)
        inc hl
        ld a,(hl)
        ifndef PACK_PLUGIN
        ld (searchByte),a
        endif
        ld e,a                  ;the 3 bytes' slot: (B rotated left ^ C ^ E) & headMask high, (B ^ C ^ E rotated
        ld a,b                  ;right 3 times) & #FE low
        rlca
        xor c
        xor e
        and headMask
        ifdef PACK_PLUGIN
        cp #18
        jr c,gatherHashHigh
        and #0F
gatherHashHigh
        endif
        or high head3Table
        ld d,a
        ld a,e
        rrca
        rrca
        rrca
        xor b
        xor c
        and #FE
        ld e,a
        ld a,c                  ;the pair's slot: (B ^ C << 4, C >> 4 & near2Mask) * 2
        rrca
        rrca
        rrca
        rrca
        ld h,a
        and #F0
        xor b
        ld l,a
        ld a,h
        and near2Mask
        sla l
        rla
        ifdef PACK_PLUGIN
        sla l
        rla
        endif
        or high near2Table
        ld h,a
        ifdef PACK_PLUGIN
        push de
        ld de,(gatherSlot)
        ld a,(hl)
        ld (hl),c
        cp c
        inc hl
        ld b,ixh
        ld c,ixl
        jr nz,pairTagMiss
        ld a,(hl)
        ld (de),a
        inc e
        inc l
        ld a,(hl)
        ld (de),a
        dec l
        jr pairTagKnown
pairTagMiss
        inc e
        xor a
        ld (de),a
pairTagKnown
        ld (hl),c
        inc l
        ld (hl),b
        pop de
        else
        ld bc,(position)
        ld a,(hl)               ;the pair's: position in, the last before out
        ld (near2Found),a
        ld (hl),c
        inc l
        ld a,(hl)
        ld (near2Found+1),a
        ld (hl),b
        endif
        ex de,hl
        ld e,(hl)               ;the 3 bytes': position in, the nearest candidate out
        ld (hl),c
        inc l
        ld d,(hl)
        ld (hl),b
        ld h,b
        ld l,c
        add hl,hl               ;position's chain: the old head
        ld a,h
        or high chainTable
        ld h,a
        ld (hl),e
        inc l
        ld (hl),d
        ifndef PACK_PLUGIN
        if packSkip
searchSkips equ $+1
        ld a,0
        or a
        ret nz
        endif
        endif
        ifdef PACK_PLUGIN
        assert low packTemp == 0
; Collect candidate positions from the table page, then check them on the
; ring page. A chain stops at the search window or an overwritten link.
        ld h,d
        ld l,e
        ld de,(gatherSlot)
        inc e
        inc e
        ld b,packDepth
collectCandidate
        ld a,h
hopHi equ $+1
        cp 0
        jr c,lastCandidate
        ld a,l
        ld (de),a
        inc e
        ld a,h
        ld (de),a
        inc e
        add hl,hl
        ld a,h
        or high chainTable
        ld h,a
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        djnz collectCandidate
        jr candidatesReady
lastCandidate
searchLowHi equ $+1
        cp 0
        jr c,candidatesReady
        jr nz,lastInWindow
        ld a,l
searchLowLo equ $+1
        cp 0
        jr c,candidatesReady
lastInWindow
        ld a,l
        ld (de),a
        inc e
        ld a,h
        ld (de),a
        inc e
candidatesReady
        xor a
        ld (de),a
        inc e
        ld (de),a
        ret
        endif
        ifdef PACK_PLUGIN
candidateScan
        ld a,d
        or a
        call nz,near2
        pop bc
        ld ixl,0
candidateLoop
        ld a,(bc)
        inc c
        ld e,a
        ld a,(bc)
        inc c
        ld d,a
        or e
        ret z
searchCheck equ $+1
        ld hl,0
        add hl,de
        ld a,h
        or #C0
        ld h,a
        ld a,(hl)
searchByte equ $+1
        cp 0
        jr nz,candidateLoop
        ld (candidateNow),de
        push bc
        call candidateFull
        pop bc
        dec ixl
        jr nz,candidateLoop
        ret
candidateNow
        dw 0
        else
        push de
        call near2
        pop hl
        ld ixl,packDepth
candidateLoop                   ;HL = the candidate: before the window (or 0: none), the search is over
        ld a,h
searchLowHi equ $+1
        cp 0
        ret c
        jr nz,candidateIn
        ld a,l
searchLowLo equ $+1
        cp 0
        ret c
candidateIn
        ld (candidateNow),hl
searchCheck equ $+1
        ld de,0                 ;the byte after the longest so far (the 3rd at least)
        add hl,de
ringPortB equ $+1
        ld a,0                  ;the ring's page
        packBank
        ld a,h
        or #C0
        ld h,a
        ld a,(hl)
searchByte equ $+1
        cp 0
        call z,candidateFull    ;the same byte: maybe longer
candidateNow equ $+1
        ld hl,0
        ld a,h
hopHi equ $+1
        cp 0
        ret c                   ;older than the chunk's last position less hopSlots: its slot is a newer one's
        add hl,hl               ;its chain's slot
chainPortA equ $+1
        ld a,0                  ;the tables and chains page
        packBank
        ld a,h
        or high chainTable
        ld h,a
        ld a,(hl)
        inc l
        ld h,(hl)
        ld l,a
        dec ixl
        jr nz,candidateLoop
        ret
        endif

; windowRun: the page of virtual HL in, HL = its place in the window, BC = how many of BC (not 0) bytes from it the
; page has; runRest = the others. Keeps DE.
windowRun
        call virtualIn
runInPage
        push hl
        push de
        xor a
        sub l
        ld e,a
        ld a,0
        sbc a,h
        ld d,a                  ;DE = to the page's end
        ld h,b
        ld l,c
        or a
        sbc hl,de
        jr nc,runCut
        ld hl,0
        jr runKnown
runCut
        ld b,d
        ld c,e
runKnown
        ld (runRest),hl
        pop de
        pop hl
        ret

; compareAt: HL = how many of the bytes at virtual HL (the earlier) and at DE (not in the window) are the same, BC at
; most (not 0). With PACK_PLUGIN, the ring is already selected by search or readVirtual. Spoils AF, BC, DE.
compareAt
        ld (compareMost),bc
        push hl
        ifdef PACK_PLUGIN
        set 7,h
        set 6,h
        else
        call virtualIn
        endif
        push hl
        add hl,bc
        pop hl
        jr c,compareSlow        ;to the page's end or past it
        pop af                  ;(the virtual address dropped)
compareInPage
        ifdef PACK_PLUGIN
        ld a,c
        or e
        jr nz,compareOtherSize
        ld a,b
        dec a
        jp z,compareSector
compareOtherSize
        ld a,c
        and 7
        jr nz,compareTail
compareGroups
        dup 8
        ld a,(de)
        inc de
        cpi
        jr nz,compareInDiffer
        edup
        jp pe,compareGroups
        jr compareEqual

compareTail
        endif
        ld a,(de)
        inc de
        cpi
        jr nz,compareInDiffer
        ifdef PACK_PLUGIN
        jp pe,compareTail
compareEqual
        else
        jp pe,compareInPage
        endif
        ld hl,(compareMost)     ;all the same (no tail can follow: compareAfter left)
        ret

compareInDiffer
        ld (compareAfter),hl    ;the byte after the one that differs, in the window
        inc bc
        ld hl,(compareMost)
        or a
        sbc hl,bc
        ret

compareSlow
        pop hl
compareRun
        ld a,h
        and #C0
        add a,#40
        ld (compareNext),a      ;the next page's virtual high byte
        ifdef PACK_PLUGIN
        set 7,h
        set 6,h
        call runInPage
        else
        call windowRun
        endif
compareByte
        ld a,(de)
        inc de
        cpi
        jr nz,compareDiffer
        jp pe,compareByte
        ld bc,(runRest)
        ld a,b
        or c
        jr z,compareAll
compareNext equ $+1
        ld h,0                  ;on in the next page
        ld l,0
        jr compareRun

compareAll
        ld hl,(compareMost)
        ret

compareDiffer
        ld (compareAfter),hl    ;the byte after the one that differs, in the ring
        inc bc                  ;the byte that differed
        ld hl,(runRest)
        add hl,bc               ;those not matched
        ex de,hl
compareMost equ $+1
        ld hl,0
        or a
        sbc hl,de
        ret

; virtualIn selects the ring page and maps the virtual address in HL into its 16K window. Spoils AF and HL.
virtualIn
        ld a,h
        or #C0
        ld h,a
; ringIn switches in the ring's page (PackPorts' first). Keeps all but AF.
ringIn
        ld a,(PackPorts)
        ifdef PACK_PLUGIN
        jp pk.Map
        else
        packBank
        ret
        endif

; tablesIn switches in the tables' page (PackPorts' second). Keeps all but AF.
tablesIn
        ld a,(tablesPort)
        ifdef PACK_PLUGIN
        jp pk.Map
        else
        packBank
        ret
        endif

; PackRead, PackWrite: the caller's, a JP each to it (Pack's comment); with PACK_CALLER defined (QC's P,
; files/pack.asm) the caller's own labels.
        ifndef PACK_CALLER
PackRead
        jp 0
PackWrite
        jp 0
        endif

; PackPorts lists the paging values for the ring and tables, in that order.
PackPages       equ 2
PackPorts
        ds PackPages
tablesPort      equ PackPorts+1

fileBase
        dw 0            ;the file's first byte's virtual address (the file at the top of 64K from a 256-byte boundary;
                        ;past 65 280 bytes #0100, the frame's start),
fileTop
        dw 0            ;the address after its last (0: #10000; past the frame #FF00)
PackLengthHigh
        db 0            ;the file's length's bits 16-23 (Pack's; the caller's)
fileSectors
        dw 0
frameTop
        ds 3            ;a file past 65 280 bytes: fileTop in 24 bits
packZeroed              ;(Pack's: 0 at its start)
loadedSectors
        dw 0            ;the file's sectors read into the ring
frameBias
        dw 0            ;the file's sectors before the frame's #0000 (fileBase's: 0, then #80 for each frameShift)
outSector
        dw 0            ;packOut's sector in the stream
BufferedSectors
        db 0            ;outBuffer's, before packOut's
        ifdef PACK_PLUGIN
PackLast
        db 0
        else
        ifdef PACK_CALLER
PackLast        equ files.StreamLast ;(the streams' library's: files/stream.asm, its onCard's)
        else
PackLast
        db 0            ;the last write's last sector's bytes (0: 256)
        endif
        endif
literalStart
        ds 3            ;the literals gathered: their place (24 bits, a frame's), their count
literalCount
        ds 3
packZeroedEnd
literalAt
        ds 3            ;flushLiterals': the place, the count left
literalsLeft
        ds 3
bitSector
        dw 0            ;the open byte of bits' place in the stream: its sector, its low byte
bitLow
        db 0
chunkStart
        dw 0
chunkLength
        db 0
stateRun
        db 0
stateLast
        dw 0
packLeft
        dw 0            ;the bytes from the chunk or the position to the file's end
position
        dw 0
nodeIndex
        db 0
nodeCost
        dw 0
nodeLast
        dw 0
nodeRunNow
        db 0
limit
        dw 0
gammaSkip
        db 0
emitAt
        dw 0
emitLengthTail
        dw 0
emitOffset
        dw 0
near2Offset
        dw 0
compareAfter
        dw 0
searchLongest
        dw 0            ;the longest a copy is found: to the file's or packAhead's end
niceLength
        dw 0
niceOffset
        dw 0
pairCount
        db 0
        ifndef PACK_PLUGIN
near2Found
        dw 0
        endif
repeatFound
        dw 0
repeatTail
        db 0
relaxRoom
        db 0
pairsLeft
        db 0
pairCost
        dw 0
pieceLength
        dw 0
insertAt
        dw 0
insertsHere
        db 0
extendFrom
        dw 0
extendLength
        dw 0
        ifndef PACK_PLUGIN
extendPiece
        dw 0
runRest
        dw 0
        endif

        ifdef PACK_PLUGIN
; Store a literal transition with cost DE, run C and node HL.
takeLiteral
        ld (hl),d
        dec h
        ld (hl),e
        ld h,nodeLength
        ld (hl),1
        inc h
        assert kindLiteral == 0
        ld (hl),0
        inc h
        ld a,(relaxLastLo)
        ld (hl),a
        inc h
        ld a,(relaxLastHi)
        ld (hl),a
        inc h
        ld (hl),c
        inc h
        ld (hl),0
        ret
        endif

; Fixed buffers for the chunk, path and output. The layout depends on the caller's paging and storage callbacks.
        ifdef PACK_PLUGIN
packAhead       equ pk.BufferAt+pk.ReadPoolSectors*256
gammaBits       equ packAhead+#200 ;the path is linked through the nodes
        else
packAhead       equ gammaBits-#700
        endif
pairs           equ packAhead+packChunk+packNice+1+12 ;within a 256-byte block
        ifndef PACK_PLUGIN
packPath        equ pairs+(packDepth+1)*5 ;the way's steps, and the stack under them meanwhile
packPathEnd     equ gammaBits-61 ;the path and the temporary stack grow towards each other
; The path uses at most 4*packChunk+2 bytes: a literal run uses two bytes per position, and a copy uses six bytes
; for at least two positions except when reusing an offset after a literal. The remainder is for the packer's
; own calls and the I/O callbacks, including their interrupt frames.
        assert packPathEnd-packPath-(4*packChunk+2) >= 64
        endif
        ifdef PACK_PLUGIN
        assert pairs+(packDepth+1)*5 <= gammaBits
packOut         equ gammaBits+256
PackHeld        equ pk.BufferAt-256
packTemp        equ packOut+256
ScratchEnd      equ packTemp+512
outBuffer       equ pk.BufferAt
        else
gammaBits       equ overlay.Area+overlay.AreaSize-2*256
packOut         equ gammaBits+256
        assert packPathEnd <= gammaBits && packOut+256 == overlay.Area+overlay.AreaSize
; PackHeld and packTemp use the first two sectors of Area2 while the catalogue module is unloaded.
; The output batch itself stays in a contiguous buffer above.
PackHeld        equ (overlay.Area2+255)&#FF00 ;the stream's sector with a byte of bits open written already
                                    ;(flushBuffer), kept
packTemp        equ PackHeld+256    ;a sector of literals read again
        assert packTemp+256 <= disk.Module && disk.Module <= ModulesEnd
outBuffer       equ packAhead-OutSectors*256 ;the contiguous batch of output sectors
        endif
        assert low gammaBits == 0 && low packAhead == 0 && high pairs == high (pairs+(packDepth+1)*5-1)
        assert $ <= outBuffer           ;the overlay's end (main.asm: this file is its last): its tail above

        endmodule

        ifdef PACK_PLUGIN
; Startup uses the held output sector before the stream is written.
        macro packBoot
        module zx0
; With two working pages page 0 is the ring itself. Keep QC's prefix there,
; rotated by the virtual file start so the ordinary ring addresses still work.
primeRing
        ld a,(PackPorts)
        or a
        jp nz,pk.PrimePrefix
        call pk.Map
        ld hl,(fileSectors)
        ld a,h
        or a
        jr nz,primeFull
        ld a,l
        cp 64
        jr nc,primeFull
        ld (loadedSectors),hl
        ld b,a
        ld c,0
        add a,#BF
        ld h,a
        ld l,#FF
        ld de,#FFFF
        lddr                    ;short files end in the last sector of the ring
        ret
primeFull
        ld hl,64
        ld (loadedSectors),hl
        ld a,(fileBase+1)
        and #3F
        ret z
        ld b,a
        neg
        ld (rotateStep),a
        and b                   ;gcd of the shift and 64
        ld (rotateCycles),a
        xor a
rotateCycle
        ld (rotateStart),a
        or #C0
        ld h,a
        ld l,0
        ld de,packTemp
        ld bc,256
        call pk.CopySectors
        ld a,(rotateStart)
rotateSector
        ld e,0
        or #C0
        ld d,a
rotateStep equ $+1
        add a,0
        and #3F
        ld h,a
        ld a,(rotateStart)
        cp h
        jr z,rotateSaved
        set 7,h
        set 6,h
        ld l,0
        ld bc,256
        call pk.CopySectors
        ld a,h                  ;CopySectors advanced to the next sector
        dec a
        and #3F
        jr rotateSector
rotateSaved
        ld hl,packTemp
        ld bc,256
        call pk.CopySectors
        ld hl,rotateCycles
        dec (hl)
        ret z
        ld a,(rotateStart)
        inc a
        jr rotateCycle
rotateStart     db 0
rotateCycles    db 0

; Calculate the gamma code costs and clear the hash heads before any output.
initTables
        ld a,1
        ld (batchSize),a
        packInitTables
        ret

        endmodule
        endm

; Emit the rest of the optimizer after the plugin's I/O buffers and code.
        macro packSearchTail
        module zx0
BatchNodes      equ 8
BatchStride     equ 64
        assert BatchNodes*BatchStride <= ScratchEnd-packTemp && 2+2*packDepth+2 <= BatchStride

; Prepare the previous head and chain for a group of consecutive nodes with
; the tables selected. The optimizer consumes them with the ring selected.
searchBatch
        ld a,(nodeIndex)
lastNode equ $+1
        cp 0
        ret z
gatherEnd equ $+1
        cp 0
        call z,gatherBatch
batchRead equ $+1
        ld bc,packTemp
        ld a,(bc)
        inc c
        ld e,a
        ld a,(bc)
        inc c
        ld d,a
        ld hl,BatchStride-2
        add hl,bc
        ld (batchRead),hl
searchSkips equ $+1
        ld a,0
        or a
        ret nz
        push bc
        ld a,(nodeIndex)
        ld c,a
        ld b,0
        ld hl,packAhead+2
        add hl,bc
        ld a,(hl)
        ld (searchByte),a
        jp candidateScan

gatherBatch
        ld (gatherNode),a
        ld b,a
        cp 16                   ;sixteen consecutive nodes consumed
        jr nz,batchSizeKnown
        ld a,BatchNodes
        ld (batchSize),a
batchSizeKnown
batchSize equ $+1
        ld c,1
        ld a,(lastNode)
        sub b
        cp c
        jr c,batchShort
        ld a,c
batchShort
        add a,b
        ld (gatherEnd),a
        ld (checkGatherEnd),a
        ld ix,(position)
        ld hl,packTemp
        ld (batchRead),hl
        ld (gatherSlot),hl
        call tablesIn
batchNext
        call gatherOne
        inc ix
        ld hl,gatherNode
        inc (hl)
checkGatherEnd equ $+1
        ld a,0
        cp (hl)
        jr z,batchDone
        ld hl,(gatherSlot)
        ld de,BatchStride
        add hl,de
        ld (gatherSlot),hl
        jr batchNext
batchDone
        ld (gatherAt),ix
        jp ringIn

gatherNode      db 0
gatherAt        dw 0
gatherSlot      dw 0
extendPiece     dw 0
runRest         dw 0
        endmodule

        endm
        endif

        ifdef PACK_PLUGIN
        macro packWorkTail
        module zx0
insertUngathered
        ; A long copy ends the chunk. Gather one node at a time until the
        ; next chunk shows that consecutive nodes are useful again.
        ld a,1
        ld (batchSize),a
        ; Positions already prepared for this batch need no second insertion.
        ld de,(gatherAt)
        or a
        sbc hl,de
        add hl,de
        jr nc,insertAfterBatch
        ex de,hl
insertAfterBatch
        ex de,hl
        ld hl,(chunkStart)
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        jp insertPositions

; Rebase the position in each pair record, keeping the tag in place.
shiftPairs
        ld a,(hl)
        sub #80
        jr nc,shiftPairKnown
        xor a
        dec hl
        ld (hl),a
        inc hl
shiftPairKnown
        ld (hl),a
        inc hl
        inc hl
        inc hl
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,shiftPairs
        ret

; Compare one sector inside the ring against a source at the start of a page.
; E advances to zero on the last byte, so this path needs no count register.
compareSector
        dup 16
        ld a,(de)
        cp (hl)
        jr nz,sectorDifferent
        inc hl
        inc e
        edup
        jr nz,compareSector
        ld hl,256
        ret
sectorDifferent
        inc hl
        ld (compareAfter),hl
        ld h,0
        ld l,e
        ret

        endmodule
        endm
        endif
