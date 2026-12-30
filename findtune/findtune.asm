; SPDX-License-Identifier: MIT (see LICENSE)
;
; FindTune, a QC plugin finding music in code: the links C!!, M, S, A, P and Y (MENU.INI) send it TR-DOS's code files
; and files of types m, s, a, p and Y (a game's or a demo's code with its player glued to the music; a module itself:
; the types some disks give the trackers' modules). A file of such a type alone (no other extension's letters) can also
; contain an ASC, STC, STP, PSC, PT1, SQT or Fast Tracker module at its start, including a TurboSound SQT pair (Fast
; Tracker's by its text "Module: " alone: the FTC plugin checks the rest). ASC, STC and STP can also follow their own
; compiled players. For type C these checks follow the PT search. The PT search looks
; for a ProTracker 3 or Vortex Tracker II module by its text ("ProTracker 3." or "Vortex Tracker II", its
; positions' list ending with #FF right before its patterns) in the window (the file's first 16K), else for a
; ProTracker 2 module (or a PT3 one without its text) by its structure in the window's first 3K (Spectre's
; UniSearch), else for the text in the file's next pieces up to its first 64K (FnRead, 16K a time). It puts the module
; found at #C000 (read from its block when it isn't all in the window: its 16K, the window's last bytes first) and
; gives it to QC as a file of its own (ReasonAs: the block's extension "PT3" or "PT2" and its length): QC's plugin of
; that extension plays it (PlayPT3). The length is the farthest end of its samples' and ornaments' data, 16K at most
; (PlayPT3 plays modules within 16K); a PT3 module in the window with another PT3 header past it, the file within the
; plugin's pages: the file read into them (pairPaged), then as a file in the pages (a TurboSound pair whole). A file in
; the pages (ReasonAs's data, BlockEsx InPages: a transparent unpacker's, z_m): looked at in the window alone (FnRead
; has none of it), the module and all past it moved to #C000 on through the pages (Forward), a TurboSound pair of PT3
; modules right to the file's end given whole (its tail: "PT3!" size1 "PT3!" size2 "02TS"; PlayPT3's second AY). No
; module: the file is QC's (ReasonNotMine, the window as given: the pieces read into the plugin's page 1, or on a 128K
; into the window and its 16K read again), nothing shown.
;
; Build: just build in the plugins' folder, or sjasmplus findtune/findtune.asm (writes the file FINDTUNE).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module muz

Window          equ #C000       ;the file's 16K (the plugin's page 0)
WindowSize      equ #4000
structureWindow equ #C00        ;scan the first 3K; this covers common module offsets without scanning all 16K
pieceBlocks     equ #3E         ;the next piece's step, its text from #3E00 of the piece before on: a header there, its
pieceEnd        equ #3E08       ;"T" up to 8 bytes on, the piece before's ("T"s before pieceEnd), its check reading
                                ;up to #1C8 past it
