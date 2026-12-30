; SPDX-License-Identifier: MIT (see LICENSE)
;
; ALASM 4.x source to ACEdit-coloured text. Conversion and token table by Znahar and Spectre.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module alasm

Window          equ #C000
WindowSize      equ #4000
HeaderLength    equ AlasmHeaderLength
PrefixSize      equ #3000       ;keep the start of the input outside the output pages
ReadSize        equ #400
StackRoom       equ 96

        org plugin.At
        pluginHeader Size,plugin.KindView,0,0,0,0
Start
        assert Start == plugin.Entry
        ld (fileBlock),ix
        ld (entryStack),sp
        call AlasmStreamHeader
        jp nz,notMine
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        ld (sourceRemaining),bc
        ld a,(ix+plugin.BlockLength+2)
        ld (sourceRemaining+2),a
        or a
        jr nz,largeInput
        ld hl,Window-1
        add hl,bc
        jr c,largeInput
        ld a,(hl)
        or a
        jr nz,notMine
        ld hl,Window+HeaderLength
        ld de,HeaderLength
        ex de,hl
        or a
        sbc hl,bc               ;remaining input after header, expressed as a negative offset
        ex de,hl
scanLine
        ld a,(hl)
        or a
        jr z,valid
        push bc
        ld c,a
        ld b,0
        add hl,bc
        ex de,hl
        add hl,bc
        ex de,hl
        pop bc
        jr nc,scanLine
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

largeInput
        ld a,1
        ld (largeSource),a
        ld bc,PrefixSize+1       ;the file continues beyond the original window
        jr valid

        include "../common/alasm-header.asm"

valid
        push bc
        ld a,plugin.ValPages
        call plugin.Get
        ld a,1
        jr c,capPages
        ld a,h
        or a
        ld a,l
        jr z,capPages
        ld a,4
capPages
        cp 4
        jr c,pagesSet
        ld a,4
pagesSet
        ld (outputPages),a
        pop bc
        ld hl,-PrefixSize-1
        add hl,bc
        inc hl
        jr nc,copyPrefix
        push hl                 ;the tail's length
        ld bc,PrefixSize
        call keepPrefix
        pop bc
        ld a,(largeSource)
        or a
        jr nz,tryReadTail
        ld a,(outputPages)
        dec a
        jr nz,moveTailBytes     ;all input is already loaded and fits above the output's first page
tryReadTail
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr z,moveTail
        ld a,1
        ld (streamInput),a
moveTail
        ld a,(largeSource)
        or a
        jr z,moveTailBytes      ;a short file's tail is already in memory as a fallback
        ld a,(streamInput)
        or a
        jr z,movePagedTail
        call readBlock          ;without a local tail, decline before overwriting the input on failure
        jp c,notMine
        jr tables
movePagedTail
        ld hl,(sourceRemaining)
        ld bc,PrefixSize
        or a
        sbc hl,bc
        ld b,h
        ld c,l
moveTailBytes
        ld a,(outputPages)
        rrca
        rrca
        and #C0
        ld h,a
        ld l,0
        or a
        sbc hl,bc
        ld l,0                  ;the tail on whole 256-byte boundaries
        ld a,h
        ld (sourceHigh),a
        inc a
        push bc
        dec bc
        add a,b
        pop bc
        ld (sourceEnd),a
        ld a,#FF
        ld (sourcePending),a
        ex de,hl
        ld hl,PrefixSize
        call Backward
        jr tables
copyPrefix
        call keepPrefix

tables
        ld hl,(sourceRemaining)
        ld de,HeaderLength
        or a
        sbc hl,de
        ld (sourceRemaining),hl
        jr nc,prefixReady
        ld hl,sourceRemaining+2
        dec (hl)
prefixReady
        xor a
        call PageIn
        call BuildTokenTable
        ld hl,Prefix+HeaderLength
        ld de,Window
        jp ConvertLine

keepPrefix
        ld hl,Window
        ld de,Prefix
        ldir
        ret

; The source pointer advances by 256 bytes. Consume the saved prefix, then use an input chunk or the
; source tail kept in the output pages. AF, BC and DE belong to the converter.
SourceNext
        push af
        inc h
        ld a,(streamInput)
        or a
        jr z,sourceSingleBlock
        ld a,(streamEnd)
        cp h
        jr nz,sourceReady
        ld hl,sourceRemaining
        ld a,(hl)
        inc hl
        or (hl)
        inc hl
        or (hl)
        jr z,sourceAtBounce     ;the end marker was exactly on a block boundary
        push bc
        push de
        call readBlock
        jr c,readFailed
        pop de
        pop bc
        jr sourceAtBounce
readFailed
        ld a,(sourceHigh)
        or a
        jr z,readError
        ld a,(sourcePending)
        or a
        jr z,discardOverwrittenTail
        xor a
        ld (streamInput),a
        jr savedRefill
discardOverwrittenTail
        pop de                  ;keep just the text already produced from the prefix
        jp cutAtCollision
sourceAtBounce
        ld hl,Bounce
sourceReady
        pop af
        ret
