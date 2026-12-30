; SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE and ../unzx0/LICENSE)
;
; Write a streamed ZX0 result with up to two pages of history.
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/convert-target.asm"
        module un

Window          equ #C000
InputSize       equ #800
zxCopySize      equ 256

        define GUARD_KEPT
        include "../common/page-guard.asm"
        org plugin.At
        pluginHeader Size,plugin.KindConvert,plugin.FlagTurbo,0,0,0
Start
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        ld (WorkingPages),a
        cp 2
        jr nc,checkTarget
        ld a,plugin.ValMachineCaps
        call plugin.Get
        bit 3,l
        assert plugin.MachineDirectPaging == 1<<3
        jp z,no48
checkTarget
        checkConvertTarget failedText
        ld (outputKind),a
        call GuardStart
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        cp #FF
        jp z,TooLong
        ld (inputLeft+2),a
        or h
        jr nz,haveInput
        ld a,l
        cp 2
        jp c,NotPacked
haveInput
        ld (inputLeft),hl
        push ix
        pop hl
        ld de,Name+1
        ld bc,8
        ldir
        ld a,(hl)
        or #20
        cp "z"
        jr z,packedType
        cp "p"
        jr nz,format
packedType
        inc hl
        ld a,(hl)
        cp "_"
        jr nz,format
        inc hl
        ld a,(hl)
        ld (Name+9),a
format
        ld hl,(Window)
        ld de,"h"|"r"<<8
        or a
        sbc hl,de
        jr nz,checkHrust1
        ld a,(Window+2)
        cp "2"
        jp z,hru.Start
        jr zxStart
checkHrust1
        ld hl,(Window)
        ld de,"H"|"R"<<8
        or a
        sbc hl,de
        jr nz,zxStart
        ld hl,(Window+4)
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        call hru.WithinFile
        jp z,hru.Start          ;a length past the file makes WithinFile return NZ
zxStart
        ; QC has already loaded the prefix in page 0. Keep it as a 16K
        ; source window if there are also two pages left for the result.
        ld a,(WorkingPages)
        cp 3
        jr c,zxWideInput
        ld hl,zxOutBase
        inc (hl)
        jr zxPrime
zxWideInput
        ld a,high zxSourceSize
        ld (zxInputSize+1),a
zxPrime
        call zxInputCount
        ld hl,Window
        ld de,ZxSource
        push bc
        ldir
        ld (zxStagedAt),hl
        pop bc
        ld a,(zxOutBase)
        or a
        ld a,64
        jr nz,zxPrimed
        ld a,c
        add a,255
        ld a,b
        adc a,0
zxPrimed
        ld (inputBlock),a
        call zxInputLoaded
        push hl
        call ask
        call zxMapCurrent
        pop hl
        ld de,Window
        ld bc,(storedLength)
        ld a,b
        or c
        jp nz,storedLiterals
        ld bc,#FFFF
        push bc
        inc bc
        exx
        ld c,0
        exx
        ld a,#80

zxLiterals
        call zxGamma
        call zxPutLiterals
        add a,a
        jr c,zxNewOffset
        call zxGamma
zxRepeat
        ld (zxMatchInput+1),hl
        pop hl
        push hl
        call zxPutMatch
zxMatchInput
        ld hl,0
        add a,a
        jr nc,zxLiterals
zxNewOffset
        pop bc
        ld c,#FE
        call zxGammaLoop
        exx
        ld c,0
        exx
        inc c
        jp z,zxFinish
        ld b,c
        push af
        call zxGetByte
        ld c,a
        pop af
        rr b
        rr c
        push bc
        ld bc,1
        call nc,zxGammaBit
        inc c
        jr nz,zxRepeat
        inc b
        jr nz,zxRepeat
        exx
        inc c
        exx
        jr zxRepeat
zxGamma
        inc c
zxGammaLoop
        add a,a
        jr nz,zxGammaReady
        push af
        call zxGetByte
        ld (zxBitsByte),a
        pop af
zxBitsByte equ $+1
        ld a,0
        rla
zxGammaReady
        ret c
zxGammaBit
        add a,a
        rl c
        rl b
        exx
        rl c
        exx
        jp c,NotPacked
        jr zxGammaLoop

; Read a compressed byte, checking the last partial block before dereferencing HL.
zxGetByte
        ld a,h
zxInputHigh equ $+1
        cp 0
        jr nz,zxGetReady
        ld a,l