scanBlocks      equ #100        ;the text looked for in the file's first 64K
KindPt2         equ 0           ;kind: PT2's and PT3's (PT3's the offset of a sample's and an ornament's length)
KindPt3         equ 1
KindAsc         equ 2
KindStc         equ 3
KindStp         equ 4
KindPsc         equ 5
KindPt1         equ 6
KindSqt         equ 7
KindFtc         equ 8
StackRoom       equ 64          ;our calls, QC's fast functions, the ROM's interrupt

; The PT3 module's header and the PT2 one's (PTSPlay's, playpt3/player.asm), from the tempo's place (p: PT3's +100).
pt3Tempo        equ 100
pt3Patterns     equ 103         ;a PT3's pointers: offsets from its start
pt3Samples      equ 105
pt3Ornaments    equ 169
pt3List         equ 201         ;the positions' list
pt2Samples      equ 3           ;a PT2's samples' and ornaments' pointers: from the first sample's (0, or PT 2.4PhF's
pt2Ornaments    equ 67          ;saved address); its patterns' from its start
pt2Patterns     equ 99
pt2List         equ 131

        org plugin.At
        pluginHeader Size,plugin.KindDetect,0,0,0,0
Start
        assert Start == plugin.Entry
        ld (blockAt),ix
        ld a,(ix+plugin.BlockLength)
        ld (lengthLow),a
        ld e,a
        ld l,(ix+plugin.BlockLength+1)
        ld h,(ix+plugin.BlockLength+2)
        ld (lengthBlocks),hl
        ld d,0                  ;16K and more: the window's end #0000
        ld a,h
        or a
        jr nz,windowFull
        ld a,l
        cp WindowSize/256
        jr nc,windowFull
        add a,high Window
        ld d,a
        jr windowEndSet
windowFull
        ld e,d
windowEndSet
        ld (firstWindowEnd),de
        ld (windowEnd),de
        ld hl,(lengthBlocks)    ;the file's blocks, a part one too, scanBlocks at most
        ld a,e
        or a
        jr z,blocksSet
        inc hl
blocksSet
        ld a,h
        or a
        jr z,blocksAllSet
        ld hl,scanBlocks
blocksAllSet
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr nz,blocksAllKept
        ld (paged),a
        ld a,h
        or a
        jr nz,blocksWindow
        ld a,l
        cp WindowSize/256+1
        jr c,blocksAllKept
blocksWindow
        ld hl,WindowSize/256    ;the file in the pages: the window's alone
blocksAllKept
        ld (blocksAll),hl
        ld hl,Window+structureWindow
        ld a,d
        sub high Window         ;#40 for 16K
        cp high structureWindow
        jr nc,structureEndSet
        ex de,hl
structureEndSet
        ld (structureEnd),hl
        ld a,(ix+plugin.BlockExtension+1)
        cp " "
        jr nz,scanText
        ld a,(ix+plugin.BlockExtension)
        and #DF
        cp "C"
        jp nz,moduleAtStart     ;a type alone but code's (m, s, a, p, Y): a module at its start
        ld (codeType),a
scanText
        ld hl,Window
        ld de,(windowEnd)
        call findText
        ld a,KindPt3
        jp z,found
        ld hl,Window
scanOn                          ;HL: the structure's scan from there
        ld de,(structureEnd)
        call findStructure
        jr nz,pieceNext
        call setModule
        call ornamentEmpty
        jp z,moduleFound
        ld hl,(moduleAt)        ;not a module: the scan on past its tempo's place (a PT3's +100, a PT2's +0)
        inc hl
        ld a,(kind)
        or a
        jr z,scanOn
        ld de,pt3Tempo
        add hl,de
        jr scanOn

pieceNext                       ;the text in the file's next piece (pieceBlock: the last one's)
        ld hl,(pieceBlock)
        ld de,pieceBlocks
        add hl,de
        ex de,hl
        ld hl,WindowSize/256-pieceBlocks
        add hl,de
        ld bc,(blocksAll)
        or a
        sbc hl,bc
        jr nc,scanDone          ;no blocks within scanBlocks past the piece before's 16K
        ex de,hl
        ld (pieceBlock),hl
        ld (scanBlock),hl
        ld a,(pageRead)
        or a
        jr nz,pageSet
        ld a,plugin.ValPages    ;the first: into page 1 when the plugin has it, else page 0 (the window then read
        call plugin.Get         ;again for "not mine")
        dec l
        jr z,pageSet0
        ld l,1
pageSet0
        inc l
        ld a,l
        ld (pageRead),a
pageSet
        dec a
        ld d,a
        ld hl,(pieceBlock)
        ld bc,WindowSize
        call readInto
        ld hl,(blocksAll)
        ld de,(pieceBlock)
        or a
        sbc hl,de               ;the blocks left
        ld a,h
        or a
        jr nz,pieceMore
        ld a,l
        cp pieceBlocks+1
        jr nc,pieceMore         ;more pieces on
        ld h,l
        ld l,0
        or a
        sbc hl,bc
        add hl,bc
        jr c,pieceEndSet        ;the blocks left, else the bytes read
        ld h,b
        ld l,c
        jr pieceEndSet
pieceMore
        ld hl,pieceEnd
pieceEndSet
        ld de,Window
        add hl,de
        ld (windowEnd),hl
        ex de,hl
        ld hl,Window
        call findText
        jr nz,pieceNext
        call setModule
        ld a,KindPt3
        ld (kind),a
        call moduleLength
        call over16K
        jr nc,notMine           ;its data past 16K from its start: not played (past #FFFF the ROM)
        jr placeChecked

scanDone
        ld a,(codeType)
        or a
        jr z,notMine
        call restoreWindow
        ld hl,(firstWindowEnd)
        ld (windowEnd),hl
        jp moduleAtStart

notMine
        call restoreWindow
notMineExit
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

notMineRead
        call restoreRead
        jr notMineExit

; Put back the first window, whether the scan read into it or switched to the next page.
restoreWindow
        ld hl,(pieceBlock)
        ld a,h
        or l
        ret z
        ld a,(pageRead)
        dec a
        jr nz,pageBack
restoreRead
        ld hl,0
        ld bc,WindowSize
        jp read
pageBack
        ld l,0
        ld a,plugin.FnPage
        jp plugin.Call

found                           ;HL: the PT3 module found by its text
        ld (kind),a
        call setModule
moduleFound                     ;its length within the window's bytes; then at #C000
        call moduleLength
        call over16K
        jr nc,notMine           ;its data past 16K from its start: not played (past #FFFF the ROM)
        ld a,(paged)
        or a
        jp nz,pagedGive
        call pairPaged          ;a TurboSound pair's maybe: the file in the pages, as a file in them is
        jr z,pagedGive
        ld hl,(blocksAll)
        ld de,WindowSize/256+1
        or a
        sbc hl,de
        jr c,moveDown           ;the file ends in the window
        ld hl,(need)
        or a
        sbc hl,bc
        jr nz,moveDown          ;the module ends in the window
        ld hl,(moduleAt)
        ld de,Window
        sbc hl,de
        jr z,give               ;at #C000 already: 16K
placeChecked
        call place
        call moduleLength
        call overPlaced
        jr nc,notMineRead       ;the end can only be known once the sample's header has been read
        jr give
moveDown
        ld hl,(moduleAt)
        ld de,Window
        push bc
        ld bc,(need)
        ldir
        pop bc
give                            ;the module at #C000, BC its length: its extension and length to the block, QC's chain
        ld ix,(blockAt)
        ld (ix+plugin.BlockLength),c
        ld (ix+plugin.BlockLength+1),b
        ld (ix+plugin.BlockLength+2),0
        ld a,(kind)
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld d,0
        ld hl,extensions
        add hl,de
        ld b,3
extensionNext
        ld a,(hl)
        ld (ix+plugin.BlockExtension),a
        inc hl
        inc ix
        djnz extensionNext
        ld a,plugin.ReasonAs
        jp plugin.Exit

extensions
        db "PT2PT3ASCSTCSTPPSCPT1SQTFTC" ;by kind
        assert KindPt2 == 0 && KindPt3 == 1 && KindAsc == 2 && KindStc == 3 && KindStp == 4
        assert KindPsc == 5 && KindPt1 == 6 && KindSqt == 7 && KindFtc == 8

pagedGive                       ;a file in the pages, BC the module's length: it and all past it to #C000 (rest)
        push bc
        ld hl,(moduleAt)
        ld de,-Window
        add hl,de               ;its place
        ex de,hl
        ld a,(lengthLow)
        ld l,a
        ld a,(lengthBlocks)
        ld h,a                  ;the file's length (64K less a byte at most: ReasonAs's)
        or a
        sbc hl,de
        ld (rest),hl
        ld b,h
        ld c,l
        ld a,d
        or e
        jr z,pagedAt            ;at #C000 already
        ex de,hl
        ld de,0
        call Forward
        xor a
        call PageIn
pagedAt
        pop bc
        ld a,(kind)
        ld de,signPair
        cp KindPt3
        jr z,pagedSign
        ld de,signSqt
        cp KindSqt
        jp nz,give              ;this format has no pair
pagedSign
        ld (pairFormat),de
        push bc
        ld hl,(rest)
        ld a,(kind)
        cp KindSqt
        jr nz,pagedTail
        call sqtPairEnd
        jr nc,pagedModule
pagedTail
        ld de,-16
        add hl,de
        jr nc,pagedModule
        ld bc,16
        ld de,Bounce
        call Fetch              ;the tail
        xor a
        call PageIn
        ld hl,Bounce
        ld de,(pairFormat)
        call pairSign
        jr nz,pagedModule
        ld e,(hl)
        inc hl
        ld d,(hl)               ;size1
        inc hl
        push de
        ld de,(pairFormat)
        call pairSign
        pop de
        jr nz,pagedModule
        ld c,(hl)
        inc hl
        ld b,(hl)               ;size2
        inc hl
        ld a,(kind)
        cp KindSqt
        jr nz,pagedSizes
        push hl
        ld hl,(Window)          ;SQT's own size must match size1 in the tail
        or a
        sbc hl,de
        pop hl
        jr nz,pagedModule
pagedSizes
        ex de,hl
        add hl,bc
        jr c,pagedModule
        ld bc,16
        add hl,bc               ;the pair and its tail
        jr c,pagedModule
        ex de,hl
        push de
        ld de,signTs
        call pairSign
        pop de
        jr nz,pagedModule
        ld hl,(rest)
        or a
        sbc hl,de
        jr nz,pagedModule       ;not the file's end
        pop bc
        ld bc,(rest)            ;the pair whole
        jp give
pagedModule
        pop bc
        ld a,(kind)
        cp KindSqt
        jp z,giveSqtChecked
        jp give

; pairPaged: Z if the PT3 module found in the window (a file not in the pages: its first 16K there) may be a
; TurboSound pair's first (another PT3 header in the window past its own), the file within the plugin's pages (65 535
; bytes at most): its 16Ks past the window read into them (FnRead, the 16K k into page k), paged set; pagedGive then
; identifies the pair from its tail. Else NZ, nothing read. Keeps BC.
pairPaged
        ld a,(kind)
        dec a
        ret nz                  ;PT2: no pair
        push bc
        ld hl,(moduleAt)
        ld de,20                ;past its own header's text
        add hl,de
        ld de,(windowEnd)
        call findText
        jr nz,pairNot
        jr pairPages

; readPairPages does the reading part of pairPaged for an SQT with more bytes than its first module. Keeps BC.
readPairPages
        push bc
pairPages
        ld a,plugin.ValPages
        call plugin.Get
        ld c,l
        ld a,(lengthBlocks+1)
        or a
        jr nz,pairNot           ;64K and more
        ld a,(lengthBlocks)
        ld h,a
        ld a,(lengthLow)
        ld l,a
        dec hl                  ;the file's last byte
        ld a,h
        rlca
        rlca
        and 3                   ;its 16K
        cp c
        jr nc,pairNot           ;past the pages
        or a
        jr z,pairRead           ;the window alone
        ld b,a
        ld d,0
pairPiece
        inc d
        ld a,d
        rrca
        rrca
        ld l,a                  ;the 16K's block: D*64
        ld h,0
        push bc
        push de
        ld bc,WindowSize
        call readInto
        pop de
        pop bc
        djnz pairPiece
        xor a
        call PageIn
pairRead
        ld a,1
        ld (paged),a
        pop bc
        xor a                   ;Z
        ret
pairNot
        pop bc
        or #FF                  ;NZ
        ret

; pairSign: Z if the 4 bytes at HL are those at DE; HL past them. Spoils AF, DE.
pairSign
        ld b,4
pairSignByte
        ld a,(de)
        cp (hl)
        inc hl
        inc de
        ret nz                  ;(HL past them: not needed then)
        djnz pairSignByte
        ret
signPair
        db "PT3!"
signSqt
        db "SQT!"
signTs
        db "02TS"

; setModule sets the module at HL in the window (moduleAt) and its bytes there (need: to the window's end). Keeps HL;
; spoils AF, DE.
setModule
        ld (moduleAt),hl
        ex de,hl
        ld hl,(windowEnd)
        or a
        sbc hl,de
        ld (need),hl
        ex de,hl
        ret

; findText looks for a PT3 module's text in the window from HL to DE: "ProTracker 3." or "Vortex Tracker II" by its
; "T" (cpir), the header not before the window (its "P" 3 bytes before the "T", its "V" 7), its positions' list ending
; with #FF right before its patterns (pt3Positions; the tempo and the loop not checked: ZX-Art's modules of tempo #50
; and of the loop past the positions play). Out: Z, HL = the header; NZ: none. Spoils AF, BC, DE, IX.
findText
        ex de,hl
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        ld a,b
        or c
        jr z,textNone
textNext
        ld a,"T"
        cpir
        ret nz                  ;none (BC 0)
        push bc
        push hl
        ld de,-4
        add hl,de
        ld de,textPro
        call textAt
        jr z,textFound
        pop hl
        push hl
        ld de,-8
        add hl,de
        ld de,textVortex
        call textAt
        jr z,textFound
textNot
        pop hl
        pop bc
        ld a,b
        or c
        jr nz,textNext
textNone
        or #FF                  ;NZ: none
        ret
textFound                       ;HL: the header
        ld a,h
        cp high Window
        jr c,textNot            ;before the window (the bytes there QC's)
        push hl
        ld de,pt3Tempo
        add hl,de
        push hl
        pop ix
        call pt3Positions
        pop hl
        jr nz,textNot
        pop de
        pop de
        ret                     ;Z

; textAt: Z if the bytes at HL are the text at DE (ended by 0). Keeps HL; spoils AF, DE.
textAt
        push hl
textByte
        ld a,(de)
        or a
        jr z,textEnd
        cp (hl)
        jr nz,textEnd
        inc de
        inc hl
        jr textByte
textEnd
        pop hl
        ret

textPro
        db "ProTracker 3.",0
textVortex
        db "Vortex Tracker II",0

; pt3Positions: Z if a PT3 module's positions' list (IX its tempo's place: the count at +1, the list from +#65) has
; positions and ends with #FF right before its patterns (their pointer at +3, from the module's start, #64 before IX).
; Spoils AF, BC, DE, HL.
pt3Positions
        ld a,(ix+1)
        or a
        jr z,textNone
        ld l,(ix+pt3Patterns-pt3Tempo)
        ld h,(ix+pt3Patterns-pt3Tempo+1)
        ld bc,-pt3Tempo
        add hl,bc               ;from IX
        ld bc,pt3List-pt3Tempo
; patternsAfterList: Z if the patterns (HL: their pointer, from IX) follow right after the positions' list (BC: its
; offset from IX; (IX+1) positions) and its #FF. Out: A = 0 on Z. Spoils F, BC, DE, HL.
patternsAfterList
        ld a,(ix+1)
        add a,c
        ld c,a
        jr nc,listEndSet
        inc b
listEndSet                      ;BC: the #FF's offset
        inc bc
        or a
        sbc hl,bc
        ret nz
        push ix
        pop hl
        add hl,bc
        dec hl
        ld a,(hl)
        inc a
        ret

; Inspect candidate PT2 and PT3 module structures between HL and DE (based on Spectre's UniSearch).
; Look for a valid tempo, position count, loop position and #FF terminator. Check a PT3 header at p-#64,
; within the window, or a PT2 at p whose positions end before its patterns. Ornament 0 is checked by ornamentEmpty.
; Out: Z, HL = the module and kind set; NZ: no match. Spoils AF, BC, DE, IX.
structureByte
        ld a,(hl)
        dec a
        cp #3F
        jr c,structureTempo
structureSkip
        inc hl
findStructure
        ld a,l
        cp e
        jr nz,structureByte
        ld a,h
        cp d
        jr nz,structureByte
        or #FF                  ;NZ: none
        ret
structureTempo                  ;HL: p, its tempo 1..#3F
        push hl
        inc hl
        ld a,(hl)
        or a
        jr z,tempoNot           ;no positions
        inc hl
        cp (hl)
        jr c,tempoNot           ;the loop past the positions
        ld c,a
        ld b,0
        add hl,bc
        ld c,pt3List-pt3Tempo-2
        add hl,bc
        ld a,(hl)               ;a PT3's list's end (p+#65+n): #FF?
        inc a
        jr z,tempoListEnd
        ld c,pt2List-(pt3List-pt3Tempo)
        add hl,bc
        ld a,(hl)               ;a PT2's (p+#83+n)
        inc a
tempoListEnd
        pop hl
        jr nz,structureSkip
        push hl
        pop ix
        push de
        push hl
        call structureAt
        pop de
        jr z,structureFound
        ex de,hl
        pop de
        jr structureSkip
tempoNot
        pop hl
        jr structureSkip
structureFound
        pop de
        ret

; structureAt: Z if IX (a tempo's place, its positions and loop checked) is a PT3 module's (HL its start, kind
; KindPt3) or a PT2 one's (HL = IX, KindPt2). Spoils AF, BC, DE.
structureAt
        push ix
        pop hl
        ld bc,-pt3Tempo
        add hl,bc
        ld a,h
        cp high Window
        jr c,structurePt2       ;a PT3 header before the window (the piece before's)
        call pt3Positions
        jr nz,structurePt2
        ld a,KindPt3
        ld (kind),a
        push ix
        pop hl
        ld bc,-pt3Tempo
        add hl,bc
        xor a                   ;Z
        ret
structurePt2
        ld l,(ix+pt2Patterns)
        ld h,(ix+pt2Patterns+1)
        ld bc,pt2List
        call patternsAfterList
        ret nz
        assert KindPt2 == 0
        ld (kind),a             ;A = 0 on Z
        push ix
        pop hl
        ret

; place reads the module at moduleAt (in the piece of scanBlock at #C000) that isn't all there to #C000 of page 0 and
; sets moduleAt (#C000) and need (16K, or to the file's end): its block's 16K read and moved down by its offset there,
; the window's last bytes (past 16K from the block, read first through tailBuffer) after them. A medium's failure: the
; end with QC's text of the error (ReasonError, no ValError). Spoils AF, BC, DE, HL.
place
        call moduleOffset
        ex de,hl
        ld hl,(lengthBlocks)
        or a
        sbc hl,de               ;the file's whole blocks from the module's
        ld a,h
        or a
        jr nz,needAll
        ld a,l
        cp WindowSize/256+1
        jr nc,needAll           ;16K and more on
        ld h,l
        ld a,(lengthLow)
        ld l,a
        ld a,(moduleLow)
        ld e,a
        ld d,0
        or a
        sbc hl,de               ;the bytes from the module on
        ld de,WindowSize
        sbc hl,de
        add hl,de
        jr c,needSet
needAll
        ld hl,WindowSize
needSet
        ld (need),hl
        ld a,(moduleLow)
        ld e,a
        ld d,0
        add hl,de
        ld de,WindowSize+1
        or a
        sbc hl,de
        ld hl,(moduleBlock)
        jr c,blockRead          ;within 16K from the block
        ld de,WindowSize/256
        add hl,de
        ld bc,256
        ld d,high tailBuffer
        call readInto
        ld hl,(moduleBlock)
blockRead
        ld bc,WindowSize
        call read
        ld a,(moduleLow)
        ld c,a
        ld b,0
        ld hl,WindowSize
        or a
        sbc hl,bc
        push bc
        ld b,h
        ld c,l
        ld h,high Window
        ld l,a
        ld de,Window
        ld (moduleAt),de
        ldir
        pop bc
        ld a,b
        or c
        ret z
        ld hl,tailBuffer        ;the tail (not read: past need, whatever it holds)
        ldir
        ret

; The file's block of moduleAt, in HL and moduleBlock, and its low byte in moduleLow. Keeps BC.
moduleOffset
        ld hl,(moduleAt)
        ld a,l
        ld (moduleLow),a
        ld a,h
        sub high Window
        ld e,a
        ld d,0
        ld hl,(scanBlock)
        add hl,de
        ld (moduleBlock),hl
        ret

; read reads BC bytes of the file from block HL into the window (page 0); readInto takes the FnRead destination D.
; Out: BC those read. A medium's failure: the end with QC's text (ReasonError, no ValError). Spoils AF, DE, HL.
read
        ld d,0
readInto
        ld a,plugin.FnRead
        call plugin.Call
        ret nc
        ld a,plugin.ReasonError
        jp plugin.Exit

; ornamentEmpty: Z if the module's ornament 0 (moduleAt's) lies within need and is empty (PT3: 0, 1, 0; PT2: 1, 0,
; 0), as UniSearch checked it. Spoils AF, DE, HL, IX.
ornamentEmpty
        ld ix,(moduleAt)
        ld l,(ix+pt2Ornaments)
        ld h,(ix+pt2Ornaments+1)
        ld e,(ix+pt2Samples)
        ld d,(ix+pt2Samples+1)
        ld a,(kind)
        or a
        jr z,ornamentAt
        ld de,pt3Tempo
        add ix,de
        ld l,(ix+pt3Ornaments-pt3Tempo)
        ld h,(ix+pt3Ornaments-pt3Tempo+1)
        ld de,0
ornamentAt
        call pointerIn
        jr nc,ornamentOut
        ld a,(kind)
        xor 1
        cp (hl)
        ret nz
        inc hl
        ld a,(kind)
        cp (hl)
        ret nz
        inc hl
        ld a,(hl)
        or a
        ret
ornamentOut
        or #FF                  ;NZ
        ret

; pointerIn: HL = the place of the module's pointer HL (less DE: PT2's first sample's pointer), CF if it lies within
; need. Spoils AF, DE.
pointerIn
        or a
        sbc hl,de
        ld de,(need)
        or a
        sbc hl,de
        add hl,de               ;CF: below need
        ld de,(moduleAt)
        push af
        add hl,de
        pop af
        ret

; moduleLength: BC = the module's (moduleAt's) length: the farthest end of its samples' and ornaments' data (2
; bytes, then a sample's lines of 4 bytes in PT3, of 3 in PT2, an ornament's of 1; ZX-Art's PT3 modules end there, a
; TurboSound pair's first module), need at most (a pointer past need: need). Spoils AF, DE, HL, IX.
moduleLength
        ld ix,(moduleAt)
        ld de,pt3Samples
        ld hl,0
        ld a,(kind)
        or a
        jr nz,baseSet
        ld l,(ix+pt2Samples)
        ld h,(ix+pt2Samples+1)
        ld e,pt2Samples
baseSet
        ld (pointerBase),hl
        add ix,de
        ld hl,0
        ld (farthest),hl
        ld b,32+16
pointerNext
        ld l,(ix+0)
        ld h,(ix+1)
        inc ix
        inc ix
pointerBase equ $+1
        ld de,0
        call pointerIn
        jr nc,offsetOf          ;past need: its start's offset
        ld a,(kind)             ;its lines: PT3's at +1, PT2's at +0
        ld e,a
        ld d,0
        push hl
        add hl,de
        ld e,(hl)
        pop hl
        ld a,b
        cp 16+1
        jr c,linesAdded         ;an ornament
        add hl,de
        add hl,de
        ld a,(kind)
        or a
        jr z,linesAdded         ;PT2: 3 bytes a line
        add hl,de
linesAdded
        add hl,de
        inc hl
        inc hl
offsetOf
        ld de,(moduleAt)
        or a
        sbc hl,de               ;its end's offset
farther
        ld de,(farthest)
        or a
        sbc hl,de
        add hl,de
        jr c,pointerDone
        ld (farthest),hl
pointerDone
        djnz pointerNext
        ld hl,(farthest)
        ld de,(need)
        or a
        sbc hl,de
        add hl,de
        jr c,lengthSet
        ex de,hl
lengthSet
        ld b,h
        ld c,l
        ret

; NC if the module's data and the file both go past the 16K limit. A shorter file still ends at EOF. Keeps BC.
over16K
        call overExtent
        ret c
        call moduleOffset
        jr overFile
overPlaced
        call overExtent
        ret c
        ld hl,(moduleBlock)
overFile
        ld de,WindowSize/256
        add hl,de
        ex de,hl
        ld hl,(lengthBlocks)
        or a
        sbc hl,de
        ret nz
        ld a,(moduleLow)
        ld l,a
        ld a,(lengthLow)
        cp l
        ret nz
        scf                     ;the file ends exactly at the limit
        ret
overExtent
        ld hl,(farthest)
        ld de,WindowSize+1
        or a
        sbc hl,de
        ret

blockAt                         ;the file's block (IX at the entry)
        dw 0
lengthLow                       ;the file's length: its last block's bytes, its whole blocks
        db 0
lengthBlocks
        dw 0
firstWindowEnd
        dw 0
codeType                        ;0 for other types, "C" for a standalone C extension
        db 0
windowEnd                       ;the file's bytes' end in the window (#0000: 16K)
        dw 0
structureEnd                    ;findStructure's: the window's first structureWindow bytes
        dw 0
blocksAll                       ;the file's blocks to look at, scanBlocks at most
        dw 0
pieceBlock                      ;the last piece's block (0: none read)
        dw 0
scanBlock                       ;the piece's at #C000 (0: the window's)
        dw 0
pageRead                        ;the pieces' page, plus 1 (0: none yet)
        db 0
moduleAt                        ;the module found: its place, its bytes there (16K at most)
        dw 0
need
        dw 0
moduleBlock                     ;place's: the module's block, its offset there
        dw 0
moduleLow
        db 0
farthest                        ;moduleLength's
        dw 0
kind                            ;a module's format, indexed in extensions
        db 0
paged                           ;the file in the pages (InPages; 0 not)
        db 0
rest                            ;pagedGive's: the file's bytes from the module on
        dw 0
pairFormat                      ;pagedGive's footer signature for each of the two modules
        dw 0

        include "formats.asm"
        include "compiled.asm"
        include "../common/structure.asm"
        include "../common/sqt-structure.asm"
        include "../common/asc-structure.asm"
        include "../common/stc-structure.asm"
        include "../common/stp-structure.asm"
        include "../common/psc-structure.asm"
        include "../common/pt1-structure.asm"
        include "../common/asc-header.asm"
        include "../common/stc-header.asm"
        include "../common/stp-header.asm"
        include "../common/psc-header.asm"
        include "../common/pt1-header.asm"
        include "../common/sqt-header.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
        endmodule

CodeEnd                         ;the file's end: the tail's buffer past it in its memory alone
        module muz
tailBuffer      equ (CodeEnd+255)&#FF00 ;a module's last block (place); the tail and moves of a file in the pages
Bounce          equ tailBuffer
playerHead      equ tailBuffer  ;original prefix while one candidate is checked
playerTail      equ (playerHead+playerMax+255)&#FF00
        endmodule

Size            equ muz.playerTail+((muz.playerMax+255)&#FF00)+muz.StackRoom-plugin.At
        assert Size <= #A300-plugin.At  ;one chunk: QC's screen kept

        savebin "FINDTUNE",plugin.At,CodeEnd-plugin.At
