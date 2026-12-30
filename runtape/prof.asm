; SPDX-License-Identifier: MIT (see LICENSE)
;
; The tape through ProfROM, a Scorpion's or a GMX's ROM: its BASIC 48 reads the blocks of a TAP or a TZX of a FAT32
; partition itself wherever a program calls the ROM's loader, a tape of any length, and writes a program's SAVE to
; the file's end. The ROM keeps the tape in its settings: it is in till another takes its place or QC takes it out.
; QC has checked the ROM and its memory page before it says that a card mounts a tape (PanelCanTape with no esxDOS's
; tape panel). The ROM has no blocks of other timings than #10 and #11 in a TZX.
profByName      equ 8|4         ;the tape by its name
profOfSettings  equ #80|4       ;the tape the settings have
profLoad        equ #0562       ;LD-BYTES past its start
profHook        equ #0568       ;in it: RST 8, DB #94 in ProfROM, the block asked of its service
profHookCall    equ #94
profHeader      equ 17          ;the first block's bytes compared at most

; profAlone: CF if the ROM is ProfROM and QC has no esxDOS's tape panel. A: PanelsCan's bits then. Spoils BC, DE, HL.
profAlone
        ld a,(profHook)
        xor profHookCall
        ret nz                  ;(NC)
        ld hl,profPanels
        ld a,plugin.ValPanels
        call plugin.Get
        ld a,(profPanels+plugin.PanelsCan)
        bit 4,a
        assert plugin.PanelCanTapePanel == 1<<4
        ret nz                  ;(NC)
        scf
        ret

; profTape: the file in the ROM's tape, then its program run from the block of ValEntry. Back, everything as before it,
; if the ROM can't or the tape's loader takes the ROM away (profPlus): the program runs from the pages. fileLen the
; file's length.
profTape
        call profAlone
        ret nc
        and plugin.PanelCanTape
        jr z,profNoMount
        call profPlus
        ret z
        call profWalk
        jr c,profRefused
        call profIn
        jr c,profRefused
        call profPassed
        jp esxProbe
profNoMount
        call ProfStorage
        ret c
        ld a,c
        cp ProfHard2
        ret nz
        ld hl,ProfCopyToHD1
        jp failedText
profRefused
        xor a                   ;the walk's traces
        ld (tzxKind),a
        ld (inHave),a
        ld h,a
        ld l,a
        ld (pos),hl
; profPlus: Z if the loader, in the file's first 16K, writes 4 to #1FFD: a +3's ROM of BASIC 48 with bit 4 of #7FFD. On
; a Scorpion and a GMX BASIC 48 is not there past it; the calls of its loader the pages serve with no ROM. Spoils all.
profPlus
        xor a
        call page
        call fileRest
        ld bc,pageBytes
        ex de,hl
        call z,bcAtMost
        ld de,codePlus
        jp esxText
codePlus        db #FD,#1F,#3E,#04,#ED ;LD BC,#1FFD: LD A,4: OUT (C),A but the ends
; profLoaded: the file's first 16K in page 0, as QC gives them.
profLoaded
        ld hl,0
        ld (pos+2),hl
        ld (inStart),hl
        ld bc,pageBytes
        ld d,l
        ld a,plugin.FnRead
        call plugin.Call
        ret nc
        jp failed

; profAttached: the tape QC has put in the ROM (InTape) at its program's block; its length is not known.
profAttached
        ld hl,-1
        ld (fileLen),hl
        ld (fileLen+1),hl
        call profAgain
        call profLoaded
; profPassed: the ROM's tape, now at its start, at the block of ValEntry: the ROM looks for a block by its flag, so each
; block before it is read (a byte of it) by its own.
profPassed
        ld a,1
        ld (profServes),a
        ld a,plugin.ValEntry
        call get
        ld a,h
        or l
        ret z
        push hl
        call profRewind
        pop hl
profPass
        push hl
profPassNext
        call block
        jr c,profPassEnd
        push af
        call posNext
        pop af
        jr z,profPassNext       ;no data
        ld a,(step)
        add a,low hdr
        ld l,a
        ld h,high hdr
        ld a,(hl)
        ld ix,profBuffer
        ld de,1
        call profBlock
        pop hl
        dec hl
        ld a,h
        or l
        jr nz,profPass
        ld hl,(pos+1)           ;the program's own blocks are looked at, not those before it
        ld (esxFrom),hl
        ld a,(pos)
        ld (esxFromLow),a
        ret
profPassEnd
        pop hl
        ret

