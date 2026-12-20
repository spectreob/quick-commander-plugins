; SPDX-License-Identifier: MIT AND BSD-3-Clause (see LICENSE and ../unzx0/LICENSE)
;
; ZX0 v2 forward decoder. The token reader follows the standard decoder by Einar Saukas and Urusergi.
; A decoder stack holds its position between output pages. Input is read into an independent buffer.
zxStart
        ld hl,#FFFF
        ld a,h
        ld (textBytes+2),a
        ld (ShownLength+2),a
        ld (pageLast),a
        ld (textBytes),hl
        ld (ShownLength),hl
        jp zxSeedSetup

; Map logical page A to a retained output slot, replaying for older pages.
zxPage
        ld (zxWanted),a
        ld b,a
        ld a,(zxMade)
        cp b
        jp z,zxMapCurrent
        inc a
        jr z,zxReset
        dec a
        sub b
        jr c,zxAdvance
        ld hl,packedSlots
        cp (hl)
        jr nc,zxReset
        ld b,a
        ld a,(zxSlot)
        call packedBack
        jp zxMapSlot
zxReset
        ld hl,0
        ld (zxInputBlock),hl
        ld (zxHistoryAt),hl
        call forgetBlocks
        xor a
        ld (zxEnded),a
        ld (zxMade),a
        ld (zxSlot),a
        ld (zxOutPage),a
        call zxMapCurrent
        ld (zxCaller),sp
        ld sp,ZxStackEnd
        call zxFirstInput
        ld de,Window
        ld bc,#FFFF
        push bc
        inc bc
        exx
        ld c,0
        exx
        ld a,#80
        jr zxLiterals
zxAdvance
        ld a,(zxEnded)
        or a
        jp nz,zxMapCurrent
        ld (zxCaller),sp
        ld sp,(zxDecoder)
        ret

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
        jp c,zxFallback
        jr zxGammaLoop

; Read a compressed byte, checking the last partial block before dereferencing HL.
zxGetByte
        ld a,(zxInputEnd+1)
        cp h
        jr nz,zxGetReady
        ld a,(zxInputEnd)
        cp l
        jr nz,zxGetReady
        call zxNeedMore
zxGetReady
        ld a,(hl)
        inc hl
        ret

; Only a full buffer can be followed by another read.
zxNeedMore
        ld a,h
zxFullEnd equ $+1
        cp high (ZxInput+packedInputSize)
        jp nz,zxFallback
; Keep the bit buffer, DE and both BC registers.
zxRefill
        push af
        push bc
        push de
        exx
        push bc
        exx
zxInputBlock equ $+1
        ld hl,0
        ld (zxInputStart),hl
        ld a,(zxSlot)
zxReadSize equ $+1
        ld bc,packedInputSize
zxInputPage equ $+1
        ld de,ZxInput
        push de
zxReadInput equ $+1
        call readPackedInput
        pop de
        jp c,zxReadFailed
        ld (zxInputBlock),hl
        ld a,b
        or c
        jp z,zxFallback
        ld h,d
        ld l,e
        push hl
        add hl,bc
        ld (zxInputEnd),hl
        pop hl
        exx
        pop bc
        exx
        pop de
        pop bc
        pop af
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
        call zxLimitEviction
        call zxChunk
        call zxEvict
        ldir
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
        jp c,zxFallback
zxMatchValid
        ld a,(slotCount)
        cp 2
        jp c,zxMatchSingle
        push hl
        push de
        ld a,(zxOutPage)
        cp 1
        jr nz,zxMatchRing
        bit 7,h
        jp z,zxFallback
zxMatchRing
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
        ld l,a
        call switchPage
        pop hl
        ld de,ZxCopy
        ldir
        call zxMapCurrent
        pop bc
        pop de
        ld hl,ZxCopy
        ldir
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
        ldir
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
        jp z,zxFallback
        ret
zxCount
        ld bc,0
        ld a,(zxRun)
        push hl
        ld hl,(zxRun+1)
        or h
        or l
        pop hl
        ret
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

; Store one completed 16K page. A single bank backs up its bytes as they are overwritten.
zxTurn
        push af
        push bc
        push hl
        ld a,(zxOutPage)
        ld (zxMade),a
        call zxYield
        ld a,(zxOutPage)
        inc a
        cp #FC
        jp nc,zxFallback
        ld (zxOutPage),a
        ld a,(slotCount)
        cp 2
        jr c,zxTurnSingle
        ld a,(zxSlot)
        call packedNext
        ld (zxSlot),a
        call zxMapCurrent
        pop hl
zxTurnReady
        pop bc
        pop af
        ld de,Window
        exx
        ld c,0
        exx
        ret

zxTurnSingle
        call zxSizeHistory
        pop hl
        ld a,(zxOutPage)
        dec a
        call z,zxNarrowInput
        jr zxTurnReady

zxSetInput
        ld (zxInputPage+1),a
        add a,b
        ld (zxFullEnd),a
        ld a,b
        ld (zxReadSize+1),a
        ret

zxTooFar
        ld a,1
        ld (zxTruncated),a
        jr zxSetEnd
zxFinish
        xor a
        ld (zxTruncated),a
zxSetEnd
        ld a,(zxOutPage)
        ld (zxMade),a
        ld (pageLast),a
        res 7,d
        res 6,d
        ld (pageTailBytes),de
        rrca
        rrca
        ld b,a
        and #C0
        or d
        ld h,a
        ld l,e
        ld (textBytes),hl
        ld a,b
        and #3F
        ld (textBytes+2),a
        ld a,1
        ld (zxEnded),a
        push de
        call windowMark
        pop de
        call zxYield
        jp zxFallback

zxYield
        ld (zxDecoder),sp
        ld sp,(zxCaller)
        ld a,(zxMade)
        ld hl,zxWanted
        cp (hl)
        jp c,zxAdvance
        jr zxMapCurrent
zxMapCurrent
        ld a,(zxSlot)
zxMapSlot
        ld l,a
        jp switchPage

zxReadFailed
        ld sp,(zxCaller)
        jp failedRead
zxFallback
        ld sp,(zxCaller)
        jp packedFallback

zxMade          db #FF
zxWanted        db 0
zxSlot          db 0
zxOutPage       db 0
zxEnded         db 0
zxTruncated     db 0
zxSourceSlot    db 0
zxInputStart    dw 0
zxRun           ds 3
zxDistance      dw 0
zxCaller        dw 0
zxDecoder       dw 0
zxCopySize      equ 256

; Slow calls may reuse the beginning of page 7 for the plugin's second chunk.
        ifdef ATM_VIEW
; The swap counts bytes, so the history can also use the end of the last partial page.
zxShadowUsed    equ (Size-#2300) & -((Size>#2300)&1)
        else
zxShadowUsed    equ (((Size-#2300) & -((Size>#2300)&1))+255)&~255
        endif
zxShadowSize    equ (#1B00-zxShadowUsed) & -((zxShadowUsed<#1B00)&1)
