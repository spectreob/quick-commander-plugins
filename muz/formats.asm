; SPDX-License-Identifier: MIT (see LICENSE)
;
; Standalone modules in a type m file. Each check starts at Window; the offsets it follows must be within
; formatLimit, the actual bytes of the file in the window. A match also has to pass the player's header check.
moduleAtStart
        ld hl,(windowEnd)
        ld de,-Window
        add hl,de
        ld (formatLimit),hl
        ld de,12                ;the shortest fixed header (SQT)
        or a
        sbc hl,de
        jp c,scanText
        call checkSqt
        ld hl,Window
        call c,CheckSqtHeader
        jr c,sqtFound
        call checkAsc
        call c,CheckAscHeader
        ld a,KindAsc
        jr c,formatFound
        call checkStc
        ld hl,(formatLimit)
        call c,CheckStcHeader
        ld a,KindStc
        jr c,formatFound
        call checkStp
        call c,CheckStpHeader
        ld a,KindStp
        jr c,formatFound
        call checkPsc
        call c,CheckPscHeader
        ld a,KindPsc
        jr c,formatFound
        call checkPt1
        call c,CheckPt1Header
        jp nc,scanText
        ld a,KindPt1
formatFound
        ld (kind),a
        ld bc,(formatLimit)
        jp give

sqtFound
        ld a,KindSqt
        ld (kind),a
        ld hl,Window
        ld (moduleAt),hl
        ld bc,(Window)          ;SQT's size word: the first module's length
        ld hl,(lengthBlocks)
        ld a,h
        or a
        jp nz,give              ;more than 65535 bytes: only the first module
        ld h,l
        ld a,(lengthLow)
        ld l,a
        sbc hl,bc
        ld de,12+16             ;room for a second header and the footer
        or a
        sbc hl,de
        jp c,give
        ld a,(paged)
        or a
        jp nz,pagedGive
        call readPairPages      ;the footer may be in a later 16K
        jp z,pagedGive
        jp give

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
        jp c,wrongFormat
        add hl,de
        ld de,(Window)
        add hl,de
        jp c,wrongFormat
        ld de,16
        add hl,de
        jr c,wrongFormat
        ex de,hl
        ld hl,(rest)
        or a
        sbc hl,de
        jr c,wrongFormat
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

; SQT: size, then the table addresses in order. The samples' table follows the size and addresses, so its address
; less 10 is the module's base (zero for a relocated file). Each position needs seven bytes.
checkSqt
        ld hl,(Window)
        ld de,19
        or a
        sbc hl,de
        jr c,wrongFormat
        ld hl,(formatLimit)
        ld de,(Window)
        or a
        sbc hl,de
        jr c,wrongFormat
        ld hl,(Window+2)
        ld de,10
        or a
        sbc hl,de
        jr c,wrongFormat
        ld b,h
        ld c,l                  ;the module's base
        ld hl,(Window+2)
        ld de,(Window+4)
        or a
        sbc hl,de
        jr nc,wrongFormat
        ex de,hl
        ld de,(Window+6)
        or a
        sbc hl,de
        jr nc,wrongFormat
        ex de,hl
        ld de,(Window+8)
        or a
        sbc hl,de
        jr nc,wrongFormat
        ld hl,(Window+10)
        or a
        sbc hl,de
        jr c,wrongFormat        ;loop before the list
        ld hl,(Window+10)
        or a
        sbc hl,bc
        ld de,6
        add hl,de
        jr c,wrongFormat
        ld de,(Window)
        or a
        sbc hl,de
        ret                     ;the loop's whole position inside the first module

wrongFormat
        or a
        ret

; ASC1 and ASC0: the patterns follow the positions (and the optional 63-byte title). The samples and ornaments
; have 32 offsets each. Both tables start with an offset of 64, to their first entry's data.
checkAsc
        ld a,(Window)
        or a
        ret z
        ld ix,Window+2
        ld b,9
        call ascVersion
        ret c
        dec ix
        ld b,8
ascVersion
        ld a,(ix+6)             ;position count
        or a
        ret z
        ld l,a
        ld h,0
        ld e,b
        ld d,h
        add hl,de
        ld e,(ix)
        ld d,(ix+1)
        sbc hl,de
        jr z,ascTables
        ld de,63
        add hl,de
        ld a,h
        or l
        ret nz
ascTables
        ld l,(ix+2)
        ld h,(ix+3)             ;sample table
        ld e,(ix)
        ld d,(ix+1)
        or a
        sbc hl,de
        jr c,wrongFormat
        jr z,wrongFormat
        add hl,de
        call ascTable
        ret nc
        ld l,(ix+4)
        ld h,(ix+5)             ;ornament table
        ld e,(ix+2)
        ld d,(ix+3)
        or a
        sbc hl,de
        jr c,wrongFormat
        ld de,64
        sbc hl,de
        jr c,wrongFormat
        ld l,(ix+4)
        ld h,(ix+5)
ascTable
        push hl
        ld de,64
        add hl,de
        jr c,ascTableEnd
        call offsetIn
        jr nc,ascTableEnd
        pop hl
        ld de,Window
        add hl,de
        ld a,(hl)
        cp 64
        jr nz,wrongFormat
        inc hl
        ld a,(hl)
        sub 1
        ret                     ;CF when the high byte is zero