; profWalk: the first block of data known: its flag and up to profHeader bytes in profFirst, as many in profBytes. CF:
; none, or a TZX has blocks the ROM does not play (#12-#15, #18, #19).
profWalk
        call profRewind
profWalkNext
        call block
        jr c,profWalked
        jr z,profWalkOn         ;no data
        ld a,(profBytes)
        or a
        jr nz,profWalkOn        ;(the first alone)
        ld hl,(dataSize)
        ld bc,-2
        add hl,bc
        jr nc,profWalkOn
        ld b,h
        ld c,l
        ld de,profHeader
        call bcAtMost
        ld a,c
        ld (profBytes),a
        ld a,(step)
        add a,low hdr
        ld l,a
        ld h,high hdr
        ld de,profFirst
        ld bc,1+profHeader
        ldir
profWalkOn
        call posNext
        ld a,(tzxKind)
        or a
        jr z,profWalked         ;a TAP: its first block is enough
        ld a,(hdr)
        sub #12
        cp #15+1-#12
        ret c
        sub #18-#12
        cp #19+1-#18
        jr nc,profWalkNext
        ret
profWalked
        ld a,(profBytes)
        cp 1                    ;CF: none
        ret

; profRewind: the blocks' walk at the file's start, its first 16K in page 0 or read there by the walk.
profRewind
        xor a
        ld (inputPage),a
        ld h,a
        ld l,a
        ld (pos),hl
        ld (pos+2),hl
        ld hl,(inStart)
        ld a,h
        or l
        call nz,profLoaded
        call inputSet
        ld de,tzxText
        ld b,tzxSignature-2
        call fileBegins
        ret nz
        ld a,tzxSignature
        ld (pos),a
        ld (tzxKind),a
        ret

; profIn: the file in the ROM's tape: found among the ROM's devices by its name, its first block compared. CF: not
; there, the ROM's tape is what it was.
profIn
        ld ix,(blockAt)
        call ProfNamed
        ret c
        call ProfSourceDevices
profDevice
        ld a,(hl)
        or a
        jr z,profNotIn
        inc hl
        ld (ProfUnit),a
        ld a,"0"
profPart
        ld (ProfPartition),a
        push hl
        ld b,ProfNoSettings
        call ProfMounted
        call nc,profSame
        call nc,ProfSave        ;the settings written: the tape is in after a reset too
        pop hl
        ret nc
        ld a,(ProfPartition)
        inc a
        cp "0"+ProfParts
        jr nz,profPart
        jr profDevice
profNotIn
        call profAgain
        scf
        ret
; profAgain: the tape the settings have, at its start.
profAgain
        ld a,profOfSettings
        ld b,ProfNoSettings
        jr profCall
; ProfMounted: ProfDisk in the ROM's tape, at its start, B the call's flags. CF: the ROM has not found it. Spoils all.
ProfMounted
        ld a,profByName
profCall
        ld de,ProfDisk
        ld c,ProfMount
        rst 8
        db ProfBios
        jp ProfBack

; profSame: CF if the first block of the ROM's tape is not the file's.
profSame
        ld a,(profBytes)
        ld e,a
        ld d,0
        ld ix,profBuffer
        ld a,(profFirst)
        call profBlock
        ld hl,profBuffer
        ld de,profFirst+1
        ld a,(profBytes)
        ld b,a
profSameByte
        ld a,(de)
        cp (hl)
        scf
        ret nz
        inc de
        inc hl
        djnz profSameByte
        or a
        ret
; profBlock: the ROM's LD-BYTES: the tape's next block of the flag A, DE bytes of it to IX. Spoils all.
profBlock
        scf
        ex af,af'
        di
        call profLoad
        ei
        jp ProfBack

; profStart48: a program with no 128K code: BASIC 48, the ports of the 128K closed but for a BASIC loader that pages by
; itself (esxBasic).
profStart48
        call esxClosed
profPort equ $+1
        ld a,basicPage|#20
        ld (tapestub.start48Port+tapestub.StartAtImage),a
        ld hl,tapestub.startRom48
        ld a,l
        ld (tapestub.start48Low+tapestub.StartAtImage),a
        ld a,h
        ld (tapestub.start48High+tapestub.StartAtImage),a
        jp launch

profBytes       db 0            ;profFirst's bytes past the flag, 0 not known yet
profServes      db 0            ;1: the ROM has the tape for the program
profFirst       ds 1+profHeader
profBuffer      ds profHeader
        include "../common/profrom.asm"
