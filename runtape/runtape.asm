; SPDX-License-Identifier: MIT (see LICENSE)
;
; RunTape, a QC plugin running a TAP or a TZX with no esxDOS (MENU.INI: Symbol Shift+R on the tape's file, @#R-TAP and
; @#R-TZX; QC gives Enter on a program of an open tape the same way, the program's header's block in ValEntry). The
; tape's bytes are laid in the plugin's pages. On TS-Conf and BaseConf a ROM copy catches LOAD (runtape/ts.asm,
; runtape/base.asm), on ATM2 for some tapes (atmBanks); else the program runs with the real ROM, its loads served from
; those pages
; by a stub (runtape/stub.asm) through QC's page switch (plugin.PageIn, plugin.BankIn): a gate in the streams' table, the
; logic in a page of the tape's, the printer buffer lent for a call's time. ValTurbo 1 follows "Preparing" and
; QC's last call is ValTurbo 0 once the tape is in the pages; a read error or Break goes back to QC's panels.
; The pages by ValGate: K of them from i0, the file read 16K a time into page 0 (K 0: page 0 alone, the file read 1K
; a time into the plugin's memory); kind 1 with i0 1, K under 8 and a file longer than the K pages hold: page 0 (a
; standard bank) first, then the K. The prefix lent by ValTapeTail reads ahead on FAT. A tape longer than the pages:
; the first whole blocks that fit;
; with one tape page (128K, LEO 512K with the RAM disk D), the whole tape or "Too long."; a file cut inside a block:
; only the available bytes.
; The mode by the tape and the gate's kind: a 128K program (LD BC,#7FFD, OUT (#FD),A or SAVE !" in it) runs under BASIC
; 128 when ROM 0 sums as BASIC 128 (four spans: Sinclair 128's, the Pentagon's, the clones' but the Sprinter and the
; +2A), else under BASIC 48 (kind 0 alone: kind 1 has no mark for the program's page); kind #FF (no gate to the
; plugin's pages) and any 48K program under BASIC 48.
; With an esxDOS tape-in, only probe the TAP and start BASIC 128 when it matches. esxDOS serves its LOADs.
; On a Scorpion or a GMX with ProfROM its ROM takes the file as its tape and serves the LOADs (runtape/prof.asm); a file
; it can't take runs from the pages.
;
; Build: just build in the plugins' folder, or sjasmplus runtape/runtape.asm (writes the file RUNTAPE).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/page-port.asm"
        module tr

StackRoom       equ 96          ;our calls, QC's slow ones' frames, the ROM's interrupt
CopySize        equ #400        ;a piece of the file copied a time (the input buffer with one page)
pageBytes       equ #4000
basicPage       equ #10         ;#7FFD's bit 4: BASIC 48's ROM (ROM 1)
saveToken       equ #F8         ;BASIC's SAVE
tzxSignature    equ 10          ;"ZXTape!", #1A, the version
hdrSize         equ 1+18+18     ;a block's first bytes read: a TZX's ID, its parameters (a turbo block's the most),
                                ;its data's first 18
noInput         equ #FF         ;inputPage: the file read into the plugin's memory
loanInput       equ #FE         ;read ahead in the prefix lent by ValTapeTail
keyBreak        equ 7           ;FnKey: Edit (Break)
lineColour      equ 7           ;line 23's: QC's for its messages (white ink, black paper, not bright: grey)
lineChars       equ 51          ;line 23's characters (QC's font, 5 pixels each)
dotsMost        equ 8           ;the pages' dots sure of their room past the name
nameMost        equ lineChars-10-dotsMost-1 ;the name's characters shown ("Preparing ", the dots, "∼")

        org plugin.At
        pluginHeader Size,plugin.KindRun,0,plugin.MachineDirectPaging,0,0
Start
        assert Start == plugin.Entry
        ld (blockAt),ix
        call NeoGsAsk
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InTape
        jp z,esxTape
        ld de,fileLen           ;the file's length (3 bytes; the fourth 0)
        ld hl,plugin.BlockLength
        call blockBytes
        ld bc,3
        ldir
        call profTape
        ld a,plugin.ValMachineCaps
        call get
capsGot                         ;(L: ValMachineCaps')
        ld a,l
        and plugin.MachineTsVideo
        jr nz,romRamGet
        ld (romRam),a
        ld hl,gate
        ld a,plugin.ValGate
        call get
        jr gateGot
romRamGet
        ld hl,romRam
        ld a,plugin.ValRomRam
        call plugin.Get
        jp c,romRamError
        call tsTape.Clone48
        jp nz,failedRoom
gateGot
        ld a,plugin.ValEntry
        call get
        ld (startBlock),hl
        call tapeSortBanks
        call pagesGate
        call inputSet
        ld hl,textPreparing
        call statusShown
        ld hl,1
        ld a,plugin.ValTurbo
        call plugin.Put         ;normal speed on a machine without a turbo driver
        call baseBanks
; the walk from the tape's start: a TZX's past its signature; the blocks of data before the first one passed
        ld de,tzxText
        ld b,tzxSignature-2
        call fileBegins
        jr nz,kindKnown
        ld a,tzxSignature
        ld (pos),a
        ld (tzxKind),a          ;(not 0)
kindKnown
        call atmBanks
passNext
        ld hl,(blocksPassed)
startBlock equ $+1
        ld de,0
        or a
        sbc hl,de
        jr nc,passed
        call block
        jr c,passed             ;the tape's end: nothing more (LOAD "" waits for the tape)
        call posNext
        jr z,passNext           ;(no data)
        ld hl,(blocksPassed)
        inc hl
        ld (blocksPassed),hl
        jr passNext
passed
        xor a
        call pageTaken          ;the first page, cleared; its blocks past the stub's
        ld hl,(tapeFirst)
        ld (tapeAt),hl
        ld hl,fixNumbers
        ld de,fixNumbers+1
        ld bc,tapestub.FixCount-1
        ld (hl),0
        ldir
; the blocks by turns: one that the pages left have no room for, with the end's length after it, and those past it
; are left out. A TAP's block: its flag, data and sum; a TZX's blocks of data so (standard, turbo, pure data), the
; others passed. The tape's end: the file's, a length 0, a block past 64K.
blockNext
        call block
        jp c,loaded
        jr nz,blockData
        call posNext            ;no data
        jr blockNext
blockData
        call programNamed
        ld hl,(dataSize+2)
        ld a,h
        or l
        jp nz,loaded
        ld de,(dataSize)        ;DE its bytes
        ld a,d
        or e
        jr z,loaded
        call clipBlock
        ld a,d
        or e
        jr z,loaded
        call roomFor
        jp c,roomOut
        ld hl,(tapeAt)
        ld (lastBlockAt),hl
        ld a,(pageNow)
        ld (lastBlockPage),a
        ld hl,blocksCount       ;only the stub's one-byte rewrite list uses the ordinal
        inc (hl)
        jr nz,blockCounted
        dec (hl)
        call fixOverflow
blockCounted
        ld a,e
        call bytePut
        ld a,d
        call bytePut
blockPart                       ;DE its bytes left: as many as the page and the copy have room for at once
        ld a,d
        or e
        jr z,blockNext
        push de
        ld a,plugin.FnKey       ;Break: back to QC's panels
        call plugin.Call
        pop de
        cp keyBreak
        jp z,broken
        ld hl,(tapeAt)
        xor a
        sub l
        ld c,a
        sbc a,a
        sub h
        ld b,a                  ;BC the page's bytes left
        call bcAtMost           ;(DE)
        push de
        ld de,CopySize
        call bcAtMost
        call take               ;HL the bytes, BC as many
        call tapeIn
        ld de,(tapeAt)
        push bc
        push de
        ldir
        ld l,4                  ;the four bytes past the piece that scanPiece reads, zeros (the page not cleared: its
zeroPast                        ;bytes of before; past the page's end, at #0000, the ROM: none)
        xor a
        cp d
        jr z,zeroDone
        ld (de),a
        inc de
        dec l
        jr nz,zeroPast
zeroDone
        pop hl
        pop bc
        pop de
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl                ;DE the block's bytes left
        call scanPiece
        add hl,bc
        ld (tapeAt),hl
        ld a,h
        or l
        call z,pageOver         ;the page's end
        jr blockPart
loaded
        xor a                   ;the end's length: its first byte (the page's last: the next page taken, no block may
        call bytePut            ;end in a page not taken, roomFor kept the room), then its second one
        ld hl,(tapeAt)
        ld (hl),0
        ld hl,0                 ;QC's last call: the normal speed
        ld a,plugin.ValTurbo
        call plugin.Put
        jp c,failed
        di
        call NeoGsSound
        ld a,(romRam)
        or a
        jp z,leave
        ld a,(romRam+plugin.RomRamGroup)
        rlca
        jp nc,tsTape.Prepare
        call windowedAtm
        jp z,atmTape.Prepare
        jp baseTape.Prepare

; The fixed gate on BaseConf and ATM2 occupies bank 1. The ROM's copy leaves the program all eight standard banks.
; BaseConf makes the copy read-only: every tape runs from it, if there is room. Asked before the tape is read: the input
; page is the check's too.
baseBanks
        ld b,2                  ;ZX Evolution
        call baseHost
        ret nz
        call baseAsk
        jr c,baseDecline
baseRoom
        ld a,(fileLen+1)
        rlca
        rlca
        and 3
        ld b,a
        ld a,(fileLen+2)
        cp 32                   ;at most 128 pages
        jr nc,baseDecline
        rlca
        rlca
        or b
        ld hl,romRam
        cp (hl)                 ;room for the tape and its end marker
        jr nc,baseDecline
        call windowedAtm
        jr nz,baseRomCheck
        call atmTape.CheckROM
        jr baseRomChecked
baseRomCheck
        call baseTape.CheckROM
baseRomChecked
        jp z,pagesGate
baseDecline                     ;romRam 0: the gate
        xor a
        ld (romRam),a
        jp pagesGate

; ATM2 can't protect the copy: there it is for a TAP whose loader fills the banks one by one, four blocks of 16K with
; headers between them or not.
atmBanks
        ld a,(tzxKind)
        or a
        ret nz
        ld a,(fileLen+2)
        or a
        ret z
        ld b,3                  ;ATM
        call baseHost
        ret nz
        ld a,33                 ;look at most this far into the tape's loader
        ld (baseProbe),a
atmBlock
        ld hl,baseProbe
        dec (hl)
        jr z,atmRewind
        call block
        jr c,atmRewind
        call posNext
        ld hl,(dataSize)
        ld de,#4002
        or a
        sbc hl,de
        jr nz,atmOther
        ld a,(hdr+2)
        inc a
        jr nz,atmBlock          ;not a data block
        ld hl,baseFull
        inc (hl)
        bit 2,(hl)
        jr z,atmBlock
        call atmRewind
        call baseAsk
        jr c,baseDecline
        jr baseRoom
atmOther
        ld a,(hdr)              ;a block of no bytes: the tape's end
        ld hl,hdr+1
        or (hl)
        jr nz,atmBlock
atmRewind                       ;the tape's start again, its input too: the ROM's check takes its page
        ld hl,0
        ld (pos),hl
        ld (pos+2),hl
        xor a
        ld (inHave),a
        ret

; baseHost: Z on the machine B (ValMachine) with the gate in bank 1.
baseHost
        ld a,(romRam)
        or a
        ret nz
        push bc
        ld a,plugin.ValMachine
        call get
        pop bc
        ld a,l
        cp b
        ret nz
        ld a,(gate+2)
        inc a
        ret

; baseAsk: the ROM copy's pages and ports in romRam; CF none.
baseAsk
        ld hl,romRam
        ld a,plugin.ValRomRam
        jp plugin.Get

windowedAtm
        ld a,(romRam+plugin.RomRamPorts+8)
        cp low atmTape.system
        ret

; DE is the declared block length. Only bytes still in the file go on the tape,
; so a truncated block cannot gain a synthetic checksum.
clipBlock
        push de
        call fileRest
        pop de
        jr c,clipPast
        ret nz                  ;at least 64K before the file's end
        sbc hl,de
        ret nc
        add hl,de
        ex de,hl
        ret
clipPast
        ld de,0
        ret

; fileRest: HL the low word of fileLen-pos, NZ if the high word is nonzero, CF if pos is past EOF.
fileRest
        push bc
        ld hl,(fileLen)
        ld bc,(pos)
        or a
        sbc hl,bc
        ex de,hl
        ld hl,(fileLen+2)
        ld bc,(pos+2)
        sbc hl,bc
        ex de,hl
        pop bc
        ret c
        ld a,d
        or e
        ret

; get: Get A (HL its value). An error: the plugin's end, QC's text for it.
get
        call plugin.Get
        ret nc
        pop hl
failed
        call restoreSortBanks
        ld a,plugin.ReasonError
        jp plugin.Exit
broken
        call restoreSortBanks
        ld a,plugin.ReasonEnd
        jp plugin.Exit
; blockBytes: HL = the file's block's place HL (its offset). Spoils AF, BC.
blockBytes
        ld bc,(blockAt)
        add hl,bc
        ret
; bcAtMost: BC = the least of BC and DE. Spoils AF.
bcAtMost
        ld a,c
        sub e
        ld a,b
        sbc a,d
        ret c
        ld b,d
        ld c,e
        ret
; page: the plugin's page A at #C000. Keeps BC, DE, HL.
page
        push hl
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
paged                           ;(L: the page)
        pop hl
        ret
; tapeIn: the tape's page now (pageNow) at #C000; with A: the tape's page A. Keeps BC, DE, HL.
tapeIn
        ld a,(pageNow)
        push af
        ld a,(romRam)
        or a
        jr nz,tapeRomRam
        pop af
        push hl
        ld hl,tapeBase          ;the tape's pages one after another from i0
        add a,(hl)
        pop hl
        push hl
        ld hl,tailPage
        cp (hl)
        jr z,tapeTailPage
        ld hl,inputTail
        cp (hl)
        pop hl
        jr nz,tapeBufferPage
        xor a
        jp page
tapeTailPage
        pop hl
        ld a,(tailBank)
tapeLoanPage
        push bc
        push hl
        call plugin.PageIn
        pop hl
        pop bc
        ret
tapeBufferPage
        push hl
        ld hl,loanSlot
        bit 7,(hl)
        jr nz,tapeOrdinaryPage
        cp (hl)
        jr c,tapeOrdinaryPage
        jr z,tapeIndexPage
        dec a
tapeOrdinaryPage
        pop hl
        jp page
tapeIndexPage
        pop hl
        ld a,(loanIndex)
        jr tapeLoanPage
tapeRomRam
        pop af
        push bc
        ld b,a
        ld a,(romRam+plugin.RomRamGroup)
        bit 7,a
        jr z,tapeGroup
        ld a,b
        add a,4                 ;BaseConf's four reserved pages come first
        jr tapePicked
tapeGroup
        ld c,a
        ld a,b
        add a,2                 ;past the input and the loader
        cp c
        jr c,tapePicked
        add a,4                 ;skip the four ROM copies
tapePicked
        pop bc
        jr page

; statusShown: line 23 cleared in QC's message colours, the prefix at HL, then the file's long name or its 8.3 one.
; A long name cuts at nameMost with "∼". The standalone loader adds a dot per page (pageOver).
statusShown
        call lineCleared
        ld ix,(blockAt)
        call FileName
        ld a,b
        cp nameMost+1
        jr c,nameFits
        ld hl,NameText+nameMost
        ld (hl),plugin.CharNameCut
        ld b,nameMost+1
nameFits
        ld hl,NameText
; nameAt: B characters at HL past the prefix, the dots' place past them (dotAt).
nameAt
        ld a,b
        add a,textPreparingSize
        ld e,a
        add a,a
        add a,a
        add a,e
        ld (dotAt),a            ;(5 pixels a character)
        ld de,23*256+textPreparingSize*5
        ld a,plugin.FnPrint
        jp plugin.Call
; lineCleared: line 23 cleared in QC's message colours, the prefix at HL on it.
lineCleared
        push hl
        ld hl,#50E0             ;line 23's pixels: its 8 rows of 32 bytes, #100 apart
lineClear
        ld (hl),0
        inc l
        jr nz,lineClear
        ld l,#E0
        inc h
        bit 3,h
        jr z,lineClear          ;(#5800: past them)
        ld h,#5A                ;its attributes, #5AE0
lineColoured
        ld (hl),lineColour
        inc l
        jr nz,lineColoured
        pop hl
        ld b,textPreparingSize
        ld de,23*256
        ld a,plugin.FnPrint
        jp plugin.Call
; programNamed (the first block of data the pages take, before their first dot): a program's header (19 bytes,
; flag 0, type 0), the one LOAD "" takes, its name on line 23 in place of the file's (Enter on a program in an open
; tape, Symbol Shift+R on a tape that starts with one); else the file's name stays. Spoils AF, BC, DE, HL, IX.
programNamed
namedOnce equ $+1
        ld a,0
        or a
        ret nz
        inc a
        ld (namedOnce),a
        ld hl,(dataSize+2)
        ld a,h
        or l
        ret nz
        ld hl,(dataSize)
        ld de,headerLength
        sbc hl,de               ;(CF 0: OR's)
        ret nz
        ld a,(step)
        add a,low hdr
        ld l,a
        ld h,high hdr           ;the data's first bytes: the flag, the type, the name
        ld a,(hl)
        inc hl
        or (hl)
        ret nz
        inc hl
        push hl                 ;the name
        ld de,9
        add hl,de
        ld b,10                 ;its characters, the spaces at its end dropped
programEnd
        ld a,(hl)
        cp " "
        jr nz,programName
        dec hl
        djnz programEnd
        pop hl
        ret                     ;a name of spaces: the file's stays
programName
        push bc
        ld hl,textPreparing
        call lineCleared
        pop bc
        pop hl
        jr nameAt
headerLength    equ 19          ;a header's block: the flag, 17 bytes, the sum
        include "../common/file-name.asm"
; fileBegins: Z if the file's first B bytes are DE's (the window's: page 0 at #C000, as QC gave it). Spoils AF, B,
; DE, HL.
fileBegins
        xor a
        call page
        ld hl,#C000
fileByte
        ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        djnz fileByte
        ret
tzxText
        db "ZXTape!"
        db #1A

scorpionPagePort equ #1FFD
scorpionUpper    equ #10
loanLastBank    equ 15
loanIndexBank   equ 13
loanLastBuffer  equ 14
loanTapeEnd     equ #F000       ;the archive write limit when its backup shares this bank
loanIndexBackup equ loanTapeEnd+plugin.TapeArchiveCopyBytes
loanIndexExtraSize equ #100
loanIndexMainSize equ plugin.TapeIndexCopyBytes-loanIndexExtraSize
        assert loanIndexBackup+loanIndexMainSize == #10000
; The rest of the driver slot lies after the sorter and ProfROM calls.
loanDriverFrom  equ tapestub.Window+plugin.TapeArchiveCopyBytes
loanDriverBytes equ #D400-loanDriverFrom
loanSectors     equ high plugin.TapeLoanAt-high tapestub.Window

; The 256K #1FFD map needs a complete second eight for the gate heads,
; even when the tape data fits in the ordinary pages.
tapeSortBanks
        ld hl,(gate)
        ld a,h
        dec a
        ret nz
        ld a,(gate+2)
        inc a
        ret nz
        ld a,l
        sub 5
        cp 2
        ret nc
        ld a,plugin.ValTapeTail
        call plugin.Get
        ret c
        ld a,b
        cp high scorpionPagePort
        ret nz
        ld a,c
        cp loanLastBank
        ret nz
        push hl
        ld h,high tapestub.Lent
        ld a,(hl)
        cp loanIndexBank
        pop hl
        ret nz
        ld a,l
        ld (loanIndex),a
        inc a
        ld (loanArchive),a
        ld a,(gate)
        ld b,a
        ld l,a
        ld h,high tapestub.Lent
        ld a,(hl)
        cp loanLastBuffer
        ret nz
        ld hl,tapestub.Lent+1
        ld a,loanLastBuffer
        sub b
        dec b
checkTapeBanks
        cp (hl)
        ret nz
        inc a
        inc l
        djnz checkTapeBanks
        ld a,(loanArchive)
        ld l,a
        ld h,high tapestub.Lent
        ld a,(hl)
        ld (loanSaved),a
        ld (hl),loanLastBank
        ld a,(gate)
        ld (loanSlot),a
        inc a
        ld (gate),a
        ld a,1
        ld (gate+2),a
        ld a,(tapestub.Lent+1)
        and 7
        ld (gate+3),a
        ld a,high scorpionPagePort
        ld (gate+6),a
        ld a,scorpionUpper
        ld (gate+8),a
        ld hl,(low scorpionPagePort)*256+#01
        ld (gate+11),hl
        ld hl,#3E00+high scorpionPagePort
        ld (gate+13),hl
        ld a,(loanArchive)
        call plugin.PageIn
        ld hl,tapestub.Window
        ld de,loanTapeEnd
        ld bc,plugin.TapeArchiveCopyBytes
        ldir
        ld de,loanDriverBackup
        ld bc,loanDriverBytes
        ldir
        ld a,(loanIndex)
        call plugin.PageIn
        ld hl,plugin.TapeIndexCopyAt
        ld de,copyBuf
        ld bc,loanIndexMainSize
        ldir
        ld de,loanIndexExtra
        ld bc,loanIndexExtraSize
        ldir
        ld a,(loanArchive)
        call plugin.PageIn
        ld hl,copyBuf
        ld de,loanIndexBackup
        ld bc,loanIndexMainSize
        ldir
        ld hl,#10000-loanTapeEnd+4
        ld (tailRoom),hl
        ret

restoreSortBanks
        ld a,(loanSlot)
        inc a
        ret z
        ld a,(loanArchive)
        call plugin.PageIn
        ld hl,loanIndexBackup
        ld de,copyBuf
        ld bc,loanIndexMainSize
        ldir
        ld hl,loanTapeEnd
        ld de,tapestub.Window
        ld bc,plugin.TapeArchiveCopyBytes
        ldir
        ld hl,loanDriverBackup
        ld bc,loanDriverBytes
        ldir
        ld hl,loanTapeEnd
        ld (hl),0
        ld de,loanTapeEnd+1
        ld bc,#10000-loanTapeEnd-1
        ldir
        ld a,(loanIndex)
        call plugin.PageIn
        ld hl,copyBuf
        ld de,plugin.TapeIndexCopyAt
        ld bc,loanIndexMainSize
        ldir
        ld hl,loanIndexExtra
        ld bc,loanIndexExtraSize
        ldir
        ld a,(loanArchive)
        ld l,a
        ld h,high tapestub.Lent
        ld a,(loanSaved)
        ld (hl),a
        ret

; pagesGate: the tape's pages by ValGate: K of them from i0 (tapeBase), the file read 16K a time into page 0 (the
; window: its first 16K there already); K 0: page 0 alone, the file read 1K a time into the plugin's memory. The
; tape's first byte (tapeFirst): kinds 0 and 1 past the stub's logic (tapestub.TapeFrom: the logic in that page),
; kind #FF tapestub.TapeData; in the other pages (tapeData) kind 1 past the head (tapestub.HeadEnd), else
; tapestub.TapeData. Kind 1 with i0 1 and K under 8 (Scorpion and KAY 256 with page 8 not the buffer's: page 0 is
; a standard bank, the eight's from 1) and the file past K pages (its length and 3K, K*16K at least): the tape from
; page 0 on (tapeBase 0, K+1 of them, the first from tapestub.TapeData, the logic's page 1 from TapeFrom), the file
; read 1K a time; that bank not cleared at the start (launchPages). Spoils AF, BC, HL.
pagesGate
        ld a,(romRam)
        or a
        jr z,pagesLegacy
        ld (pagesAll),a
        ld hl,tapestub.Window
        ld (tapeFirst),hl
        ld (tapeData),hl
        xor a
        ld (inputPage),a
        inc a
        ld (tapeBase),a         ;never the long tape's page 1 (pageOver): each page's tape from tapeData
        ret
pagesLegacy
        ld hl,tapestub.TapeData
        ld (tapeData),hl
        ld a,(gate+2)
        inc a
        jr z,gateFirst          ;(kind #FF)
        dec a
        jr z,gateFrom           ;(kind 0)
        ld hl,tapestub.HeadEnd
        ld (tapeData),hl
gateFrom
        ld hl,tapestub.TapeFrom
gateFirst
        ld (tapeFirst),hl
        ld hl,(gate)            ;L: K, H: i0
        ld a,l
        or a
        jp z,gateNone
        ld (pagesAll),a
        ld a,h
        ld (tapeBase),a
        ld (logicPage),a
        xor a
        ld (inputPage),a
        dec h
        ret nz                  ;(i0 not 1)
        ld a,(gate+2)
        or a
        jr z,singlePortTail
        dec a
        ret nz                  ;(not kind 1)
        ld a,l
        cp 8
        jp nc,largeGateTail     ;the initial eight is available; consider the input bank for a long tape
        ld hl,(fileLen+1)
        ld bc,3*1024/256
        add hl,bc
        add hl,hl
        add hl,hl
        cp h
        jr c,gateTryTail
        ret nz                   ;K banks have enough space
gateTryTail
        ld a,plugin.ValPages
        call get
        ld a,l
        ld (tailPage),a         ;the reserved endpoint follows the available tape pages
        ld a,plugin.ValTapeTail
        call plugin.Get
        jr c,gateNoTail
        ld a,h
        cp high plugin.TapeLoanAt
        jr nz,gateNoTail
        ld a,(loanSlot)
        inc a
        ld a,l
        jr z,legacyTailBank
        inc a
        ld hl,tailPage
        inc (hl)
legacyTailBank
        ld (tailBank),a
        ld hl,pagesAll
        inc (hl)
        ld a,(hl)
        cp 8
        ret nc                  ;seven tape banks and the reserved tail
        jr gateLong
gateNoTail
        ld a,#FF
        ld (tailPage),a
gateLong
        ld hl,pagesAll
        inc (hl)
        xor a
        ld (tapeBase),a
        ld a,(tailPage)
        inc a
        ld a,noInput
        jr z,gateInput
        ld a,loanInput
gateInput
        ld (inputPage),a
        ld hl,tapestub.TapeData
        ld (tapeFirst),hl
        ld hl,4+tapestub.TapeFrom-tapestub.HeadEnd
        ld (roomExtra),hl
        ld hl,launchPages+1     ;the standard bank the plugin's page 0 is: 3, or 6
        ld a,3
        call pageIsBank
        jr z,gateKeepBank
        inc hl
        inc hl
        ld a,6
        call pageIsBank
        ret nz
gateKeepBank
        ld (hl),#17             ;keep the tape in it at startup (bank 7 is cleared twice)
        ret

; A long tape on a single-port gate can take the input bank if it is in extended RAM.
; It can also use the invalidated sort index below the live code at its end.
singlePortTail
        ld a,l
        cp 5
        ret c
        cp 7
        ret z                   ;the eighth bank is already available without the sorter
        ld h,l
        ld l,0
        dup 2
        srl h
        rr l
        edup
        ld de,-((tapestub.TapeFrom-tapestub.Window+2+255)/256)
        add hl,de               ;the available bytes in 256-byte blocks, rounded down
        ex de,hl
        ld hl,(fileLen+1)
        or a
        sbc hl,de
        ret c
        jr nz,singlePortLong
        ld a,(fileLen)
        cp #FF                  ;two bytes for the end marker; the tape starts on a block boundary
        ret c
singlePortLong
        ld a,(gate)
        cp 8
        jr c,gateIndexTail
        call useInputTail
        ld de,pageBytes/256
        sbc hl,de               ;the port comparison left carry clear
        ret c
gateIndexTail
        ld a,plugin.ValTapeTail
        call plugin.Get
        ret c
        ld a,c
        or a
        ret z                   ;the archive and index are not separate
        ld a,h
        cp high plugin.TapeLoanAt
        ret nz
        ld a,l
        ld (tailBank),a
        ld hl,pagesAll
        inc (hl)
        ld a,(hl)
        ld (tailPage),a         ;i0 is 1, so K is the logical number of the new last page
        ret

; A gate with heads reserves their size in every bank past its first. Compare the 24-bit
; file length with the capacity before reusing page 0 or the index.
largeGateTail
        ld b,a
        dec b
        ld hl,tapestub.TapeFrom-tapestub.Window+2
        ld de,tapestub.HeadSize
largeGateHeads
        add hl,de
        djnz largeGateHeads
        ex de,hl
        ld a,(gate)
        rrca
        rrca
        ld c,a
        and #3F
        ld b,a                  ;the total capacity's upper byte before the headers
        ld a,c
        and #C0
        ld h,a
        ld l,0
        sbc hl,de
        ld a,b
        sbc a,0
        ld b,a                  ;B:HL = capacity excluding the headers and end marker
        ex de,hl
        ld hl,(fileLen)
        or a
        sbc hl,de
        ld a,(fileLen+2)
        sbc a,b
        ret c
        ld c,a
        or h
        or l
        ret z
        call useInputTail
        ld a,c
        or a
        jr nz,gateIndexTail
        ld de,pageBytes-tapestub.HeadSize
        sbc hl,de
        ret c
        ret z
        jr gateIndexTail

useInputTail
        ld a,(pagesAll)
        inc a
        ld (inputTail),a
        ld (pagesAll),a
        ret

; pageIsBank: Z if the plugin's page 0 is standard bank A: a byte changed in the one is seen in the other. Page 0 in
; after it. Keeps HL. Spoils AF, BC, DE.
pageIsBank
        push hl
        push af
        call plugin.BankIn
        ld a,(tapestub.Window)
        ld e,a                  ;the bank's byte
        push de
        xor a
        call plugin.PageIn
        pop de
        ld hl,tapestub.Window
        inc (hl)
        pop af
        push de
        call plugin.BankIn
        pop de
        ld a,(tapestub.Window)
        sub e
        push af                 ;NZ: the same bank
        xor a
        call plugin.PageIn
        ld hl,tapestub.Window
        dec (hl)
        pop af
        pop hl
        cp 1                    ;the byte one more
        ret
gateNone
        inc a
        ld (pagesAll),a
        xor a
        ld (tapeBase),a
        ld a,noInput
        ld (inputPage),a
        ret
romRamError
        cp plugin.ErrNoMemory
        jr nz,failedRoom
        ld a,plugin.ValPages
        call get
        ld a,l
        cp 4                    ;the plugin's page set in QC's 128K mode
        ld hl,text128
        jr c,failedText
        ld hl,textMemory        ;a larger set can still lack an aligned group
        jr failedText
failedRoom
        ld hl,textMachine
failedText                      ;HL: the text
        ld a,plugin.ValError
        call plugin.Put
        jp failed
roomOut                         ;no room for the block: with one page for the tape "Too long.", back to QC (the game's
        ld a,(pagesAll)         ;later loads would find nothing); with more, the blocks that fit (a multiload's)
        dec a
        jr z,tooLong
        ld a,(loanSlot)
        inc a
        jp z,loaded
tooLong
        ld hl,textLong
        jr failedText
; inputSet: the input's size and place by inputPage: noInput 1K in copyBuf; page 0, the file's first 16K there
; already (the window as QC gave it). Spoils AF.
inputSet
        ld a,(inputPage)
        cp loanInput
        jr c,inputPaged
        ld a,CopySize/256
        ld (inSize),a
        ld a,high copyBuf
        ld (inHigh),a
        ret
inputPaged
        or a
        ret nz
        ld a,pageBytes/256
        ld (inHave),a
        ret

; The reader caches blocks from inStart at inHigh: up to 16K in an ordinary buffer page, up to 12K in the loan,
; or 1K at copyBuf. The input after the file's end is zero.
; take: HL = the next BC bytes or fewer (BC as many, 1 at least; BC CopySize at most), pos past them: in copyBuf
; (the input page's, past the file's end), or in the plugin's memory read (noInput). Spoils AF, DE.
take
        call fileRest
        jr c,takeZeros
        or h
        or l
        jr nz,takeData
takeZeros
        ld hl,copyBuf           ;past the file's end: zeros
        push bc
        push hl
zeroNext
        ld (hl),0
        inc hl
        dec bc
        ld a,b
        or c
        jr nz,zeroNext
        pop hl
        pop bc
        jp posAdd
takeData
        ld hl,(pos+1)
        ld de,(inStart)
        or a
        sbc hl,de               ;the block's offset in the input
        ld a,h
        or a
        jp nz,takeRead
        ld a,l
        ld hl,inHave
        cp (hl)
        jp nc,takeRead
        ld d,a                  ;D the offset
        ld a,(inputPage)
        cp loanInput
        jr nz,takeAvailable
        ld a,(inHigh)
        cp high tapestub.Window
        jr c,takeAvailable
        call currentTail
        jr nz,takeAvailable
        ld a,(inHigh)
        add a,d
        ld e,a
        ld a,(tapeAt+1)
        add a,2                 ;leave room for the scanner's lookahead
        cp e
        jr c,takeAvailable
        jr z,takeAvailable
        jp takeRead
takeAvailable
        ld a,(hl)
        sub d
        ld h,a
        ld l,0                  ;HL the input's bytes from the block on
        ld a,(pos)
        ld e,a                  ;E the byte's place in the block
        push de
        ld d,0
        or a
        sbc hl,de
        ex de,hl
        call bcAtMost           ;BC at most the input's bytes from pos on
        call fileRest
        ex de,hl
        call z,bcAtMost         ;(under 64K left: BC at most them)
        pop de
        ld a,(inHigh)
        add a,d
        ld h,a
        ld l,e                  ;HL the bytes in the input
        ld a,(inHigh)
        cp high tapestub.Window
        jr c,posAdd
        ld a,(inputPage)
        cp loanInput
        jr z,takeLoan
        call page
        jr takeCopy
takeLoan
        ld a,(tailBank)
        push hl
        push bc
        call plugin.PageIn
        pop bc
        pop hl
takeCopy
        push bc
        ld de,copyBuf
        push de
        ldir
        pop hl
        pop bc
; posAdd: pos plus BC. Keeps BC, HL. Spoils AF, DE.
posAdd
        push hl
        ld hl,(pos)
        add hl,bc
        ld (pos),hl
        ld hl,(pos+2)
        ld de,0
        adc hl,de
        ld (pos+2),hl
        pop hl
        ret
takeRead
        push bc
        ld a,(inputPage)
        cp loanInput
        jr nz,takeReadSmall
        call takeReadLoan
        jr nc,takeLoaded
takeReadSmall
        ld hl,(pos+1)
        ld a,(inputPage)
        cp loanInput
        jr nc,takeIntoMemory
        ld d,a
        ld a,l
        and #C0
        ld l,a                  ;start at a 16K boundary for the ordinary input page
        ld bc,pageBytes
        ld a,high tapestub.Window
        jr takeIntoAt
takeIntoMemory
        ld bc,CopySize
        ld d,high copyBuf
        ld a,d
takeIntoAt
        ld (inStart),hl
takeInto
        ld (inHigh),a
        ld a,plugin.FnRead
        call plugin.Call
        jp c,failed
        ld a,(inSize)
        ld (inHave),a
takeLoaded
        pop bc
        jp take

; Read forward into the loan. Once it also holds tape data, start above the writer and its lookahead.
; A partial final block or an unsupported source uses the small read.
takeReadLoan
        call currentTail
        ld e,0
        jr nz,loanOffset
        ld a,(tapeAt+1)
        sub high tapestub.Window-2
        cp loanSectors
        ccf
        ret c
        ld e,a
loanOffset
        ld a,loanSectors
        sub e
        ld c,a
        ld b,0
        push de
        ld hl,(fileLen+1)
        ld de,(pos+1)
        or a
        sbc hl,de
        ld a,h
        or l
        scf
        jr z,loanShort
        ex de,hl
        call bcAtMost
        pop de
        ld (inStart),hl
        ld a,e
        add a,high tapestub.Window
        ld (inHigh),a
        ld a,c
        ld (inHave),a
        ld a,(loanSlot)
        inc a
        jr z,loanDestination
        set plugin.TapeArchiveBit,e
loanDestination
        ld d,plugin.ReadTapeBank
        ld a,plugin.FnReadRam
        call plugin.Call
        ret nc
        cp plugin.ErrParameter
        jp nz,failed
        ld a,noInput
        ld (inputPage),a        ;the reader does not support a loan for this source
        scf
        ret
loanShort
        pop de
        ret

; fetch: BC bytes from the file to DE (BC CopySize at most). Spoils AF, BC, DE, HL.
fetch
        ld a,b
        or c
        ret z
        push de
        push bc
        call take
        ex (sp),hl              ;HL the bytes wanted, the bytes' place kept
        or a
        sbc hl,bc
        pop de
        ex (sp),hl              ;HL the place to, the bytes left kept
        ex de,hl
        ldir
        pop bc
        jr fetch

; block: the block at pos: NZ a block of data (dataSize its length: the flag, the bytes, the sum), Z another one (a
; TZX's tone, pause, text...); pos at its data, nextPos past it. CF: the tape's end (the file's, a length past 4G).
; A TZX's block by its ID: its length's place and size (tzxBlocks), a multiplier for the blocks of pulses and calls
; (2 bytes each) and of the hardware's entries (3 bytes each). Spoils AF, BC, DE, HL.
block
        call fileRest
        ret c
        or h
        or l
        scf
        ret z                   ;the file's end
        ld hl,pos
        ld de,blockPos
        ld bc,4
        ldir
        ld de,hdr
        ld bc,hdrSize
        call fetch
        ld hl,hdr
        ld bc,1*256+tapLength   ;a TAP's block: its length first (C), B the multiplier 1, D data
        ld d,b
tzxKind equ $+1
        ld a,0
        or a
        jr z,blockKnown
        ld a,(hl)               ;a TZX's: its ID
        inc hl
        push hl
        ld hl,tzxBlocks
        ld e,-1
tzxFind
        inc e
        ld c,(hl)
        inc hl
        cp c
        jr z,tzxFound
        inc c
        dec c
        jr z,tzxFound           ;none of them: the default
        inc hl
        jr tzxFind
tzxFound
        ld c,(hl)
        pop hl
        ld a,e
        ld b,1
        cp tzxData
        jr c,blockKnown
        ld d,0
        cp tzxData+3
        jr nc,blockKnown
        inc b
        cp tzxData+2
        jr c,blockKnown
        inc b
blockKnown                      ;HL: the block past its ID; C: its length's place and size; B: the multiplier; D: data
        push de
        push bc
        ld de,0
        ld (dataSize),de
        ld (dataSize+2),de
        ld a,c
        and %11111
        add a,l
        ld l,a                  ;its length
        ld a,c
        rlca
        rlca
        rlca
        and %111
        jr z,lengthRead         ;none: a block of its size
        ld c,a
        ld b,d
        ld de,dataSize
        ldir
lengthRead                      ;HL: past the length: the data's first bytes
        ld a,l
        sub low hdr
        ld (step),a
        ld hl,blockPos
        ld de,step
        call add32              ;the data's place
        ld hl,blockPos
        ld de,pos
        ld bc,4
        ldir
        pop bc
blockPassed
        push bc
        ld hl,blockPos
        ld de,dataSize
        call add32
        pop bc
        jr c,blockWrapped
        djnz blockPassed
        pop af                  ;A: data
        or a
        ret
blockWrapped
        pop de
        scf
        ret
        assert high hdr == high (hdr+hdrSize)
tapLength       equ 2*32        ;2 bytes at the block's start
; posNext: pos past the block (block's nextPos). Keeps the flags but P/V. Spoils BC, DE, HL.
posNext
        ld hl,blockPos
        ld de,pos
        ld bc,4
        ldir
        ret
; add32: the 4 bytes at HL plus those at DE. Out: CF past 4G, B 0. Spoils AF, B, DE, HL.
add32
        ld b,4
        or a
add32Byte
        ld a,(de)
        adc a,(hl)
        ld (hl),a
        inc de
        inc hl
        djnz add32Byte
        ret
; tzxBlocks: a TZX block's ID and its length's place after the ID (bits 0-4) and its size (5-7): its data, or the next
; block, at the place + the size + the length; the blocks of data first, then those of pulses and calls (2 bytes each),
; of hardware's entries (3 bytes each), the others, the default last (ID 0: TZX 1.10's, a length of 4 bytes first).
tzxBlocks
        db #14, 7+3*32          ;pure data
        db #10, 2+2*32          ;standard speed data
        db #11, 15+3*32         ;turbo speed data
        db #26, 0+2*32          ;call sequence
        db #13, 0+1*32          ;pulses
        db #33, 0+1*32          ;hardware type
        db #23, 2               ;jump
        db #27, 0               ;return
        db #35, 16+4*32         ;custom info
        db #34, 8               ;emulation info
        db #30, 0+1*32          ;text
        db #40, 1+3*32          ;snapshot
        db #21, 0+1*32          ;group start
        db #32, 0+2*32          ;archive info
        db #28, 0+2*32          ;select
        db #15, 5+3*32          ;direct recording
        db #12, 4               ;pure tone
        db #20, 2               ;pause
        db #24, 2               ;loop start
        db #25, 0               ;loop end
        db #5A, 9               ;glue
        db #22, 0               ;group end
        db #31, 1+1*32          ;message
        db 0, 0+4*32
tzxData         equ 3           ;its first entries: the blocks of data

; roomFor: CF if the pages left have no room for a block of DE bytes with its length and the end's length after it
; (DE + 4 bytes from the place on; each page past this one from tapeData on; in page 0 of a long tape (pagesLegacy)
; the logic's page past it from TapeFrom: its bytes below more). Keeps DE. Spoils AF, BC, HL.
roomFor
roomExtra equ $+1
        ld hl,4
        call currentTail
        jr nz,roomSum
        ld hl,(tailRoom)
        inc hl
        inc hl
        inc hl
        inc hl
roomSum
        add hl,de
        ld a,0
        adc a,a
        ld bc,(tapeAt)
        add hl,bc
        adc a,-1                ;A:HL the bytes past this page's end (negative: none)
        ret m                   ;(NC)
        ld c,a
        or h
        or l
        ret z                   ;(NC: to this page's last byte)
        ld a,(pageNow)
        ld b,a
        ld a,(pagesAll)
        sub b
        ld b,a                  ;B: this page and those left
roomPage
        dec b
        scf
        ret z                   ;none left: CF
        push de
        ld de,(tapeData)        ;(-(pageBytes-(tapeData-#C000)): #C000+pageBytes = #10000)
        assert tapestub.Window+pageBytes == #10000
        ld a,b
        dec a
        jr nz,roomFullPage
        ld a,(tailPage)
        inc a
        jr z,roomFullPage
        push hl
        ld hl,(tailRoom)
        add hl,de
        ex de,hl
        pop hl
roomFullPage
        add hl,de
        ld a,c
        adc a,-1                ;C:HL less a page's room
        pop de
        ret m                   ;(NC: it fits)
        ld c,a
        or h
        or l
        ret z                   ;(NC)
        jr roomPage
tailRoom dw #10000-plugin.TapeLoanAt+4 ;the live cache and the scanner's four-byte guard
currentTail
        push hl
        ld a,(pageNow)
        ld hl,tapeBase
        add a,(hl)
        ld hl,tailPage
        cp (hl)
        pop hl
        ret
; bytePut: A the tape's next byte in the pages; pageOver: the page's end reached (tapeAt 0): the next page taken and
; cleared, a dot told; its tape from tapeData, the logic's page past page 0 (a long tape's: pagesLegacy) from TapeFrom.
; Keep DE. Spoil AF, BC, HL.
bytePut
        push af
        call tapeIn
        pop af
        ld hl,(tapeAt)
        ld (hl),a
        inc hl
        ld (tapeAt),hl
        ld a,h
        or l
        ret nz
pageOver
        push de
        ld a,(dotAt)
        cp lineChars*5-4
        jr nc,dotsFull          ;the line's end: no more dots
        ld e,a
        add a,5
        ld (dotAt),a
        ld hl,dotText
        ld b,1
        ld d,23
        ld a,plugin.FnPrint
        call plugin.Call
dotsFull
        ld a,(pageNow)
        inc a
        call pageTaken
        ld a,(pageNow)
        ld hl,tapeBase
        add a,(hl)
        dec a
        ld hl,(tapeData)
        jr nz,pageFrom          ;(the plugin's page 1 past page 0: the long tape's)
        ld hl,4
        ld (roomExtra),hl
        ld hl,tapestub.TapeFrom
pageFrom
        ld (tapeAt),hl
        pop de
        ret
; pageTaken: the tape's page A at #C000; the first one's bytes below its tape (tapeFirst) cleared (the logic's place,
; the byte before the first piece that scanPiece reads; the tape past its end never read; the heads put at leave).
; Spoils AF, BC, DE, HL.
pageTaken
        ld (pageNow),a
        ld hl,tapeBase
        add a,(hl)
        ld hl,inputTail
        cp (hl)
        jr nz,tapePageReady
        ld a,noInput            ;page 0 now holds tape data, so refill the small buffer instead
        ld (inputPage),a
        xor a
        ld (inHave),a
        call inputSet
tapePageReady
        ld a,(pageNow)
        or a
        jp nz,tapeIn
        call tapeIn
        ld hl,(tapeFirst)       ;the first: below its tape (kind 0: the logic's place) cleared
        ld bc,-(tapestub.Window+1)
        add hl,bc
        ret nc                  ;(from TapeData: none)
        ld b,h
        ld c,l
        ld hl,tapestub.Window
        ld de,tapestub.Window+1
        ld (hl),l               ;(0)
        ldir
        ret
; scanPiece scans BC bytes just put at HL. A call to a ROM loader marks the block for operand rewriting at LOAD.
; LD BC,#7FFD, OUT (#FD),A or BASIC's SAVE !" selects 128K, except for the first 48K lock whose bit 5 is masked here.
; The guards allow one byte before the piece and four after it. Keeps BC, DE, HL.
scanPiece
        ld a,b
        or c
        ret z
        push hl
        push de
        push bc
        dec bc
        inc b
        ld a,c
        inc a
        ld c,b                  ;C the rounds of DJNZ
        ld b,a                  ;B the first one's bytes (0: 256)
scanByte
        ld a,(hl)
        cp #C0
        jr nc,scanOpcode        ;the common data byte falls through
scanOn
        inc hl
        djnz scanByte
        dec c
        jr nz,scanByte
        pop bc
        pop de
        pop hl
        ret
scanSave
        inc hl
        ld a,(hl)
        inc hl
        sub "!"
        jr nz,scanSaveDone
        ld a,(hl)
        cp #22
scanSaveDone
        dec hl
        dec hl
        jr nz,scanOn
        jr scanSeen             ;SAVE !": BASIC 128's disk
scanOpcode
        cp #CD
        jr z,scanCalled
        cp #C3
        jr z,scanCalled
        cp saveToken
        jr z,scanSave
        cp #FD
        jr nz,scanOn
        dec hl
        ld a,(hl)
        inc hl
        cp #D3
        jr z,scanSeen           ;OUT (#FD),A
        dec a
        jr nz,scanOn            ;(not LD BC)
        inc hl
        ld a,(hl)
        dec hl
        cp #7F
        jr nz,scanOn
        call scanLogicBank      ;the old gate owns page 1 throughout playback
        ld a,(want128)          ;LD BC,#7FFD the tape's first sign, LD A,n (bit 5) and OUT (C),A after it: a 48K
        or a                    ;program's switch to the 48K mode, its bit 5 off and no sign from here on, the mode 1
        jr nz,scanSeen          ;on any machine (a sign before it: a 128K program's own lock, kept)
        push hl
        inc hl
        inc hl
        ld a,(hl)
        inc hl
        cp #3E                  ;LD A,n
        jr nz,scanPlain
        bit 5,(hl)
        jr z,scanPlain
        inc hl
        ld a,(hl)
        dec hl
        cp #ED                  ;OUT (C),A's first byte
        jr nz,scanPlain
        ld a,(romRam)
        or a
        jr nz,scanPlain         ;the original #7FFD lock also works with the ROM copies
        res 5,(hl)
        inc hl
        ld (logicPart+tapestub.lockAt-tapestub.LogicStart),hl
        ld a,(tapeBase)
        ld h,a
        ld a,(pageNow)
        add a,h
        ld (logicPart+tapestub.lockPage-tapestub.LogicStart),a
        ld a,#3A
        ld (scanSeen),a
scanPlain
        pop hl
        or h                    ;(not 0)
scanSeen
        ld (want128),a          ;(not 0)
        jr scanOn
scanLogicBank
        push hl
        inc hl
        inc hl
        ld a,(hl)
        cp #3E
        jr nz,logicBankDone
        inc hl
        ld a,(hl)
        and 7
        cp tapestub.LogicBank
        jr nz,logicBankDone
        inc hl
        ld a,(hl)
        cp #ED                  ;OUT (C),A prefix, within scanPiece's guard
        jr nz,logicBankDone
        ld (baseLogicSeen),a
logicBankDone
        pop hl
        ret

scanCalled
        ld a,(romRam)
        or a
        jp nz,scanOn            ;the copy catches the loader's entry points
        push hl
        push bc
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ;DE the address called, HL its high byte's place
        ld bc,tapestub.PatchWaysImage
        call tapestub.MatchImage
        jr nc,scanDone
        ld a,d
        cp #05
        jr nz,fixBlock
        ld a,e
        and #FE
        cp #62
        jr nz,fixBlock
        ld (baseDirectSeen),a
fixBlock
        ld a,(blocksCount)
fixLast equ $+1
        cp 0
        jr z,scanDone
        ld (fixLast),a
fixNext equ $+1
        ld hl,fixNumbers
        ; Positions for the blocks that contain an operand rewrite, in tape order.
        ld (hl),a
        inc hl
        ld (fixNext),hl
        ld a,l
        cp low (fixNumbers+tapestub.FixCount)
        call z,fixOverflow
scanDone
        pop bc
        pop hl
        jp scanOn

fixOverflow
        ld a,#18                ;JR selects the slow path instead of consulting the list
        ld (logicPart+tapestub.fixSelect-tapestub.LogicStart),a
        ld (fixNumbers),a       ;the loader must consult fixSelect even if the list was empty
        ; Further matches can overwrite the last entry after falling back.
        ld hl,fixNumbers+tapestub.FixCount-1
        ld (fixNext),hl
        ret
rom0From1       equ #0028       ;ROM 0's spans summed (basic128): RST 28 and SWAP's image (the hook's), the start's way
rom0Bytes1      equ #0137-rom0From1 ;to its LDIR (KAY's other at #0137..#0139), then BASIC 128's start to its last call
rom0From2       equ #013A       ;of ROM 1 (#0240's RST 28, tapestub.MenuCheck's, not its word: one of GMX's ProfROM 6.44
rom0Bytes2      equ #017D-rom0From2 ;banks calls #3C10; ProfROM's RST 8 at #0268 past it) but #017D..#017F (Sinclair's
rom0From4       equ #0180       ;LD HL,#FFFF of P_RAMT; GMX's XOR A: RST 8: DB #98, its ProfROM's service), #2584 (its
rom0Bytes4      equ #0241-rom0From4 ;editor's screen, tapestub.MenuSkip's). The same in Sinclair 128's, the Pentagon's,
rom0From3       equ #2584       ;the Profi's, ATM's, the ZX-Evolution's, GMX's (its Sinclair bank and ProfROM 6.44's),
rom0Bytes3      equ #259F-rom0From3 ;the Scorpion's (2.95, 4.02), ProfROM's, KAY's (xBIOS); not in the Sprinter's, nor
rom0Sum         equ #44F2       ;the +2A's
; basic128: Z if ROM 0 is BASIC 128 as the start counts on it: four spans of it summed (sumMore): the start's copy of
; #5B00 (tapestub.ROM0Image), BASIC 128's start to tapestub.MenuCheck's call, #2584. The interrupts off: Sinclair 128's
; ROM 0 has its IM 1 through #5B00. Spoils AF, BC, DE, HL.
basic128
        xor a                   ;the standard page 0 (the extended ports at their base), ROM 0 in
        call plugin.BankIn
        xor a
        ld bc,#7FFD
        out (c),a
        call sum128
        ld a,basicPage
        ld bc,#7FFD
        out (c),a
        jr check128Sum
check128
        call sum128
check128Sum
        ex de,hl
        ld bc,rom0Sum
        or a
        sbc hl,bc
        ret
sum128
        ld de,0
        ld hl,rom0From1
        ld bc,rom0Bytes1
        call sumMore
        ld hl,rom0From2
        ld bc,rom0Bytes2
        call sumMore
        ld hl,rom0From4
        ld bc,rom0Bytes4
        call sumMore
        ld hl,rom0From3
        ld bc,rom0Bytes3
        jp sumMore
; sumMore: DE on with the fast sum of BC bytes (not 0) from HL: each byte added to E, then D and E exchanged (QC's
; own sum). Spoils AF, BC, HL.
sumMore
        dec bc
        inc c
        inc b
        ld a,b                  ;B: the first round's bytes (BC's low byte, 0: 256), C: the rounds
        ld b,c
        ld c,a
sumByte
        ld a,e
        add a,(hl)
        ld e,d
        ld d,a
        inc hl
        djnz sumByte
        dec c
        jr nz,sumByte
        ret

baseGateCheck
        ld a,(baseDirectSeen)
        or a
        ret z
        ld a,(baseLogicSeen)
        or a
        ret nz
        ld a,(gate+2)
        inc a
        ret nz
        ld a,plugin.ValMachine
        call get
        ld a,l
        cp 2                    ;ZX Evolution with the old gate, no ROM copies
        ret nz
        ld (basePaging),a
        call basePort
        ld (tapestub.BaseGateImage+tapestub.BaseGatePort-tapestub.Gate),a
        ret

; basePort: A the low byte of the port BaseConf's firmware reads its configuration back from: #BD on the newer
; firmware (its #EFF7, register #0B, there; #FF on the older ones, a port of breakpoints), else #BE. Spoils BC.
basePort
        ld bc,#0BBD
        in a,(c)
        inc a
        ld a,c
        ret nz
        inc a
        ret

; leave: QC's last call made, the interrupts off. The mode: 1 (0) but with the tape's sign on kind 0 or 1: 3 (2) with
; BASIC 128 in ROM 0, else kind 0's 2 (1). The logic into its page (kinds 0 and 1: the tape's first, PageIn; kind #FF
; the standard page 1) with the tape's place, its pages' first byte and its blocks, the mode, the mark's use (kind
; 0's 2 and 3), the way out (kind 1: OutAny), the mover's way back to it; R into its ImageR, the mover into the
; printer buffer, T (the printer buffer as QC left it, the mover in it) into the logic's ImageT; kind 1's heads; the
; start into its place with the mode's gate and ValGate's code in it, the piece and 2's PrOut2, the pages to clear,
; the mode's way; run with the standard page 0 in, the extended ports at their base (BankIn's).
leave
        ld a,(loanSlot)
        inc a
        jr z,legacyLeave
        dec a
        ld e,a
        ld l,a
        ld h,high tapestub.Lent
        ld a,(hl)
        inc l
        ld (hl),a
        ld a,(loanIndex)
        ld l,a
        ld a,(hl)
        ld l,e
        ld (hl),a
legacyLeave
        ld a,(inputTail)
        inc a
        jr z,indexLeave
        dec a
        ld l,a
        ld h,high tapestub.Lent
        ld a,(tapestub.Lent)
        ld (hl),a               ;move page 0's banking code to its tape slot
indexLeave
        ld a,(tailPage)
        inc a
        jr z,leaveReady
        dec a
        ld e,a
        ld a,(tailBank)
        ld l,a
        ld h,high tapestub.Lent
        ld a,(hl)
        ld l,e
        ld (hl),a               ;after the last QC call, the runner can reuse its screen's page slot
leaveReady
        call baseGateCheck
        ld a,(want128)
        or a
        jr z,modeKnown          ;1
        ld a,(gate+2)
        inc a
        jr z,modeKnown          ;1: no gate to the tape's pages (kind #FF)
        call basic128
        ld a,2                  ;3: BASIC 128 there
        jr z,modeKnown
        ld a,(gate+2)
        xor 1                   ;kind 0: 2 (1); kind 1: 1 (0)
modeKnown
        ld (mode),a
        ld (logicPart+tapestub.mode-tapestub.LogicStart),a
        ld b,a
        ld a,(gate+2)
        or a
        jr z,markKnown          ;kind 0: by the mode
        ld b,0
        dec a
        jr nz,markKnown         ;(kind #FF)
        ld hl,tapestub.OutAny
        ld (logicPart+tapestub.BackWay-tapestub.LogicStart),hl
markKnown
        ld a,b
        ld (logicPart+tapestub.marked-tapestub.LogicStart),a
        ld a,(tapeBase)
        ld (logicPart+tapestub.tapePage-tapestub.LogicStart),a
        ld hl,(tapeFirst)
        ld (logicPart+tapestub.tapeAt-tapestub.LogicStart),hl
        ld hl,(tapeData)
        ld (logicPart+tapestub.tapeData-tapestub.LogicStart),hl
        ld hl,(lastBlockAt)
        ld (logicPart+tapestub.lastAt-tapestub.LogicStart),hl
        ld a,(lastBlockPage)
        ld hl,tapeBase
        add a,(hl)
        ld (logicPart+tapestub.lastPage-tapestub.LogicStart),a
        ld a,(gate+2)
        inc a
        ld a,tapestub.LogicBank
        jr z,logicBank
        ld a,(logicPage)        ;kinds 0 and 1: the logic in ValGate's i0, the mover back to it by PageIn
        ld (tapestub.MoverImage+tapestub.MoverBack-tapestub.MoverAt),a
        ld hl,tapestub.MoverImage+tapestub.MoverBackIn-tapestub.MoverAt
        ld (hl),low plugin.PageIn
        call plugin.PageIn
        jr logicIn
logicBank
        call plugin.BankIn
logicIn
        ld a,(basePaging)
        or a
        jr z,logicBody
        ld hl,tapestub.BaseLendImage
        ld de,tapestub.BaseLend
        ld bc,tapestub.BaseLendSize
        ldir
logicBody
        ld hl,logicPart
        ld de,tapestub.LogicStart
        ld bc,tapestub.LogicSize
        ldir
        ld hl,fixNumbers
        ld de,tapestub.FixNumbers
        ld bc,tapestub.FixCount
        ldir
        ld hl,tapestub.RImage
        ld de,tapestub.ImageR
        ld bc,tapestub.RSize
        ldir
        ld hl,tapestub.MoverImage
        ld de,tapestub.MoverAt
        ld bc,tapestub.MoverSize
        ldir
        ld hl,tapestub.Lent
        ld de,tapestub.ImageT
        ld bc,256
        ldir
; kind 1's heads: ValGate's step back in them; the pages from i0 to the eight's end (PageIn), numbers L (byte 3) on;
; at L 1 the eight's page 0 too (not the plugin's): BankIn(0), then the gate's code (RET past it, the step back's
; place spent)
        ld a,(gate+2)
        dec a
        jr nz,headsDone
        ld hl,gate+11
        ld de,tapestub.HeadImage+tapestub.HeadBack-tapestub.Window
        ld bc,5
        ldir
        ld a,(gate+3)
        ld c,a
        or tapestub.Home
        ld (tapestub.HeadImage+tapestub.HeadLogic-tapestub.Window),a
        ld a,(logicPage)
        ld b,a
headNext
        push bc
        ld a,c
        or tapestub.Home
        ld (tapestub.HeadImage+tapestub.HeadSelf-tapestub.Window),a
        ld a,(tailPage)
        cp b
        jr z,headReserved
        ld a,(tapeBase)
        ld hl,pagesAll
        add a,(hl)
        cp b
        ld a,b
        jr nz,headPage
headReserved
        ld a,7                  ;the reserved endpoint is outside the ordinary plugin pages
        call headAt
        jr headPlaced
headPage
        call plugin.PageIn
        call headPut
headPlaced
        pop bc
        inc b
        inc c
        bit 3,c
        jr z,headNext
        ld a,(gate+3)
        or a
        jr z,headsDone
        ld a,tapestub.Home
        ld (tapestub.HeadImage+tapestub.HeadSelf-tapestub.Window),a
        xor a
        call headAt
headsDone
        xor a
        call plugin.BankIn
; launch: the start's parts by the mode: the gate (1 and kind 1's every mode: the 48K one; 2, 3: the 128K one) with
; ValGate's code (kind 1: its way InAny), the piece and 2's PrOut2, the pages to clear (2, 3 and kind 1's every mode:
; all of 0-7 but 2 and 5), 2 the printer channel's entry, 3 the start's way
        ld a,(gate+2)
        dec a
        ld a,(mode)
        ld hl,tapestub.GateImage
        jr z,launchGate         ;(kind 1)
        or a
        jr z,launchGate
        ld hl,tapestub.Gate128Image
launchGate
        ld a,(basePaging)
        or a
        jr z,launchGateCopy
        ld hl,tapestub.BaseGateImage
launchGateCopy
        ld de,tapestub.StartGate+tapestub.StartAtImage
        ld bc,tapestub.GateRoom
        ldir
        ld a,(basePaging)
        or a
        jr nz,launchPiece
        ld hl,gate+4
        ld de,tapestub.StartGate+tapestub.GateCode-tapestub.Gate+tapestub.StartAtImage
        ld c,tapestub.GateCodeSize
        ldir
        ld a,(gate+2)
        dec a
        jr nz,launchCode
        ld hl,tapestub.InAny
        ld (tapestub.StartGate+tapestub.GateWay-tapestub.Gate+tapestub.StartAtImage),hl
launchPiece
launchCode
        call copyPiece
        ld a,(basePaging)
        or a
        jr nz,launchBaseProut
        ld a,(gate+2)
        dec a
        ld a,(mode)
        jr z,launchAll          ;(kind 1)
        or a
        jr z,launch
launchAll
        ld hl,launchPages
        ld de,tapestub.StartPages+1+tapestub.StartAtImage
        ld c,5
        ldir
        or a
        jr z,launch
        dec a
        jr nz,launchThree
        ld hl,tapestub.PrOut2
        ld (tapestub.StartPrOut+tapestub.StartAtImage),hl
        jr launch
launchThree
        ld a,tapestub.start128-tapestub.StartWay-1
        ld (tapestub.StartWay+tapestub.StartAtImage),a
        jr launch
launchBaseProut
        ld hl,tapestub.PrOut2
        ld (tapestub.StartPrOut+tapestub.StartAtImage),hl
        jr launch
copyPiece
        ld hl,tapestub.PieceImage
        ld de,tapestub.StartPiece+tapestub.StartAtImage
        ld c,tapestub.PieceSize+tapestub.Prout2Size
        ldir
        assert tapestub.StartProut == tapestub.StartPiece+tapestub.PieceSize
        ret

; headPut: the head (tapestub.HeadImage) at #C000
headAt
        call plugin.BankIn
        ld a,#C9                ;RET after the gate's OUT
        ld (gate+11),a
        call gate+4
        jp headPut

headPut
        ld hl,tapestub.HeadImage
        ld de,tapestub.Window
        ld bc,tapestub.HeadSize
        ldir
        ret
logicPart       equ tapestub.LogicImage ;(its places as the plugin has it)
launch
        ld hl,launchImage       ;the start's copy over this code: from the printer buffer (the start clears it)
        ld de,launchAt
        ld bc,launchSize
        ldir
        jp launchAt
launchImage
        disp tapestub.Lent
launchAt
        ld hl,tapestub.StartImage
        ld de,tapestub.StartAt
        ld bc,tapestub.StartSize
        ldir
        jp tapestub.Start
launchEnd
        ent
launchSize      equ launchEnd-launchAt
        assert tapestub.StartImage >= tapestub.StartAt ;(LDIR down)
launchPages
        db #11,#13,#14,#16,#17  ;2, 3: past page 0 (#10), the program's all but 2 and 5
        include "esx.asm"
text128
        db "Not available on 128K.",0
textMemory
        db "Not enough memory.",0
textMachine
        db "Not available on this machine.",0
textLong
        db "Too long.",0
textPreparing
        db "Preparing "
textPreparingSize equ $-textPreparing
        assert textPreparingSize == 10 && nameMost+1+textPreparingSize+dotsMost == lineChars
dotText
        db "."
dotAt
        db 0                    ;the next dot's x (pixels)
inSize
        db 64                   ;the input's blocks (inputPick's)
inHigh
        db #C0                  ;the input's place's high byte
inHave
        db 0                    ;its blocks read (inSize; 0: none yet)
inStart
        dw 0                    ;the input's first block (FnRead's)
pos
        dd 0                    ;the file's next byte
fileLen
        dd 0                    ;the file's length
blockPos
        dd 0                    ;the block's start, then the next one's (block's)
dataSize
        dd 0                    ;the block's data's length
step
        dd 0                    ;the data's offset in the block (its low byte alone written)
blocksPassed
        dw 0                    ;the blocks of data passed before the start
tapeAt
        dw 0                    ;the tape's next byte's place in the page at #C000
pageNow
        db 0                    ;the tape's page at #C000
blocksCount
        db 0                    ;the tape's block ordinal, saturated
lastBlockAt
        dw 0
lastBlockPage
        db 0
baseProbe
        db 0
baseFull
        db 0
baseDirectSeen
        db 0
baseLogicSeen
        db 0
basePaging
        db 0
want128
        db 0                    ;not 0: the tape's #7FFD seen (scanPiece)
mode
        db 0                    ;0: 1, 1: 2, 2: 3
inputTail       db #FF          ;input page remapped to this tape slot
tailPage        db #FF          ;the virtual page beyond the ordinary tape pages
tailBank        db 0            ;its logical PageIn number
loanSlot        db #FF          ;index bank reinserted into the tape's page run
loanIndex       db 0
loanArchive     db 0
loanSaved       db 0
gate            ds 16,0
romRam          ds plugin.RomRamSize,0
profPanels      ds plugin.PanelsSize,0
        assert $ <= #A300        ;the three records must fit QC's first swap chunk
        include "stub.asm"
        include "base.asm"
        include "atm.asm"
; A loan of the archive (Scorpion, KAY) excludes ROM copies in RAM. Back up the drivers and the last part
; of the index over that code, keeping the whole backup below #10000.
loanDriverBackup
loanIndexExtra  equ $+loanDriverBytes
        include "ts.asm"
        assert $ >= loanIndexExtra+loanIndexExtraSize
        include "prof.asm"
        include "../common/neogs-sound.asm"
Image
copyBuf         equ (Image+255)&#FF00 ;a piece of the file (noInput: the input)
NameText        equ copyBuf     ;FileName's 256 bytes (statusShown's, before the file is read)
hdr             equ copyBuf+CopySize ;a block's first bytes
; the variables written at the start before any read (no bytes in the file)
blockAt         equ hdr+hdrSize ;the file's block (IX at the entry)
inputPage       equ blockAt+2   ;the plugin's page the file is read into (noInput: copyBuf)
pagesAll        equ inputPage+1 ;the pages a tape may take (ValGate's K; 1 with none)
tapeBase        equ pagesAll+1  ;the tape's first page (FnPage's): ValGate's i0, 0 with K 0 and a long tape's
tapeFirst       equ tapeBase+1  ;the tape's first byte's place in its first page (pagesGate's)
tapeData        equ tapeFirst+2 ;and in the others
logicPage       equ tapeData+2  ;the stub's logic's page (FnPage's): ValGate's i0
fixNumbers      equ logicPage+1
Size            equ fixNumbers+tapestub.FixCount+StackRoom-plugin.At
        assert low copyBuf == 0 && Size <= plugin.SizeMost
        savebin "RUNTAPE",plugin.At,Image-plugin.At

        endmodule