sourceSingleBlock
        ld a,h
        cp high PrefixEnd
        jr z,sourceRefill
        cp high (Bounce+256)
        jr nz,sourceReady
sourceRefill
        ld a,(sourcePending)
        or a
        jr z,sourceAtBounce
        push bc
        push de
savedRefill
        ld hl,sourceHigh
        ld a,(hl)
        inc (hl)
        push af
        ld a,(sourceEnd)
        cp (hl)
        jr nz,lastSource
        xor a
        ld (sourcePending),a
lastSource
        pop af
        ld h,a
        ld l,0
        ld de,Bounce
        ld bc,256
        call Fetch
        ld a,(outputPage)
        call PageIn
        pop de
        pop bc
        pop af
        ld hl,Bounce
        ret

; Read an input block into the plugin's memory, leaving the output page in place.
readBlock
        ld hl,(streamBlock)
        ld d,high Bounce
        ld bc,ReadSize
        ld a,plugin.FnRead
        call plugin.Call
        ret c
        ld a,b
        or c
        scf
        ret z
        ld (streamBlock),hl
        dec bc
        ld a,b
        add a,high Bounce+1
        ld (streamEnd),a
        ld hl,0
        ld (sourceHigh),hl      ;the stream is open, drop the local fallback
        xor a
        ret
readError
        ld a,plugin.ReasonError
        jp plugin.Exit

; A nonzero line length includes its length byte. Keep at least the end marker after a line.
CheckSourceLine
        push af
        ld c,a
        or a
        jr nz,sourceCount
        inc c
sourceCount
        ld b,0
        push hl
        ld hl,(sourceRemaining)
        or a
        sbc hl,bc
        ld (sourceRemaining),hl
        ld a,(sourceRemaining+2)
        sbc a,b
        jr c,invalidSource
        ld (sourceRemaining+2),a
        or h
        or l
        pop hl
        jr nz,sourceFits
        pop af
        or a
        ret z
        jr invalidSource
sourceFits
        pop af
        ret
invalidSource
        ld hl,sourceError
        ld a,plugin.ValError
        call plugin.Put
        jp readError
sourceError
        db "Invalid source","."+#80

fileBlock       dw 0
streamBlock     dw PrefixSize/256
streamInput     db 0
streamEnd       db high PrefixEnd ;read the first chunk only when the prefix ends
sourceRemaining ds 3
largeSource     db 0
entryStack      dw 0
sourceHigh      db 0
sourcePending   db 0
        assert sourcePending == sourceHigh+1
sourceEnd       db 0
outputPage      db 0
outputPages     db 0

; PutByte puts A to the text, the page turned at its end. Keeps A and the carry.
PutByte
        ld (de),a
        inc e
        ret nz
outNext
        push af
        push hl
        inc d
        jr nz,outputRoom
        ld a,(outputPage)
        inc a
        ld (outputPage),a
        ld d,high Window
        ld hl,outputPages
        cp (hl)
        jr nc,outputFull
        call PageIn
outputRoom
        ld a,(sourcePending)
        or a
        jr z,byteDone
        ld a,(outputPage)
        rrca
        rrca
        and #C0
        add a,d
        sub high Window
        ld hl,sourceHigh
        sub (hl)
        jr z,outputCollision
byteDone
        pop hl
        pop af
        ret

outputFull
        ld hl,outputPage
        dec (hl)                ;the last output page is still mapped
        ld de,-noteSize-1       ;one spare byte for the end of the last text window
        jr outputNotice
outputCollision
        ld a,(streamInput)
        or a
        jr z,cutAtCollision
        xor a                   ;the local tail is about to be overwritten
        ld (sourcePending),a
        jr byteDone
cutAtCollision
        ld hl,-noteSize
        add hl,de
        ex de,hl
outputNotice
        ld hl,tooLong
        ld bc,noteSize
        ldir
        ld sp,(entryStack)
        jr ConvertDone
tooLong
        db #D,"Too long.",#D
noteSize        equ $-tooLong

ConvertDone
        ld a,(outputPage)
        rrca
        rrca
        and #C0
        add a,d
        sub high Window
        ld b,a
        ld c,e
        or c
        jr nz,resultLength
        ld bc,#FFFF             ;a full 64K cannot be described by ReasonAs
resultLength
        xor a
        call PageIn
        ld ix,(fileBlock)
        ld (ix+plugin.BlockExtension),"T"
        ld (ix+plugin.BlockExtension+1),"X"
        ld (ix+plugin.BlockExtension+2),"T"
        ld (ix+plugin.BlockLength),c
        ld (ix+plugin.BlockLength+1),b
        ld (ix+plugin.BlockLength+2),0
        ld a,plugin.ReasonAs
        jp plugin.Exit

        include "../common/alasm-convert.asm"
        include "../common/pages.asm"
        include "../common/move.asm"
Image
        align 256
TokenPointers  equ $
        ds 512
Prefix          equ $
        ds PrefixSize
PrefixEnd       equ $
Bounce          equ $           ;the eager read's data also follow the prefix in memory
        ds ReadSize
Size            equ $+StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        savebin "VIEWAL",plugin.At,Image-plugin.At
        endmodule