zxInputLow equ $+1
        cp 0
        jr nz,zxGetReady
        call zxNeedMore
zxGetReady
        ld a,(hl)
        inc hl
        ret

; Read within the remaining length, keeping the decoder's bit buffer.
zxNeedMore
        ld a,(inputLeft+2)
        ld hl,(inputLeft)
        or h
        or l
        jp z,NotPacked
zxRefill
        call checkStop
        push af
        push bc
        push de
        exx
        push bc
        exx
        ld a,(zxOutBase)
        or a
        jr nz,zxReadStaged
        ld hl,(inputBlock)
        ld bc,(zxInputSize)
        ld de,high ZxSource*256
        ld a,plugin.FnRead
        call GuardCall
        jp c,failed
        ld (inputBlock),hl
        jr zxReadReady
zxReadStaged
        ld hl,(zxStagedAt)
        ld a,h
        or a
        jr nz,zxStagedHere
        ld hl,(inputBlock)
        ld bc,#4000
        ld de,0
        ld a,plugin.FnRead
        call GuardCall
        jp c,failed
        ld (inputBlock),hl
        ld hl,Window
zxStagedHere
        push hl
        ld l,0
        call switchPage
        call zxInputCount
        pop hl
        ld de,ZxSource
        push bc
        ldir
        ld (zxStagedAt),hl
        call zxMapCurrent
        pop bc
zxReadReady
        call zxInputLoaded
        exx
        pop bc
        exx
        pop de
        pop bc
        pop af
        ret

zxInputCount
zxInputSize equ $+1
        ld bc,InputSize
        ld a,(inputLeft+2)
        or a
        ret nz
        ld hl,(inputLeft)
        jp shortenCount

zxInputLoaded
        ld hl,(inputLeft)
        or a
        sbc hl,bc
        ld (inputLeft),hl
        ld hl,inputLeft+2
        jr nc,readCounted
        dec (hl)
readCounted
        ld hl,ZxSource
        add hl,bc
        ld (zxInputEnd),hl
        ld a,h
        ld (zxInputHigh),a
        ld a,l
        ld (zxInputLow),a
        ld hl,ZxSource
        ret

zxPutLiterals
        push af
        call zxSetCount
zxLiteralChunk
        push de
        ex de,hl
zxInputEnd equ $+1
        ld hl,0
        or a
        sbc hl,de
        ld b,h
        ld c,l
        ex de,hl
        pop de
        ld a,b
        or c
        jr nz,zxLiteralHave
        call zxNeedMore
        jr zxLiteralChunk
zxLiteralHave
        call zxChunk
        call zxCopyBytes
        ld a,d
        or e
        call z,zxTurn
        call zxCount
        jr nz,zxLiteralChunk
        pop af
        ret

; HL is the negative offset. Keep source and destination in the virtual window across page changes.
zxPutMatch
        push af
        ld (zxDistance),hl
        call zxSetCount
zxMatchChunk
        ld hl,(zxDistance)
        add hl,de
        ld a,(zxOutPage)
        or a
        jr nz,zxMatchValid
        ld a,h
        cp high Window
        jp c,NotPacked
zxMatchValid
        push hl
        push de
        ld a,(zxOutPage)
        cp 1
        jr nz,zxMatchRing
        bit 7,h
        jp z,NotPacked
