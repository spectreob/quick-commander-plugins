; SPDX-License-Identifier: MIT (see LICENSE)
;
; A converter keeps a prefix in its own RAM and moves the rest of the input already in pages
; to the end of its available pages. FnRead starts beyond that input. Output starts in page 0. Once it reaches the
; moved input, a file on a medium is read from there on; input without a backing file ends the listing.
ListingWindow   equ #C000
listingWindowSize equ #4000
ListingPrefixSize equ #3000
ListingReadSize equ #400

; IX is the file block. DE returns the output cursor.
ListingOpen
        ld (listingFile),ix
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld (listingRemain),hl
        ld a,(ix+plugin.BlockLength+2)
        ld (listingRemain+2),a
        ld a,1
        call HasPages
        ld a,1
        jr c,listingPagesSet
        ld a,h
        or a
        ld a,4
        jr nz,listingPagesSet
        ld a,l
        cp 4
        jr c,listingPagesSet
        ld a,4
listingPagesSet
        ld (listingPages),a
        ld hl,(listingRemain)
        ld bc,listingWindowSize
        ld a,(FileEsx)
        cp plugin.InPages
        jr nz,listingLocalLimit
        ld a,(listingPages)
        rrca
        rrca
        and #C0
        ld b,a
        jr nz,listingLocalLimit
        ld bc,#FFFF
listingLocalLimit
        ld a,(listingRemain+2)
        or a
        jr nz,listingUseLocalLimit
        sbc hl,bc
        add hl,bc
        jr c,listingLocalReady
listingUseLocalLimit
        ld h,b
        ld l,c
listingLocalReady
        push hl
        ld bc,ListingPrefixSize
        or a
        sbc hl,bc
        jr nc,listingCopyPrefix
        pop bc
        push bc
listingCopyPrefix
        ld hl,ListingWindow
        ld de,ListingPrefix
        ldir
        pop hl
        ld bc,ListingPrefixSize
        or a
        sbc hl,bc
        jr c,listingStart
        jr z,listingStart
        ld b,h
        ld c,l                  ;bytes after the saved prefix
        dec hl
        inc h                   ;round up to whole input blocks
        ld a,h
        ld (listingTailBlocks),a
        ld h,a
        add a,ListingPrefixSize/256
        ld (listingDiskBlock),a ;the first block of a file past the input in the pages
        ld l,0
        ld a,(listingPages)
        rrca
        rrca
        and #C0
        ld d,a
        ld e,0
        ex de,hl
        or a
        sbc hl,de
        ld a,h
        ld (listingTailBlock),a
        ex de,hl
        ld hl,ListingPrefixSize
        call Backward
listingStart
        xor a
        call PageIn
        ld de,ListingWindow
        ret

; Read a byte in A. CF at the end. Keeps BC, DE, HL.
ListingByte
        push bc
        push de
        push hl
        ld hl,listingRemain
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        scf
        jr z,listingReadBack
        ld hl,(listingRemain)
        ld a,h
        or l
        dec hl
        ld (listingRemain),hl
        jr nz,listingTake
        ld hl,listingRemain+2
        dec (hl)
listingTake
        ld hl,(listingInput)
        ld a,(listingInputEnd)
        cp h
        call z,listingRefill
        ld a,(hl)
        inc hl
        ld (listingInput),hl
        or a
listingReadBack
        pop hl
        pop de
        pop bc
        ret

listingRefill
        ld hl,listingTailBlocks
        ld a,(hl)
        or a
        jr z,listingDiskRead
        dec (hl)
        ld hl,listingTailBlock
        ld a,(hl)
        inc (hl)
        ld h,a
        ld l,0
        ld de,Bounce
        ld bc,256
        call Fetch
        ld a,(listingPage)
        call PageIn
        ld a,high Bounce+1
        jr listingRefilled
listingDiskRead
        ld a,(FileEsx)
        cp plugin.InPages
        jp z,ListingInvalid
        ld hl,(listingDiskBlock)
        ld d,high Bounce
        ld bc,ListingReadSize
        ld a,plugin.FnRead
        call plugin.Call
        jr c,listingReadError
        ld a,b
        or c
        jr z,listingReadError
        ld (listingDiskBlock),hl
        dec bc
        ld a,b
        add a,high Bounce+1
listingRefilled
        ld (listingInputEnd),a
        ld hl,Bounce
        ret
listingReadError
        ld sp,(ListingStack)
        ld a,plugin.ReasonError
        jp plugin.Exit

; Append A, keeping A, BC, HL and carry. DE points at the next output byte.
ListingPut
        ld (de),a
        inc e
        ret nz
        push af
        push hl
        inc d
        jr nz,listingCheckTail
        ld a,(listingPage)
        inc a
        ld hl,listingPages
        cp (hl)
        jr nc,listingFull
        ld (listingPage),a
        ld d,high ListingWindow
        call PageIn
listingCheckTail
        ld a,(listingTailBlocks)
        or a
        jr z,listingPutBack
        ld a,(listingPage)
        rrca
        rrca
        and #C0
        add a,d
        sub high ListingWindow
        ld hl,listingTailBlock
        cp (hl)
        jr z,listingTailReached
listingPutBack
        pop hl
        pop af
        ret
listingTailReached
        ld a,(FileEsx)
        cp plugin.InPages
        jr z,listingCut
        ld hl,listingTailBlocks
        ld a,(listingDiskBlock)
        sub (hl)
        ld (listingDiskBlock),a ;the first of its blocks not taken yet
        ld (hl),0
        jr listingPutBack
listingFull
        ld de,#FFFF             ;leave a valid length even when four pages were filled
listingCut
        ld a,d
        cp high ListingWindow
        jr nz,listingCutAt
        ld hl,listingPage       ;the note belongs to the preceding page
        dec (hl)
        ld a,(hl)
        call PageIn
        ld de,#FFFF
listingCutAt
        ld hl,-listingNoteLength
        add hl,de
        ex de,hl
        ld hl,listingNote
        ld bc,listingNoteLength
        ldir
        ld sp,(ListingStack)
        jr ListingDone
listingNote
        db 13,"Too long.",13
listingNoteLength equ $-listingNote

ListingDone
        ld a,(listingPage)
        rrca
        rrca
        and #C0
        add a,d
        sub high ListingWindow
        ld b,a
        ld c,e
        xor a
        call PageIn
        ld ix,(listingFile)
        ld (ix+plugin.BlockExtension),'T'
        ld (ix+plugin.BlockExtension+1),'X'
        ld (ix+plugin.BlockExtension+2),'T'
        ld (ix+plugin.BlockLength),c
        ld (ix+plugin.BlockLength+1),b
        ld (ix+plugin.BlockLength+2),0
        ld a,plugin.ReasonAs
        jp plugin.Exit
ListingNotMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
ListingInvalid
        ld hl,listingInvalidText
        ld a,plugin.ValError
        call plugin.Put
        jp listingReadError
listingInvalidText
        db "Invalid listing","."+#80

listingFile     dw 0
listingRemain   ds 3
ListingStack    dw 0
listingPages    db 0
listingPage     db 0
listingTailBlock db 0
listingTailBlocks db 0
listingInput    dw ListingPrefix
listingInputEnd db high ListingPrefixEnd
listingDiskBlock dw 0

        include "../common/pages.asm"
        include "../common/move.asm"
