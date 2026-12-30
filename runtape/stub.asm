; SPDX-License-Identifier: MIT (see LICENSE)
;
; The tape's stub through QC's page switch (module tapestub): the program's loads served from the tape
; laid in the plugin's pages, the real ROM all the time; the pages switched within a call by QC's own switch
; (plugin.PageIn, plugin.BankIn), its bytes T, the printer buffer's as QC left it, lent back to it for a call's time.
; Three modes: 1, a 48K program under BASIC 48; 2, a 128K program under BASIC 48 (ROM 0 not BASIC 128); 3, a 128K
; program under BASIC 128. The logic: in the tape's first page where QC's gate code takes it in (ValGate's kind 0:
; #7FFD alone; kind 1: the page of the tape's eight with the program's page's number, its head to the logic), the
; modes by the tape (kind 1: 1 or 3); else in the standard page 1 (kind #FF), mode 1.
; Its loads by the ROM's loader's ways in (#0556, #0802, #0559, #0562, #0563), BASIC 48's LOAD (PrOut, PrOut2), BASIC
; 128's (the hook), the adventure engines' #0708, #075A.
; - the gate (Gate, #5C1E, 23 bytes, then PageVar, the program's page's value): the ways in, A and CF telling them,
;   the logic's page in by QC's gate code (ValGate's, tr's); 1's (PrOut too; kind 1's in every mode), 2's and 3's (the
;   program's page marked by its SP at MarkAt);
; - kind 1's head (#C000 of each page of the logic's eight, 23 bytes): InAny, the gate's way there: the program's
;   page's number this page's own, the logic's page in; OutAny, the logic's way out: the program's page's number at
;   #7FFD, then the extended port at its base by ValGate's step back and the ROM's OUT (C),A: RET;
; - BASIC 128's piece (PinAt, 36 of PIN's 41 bytes): the hook at SWAP's end (3: JP Hook at SwapEnd), the menu's
;   Enter, then the adventure engines' ways in (all the modes: the same place); 2: PrOut2 at #5BED;
; - the mover (MoverAt, #5B80, in T past QC's PAGES): bytes from a page at #C000 to the main memory or back, the
;   border flashed by each; its buffer, 32 bytes, for those that go by the rules (store);
; - the logic (#C000 of its page): Lend lends the printer buffer to T and the stack MEMBOT's tail to the mover's
;   calls, finds the program's page (kind 0's 2, 3: its mark), the block read in pieces, Back gives them back and
;   leaves by the ROM's OUT (C),A: RET (kind 1: by OutAny);
; - R (#5B00-#5BBD while the ROM works for the logic: ImageR and T's first bytes exchanged, QC's switch in place): the
;   ROM's routines with the program's page in, BASIC 48's LOAD parsed (RPrt), LD-PROG's room (RProg); back to the
;   logic through the gate's code (A 3); BASIC 128's error return (3: ONERR) back to the logic, then to BASIC 128.
; The places tr puts: the gate's code and way (kind 1: InAny), the mode, the mark's use, the tape's (tapeAt, tapePage,
; tapeData, blocksLeft), the mover's way back to the logic (MoverBack, MoverBackIn), the logic's way out (kind 1:
; OutAny), T (ImageT, with the mover in it), the heads, the start's by the mode.
; (The blocks run at addresses of their own, DISP each; ...Image their places in the plugin.)
        module tapestub

Port            equ #7FFD
Window          equ #C000       ;the pages' place
WindowSize      equ #4000
Home            equ #10         ;the program's page (page 0, ROM 1)
LogicBank       equ 1           ;the logic's standard page
Lent            equ #5B00       ;the printer buffer: T while a call runs
MoverAt         equ #5B80       ;T's room past PAGES, the plugin's after QC's last call (#5B80-#5BBD)
PageIn          equ plugin.PageIn
BankIn          equ plugin.BankIn
BufferSize      equ 32
Gate            equ #5C1E       ;the streams 4..15
GateRoom        equ 24          ;all of them: the gate's 23 bytes, then PageVar
PageVar         equ Gate+23     ;the program's page's value, seen from every page
GateIn          equ Gate+4      ;the way in past the entries' A and CF
GateCodeSize    equ 7           ;LD BC,port: LD H,value: OUT (C),H (ValGate's)
MEMBOT          equ #5C92       ;the calculator's memories, 30 bytes
TailAt          equ MEMBOT+17   ;their last 13: the mover's stack while a call runs (its copy in the logic)
TailSize        equ 13
TailStack       equ TailAt+TailSize
CHANS           equ #5C4F
PrinterChannel  equ 3*5         ;stream 3's output address in a standard BASIC 48 channel table
CrAt            equ #1FF9       ;a #0D of the ROM (PRINT-CR's LD A,#0D)
RomReturn       equ #0052       ;the interrupt routine's RET

ERR_NR          equ #5C3A
FLAGS           equ #5C3B
ERR_SP          equ #5C3D
VARS            equ #5C4B
PROG            equ #5C53
editLine        equ #5C59
CH_ADD          equ #5C5D
T_ADDR          equ #5C74
MAIN_3          equ #12CF       ;the main loop past the editor: the edit line run
MAIN_4          equ #1303
STMT_RET        equ #1B76
CHAN_OPEN       equ #1601
MAKE_ROOM       equ #1655
setMin          equ #16B0
RECLAIM_1       equ #19E5
EXPT_1NUM       equ #1C82
FIND_INT2       equ #1E99
PR_ST_END       equ #2048
E_LINE_1        equ #2BEC       ;LD HL,(E_LINE): DEC HL: RET
GO_TO_2         equ #1E73       ;GO TO's end: LD (NEWPPC),HL: LD (IY+10),D: RET
SA_LD_RET       equ #053F       ;the border, BREAK, EI, POP AF, RET
REPORT_D        equ #0552       ;SA/LD-RET's RST 8: the report D
SA_ALL_2        equ #0762       ;SA-ALL past its PUSH HL
SA_CONTRL_2     equ #0971       ;SA-CONTRL past its PUSH HL
LD_BLOCK_2      equ #0805       ;LD-BLOCK past its CALL LD-BYTES: RET C, else the report R
MarkAt          equ #FFFE       ;2, 3: the program's page's mark, its SP put there by the gate
ONERR           equ #5B1D       ;BASIC 128's error return (the word ROM 0 puts under ERR_SP: #0279, #0311)
SwapEnd         equ #5B11       ;SWAP's POP BC: POP AF: RET (ROM 0's image, #007C): JP Hook put there
PinAt           equ #5B2F       ;PIN, POUT, POUT2: the RS232's 41 bytes
PieceAt         equ PinAt+25    ;the ways in #0708, #075A (the same place in every mode: the piece whole in each)
Prout2At        equ #5BED       ;2's PrOut
ROM0Image       equ #0141       ;ROM 0's LD DE,#5B00: LD HL,nn: LD BC,nn: LDIR (Sinclair 128's, the Pentagon's: tr's
                                ;check by the sum of ROM 0's spans)
ROM0Ramt        equ #017D       ;ROM 0's LD HL,#FFFF of P-RAMT (Sinclair's; not in tr's sum)
TV_FLAG         equ #5C3C
DF_SZ           equ #5C6B
RAMTOP          equ #5CB2
BANK_M          equ #5B5C       ;BASIC 128's: #7FFD's value
OLDSP           equ #5B81       ;BASIC 128's: the other stack's SP (#1F20, #1F45)
StartProbe      equ #3C04       ;ROM 1's keyboard probe: BASIC 128's start's last call of ROM 1 (#0240)
basicStack      equ #1F20       ;ROM 0's: page 0 and the interpreter's stack
SwapStack       equ #1F45       ;ROM 0's: page 7, the stack OLDSP's (the current one there)
EditorAttr1     equ #EC11       ;ROM 0's (page 7): #025A's
EditorAttr2     equ #EC0F
EditorScreen    equ #2584       ;ROM 0's: #0262's
MenuFlags       equ #EC0D       ;ROM 0's (page 7): bit 1 the menu
EditorMode      equ #EC0E       ;ROM 0's (page 7)
PrintString     equ #057D       ;ROM 0's: DE the words, the last with bit 7
PrintAt         equ #372B       ;ROM 0's: AT B,C
CancelText      equ #27EB       ;ROM 0's: Tape Loader's line, "To cancel - press BREAK twice"
TapeLoaderRun   equ #1AF1       ;ROM 0's: Tape Loader's end, LOAD "" in the edit line and run
tapeLoaderCopy  equ #1B05       ;ROM 0's: in it, LOAD "" copied into the edit line and run
SWAP_BYTE       equ #343E       ;the calculator's exchange: B bytes of (DE) and (HL) swapped, RET
OUT_A_RET       equ #1E7D       ;any BASIC 48's ROM: OUT (C),A: RET
InitFrom        equ #1200       ;BASIC 48's start past its memory's test (P-RAMT in HL): its copy run up to the
InitEditor      equ #12B1       ;editor's call (the copyright printed, as on a 48K, then cleared: start48Basic)
CLS_LOWER       equ #0D6E       ;the lower screen cleared in BORDCR's colours
StartAt         equ #8000       ;the start's place: main memory's page 2

;================================================================== the gates: the streams' table
; The reader (tr's scanPiece) puts the loaded code's CALL/JP of the ROM's loader as calls of these: #0556 and #0802
; (no report R at the tape's end) to Ld0556, #0559 (the flag in AF' already) to Ld0559, #0562, #0563 to Ld0562. The
; way in by A and CF: #AF and CF a block, SA/LD-RET's address on the program's stack first (#0556, #0559); 0 and NC a
; block (#0562); 0 and CF BASIC 48's LOAD (PrOut or PrOut2 receives its name through the RAM printer channel);
; 1 and 2 the piece's #0708 and #075A (GateIn, any CF); 3 R's way
; back (GateCode). The 48K gate (mode 1; kind 1's every mode) has PrOut in it; the 128K one (kind 0's 2, 3) marks the
; program's page: the two bytes at MarkAt onto the program's stack, its SP there. The gate's code in both at GateCode
; (tr's: ValGate's); past it the way to the logic: Lend, kind 1's InAny (tr's).
GateImage       equ $
        disp Gate
Ld0556
        ex af,af'
Ld0559
        scf
        db #3E                  ;(LD A,n: XOR A's byte, #AF)
Ld0562
        xor a
        assert $ == GateIn
        jr In48
        ds 2
PrOut
        sub #0D
        ret nz                  ;(the name's characters)
        scf
In48
        di
GateCode                        ;(tr's: the logic's page in; spoils BC, H)
        ld bc,Port
        ld h,Home+LogicBank
        out (c),h
        assert $-GateCode == GateCodeSize
GateWay equ $+1
        jp Lend                 ;(tr's: kind 1's InAny)
        assert $ == PageVar
        db Home                 ;PageVar
GateEnd
        ent
; BaseConf reads the original paging latch before mapping the logic page.
BaseGateImage   equ $
        disp Gate
        ex af,af'
        scf
        db #3E
        xor a
        assert $ == GateIn
        di
BaseGatePort    equ $+1
        ld bc,#0ABE             ;(#0ABD on the newer firmware: runtape.asm's baseGateCheck)
        in l,(c)                 ;preserves carry and the entry tag A
        ds GateCode-$            ;R's return maps page 1 at the original entry
        ld bc,Port
        ld h,Home+LogicBank
        out (c),h
        jp BaseLend
        ds PageVar-$
        db Home
        assert $ == GateEnd
        ent

Gate128Image    equ $
        disp Gate
        ex af,af'
        scf
        db #3E
        xor a
        assert $ == GateIn
        di
        ld hl,(MarkAt)          ;the program's page's mark: its SP, the two bytes that were there on its stack
        push hl
        ld (MarkAt),sp
        assert $ == GateCode
        ds GateCodeSize         ;(tr's)
        jp Lend
        assert $ == PageVar
        db Home                 ;PageVar (Lend's by the mark)
Gate128End
        ent

; BASIC 128's piece (PinAt, the program's printer buffer: the start puts it there): the hook (3) and the adventure
; engines' ways in (all the modes), #0708 (SAVE-ETC's CODE: the start in BC) and #075A (SA-ALL: the start in HL), the
; start in DE for the logic; LD DE,nn (#11) takes #075A's LD A,2. Hook: SWAP's end, the ROM switched: on the stack's
; top the routine SWAP goes to; #07xx is ROM 0's call of SA-ALL's LOAD (#0761, its only call of ROM 1's #07xx):
; Ld075A in its place, with ROM 1 in, as #0761 would be. Till MenuSkip the other passes of SWAP (the interrupt's too)
; go to the start's MenuCheck (BASIC 128's start taken at its last call of ROM 1); MenuSkip or a LOAD makes that JP NZ
; a JP Z (never: NZ there). 2's PrOut2 past it in the image (the start copies the two).
PieceImage      equ $
        disp PinAt
Hook
        pop bc                  ;SWAP's own POP BC: POP AF
        pop af
        ex (sp),hl
        push af
        ld a,h
        cp #07
HookJr equ $+1
        jr z,hookLoad
HookFar
        jp nz,MenuCheck         ;(NZ here, A = H; JP Z, never, from MenuSkip or a LOAD on)
HookOut
HookPass        equ HookOut-HookJr-1
        pop af
        ex (sp),hl
        ret
hookLoad
        ld hl,Ld075A
        ld a,#CA
        ld (HookFar),a
        jr HookOut
        assert $ == PieceAt
Ld0708
        ld h,b
        ld l,c
        ld a,1
        db #11
Ld075A
        ld a,2
        ex de,hl
        jp GateIn
PieceEnd
        assert PieceEnd <= PinAt+41
        ent
Prout2Image     equ $
        disp Prout2At
PrOut2
        sub #0D
        ret nz                  ;(the name's characters)
        scf
        jr GateIn
Prout2End
        ent
PieceSize       equ PieceEnd-PinAt
Prout2Size      equ Prout2End-Prout2At
        assert Prout2Image == PieceImage+PieceSize

;================================================================== the mover: T's room past PAGES
; Mover: from the logic by JP, the stack the MEMBOT tail's (TailStack): A the page, HL from, DE to, BC the bytes (not
; 0); the page in at #C000 by MoverIn (PageIn: the tape's; BankIn: the program's), the bytes moved, the logic's page
; in again (MoverBack by MoverBackIn), on at LogicBack. The other set QC's switch's.
MoverImage      equ $
        disp MoverAt
Mover
        exx
MoverIn equ $+1
        call PageIn
        exx
        xor a
moverByte
        xor (hl)
        ldi
        jp pe,moverByte
        ld (MoverByte),a        ;single-byte moves already put this value there
        exx
MoverBack equ $+1
        ld a,LogicBank
MoverBackIn equ $+1
        call BankIn
        exx
        jp LogicBack
MoverBuffer
MoverByte equ MoverBuffer+BufferSize ;a byte of the program's above #C000 (storeAny, fetchAny)
        assert MoverByte+1 <= PageIn
        ent
MoverSize       equ MoverBuffer-Mover

;================================================================== kind 1's head: #C000 of each page of the eight
; In every page of the logic's eight (L, ValGate's byte 3: the logic's page's number; at L 1 the eight's page 0 too,
; not the plugin's): the gate's code brings in the page of the program's page's number; InAny (A and L the way in)
; puts that number in PageVar, the logic's page in under these bytes: LendX there. OutAny (the logic's Back: A
; PageVar, BC Port, the program's stack): the page of the program's page's number comes in under these bytes, then
; ValGate's step back (LD BC,port: LD A,base) and the ROM's OUT (C),A: RET: the extended port at its base. The
; flags kept.
HeadImage       equ $
        disp Window
OutAny
        out (c),a
HeadBack
        ds 5                    ;(tr's: ValGate's step back)
        jp OUT_A_RET
InAny
        ld l,a
HeadSelf equ $+1
        ld a,Home               ;(tr's: #10 + this page's number)
        ld (PageVar),a
        ld bc,Port
HeadLogic equ $+1
        ld a,Home               ;(tr's: #10 + L)
        out (c),a
HeadEnd
        ent
HeadSize        equ HeadEnd-Window
        assert HeadSize == 23

;================================================================== the logic: #C000 of its page
; Its page: the tape's first (kinds 0 and 1: the tape there from TapeFrom on, in the others from tapeData) or the
; standard page 1 (kind #FF: the tape's pages all from TapeData).
LogicImage      equ $
        disp Window+HeadSize
LogicStart equ $                ;the head before this address is installed separately
TapeData        equ Window      ;the tape's bytes in each of its pages (kinds 0 and #FF: no head)
; LendX: kind 1's head's way here (its InAny keeps A in L)
LendX
        assert LendX == HeadEnd
        ld a,l
; Lend: from the gate, the logic's page in: A and CF the way in, AF' the caller's flag. A 3: R's way back (fromR),
; nothing kept. Else the program's SP kept, the stack the page's, the other set kept, the MEMBOT tail kept, the
; printer buffer and T exchanged; kind 0's 2, 3: the program's page by its mark (markFind). (DEC and INC keep CF.)
Lend
        dec a
        dec a
        dec a
        jp z,fromR
        inc a
        inc a
        inc a
        ld (stackKept),sp
        ld sp,PageStack
        exx
        push hl
        push de
        push bc
        exx
        push af
        push de
        ld hl,TailAt
        ld de,tailKept
        ld bc,TailSize
        ldir
        call swapT
        ld a,(marked)
        or a
        call nz,markFind
        pop de
        pop af
        jr nc,lendNc
        or a
        jr z,load48             ;0 and CF: BASIC 48's LOAD
        cp #AF
        jr nz,lendWays
        ld hl,SA_LD_RET         ;#0556, #0559: as the ROM's LD-BYTES puts it
        call pushProgram
        jr lendBlock
lendNc
        or a
        jr nz,lendWays
lendBlock
        ex af,af'               ;A the flag asked
        call blockLoad
        jr Back
; lendWays: the piece's, A 1 #0708 (the type 3 at IX, then as #075A), 2 #075A: IX the header wanted, DE the start
; asked or 0; T_ADDR the statement. A LOAD is served (find, NC: no tokens); SAVE, VERIFY and MERGE are the ROM's with
; the real tape: DE (SA-xx's HL) and SA-CONTRL's or SA-ALL's way past its PUSH HL on the program's stack.
lendWays
        dec a
        jr nz,lend075A
        push ix
        pop hl
        ld a,3
        call storeAny
lend075A
        ld a,(T_ADDR)
        cp 1
        jr z,findIx             ;(NC: not BASIC 48's)
        ld hl,SA_ALL_2          ;VERIFY, MERGE
        jr nc,lendRom
        ld hl,SA_CONTRL_2       ;SAVE
lendRom
        ex de,hl
        call pushProgram
        ex de,hl
        call pushProgram
        jr Back
findIx
        push ix
        pop hl
        call fetchAny           ;the type wanted
        or a
        jr find
; load48: BASIC 48's LOAD (the gate's PrOut, the ROM's PRINT-CR's under LPRINT: the name passed): R parses the rest
; (RPrt): IXL the type, DE the start asked or 0, the program's stack at the statement's level; then find with CF.
load48
        ld hl,RPrt
        call callR
        ld a,ixl
        scf
; find: A the type, DE the start asked or 0, CF BASIC 48's: the header (pFind); a program's room by R (RProg: the
; place in IX), else the start asked or the header's in IX; then load: DE bytes of the next block of flag #FF there,
; the program's stack as the ROM's LD-BLOCK's while LD-BYTES reads (its tail's address: RET C, else the report R; SA/
; LD-RET's under it). loadUnder: HL in the tail's place (pFind's BREAK: REPORT_D).
find
        call pFind
        jr nz,findBytes
        ld hl,RProg
        call callR
        jr load
findBytes
        push hl
        pop ix
load
        ld hl,LD_BLOCK_2
loadUnder
        call pushProgram
        ld hl,SA_LD_RET
        call pushProgram
        ld a,#FF
        call blockLoad
; Back: CF, DE, IX the call's results: the MEMBOT tail, the printer buffer, the other set back; out on the program's
; stack, its page in by the ROM's OUT (C),A: RET (kind 1: by the head's OutAny).
Back
        ld sp,PageStack-6
        push de
        push af
        ld hl,tailKept
        ld de,TailAt
        ld bc,TailSize
        ldir
        call swapT
        pop af
        pop de
        exx
        pop bc
        pop de
        pop hl
        exx
        ld sp,(stackKept)
        ld bc,Port
        ld a,(PageVar)
BackWay equ $+1
        jp OUT_A_RET            ;(tr's: kind 1's OutAny)
; swapT: the printer buffer and ImageT exchanged (the calculator's exchange: A, BC, DE, HL)
swapT
        ld de,ImageT
        ld b,0
        jr swapBytes
; swapR: R's bytes and T's first ones exchanged (QC's switch past them stays). Spoils AF, B, DE, HL.
swapR
        ld de,ImageR
        ld b,RSize
swapBytes
        ld hl,Lent
        jp SWAP_BYTE

; callR: R's way HL (RPrt, RProg) with the program's page in (BankIn) and its stack (stackKept): R in the printer
; buffer, the logic's SP kept, the MEMBOT tail the stack of R's BankIn. Back past R's toLogic through the gate (Lend's
; fromR): R out again, stackKept R's SP then; IX, DE R's results.
callR
        ld (ImageR+rWay-RStart),hl
        ld a,(PageVar)
        and 7
        ld (ImageR+rBank-RStart),a
        ld hl,(stackKept)
        ld (ImageR+rSp-RStart),hl
        call swapR
        ld (rLogicSp),sp
        ld sp,TailStack
        jp REntry
fromR
        ld sp,(rLogicSp)
        push de
        call swapR
        pop de
        ld hl,(ImageR+rSp-RStart)
        ld (stackKept),hl
        ld a,(ImageR+rWay+1-RStart)
        or a
        ret nz
        jr Back                 ;(3: BASIC 128's error return, rOnErr's: ONERR on the program's stack, out to it)

; markFind: 2, 3: the program's page by the gate's mark: the standard page n (7 down to 0) whose MarkAt holds the
; program's SP (none of them: a program with #7FFD's bits 6..7 set; page 0 then), PageVar #10+n; the mark's two bytes
; from the program's stack back to MarkAt, its SP past them. Spoils AF, BC, DE, HL.
markFind
        ld c,8
markNext
        dec c
        push bc
        ld a,c
        ld hl,MarkAt
        ld de,MoverBuffer
        ld bc,2
        call moveBank
        pop bc
        ld hl,(MoverBuffer)
        ld de,(stackKept)
        or a
        sbc hl,de
        jr z,markFound
        inc c
        dec c
        jr nz,markNext
markFound
        ld a,c
        or Home
        ld (PageVar),a
        ld hl,(stackKept)
        call fetchAny
        ld e,a
        inc hl
        call fetchAny
        ld d,a
        inc hl
        ld (stackKept),hl
        ld hl,MarkAt
        ld a,e
        call storeAny
        inc hl
        ld a,d
        jp storeAny

; pFind: A the type wanted, DE the start asked or 0, CF BASIC 48's LOAD: the tape's blocks read as headers (17 bytes
; to MEMBOT, not to IX+17, where the ROM's LD-LOOK-H leaves each header: with that copy fewer 128K tapes worked) till
; one of the type (a header of another type passed, as the ROM passes it). At the tape's end it waits, as the ROM waits
; for the tape, till Space (the ROM's LD-EDGE's key): then the report D by the ROM's way (load, the tape's end again:
; NC to SA/LD-RET, REPORT_D under it whatever Space is at its own read), the tape's place kept. Out: DE the block's
; bytes; Z a program (BASIC 48's: its LOAD tokens put as it is read, tokCall); NZ HL the start (asked, or the
; header's).
pFind
        ld (pFindType),a
        push af
        push de
pFindNext
        ld ix,MEMBOT
        ld de,17
        xor a
        call blockLoad
        jr c,pFindHeader
        jr nz,pFindNext         ;a block passed
        ld a,#7F                ;the tape's end: Space
        in a,(#FE)
        rra
        jr c,pFindNext
        ld hl,REPORT_D
        jp loadUnder
pFindHeader
        ld a,(MEMBOT)
pFindType equ $+1
        cp 0
        jr nz,pFindNext
        pop hl
        ld de,(MEMBOT+11)
        pop af
        inc a
        dec a
        jr nz,pFindBytes
        ret nc
        ld a,#D4                ;CALL NC (the flags stay: Z)
        ld (tokCall),a          ;(tokLast as the last program left it: its last byte, never #EF before a quote here:
        ret                     ;a program's first byte is a line's high byte)
pFindBytes
        ld a,h
        or l
        ret nz
        ld hl,(MEMBOT+13)
        inc a                   ;NZ
        ret

; tok: a BASIC 48's LOAD's program's byte A for the program's HL: LOAD's token (#EF) with a quote after it (spaces
; between them passed) is LPRINT's (#E0): put again at its place. A LOAD with no quote (LOAD a$) stays the ROM's; a
; string, a number or a REM's code with those bytes changes too. Keeps AF, BC, DE, HL.
tok
        cp " "
        ret z
        push af
        cp #22
        jr nz,tokSet
tokLast equ $+1
        ld a,0                  ;the last byte that was not a space
        cp #EF
        jr nz,tokQuote
        push hl
tokAt   equ $+1
        ld hl,0                 ;its place
        ld a,#E0
        call storeAny
        pop hl
tokQuote
        ld a,#22
tokSet
        ld (tokLast),a
        ld (tokAt),hl
        pop af
        ret
; (A walk of the program's lines would take LOAD a$ too: by the lines' lengths, as the ROM runs them, about 70 bytes
; more; by their #0D bytes it is lost on the loaders that hide code after a REM's #0D. By the samples it brings one
; tape of 450: Pizza Bar.)

; movePage: the mover with the plugin's page A (the tape's: PageIn); moveBank: with the standard page A (the
; program's: BankIn). HL from, DE to, BC the bytes (not 0). Out: HL, DE past them, BC 0. Spoils AF.
movePage
        call lockXor
        call moveTape
        ld a,(MoverByte)
sumXor equ $+1
        xor 0
        ld (sumXor),a
borderAt equ $+1
        ld a,0                  ;one stripe per transfer, no MIC or speaker bits
        inc a
        and 7
        ld (borderAt),a
        out (#FE),a
        ret
; Undo the preparer's lock mask in the sum only when this transfer includes the altered byte.
lockXor
lockPage equ $+1
        cp #FF
        ret nz
        push hl
        push de
lockAt equ $+1
        ld de,0
        or a
        sbc hl,de
        jr nc,lockDone
        add hl,bc
        jr nc,lockDone
        ld a,(sumXor)
        xor #20
        ld (sumXor),a
lockDone
        pop de
        pop hl
        ld a,(tapePage)
        ret
moveTape
        push af
        ld a,low PageIn
        jr moveSet
moveBank
        push af
        ld a,low BankIn
moveSet
        ld (MoverIn),a
        assert high PageIn == high BankIn
        pop af
        ld (logicSp),sp
        ld sp,TailStack
        jp Mover
LogicBack
        ld sp,(logicSp)
        ret

; blockLoad: flag A, DE data bytes to IX, then the next byte as parity. The rest of the block is passed.
; Out: CF on success, IX past the data and DE still requested. NC/Z at the end of tape, NC/NZ on a failed block.
blockLoad
        ld (flagAsked),a
        ld hl,(tapeAt)
        ld (placeKept),hl
        ld a,(tapePage)
        ld (placeKept+2),a
lastPage equ $+1
        cp 0
        jr nz,blockLength
lastAt equ $+1
        ld bc,0
        sbc hl,bc
        jr nz,blockLength
        xor a
        ld (storeGate),a        ;the last block alone may replace the gate
blockLength
        ld bc,3
        call tapeBuffer         ;the block's length, its flag
        ld hl,(MoverBuffer)
        ld a,h
        or l
        jr z,blockEnd
        dec hl                  ;HL its bytes past the flag: the data, the sum
        ld a,d
        or e
        ld a,(MoverBuffer+2)
        ld (sumXor),a
        jr z,blockSum           ;DE zero: the ROM checks the flag's parity
flagAsked equ $+1
        cp 0
        jr nz,blockPass
        ld bc,0
        ld (fixPair),bc
        call selectFix
        jr blockBytes
blockSum
        push af
        call blockPass
        pop af
        or a
        scf
        ret z
        ccf
        ret
blockEnd                        ;the tape's end: its place kept (the ROM waits for the tape)
        ld hl,(placeKept)
        ld (tapeAt),hl
        ld a,(placeKept+2)
        ld (tapePage),a
        cp a                    ;NC, Z
        ret
; blockBytes: HL the block's bytes left, DE asked to IX; past them the block's place on, a block less. Out: NC; DE
; the bytes asked and not given; IX past those given.
blockBytes
        ld a,h
        or l
        jr z,blockDone
        ld a,d
        or e
        jr z,blockCheck          ;no more asked: the rest passed
        push hl
        push de
        ld b,h
        ld c,l
        call bcAtMost           ;BC at most DE: asked
        ld d,b
        ld e,c
        call pageLeft
        call bcAtMost           ;and the tape's page's
        call regionOf           ;and the place's room (DE), CF: by the buffer
        push af
        call bcAtMost
        pop af
        ld (pieceSize),bc
        jr nc,bytesDirect
        call pieceBuffered
        jr bytesMoved
bytesDirect
        call pieceDirect
bytesMoved
        ld bc,(pieceSize)
        add ix,bc
        pop hl
        or a
        sbc hl,bc
        ex de,hl                ;DE asked less them
        pop hl
        or a
        sbc hl,bc               ;HL the block's less them
        jr blockBytes
blockCheck
        push hl
        ld bc,1
        call tapeBuffer
        pop hl
        dec hl
        ld a,(sumXor)
        jr blockSum
blockPass
        call tapeSkip
blockDone
        ld hl,ordinal
        inc (hl)
        ld a,storeNot-storeGateNext
        ld (storeGate),a
        ld a,#DC                ;CALL C: no tokens looked for
        ld (tokCall),a
        or a
        ret
; pieceDirect: BC bytes of the tape's page to IX at once (below #C000, no rule there).
pieceDirect
        push bc
        ld hl,(tapeAt)
        push ix
        pop de
        ld a,(tapePage)
        call movePage
        pop bc
        jp tapeOn
; pieceBuffered: BC bytes (BufferSize at most) of the tape to the buffer, then to IX by the rules: above #C000 by
; the mover (the program's page: BankIn) but page 5 there (#4000's memory), below it each by store.
pieceBuffered
        push bc
        call tapeBuffer
        pop bc
        push ix
        pop de
        ld a,(tokCall)
        cp #D4
fixStore
        jr z,pieceStored        ;a program's tokens or operand rewrites: byte by byte
        ld a,d
        cp high Window
        jr c,pieceStored
        ld a,(PageVar)
        and 7
        cp 5                    ;(by the bank: PageVar's bit 3 whatever)
        jr z,pieceFive
        ld hl,MoverBuffer
        jp moveBank
pieceFive
        res 7,d                 ;(#4000 + its offset)
pieceStored
        ld hl,MoverBuffer
pieceByte
        ld a,(hl)
        call fixByte
        ex de,hl
        or a                    ;(NC)
tokCall
        call c,tok              ;(CALL NC from pFind: a BASIC 48's LOAD's program)
        call storeAny
        ex de,hl
        inc hl
        inc de
        dec bc
        ld a,b
        or c
        jr nz,pieceByte
        ret
; Normal blocks keep the original bulk loader even on a tape with a few redirections.
selectFix
        ld a,(FixNumbers)
        or a
        ret z
        push hl
        ld a,(ordinal)
        ld hl,FixNumbers
        ld bc,FixCount
        cpir
fixSelect
        jr z,fixEnable
        ld a,#C9                ;RET
        ld b,#28                ;JR Z: only BASIC tokens need a bytewise copy
        jr fixSet
fixEnable
        ld a,#E5                ;PUSH HL
        ld b,#18                ;JR: address rewrites need the bytewise copy
fixSet
        ld (fixByte),a
        ld a,b
        ld (fixStore),a
        ld (fixRegion),a
        pop hl
        ret
ordinal db 1

; The selected block's CALL/JP operands are changed at the destination, after the mover has summed the raw bytes.
fixByte
        ret                     ;the preparer changes this to PUSH HL if needed
        push de
        push bc
        ld de,(fixPair)
        ld d,(hl)
        ld a,(fixPair+1)
        cp #CD
        jr z,fixMatch
        cp #C3
        jr nz,fixNext
fixMatch
        ld bc,patchWays
        call matchWay
        jr nc,fixNext
        ld a,(bc)
        inc bc
        ld d,a
        ld a,(bc)
        ld (fixOut),a
        ld a,d
        ld hl,0
        ld (fixPair),hl
        pop bc
        pop hl                  ;the destination's high operand
        push hl
        dec hl
        call storeAny
        pop de
        pop hl
fixOut equ $+1
        ld a,0
        ret
fixNext
        ld d,e
        ld e,(hl)
        ld (fixPair),de
        ld a,e
        pop bc
        pop de
        pop hl
        ret

MatchImage equ LogicImage+matchWay-LogicStart
PatchWaysImage equ LogicImage+patchWays-LogicStart
matchWay
        ld a,(bc)
        or a
        ret z
        inc bc
        cp e
        ld a,(bc)
        inc bc
        jr nz,matchSkip
        cp d
        jr z,matched
matchSkip
        inc bc
        inc bc
        jr matchWay
matched
        scf
        ret
patchWays
        dw #0556,Ld0556
        dw #0802,Ld0556
        dw #0559,Ld0559
        dw #0562,Ld0562
        dw #0563,Ld0562
        dw #0708,Ld0708
        dw #075A,Ld075A
        db 0
fixPair dw 0
; regionOf: DE the room of IX's place, by the rules: below #5B00 and from #5D00 to #C000 the moves straight (NC),
; #5B00-#5CFF and above #C000 by the buffer (CF; BufferSize at most). Rewrites also use the buffer. Spoils AF.
regionOf
        ld a,(tokCall)
        cp #D4
fixRegion
        jr z,regionBuffer
        push ix
        pop de
        ld a,d
        cp high Lent
        jr c,regionTo5B
        cp high Lent+2
        jr c,regionBuffer
        cp high Window
        jr nc,regionBuffer
        ld a,high Window        ;up to #C000
        jr regionTo
regionTo5B
        ld a,high Lent
regionTo
        sub d
        ld d,a
        xor a
        sub e
        ld e,a
        jr nc,regionNc
        dec d
regionNc
        or a
        ret
regionBuffer
        ld de,BufferSize
        scf
        ret
; store: the byte A to the program's HL below #C000: the printer buffer's into ImageT, the MEMBOT tail's into its copy,
; the gate's (with the stream 3's word before it) only while the tape's last block is read, PageVar never. Keeps BC,
; DE, HL.
store
        push hl
        push af
        call lowAt
        ld a,h
        cp high Gate            ;(the printer buffer's and the MEMBOT tail's in the logic's page now)
        jr nz,storePut
        ld a,l
        sub low Gate-2
        cp GateRoom+2
        jr nc,storePut
        cp PageVar-Gate+2
        jr z,storeNot
storeGate equ $+1
        jr storeNot
storeGateNext
storePut
        pop af
        ld (hl),a
        pop hl
        ret
storeNot
        pop af
        pop hl
        ret
; storeAny: the byte A to the program's HL anywhere: below #C000 store; above it the program's page by the mover (page
; 5 there at #4000). Keeps BC, DE, HL.
storeAny
        bit 7,h
        jr z,store
        bit 6,h
        jr z,store
        push af
        ld a,(PageVar)
        and 7
        cp 5
        jr z,storeFive
        pop af
        push hl
        push de
        push bc
        ld (MoverByte),a
        ex de,hl
        ld hl,MoverByte
        ld bc,1
        ld a,(PageVar)
        and 7
        call moveBank
        pop bc
        pop de
        pop hl
        ret
storeFive
        pop af
        res 7,h
        call store
        set 7,h
        ret
; fetchAny: A the program's byte at HL (above #C000 its page's by the mover, page 5 there at #4000; below it as store
; has them: the printer buffer's in ImageT, the MEMBOT tail's in its copy). Keeps BC, DE, HL.
fetchAny
        bit 7,h
        jr z,fetchLow
        bit 6,h
        jr z,fetchLow
        ld a,(PageVar)
        and 7
        cp 5
        jr z,fetchFive
        push hl
        push de
        push bc
        ld de,MoverByte
        ld bc,1
        call moveBank
        pop bc
        pop de
        pop hl
        ld a,(MoverByte)
        ret
fetchFive
        res 7,h
        ld a,(hl)
        set 7,h
        ret
fetchLow
        push hl
        call lowAt
        ld a,(hl)
        pop hl
        ret
; lowAt: HL the place of the program's HL below #C000 as the logic keeps it: the printer buffer's in ImageT, the
; MEMBOT tail's in its copy, the others their own. Spoils AF.
lowAt
        ld a,h
        cp high Lent
        jr nz,lowAt1
        ld h,high ImageT
        ret
lowAt1
        cp high Gate
        ret nz
        ld a,l
        sub low TailAt
        cp TailSize
        ret nc
        add a,low tailKept
        ld l,a
        ld h,high tailKept
        ret
; pushProgram: HL onto the program's stack (stackKept). Keeps DE.
pushProgram
        push de
        ex de,hl
        ld hl,(stackKept)
        dec hl
        ld a,d
        call storeAny
        dec hl
        ld a,e
        call storeAny
        ld (stackKept),hl
        pop de
        ret

; tapeBuffer: BC bytes (1..BufferSize) of the tape to the buffer, the place past them (over a page's end too).
; Keeps DE. Spoils AF, BC, HL.
tapeBuffer
        push de
        ld hl,MoverBuffer
tapeTo
        ld d,b
        ld e,c                  ;DE asked
        push hl
        call pageLeft
        call bcAtMost           ;BC this page's part
        ex de,hl
        or a
        sbc hl,bc               ;HL asked past it
        pop de                  ;DE where to
        push hl
        push bc
        ld hl,(tapeAt)
        ld a,(tapePage)
        call movePage
        pop bc
        call tapeOn
        ex de,hl                ;HL where to on
        pop bc
        ld a,b
        or c
        jr nz,tapeTo
        pop de
        ret
; tapeSkip: the tape's place HL bytes on. Spoils AF, BC, HL.
tapeSkip
        ld a,h
        or l
        ret z
        push de
        ex de,hl
        call pageLeft
        call bcAtMost
        ex de,hl
        or a
        sbc hl,bc
        call tapeOn
        pop de
        jr tapeSkip
; tapeOn: the tape's place BC bytes on, to its page's end at most: past it the next page's tapeData; page 1 (the
; logic's past page 0, the long tape's first: tr's pagesLegacy) from TapeFrom. Keeps BC, DE. Spoils AF.
tapeOn
        push hl
        ld hl,(tapeAt)
        add hl,bc
        ld a,h
        or l
        jr nz,tapeOnAt
        ld hl,tapePage
        inc (hl)
        ld a,(hl)
        dec a
        ld hl,(tapeData)
        jr nz,tapeOnAt
        ld hl,TapeFrom
tapeOnAt
        ld (tapeAt),hl
        pop hl
        ret
; pageLeft: BC the tape's page's bytes past its place (to #FFFF). Spoils AF.
pageLeft
        ld bc,(tapeAt)
        xor a
        sub c
        ld c,a
        sbc a,a
        sub b
        ld b,a
        ret
bcAtMost        equ ImageR+rBcAtMost-RStart
; the tape's state (tr's): its place in its page, the page (FnPage's), its pages' first byte past the first, the
; tape position of the next block
tapeAt  dw TapeData
tapePage db 0
tapeData dw TapeData            ;(kind 1: HeadEnd)
mode    db 0                    ;0: 1, 1: 2, 2: 3 (tr's)
marked  db 0                    ;not 0: the program's page by its mark (kind 0's 2, 3; tr's)
LogicCodeEnd
; Scratch written before each use. It lives before the logic's stack, outside the stored image.
stackKept       equ LogicCodeEnd
logicSp         equ stackKept+2
rLogicSp        equ logicSp+2
pieceSize       equ rLogicSp+2
placeKept       equ pieceSize+2
tailKept       equ placeKept+3
PageStack       equ tailKept+TailSize+48+6 ;the page's stack, 48, the other set kept under it, 6
ImageR          equ PageStack   ;R (tr's), T's first bytes while R runs
FixCount        equ 12
FixNumbers      equ ImageR+RSize
ImageT          equ (FixNumbers+FixCount+255)&#FF00 ;T (tr's), the program's printer buffer while a call runs
LogicEnd        equ ImageT+256
TapeFrom        equ LogicEnd    ;kinds 0 and 1: the tape in the logic's page past it
        assert high tailKept == high (tailKept+TailSize-1)
        ent
LogicSize       equ LogicCodeEnd-LogicStart
        assert TapeFrom <= #C700

; BaseConf's old gate keeps the tape in the plugin pages. The extra code fits past
; ImageT in standard page 1. Do not copy a block into the page the logic runs from.
BaseLendImage   equ $
        disp LogicEnd
BaseLend
        jp c,baseHome
        or a
        jr nz,baseHome
        ld a,ixh
        cp high Window
        jr c,baseLow
        ld a,l
        and 7
        cp LogicBank
        jr z,baseLow
        ld a,l
        and #0F
        or Home
        jr baseStore
baseLow
        ld a,Home
baseStore
        ld (PageVar),a
        xor a
        jp Lend
baseHome
        ld h,a                   ;keep the entry tag and carry for the original logic
        ld a,Home
        ld (PageVar),a
        ld a,h
        jp Lend
BaseLendEnd
        ent
BaseLendSize equ BaseLendEnd-BaseLend

;================================================================== R: the printer buffer while the ROM works
; R's first bytes in the printer buffer (callR's swapR), QC's switch past them in place. REntry: from callR by JP, the
; stack the MEMBOT tail's: the program's page in (rBank, BankIn's), its stack (rSp), on to R's way (rWay). toLogic:
; back through the gate's code (A 3: Lend's fromR), the program's SP in rSp. rOnErr (ONERR): an error of the ROM under
; R in mode 3 (BASIC 128's error return; no room for the program): ONERR's word on the stack again, rWay's high byte 0
; (fromR then leaves to it: the printer buffer the program's again, its ONERR there).
RImage          equ $
        disp Lent
RStart
REntry
rBank   equ $+1
        ld a,0
        call BankIn
rSp     equ $+1
        ld sp,0
rWay    equ $+1
        jp RPrt
toLogic
        di
        ld (rSp),sp
        ld a,3
        jp GateCode
; Called in the logic's bank while R is back in ImageR. This fills the gap before ONERR.
rBcAtMost
        ld a,c
        sub e
        ld a,b
        sbc a,d
        ret c
        ld b,d
        ld c,e
        ret
        ds ONERR-$
rOnErr
        assert rOnErr == ONERR
        ld hl,ONERR
        push hl
        xor a
        ld (rWay+1),a
        jr toLogic
; RPrt: BASIC 48's LOAD, from the ROM's PRINT-CR under LPRINT: the name evaluated and passed, CH_ADD past it. The
; stack to the statement's level: under the error return's cell is STMT-RET's address, the ROM's own, still there (the
; next statement after the LOAD). The upper screen the current channel, as the ROM's LOAD leaves it (LD-LOOK-H's
; CHAN-OPEN of #FE): not the printer's (a RST #10 of the program's code would come to PrOut). Out: IXL the type wanted
; (0 a program, 3 CODE and SCREEN$: the ROM's routines keep IX, as SAVE-ETC's), DE the start asked (0: the header's).
RPrt
        ld sp,(ERR_SP)
        dec sp
        dec sp
        ld a,#FE
        call CHAN_OPEN
        rst #18
        ld bc,0
        ld ixl,c
        cp #AF                  ;CODE
        jr z,rPrtCode
        cp #AA                  ;SCREEN$
        jr nz,rPrtGo
        ld b,#40                ;(#4000, then as a CODE with no arguments)
rPrtCode
        ld ixl,3
        rst #20
        call PR_ST_END
        jr z,rPrtGo
        call EXPT_1NUM          ;the start
        rst #18
        cp ","
        jr nz,rPrtStart
        rst #20
        call EXPT_1NUM          ;the length: evaluated, not used (the header's taken)
        call FIND_INT2
rPrtStart
        call FIND_INT2          ;BC the start
rPrtGo
        ld d,b
        ld e,c
        jr toLogic
; RProg: the ROM's LD-PROG (#0873) by the header in MEMBOT: the old program and variables reclaimed, room made, VARS,
; the line to run (none: line 0). Out: IX the program's place, DE its bytes.
RProg
        ld hl,(MEMBOT+15)
        push hl                 ;the program's length without its variables
        ld hl,(MEMBOT+11)
        push hl                 ;its bytes
        ld hl,(MEMBOT+13)       ;the line to run
        ld a,h
        and #C0
        jr z,rProgLine
        ld hl,0
rProgLine
        ld d,0
        call GO_TO_2            ;NEWPPC, NSPPC: the ROM's own lines
        ld de,(PROG)
        call E_LINE_1           ;HL the program's and variables' end (the ROM's own three lines)
        call RECLAIM_1
        pop bc
        push bc
        call MAKE_ROOM
        inc hl                  ;HL the program's place
        pop de
        pop bc
        push hl
        add hl,bc
        ld (VARS),hl
        pop ix
        jp toLogic
REnd
        assert REnd <= PageIn
        ent
RSize           equ REnd-RStart

;================================================================== the start
; Entered with the interrupts off from main memory's page 2 (tr copies it to StartAt and goes here): the main memory
; but this code cleared (#5B00 on; the screen: the starts' CLS), the gate put (BASIC 48's start and ROM 0's write the
; streams -3..3 alone), the pages in the window from StartPages cleared (1: the program's alone; 2, 3: 0-7 but 2 and
; 5), then the mode's way (StartWay):
; - BASIC 48's (1, 2): its own start past the memory's test run from a copy here up to the editor (a clean BASIC 48:
;   no TR-DOS's variables, the program at #5CCB), the printer channel's output address, the piece and 2's PrOut2, and the first program
;   as a LOAD "" of a program's line would: the error return's word and STMT-RET's under it as the ROM's main loop
;   leaves them (#1300, #1B3D), FLAGS' bit 7 and ERR_NR as LINE-RUN's, CH_ADD on a #0D, PrOut with A 13;
; - BASIC 128's (3): ROM 0's image of #5B00 copied by its own numbers (its LD HL,nn: LD BC,nn at ROM0Image), JP Hook
;   at SwapEnd, the piece, then ROM 0's start past its LDIR from a copy up to its P-RAMT (ramtTail: Sinclair's), on
;   in ROM 0 with IY at ERR_NR: ROM 0 sets its variables, IM 1, EI; taken at its last call of ROM 1 (MenuCheck), its
;   rest, the menu passed, Tape Loader's work here (MenuSkip).
StartImage      equ $
        disp StartAt
Start
        xor a
        ld hl,Lent
        ld de,Lent+1
        ld bc,Start-Lent-1
        ld (hl),a
        ldir
        ld hl,startClear
        ld de,startClear+1
        ld bc,Window-startClear-1
        ld (hl),a
        ldir
        ld hl,StartGate
        ld de,Gate
        ld c,GateRoom
        ldir
        ld hl,StartPages
startPage
        ld a,(hl)
        inc hl
        ld bc,Port
        or a
        jr z,startWay
        out (c),a
        push hl
        ld hl,Window
        ld de,Window+1
        ld (hl),l               ;(0)
        ld bc,WindowSize-1
        ldir
        pop hl
        jr startPage
startWay
StartWay equ $+1
        jr start48              ;(tr's: start128 at 3)
        assert start128-StartWay-1 < 128
start48
start48Port equ $+1
        ld a,Home
        out (c),a
        ld hl,InitFrom
        ld de,initCopy
        ld bc,InitEditor-InitFrom
        ldir
        ex de,hl
        ld (hl),#C3             ;the editor's call: on here
        inc hl
start48Low equ $+1
        ld (hl),low start48Basic ;(tr's: startRom48)
        inc hl
start48High equ $+1
        ld (hl),high start48Basic
        ld a,#3F                ;as the ROM's start (#11D2)
        ld i,a
        ld a,7
        out (#FE),a
        ld hl,#FFFF             ;P-RAMT as the memory's test leaves it
        jp initCopy
start48Basic
        call CLS_LOWER          ;the copyright's line gone: the lower screen clean for the program's own screen
        ld hl,MAIN_4
        push hl                 ;the error return's word: SP was ERR_SP+2
        ld hl,STMT_RET
        push hl
        ld (iy+0),#FF           ;no error
        set 7,(iy+FLAGS-ERR_NR) ;a program runs
        ; TR-DOS can move CHANS. Keep the stream's offset and hook its RAM record.
        ld hl,(CHANS)
        ld bc,PrinterChannel
        add hl,bc
        ld de,(StartPrOut)
        ld (hl),e
        inc hl
        ld (hl),d
        call startPiece
        ld hl,StartProut
        ld de,Prout2At
        ld c,Prout2Size
        ldir
        call clear48Startup
        ld hl,CrAt
        ld (CH_ADD),hl
        ld a,13
StartPrOut equ $+1
        jp PrOut                ;(tr's: 2's PrOut2)
start128
        xor a
        out (c),a               ;ROM 0, page 0
        ld hl,(ROM0Image+4)     ;its LD HL,nn's: the image's place
        ld de,Lent
        ld bc,(ROM0Image+7)     ;its LD BC,nn's: its bytes
        ldir
        ld a,#C3
        ld hl,Hook
        ld (SwapEnd),a
        ld (SwapEnd+1),hl
        call startPiece
        ld hl,ROM0Image+11      ;past its LDIR to its P-RAMT, run from a copy
        ld de,initCopy
        ld bc,ROM0Ramt-ROM0Image-11
        ldir
        ld hl,ramtTail
        ld c,RamtTailSize
        ldir
        ld iy,ERR_NR
        ld sp,Lent+256-1
        jp initCopy
; ramtTail: the copy's end, Sinclair's P-RAMT and the way on into ROM 0. ProfROM has XOR A: RST 8: DB #98 there (its
; service, its RST 8 too): the service's work area is the RAM page 8, on the Scorpion the logic's page.
ramtTail
        ld hl,#FFFF
        jp ROM0Ramt+3
RamtTailSize    equ $-ramtTail
; startRom48: the ROM serves the tape: LOAD "": RUN in the edit line (RUN for a program saved with no line), run by the
; ROM's main loop. ProfROM's printer channel waits for a printer: LPRINT and a loader's names sent there go nowhere.
startRom48
        call clear48Startup
        ld hl,(CHANS)
        ld bc,PrinterChannel
        add hl,bc
        ld (hl),low RomReturn
        inc hl
        ld (hl),high RomReturn
        ld hl,(editLine)
        push hl
        ld bc,RomLineSize
        call MAKE_ROOM
        pop de
        ld hl,romLine
        ld bc,RomLineSize
        ldir
        jp MAIN_3
romLine
        db #EF,#22,#22,":",#F7
RomLineSize     equ $-romLine
startPiece
        ld hl,StartPiece
        ld de,PinAt
        ld bc,PieceSize
        ldir
        ret
; BASIC 48 has finished using the startup tables and the initialization copy.
clear48Startup
        ld hl,StartPages
        ld de,StartPages+1
        ld bc,startClear-StartPages-1
        ld (hl),0
        ldir
        ret
; MenuCheck: the hook's way till MenuSkip (3: this code untouched till then, BASIC 128 starting): A, HL the routine
; SWAP goes to, ROM 1 in; BASIC 128's start's last call of ROM 1, #0240's (StartProbe: the keyboard's probe, its
; result unused; the start's only call into #3Cxx, its others #1661 and #0D6B; tr's check: ROM 0's three spans, the
; RST 28 in them, not its word), goes to MenuSkip (before ProfROM's RST 8 at #0268 too). Its high byte alone: GMX's
; ProfROM 6.44 calls #3C10 there, its BASIC 128 Sinclair's in the spans but that byte (WUS's gmx644.rom, bank 12).
; Spoils A, F (the hook's POP AF puts them back).
MenuCheck
        cp high StartProbe
        jp nz,HookOut
        assert $ == MenuSkip
; MenuSkip: BASIC 128's start's rest but the copyright's line (#0243..#0267), its menu passed, Tape Loader's work as
; Sinclair 128's ROM 0 does it from the menu (#2717, #2831: the Scorpion's, KAY's and ProfROM's menus have no Tape
; Loader, its code overwritten: so they load from the tape under BASIC 128 too): the start's stack (#01A7's: the
; call's frames dropped), ROM 0 and page 0 (BANK_M as #0178's #1C64 left it), the hook's way here no more; DF_SZ,
; TV_FLAG's bit 5, page 7 and the stack #5BFF (OLDSP the start's: #1F45), #EC11, #EC0F, #2584 (#0265's #1F20 and
; #259F's #1F45 give the same); CHAN-OPEN 2 (the menu's), out of the menu (#EC0D's bit 1: #2584's, #2717 takes it
; off), Tape Loader's body (#2834..#284E): the line at the screen's foot, AT 0,0, then its end (#1AF1): LOAD "" in
; the edit line, run (its title bar left out). The end's first part (#1AF1..#1B04: the editor's mode, page 0 and the
; interpreter's stack, SET-MIN, room for 3 bytes) is done here, ROM 0 entered at #1B05: a ROM with no Tape Loader
; may hold other code there (the LEO's, its TR-DOS item's: BASIC 48 paged in mid-way).
MenuSkip
        di
        ld hl,(RAMTOP)
        inc hl
        ld sp,hl
        ld a,#CA
        ld (HookFar),a
        xor a
        ld (BANK_M),a
        ld bc,Port
        out (c),a
        ei
        ld (iy+DF_SZ-ERR_NR),2
        set 5,(iy+TV_FLAG-ERR_NR)
        ld hl,Lent+256-1
        ld (OLDSP),hl
        call SwapStack
        ld a,#38
        ld (EditorAttr1),a
        ld (EditorAttr2),a
        call EditorScreen
        ld a,2
        rst #28
        dw CHAN_OPEN
        ld hl,MenuFlags
        res 1,(hl)
        ld hl,TV_FLAG
        set 0,(hl)
        ld de,CancelText
        call PrintString
        res 0,(hl)
        set 6,(hl)
        ld a,7
        ld (EditorMode),a
        ld bc,0
        call PrintAt
        ld hl,EditorMode
        ld (hl),#FF
        call basicStack
        rst #28
        dw setMin
        ld hl,(editLine)
        ld bc,3
        rst #28
        dw MAKE_ROOM
        jp tapeLoaderCopy
StartPages
        db Home,0,0,0,0,0,0     ;(tr's: 2, 3: #10, #11, #13, #14, #16, #17, 0)
; The preparer fills these before launching, past the stored image.
StartGate       equ $
StartPiece      equ StartGate+GateRoom
StartProut      equ StartPiece+PieceSize
StartEnd        equ StartProut+Prout2Size
initCopy        equ StartEnd    ;(BASIC 48's start's copy, run there)
startClear      equ initCopy+InitEditor-InitFrom+3
        assert startClear < Window
        ent
StartSize       equ StartEnd-Start
StartAtImage    equ StartImage-Start ;(an address there plus this: its place in the plugin)

        endmodule