zxMatchRing
        ld a,(WorkingPages)
        dec a
        jr nz,zxMatchTwoSlots
        ; Once the history wraps, a match can still use every byte of its
        ; preceding window. Older data was already handed to the writer.
        ld a,(zxDistance+1)
        cp high (-#4000)
        jp c,noMemory
        xor a
        jr zxMatchMapped
zxMatchTwoSlots
        ld a,(zxSlot)
        bit 7,h
        jr z,zxMatchSame
        bit 6,h
        jr nz,zxMatchMapped
        ld b,1
        jr zxMatchOlder
zxMatchSame
        set 7,h
        ld b,2
zxMatchOlder
        call packedBack
zxMatchMapped
        set 6,h
        ld (zxSourceSlot),a
        ld b,a
        ld a,(zxSlot)
        cp b
        jr z,zxMatchLocal
zxMatchFar
        ld bc,zxCopySize
        push hl
        ld hl,0
zxFarLeft
        ex (sp),hl
        ld e,l
        ld d,h
        pop hl
        or a
        sbc hl,de
        call shortenCount
        ex de,hl
        pop de
        push de
        call zxChunk
        push bc
        push hl
        ld a,(zxSourceSlot)
        call zxSwitch
        pop hl
        ld de,ZxBounce
        call zxCopyBytes
        call zxMapCurrent
        pop bc
        pop de
        ld hl,ZxBounce
        call zxCopyBytes
        jr zxMatchNext
zxMatchLocal
        xor a
        sub l
        ld c,a
        ld a,0
        sbc a,h
        ld b,a
        call zxChunk
        pop af
        call zxCopyBytes
zxMatchNext
        pop hl
zxMatchFinishChunk
        ld a,d
        or e
        jr nz,zxMatchCount
        ld hl,(zxMatchInput+1)
        call zxTurn
        ld (zxMatchInput+1),hl
zxMatchCount
        call zxCount
        jp nz,zxMatchChunk
        pop af
        ret

zxSetCount
        ld (zxRun),bc
        exx
        ld a,c
        ld c,0
        exx
        ld (zxRun+2),a
        or b
        or c
        jp z,NotPacked
        ret
zxCount
        ld a,(zxRun+2)
        ld bc,(zxRun)
        or b
        or c
        ld bc,0
        ret

; A stored Hrust block consists of one literal run after its header.
; Reuse the ZX0 writer's input buffer and output flushes.
WriteStored
        ld a,h
        or l
        jp z,NotPacked
        ld (storedLength),hl
        ld de,hru.BlockHeader
        add hl,de
        ld (inputLeft),hl
        ld a,0
        adc a,a
        ld (inputLeft+2),a
        jp zxStart
storedLiterals
        assert low ZxSource == 0
        ld l,hru.BlockHeader
        exx
        ld c,0
        exx
        call zxPutLiterals
        jp zxFinish

zxChunk
        push hl
        ld hl,0
        or a
        sbc hl,de
        call shortenCount
        ld hl,(zxRun)
        ld a,(zxRun+2)
        or a
        call z,shortenCount
        or a
        sbc hl,bc
        ld (zxRun),hl
        ld a,(zxRun+2)
        sbc a,0
        ld (zxRun+2),a
        pop hl
        ret

zxFinish
        ld bc,(zxInputEnd)
        or a
        sbc hl,bc
        jp nz,NotPacked
        ld hl,(inputLeft)
        ld a,(inputLeft+2)
        or h
        or l
        jp nz,NotPacked
        ld a,d
        and #3F
        ld b,a
        ld c,e
        or c
        call nz,writePage
        jp publish

zxTurn
        push af
        push bc
        push hl
        ld bc,#4000
        call writePage
        ld a,(zxOutPage)
        cp 2
        jr nc,turnCounted
        inc a
        ld (zxOutPage),a
turnCounted
        ld a,(WorkingPages)
        dec a
        jr z,turnMapped
        ld a,(zxSlot)
        xor 1
        ld (zxSlot),a
turnMapped
        call zxMapCurrent
        ld de,Window
        pop hl
        pop bc
        pop af
        ret

writePage
        call checkStop
        exx
        push bc
        exx
        push bc
        call zxMapCurrent       ;a Hrust block's page is not in yet
        call ProgramPage
        ld a,(zxOutBase)
        ld d,a
        ld a,(zxSlot)
        add a,d
        ld d,a
        ld e,0
        ld a,plugin.FnWrite
        call GuardCall
        jp c,failed
        pop bc
        exx
        pop bc
        exx
        ret

; The ring has two slots. Two pages back is the current destination.
packedBack
        dec b
        ret nz
        xor 1
        ret

zxMapCurrent
        ld a,(zxSlot)
zxSwitch
        ld l,a
        ld a,(zxOutBase)
        add a,l
        ld l,a
switchPage
        ld a,plugin.FnPage
        jp plugin.Call

; Copy the partial group first, then full 64-byte groups. Matches with an
; overlapping source and destination still copy forward a byte at a time.
; BC is nonzero, and A and flags are free at each caller.
zxCopyBytes
        ld a,b
        or a
        jr nz,zxCopyLarge
        ld a,c
        cp 32
        jr nc,zxCopyLarge
        ldir
        ret
zxCopyLarge
        ld a,c
        neg
        and 63
        add a,a
        ld (zxCopyFrom),a
zxCopyFrom equ $+1
        jr zxCopyBlock
zxCopyBlock
        dup 64
        ldi
        edup
        jp pe,zxCopyBlock
        ret

shortenCount
        or a
        sbc hl,bc
        add hl,bc
        ret nc
        ld b,h
        ld c,l
        ret

ask
        ld a,(outputKind)
        ld hl,Name
        ld de,unpackPrompt
        call savefile.OpenAt
        jr nc,asked
        cp plugin.ErrCancelled
        jp z,done
        jp failed
asked
        call savefile.StopHint
        call GuardAsked
        jp GuardKeep

; Write the checked Hrust block from the pages it occupies. BC = total length.
WriteBlock
        ld (blockLeft),bc
        call ask
        xor a
        ld (zxSlot),a
blockNext
        ld hl,(blockLeft)
        ld bc,#4000
        or a
        sbc hl,bc
        jr nc,blockPart
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
blockPart
        ld (blockLeft),hl
        call writePage
        ld hl,(blockLeft)
        ld a,h
        or l
        jr z,publish
        ld hl,zxSlot
        inc (hl)
        jr blockNext

publish
        call ProgramClose
        ld a,plugin.FnClose
        call GuardAsked
        call plugin.Call
        jr nc,done
        cp plugin.ErrParameter
        jr nz,failed
        ld de,0                 ;a host before QC 4.30, a folder's file: the draft is still open
        ld a,plugin.FnClose
        call GuardAsked
        call plugin.Call
        jr c,failed
        jr done

; The physical A and Caps Shift+Space keys are safe between blocks, including during a match.
checkStop
        push af
        ld a,#FD
        in a,(#FE)
        rra
        jr nc,done
        ld a,#FE
        in a,(#FE)
        rra
        jr c,continue
        ld a,#7F
        in a,(#FE)
        rra
        jr nc,done
continue
        pop af
        ret

NotPacked
        ld hl,notPacked
        jr showFailure
TooLong
        ld hl,TooLongText
        jr showFailure
noMemory
        ld hl,noMemoryText
        jr showFailure
no48
        ld hl,no48Text          ;a 48K's: no advice
showFailure
failedText
        call GuardAsked
failureShown
        ld a,plugin.ValError
        call plugin.Put
failedExit
        ; QC cancels an open output on Exit and keeps the last error.
        ld a,plugin.ReasonError
        jp plugin.Exit
failed                          ;A the host's error
        call GuardAsked
        ld hl,writeText
        cp plugin.ErrWrite
        jr z,failedText
        jr failedExit
done
        call GuardAsked
        xor a
        jp plugin.Exit

        include "program.asm"

WorkingPages    db 0
outputKind      db 0
storedLength    dw 0
zxOutBase       db 0
zxStagedAt      dw 0

Name
        db 0,"        ","C  "
        dw #8000
unpackPrompt db "Unpack file: ",0
writeText    db "The disk failed.",0
        convertTargetText
notPacked
        db "Not packed.",0
TooLongText
        db "Too long.",0
noMemoryText
        db "Not enough memory.",0
no48Text
        db "Not available on 48K.",0
inputLeft
        ds 3
inputBlock
        dw 0
zxRun
        ds 3
zxDistance
        dw 0
zxOutPage
        db 0
zxSlot
        db 0
zxSourceSlot
        db 0
blockLeft
        dw 0
        endmodule

        define HRUST_WRITER
        include "../unhrust/unhrust.asm"
        module un
ZxCopy
        ds zxCopySize
        align #100
ZxInput
        ds InputSize
; Hrust and ZX0 are dispatched before reading any more input. ZX0 can then
; use the Hrust code's memory for its bounce buffer and larger input block.
ZxBounce        equ (hru.Start+255)&#FF00
ZxSource        equ ZxBounce+zxCopySize
zxSourceSize    equ #E00
        assert ZxSource+zxSourceSize <= $
        endmodule
        include "../common/save-file.asm"
        module un
GuardPage       equ 8
GuardPanels     equ savefile.Panels
        guardStartCode
        guardCheckCode
        guardCopyCode
        guardData
GuardFailed
        ld hl,GuardText
        jp failureShown
        align #100
GuardBuffer
        ds 256
        ds 128                  ;stack
Size            equ $-plugin.At
        assert Size <= plugin.SizeMost
        savebin "UNPACK",plugin.At,Size
        endmodule