ascTableEnd
        pop hl
        jp wrongFormat

; STC: sample data starts at 27. The ornaments start just after the counted two-byte positions. There is room for
; ornament zero (33 bytes), then at least one pattern (number and three channel offsets).
checkStc
        ld a,(Window)
        or a
        ret z
        ld hl,(Window+1)
        ld de,27
        sbc hl,de
        jp c,wrongFormat
        add hl,de
        call offsetIn
        ret nc
        ld de,Window
        add hl,de
        ld a,(hl)               ;positions less one
        ld c,a
        ld b,0
        inc bc
        inc hl
        add hl,bc
        jp c,wrongFormat
        add hl,bc
        jp c,wrongFormat
        ld de,-Window
        add hl,de
        ld de,(Window+3)
        or a
        sbc hl,de
        jp nz,wrongFormat
        ld hl,(Window+5)
        or a
        sbc hl,de
        jp c,wrongFormat
        ld bc,33
        sbc hl,bc
        jp c,wrongFormat
        ld hl,(Window+5)
        ld de,6
        add hl,de
        jp c,wrongFormat
        jp offsetIn

; STP: positions followed by the pattern, ornament and sample tables, then the file's end. The loop is a
; position number, and the pattern table starts immediately after all position entries.
checkStp
        ld a,(Window)
        or a
        ret z
        ld hl,(Window+1)
        ld de,10
        sbc hl,de
        jr c,stpBad
        add hl,de
        call wordIn
        ret nc
        ld de,Window
        add hl,de
        ld a,(hl)
        ld c,a
        ld b,0
        inc hl
        ld a,(hl)
        cp c
        jr nc,stpBad
        inc hl
        add hl,bc
        jr c,stpBad
        add hl,bc
        jr c,stpBad
        ld de,-Window
        add hl,de
        ld de,(Window+3)
        or a
        sbc hl,de
        jr nz,stpBad
        ld hl,(Window+5)
        or a
        sbc hl,de
        jr c,stpBad
        ld bc,6                 ;at least one three-channel pattern
        sbc hl,bc
        jr c,stpBad
        ld hl,(Window+7)
        ld de,(Window+5)
        or a
        sbc hl,de
        jr c,stpBad
        jr z,stpBad
        add hl,de
        jp wordIn
stpBad
        jp wrongFormat

; PSC: the compiler's signature, at least one position and an end marker pointing back to a position.
checkPsc
        ld hl,#4D
        call offsetIn
        ret nc
        ld hl,Window
        ld de,PscHeaderId
        ld b,PscHeaderIdLength
pscIdByte
        ld a,(de)
        cp (hl)
        jr nz,stpBad
        inc hl
        inc de
        djnz pscIdByte
        ld hl,(Window+PscHeaderPositions)
        ld de,#4C
        or a
        sbc hl,de
        jr c,stpBad
        add hl,de
        call wordIn
        ret nc
        inc hl                  ;first position's row count (the second byte)
        ld de,Window
        add hl,de
        ld a,(hl)
        inc a
        jr z,stpBad
        ld de,-Window
        add hl,de
pscNext
        ld de,8
        add hl,de
        push hl
        inc hl
        inc hl
        call offsetIn
        pop hl
        ret nc
        ld de,Window
        add hl,de
        ld a,(hl)
        inc a
        jr z,pscLoop
        ld de,-Window
        add hl,de
        jr pscNext
pscLoop
        push hl
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)               ;loop position's offset
        ld hl,(Window+PscHeaderPositions)
        ex de,hl
        or a
        sbc hl,de
        jr c,pscBad
        ld a,l
        and 7
        jr nz,pscBad
        add hl,de
        ld de,Window+1
        add hl,de
        jr c,pscBad
        pop de                  ;end marker
        or a
        sbc hl,de
        ret
pscBad
        pop hl
        jp wrongFormat

; PT1: positions end in #FF immediately before the pattern table. The loop and the patterns used by every
; position must fit in their tables.
checkPt1
        ld hl,#64
        call offsetIn
        ret nc
        ld hl,(Window+#43)
        ld de,#64
        or a
        sbc hl,de
        jr c,pt1Bad
        ld a,h
        or a
        ret nz
        or l
        ret z
        ld b,l
        ld a,(Window+2)
        cp b
        jr nc,pt1Bad
        add hl,de
        call offsetIn
        ret nc
        ld hl,Window+#63
        ld c,0
pt1Position
        ld a,(hl)
        bit 7,a
        jr nz,pt1Bad
        cp c
        jr c,pt1PositionNext
        ld c,a
pt1PositionNext
        inc hl
        djnz pt1Position
        ld a,(hl)
        inc a
        jr nz,pt1Bad
        inc bc                  ;highest pattern plus one
        ld h,b
        ld l,c
        add hl,hl
        add hl,bc
        add hl,hl
        ld de,(Window+#43)
        add hl,de
        dec hl
        jr offsetIn
pt1Bad
        jp wrongFormat

; CF if the word at offset HL (wordIn) or the byte there (offsetIn) fits. Keep HL, BC; DE is the limit.
wordIn
        ld a,h
        cp #40
        jp nc,wrongFormat
        inc hl
        call offsetIn
        dec hl
        ret
offsetIn
        ld de,(formatLimit)
        or a
        sbc hl,de
        add hl,de
        ret

formatLimit
        dw 0
