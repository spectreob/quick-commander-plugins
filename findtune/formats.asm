; SPDX-License-Identifier: MIT (see LICENSE)
;
; Modules at the start of a file of a type alone (C, m, s, a, p, Y). Each structure check (../common/*-structure.asm, the
; players' too) starts at Window; the offsets it follows must be within StructureLimit, the actual bytes of the file in
; the window. A match also has to pass the player's header check; Fast Tracker's its text alone (the FTC plugin checks
; its positions and patterns).
moduleAtStart
        ld hl,(windowEnd)
        ld de,-Window
        add hl,de
        ld (StructureLimit),hl
        ld de,12                ;the shortest fixed header (SQT)
        or a
        sbc hl,de
        jr c,formatMiss
        ld hl,Window
        ld de,ftcText
        ld b,ftcTextLength
ftcByte
        ld a,(de)
        cp (hl)
        jr nz,ftcNot
        inc hl
        inc de
        djnz ftcByte
        ld a,KindFtc
        jr formatFound
ftcNot
        call CheckSqtStructure
        ld hl,Window
        call c,CheckSqtHeader
        jr c,sqtFound
        call checkAsc
        jr c,formatFound
        call checkStc
        jr c,formatFound
        call checkStp
        jr c,formatFound
        call CheckPscStructure
        call c,CheckPscHeader
        ld a,KindPsc
        jr c,formatFound
        call CheckPt1Structure
        call c,CheckPt1Header
        jr nc,formatMiss
        call tryPlayer
        ld a,KindPt1
formatFound
        ld (kind),a
        ld bc,(StructureLimit)
        jp give
formatMiss
        call tryPlayer
        ld a,(codeType)
        or a
        jp nz,notMineExit       ;type C has already been scanned for PT modules
        jp scanText
checkAsc
        call CheckAscStructure
        call c,CheckAscHeader
        ld a,KindAsc
        ret
checkStc
        call CheckStcStructure
        ld hl,(StructureLimit)
        call c,CheckStcHeader
        ld a,KindStc
        ret
checkStp
        call CheckStpStructure
        call c,CheckStpHeader
        ld a,KindStp
        ret

ftcText
        db "Module: "
ftcTextLength   equ $-ftcText

sqtFound
        ld a,KindSqt
        ld (kind),a
        ld hl,Window
        ld (moduleAt),hl
        ld bc,(Window)          ;SQT's size word: the first module's length
        ld hl,(lengthBlocks)
        ld a,h
        or a
        jp nz,giveSqtChecked              ;more than 65535 bytes: only the first module
        ld h,l
        ld a,(lengthLow)
        ld l,a
        sbc hl,bc
        ld de,12+16             ;room for a second header and the footer
        or a
        sbc hl,de
        jp c,giveSqtChecked
        ld a,(paged)
        or a
        jp nz,pagedGive
        call readPairPages      ;the footer may be in a later 16K
        jp z,pagedGive
        jp giveSqtChecked

; For code files the size of a standalone SQT must account for the file, apart from sector padding.
; A checked pair goes to give directly.
giveSqtChecked
        ld a,(codeType)
        or a
        jp z,give
        ld hl,(lengthBlocks)
        ld a,h
        or a
        jr nz,sqtMiss
        ld h,l
        ld a,(lengthLow)
        ld l,a
        sbc hl,bc
        ld a,h
        or a
        jp z,give
sqtMiss
        jp formatMiss

; sqtPairEnd: the size in each module's own header locates the footer, including on disks where the recorded
; length is rounded to a sector. CF if that footer fits the file, with its end in HL and rest.
sqtPairEnd
        ld hl,(Window)
        ld bc,2
        ld de,Bounce
        call Fetch
        xor a
        call PageIn
        ld hl,(Bounce)          ;second module's size
        ld de,12
        or a
        sbc hl,de
        jp c,StructureBad
        add hl,de
        ld de,(Window)
        add hl,de
        jp c,StructureBad
        ld de,16
        add hl,de
        jp c,StructureBad
        ex de,hl
        ld hl,(rest)
        or a
        sbc hl,de
        jp c,StructureBad
        ld a,h
        or a
        ret nz                  ;more than a sector's padding
        ld a,l
        or a
        jr z,sqtEndFits
        ld a,(lengthLow)
        or a
        ret nz                  ;a partial sector's length already given explicitly
sqtEndFits
        ex de,hl
        ld (rest),hl
        scf
        ret
