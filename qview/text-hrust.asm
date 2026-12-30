; SPDX-License-Identifier: MIT (see LICENSE)
;
; Decode a Hrust block into the viewer's pages. On a machine with one plugin page the short second
; page lives in the shadow screen. Slow calls borrow its start, so the decoder saves that part.
lastBytes       equ 6
GroupMore       equ 3
GroupEnd        equ 16
WholeHighByte   equ #FF-30
hrShadowSize    equ #1B00
hrInputSize     equ 512
hrInputScreen   equ #4000
hrInputTail     equ HrustTailInput
hrInputWhole    equ hrShadowSize+1280
        assert hrInputTail+1280 <= ZxHistoryEnd
hrSwapBytes     equ (zxShadowUsed & -((zxShadowUsed<#1B00)&1)) | (#1B00 & -((zxShadowUsed>=#1B00)&1))

        macro takeByte
        call ReadByte
        endm

hrProbe
        ld a,(ix+plugin.BlockExtension)
        or #20
        cp "p"
        ret nz
        ld a,(ix+plugin.BlockExtension+1)
        cp "_"
        ret nz
        ld a,(launchKey)
        or a
        jr nz,hrTry
        ld a,(ix+plugin.BlockExtension+2)
        or #20
        cp "t"
        ret nz
hrTry
        ld hl,(Window)
        ld a,l
        or #20
        cp "h"
        ret nz
        ld a,h
        or #20
        cp "r"
        ret nz
        ld a,1
        ld (hrActive),a
        ret

hrDecode
        ld (hrSavedIx),ix
        ld a,(Window+1)
        cp "R"
        jr z,hrustOne
        ld a,(Window+2)
        cp "2"
        jp nz,Broken
        ld hl,(Window+6)
        ld de,8
        add hl,de
        call hrInputLength
        ld hl,(Window+4)
        ld a,(Window+3)
        bit 7,a
        jr nz,hrStored
        ld de,Window+8
        ld bc,CopyDone
        call hrPacked
        ld de,GroupEnd*256+GroupMore
        ld c,#80
        jp CopyLiteral

hrustOne
        ld a,(Window+2)
        cp "i"
        jp z,Broken
        ld hl,(Window+4)
        or a                    ;Hrust 1 includes its header in the length
        call hrInputLength
        ld hl,(Window+2)
        ld de,Window+6
        ld bc,CopyBack
        call hrPacked
        jp Unpack1

hrStored
        ld de,(Window+6)
        or a
        sbc hl,de
        jp nz,Broken
        add hl,de
        call hrOutputLength
        call hrOpen
        ld de,8
        add hl,de
        ld de,Window
        ld bc,(hrLength)
hrStoreNext
        call ReadByte
        call hrPutByte
        dec bc
        ld a,b
        or c
        jr nz,hrStoreNext
        jp hrReady

hrInputLength
        ld a,0
        adc a,0                 ;Hrust 2's length plus its header can reach #10007
        ld (hrInputHigh),a
        cp (ix+plugin.BlockLength+2)
        jr c,hrInputValid
        jp nz,Broken
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        or a
        sbc hl,bc
        jr c,hrInputFits
        jp nz,Broken
hrInputFits
        add hl,bc
hrInputValid
        or h
        or l
        jp z,Broken
        ld (hrBlockLength),hl
        ret

hrOutputLength
        ld (hrLength),hl
        ld a,h
        or l
        jp z,Broken
        ld a,(slotCount)
        dec a
        jr nz,hrCheckPages
        ld de,pageSize+hrShadowSize
        or a
        sbc hl,de
        jp nc,hrOutputLimit
        add hl,de
        ret
hrCheckPages
        push hl
        dec hl
        ld a,h
        rlca
        rlca
        and 3
        ld hl,slotCount
        cp (hl)
        pop hl
        jr nc,hrTooLong
        ret
hrOutputLimit
        jr nz,hrTooLong
        add hl,de
        ret

hrTooLong
        ld hl,msgHrustTooLong
        ld a,plugin.ValError
        call TxtPut
        ld a,plugin.ReasonError
        jp TxtExit
msgHrustTooLong db "Too long","."+#80

hrPacked
        ld (CopyTarget),bc
        push de
        call hrOutputLength
        pop de
        push de
        ld de,lastBytes
        or a
        sbc hl,de
        jp c,Broken
        ld (hrLimit),hl
        pop hl
        push hl
        push hl
        ld a,(hrInputHigh)
        or a
        jr nz,hrPackedTail
        ld de,-Window+lastBytes
        add hl,de
        ld bc,(hrBlockLength)
        or a
        sbc hl,bc
        jp nc,Broken
hrPackedTail
        pop hl
        ld de,lastData
        ld bc,lastBytes
        ldir
        call hrOpen
        pop de
        ld a,e
        add a,lastBytes
        ld e,a
        ld d,0
        add hl,de
        exx
        ld de,Window
        ld bc,0
        exx
        ret

; Output replaces the file window. For small inputs save the bytes already there before decoding.
hrOpen
        ld hl,(hrBlockLength)
        ld (BytesLeft),hl
        ld a,(hrInputHigh)
        or a
        jr nz,hrOpenStream
        ld de,hrInputWhole
        sbc hl,de
        jr c,hrCopyInput
        jr z,hrCopyInput
hrOpenStream
        ld hl,0
        ld (hrInputBlock),hl
        call Refill
        jr hrFirstOutput
hrCopyInput
        ld a,1
        ld (hrBuffered),a
        ld hl,(hrBlockLength)
        ld bc,hrShadowSize
        or a
        sbc hl,bc
        jr nc,hrCopyScreen
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
hrCopyScreen
        ld (BytesLeft),hl
        ld hl,Window
        ld de,hrInputScreen
        ldir
        ld (InputEnd),de
        ld bc,(BytesLeft)
        ld a,b
        or c
        jr z,hrBufferedReady
        ld de,hrInputTail
        ldir
hrBufferedReady
        ld hl,hrInputScreen
hrFirstOutput
        push hl
        xor a
        ld (hrOutPage),a
        ld (hrMappedPage),a
        ld l,a
        call switchPage
        pop hl
        jp hrSetBankEnd

; These entry points keep both sets of BC/DE. Hrust 1 also uses IX for its current word of bits.
ReadByte
        ld a,(InputEnd+1)
        cp h
        jr nz,hrRead
        ld a,(InputEnd)
        cp l
        call z,Refill
hrRead
        ld a,(hl)
        inc hl
        ret
Refill
        ld a,(hrBuffered)
        or a
        jr z,hrReadStream
        push bc
        ld bc,(BytesLeft)
        ld a,b
        or c
        jp z,Broken
        ld hl,0
        ld (BytesLeft),hl
        ld hl,hrInputTail
        add hl,bc
        ld (InputEnd),hl
        ld hl,hrInputTail
        pop bc
        ret
hrReadStream
        push bc
        push de
        exx
        push bc
        push de
        push hl
        exx
        ld hl,(BytesLeft)
        ld bc,hrInputSize
        ld a,(hrInputHigh)
        or a
        jr z,hrReadShort
        xor a
        ld (hrInputHigh),a       ;the first 512 bytes bring the rest below 64 KiB
        sbc hl,bc
        jr hrReadCount
hrReadShort
        ld a,h
        or l
        jp z,Broken
        sbc hl,bc
        jr nc,hrReadCount
        add hl,bc
        ld b,h
        ld c,l
        ld hl,0
hrReadCount
        ld (BytesLeft),hl
        push bc
        ld hl,(hrInputBlock)
        ld d,high ZxInput
        ld a,(hrOutPage)
        or a
        call nz,hrSaveShadow
        ld a,plugin.FnRead
        call TxtRead
        jp c,hrReadFailed
        ld a,(hrOutPage)
        or a
        call nz,hrRestoreShadow
        ld (hrInputBlock),hl
        pop hl
        or a
        sbc hl,bc
        jp nz,hrReadFailed
        ld hl,ZxInput
        add hl,bc
        ld (InputEnd),hl
        ld hl,ZxInput
        exx
        pop hl
        pop de
        pop bc
        exx
        pop de
        pop bc
        ret

        define HrustCheckedOutput
        include "../common/hrust-decode.asm"
        undefine HrustCheckedOutput


Finish
        exx
        call hrOutOffset
        ld bc,(hrLimit)
        or a
        sbc hl,bc
        jp nz,Broken
        ld hl,lastData
        ld bc,lastBytes
hrLast
        ld a,(hl)
        inc hl
        call hrPutByte
        dec c
        jr nz,hrLast

hrReady
        ld ix,(hrSavedIx)
        ld hl,(hrLength)
        ld (textBytes),hl
        ld (ShownLength),hl
        xor a
        ld (textBytes+2),a
        ld (ShownLength+2),a
        ld a,h
        rlca
        rlca
        and 3
        ld (pageLast),a
        res 7,h
        res 6,h
        ld (pageTailBytes),hl
        ret

; Match source address = the number of bytes produced plus the signed offset. Both must fit the declared output.
; The checked range allows a copy to feed later bytes of the same copy.
hrMatchSlow
        push hl
        call hrOutOffset
        add hl,bc
        jp c,Broken
        push de
        ex de,hl
        ld hl,(hrLimit)
        or a
        sbc hl,de
        pop de
        jp c,Broken
        pop hl
        ld (hrDistance),hl
hrMatchNext
        push bc                 ;bytes remaining in the match
        call hrOutOffset
        ld bc,(hrDistance)
        add hl,bc
        jp nc,Broken
        ld a,h
        rlca
        rlca
        and 3
        ld (hrMatchPage),a
        ld a,h
        and #3F
        or high Window
        ld h,a
        pop bc
        push bc
        ; Each copy ends before either address leaves its window.
        push de
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        call shortenCount
        ex de,hl
        pop de
        push hl
        ld hl,0
        or a
        sbc hl,de
        call shortenCount
        pop hl
        ld a,(hrOutPage)
        push hl
        ld hl,hrMatchPage
        cp (hl)
        pop hl
        jr z,hrMatchWrite
        push hl
        ld hl,zxCopySize
        call shortenCount
        pop hl
        push bc
        push de
        ld a,(hrMatchPage)
        call hrMap
        ld de,ZxCopy
        ldir
        ld a,(hrOutPage)
        call hrMap
        ld hl,ZxCopy
        pop de
        pop bc
hrMatchWrite
        push bc
        ldir
        ld a,d
        or e
        call z,hrOutTurn
        pop bc
        pop hl
        or a
        sbc hl,bc
        ld b,h
        ld c,l
        jr nz,hrMatchNext
        ret

        include "../common/hrust-bits.asm"

; The common decoder calls OutNext on a 256-byte crossing.
hrPutByte
        ld (de),a
        inc e
        ret nz
OutNext
        inc d
        call z,hrOutTurn
        push hl
        push bc
        call hrOutOffset
        ld bc,(hrLength)
        or a
        sbc hl,bc
        pop bc
        pop hl
        jp c,hrOutOk
        jp nz,Broken
hrOutOk
        ret
hrOutTurn
        ld a,(hrOutPage)
        inc a
        ld (hrOutPage),a
        call hrMap
        ld d,high Window
        jp hrSetBankEnd

hrOutOffset
        ld a,d
        and #3F
        ld h,a
        ld a,(hrOutPage)
        rrca
        rrca
        or h
        ld h,a
        ld l,e
        ret

; Map output bank A, preserving BC, DE and HL. A partial second bank occupies the shadow screen's free tail.
hrMap
        push hl
        ld hl,hrMappedPage
        cp (hl)
        jr z,hrMapped
        ld (hl),a
        ld l,a
        ld a,(slotCount)
        cp 1
        jr nz,hrMapPage
        dec l
        jr nz,hrMapZero
        ifdef TS_VIEW
        call tsShadowPage
        else
        ld a,plugin.FnPage7
        call plugin.Call
        endif
        jr hrMapped
hrMapZero
        inc l
hrMapPage
        call switchPage
hrMapped
        pop hl
        ret

hrWindow
        call hrMap
        jp windowMark

; A slow call swaps the second chunk through the beginning of page 7. Preserve its live bytes in
; the main screen. This is safe during decoding and on commands that repaint the view afterwards.
hrSaveShadow
        push hl
        push de
        ld hl,Window
        ld de,#4000
        jr hrShadowMove
hrRestoreShadow
        push hl
        push de
        ld hl,#4000
        ld de,Window
hrShadowMove
        push bc
        ld a,(slotCount)
        dec a
        jr nz,hrShadowDone
        ld bc,hrSwapBytes
        ld a,b
        or c
        jr z,hrShadowDone
        ld a,(hrMappedPage)
        push af
        ld a,1
        call hrMap
        ldir
        pop af
        call hrMap
hrShadowDone
        pop bc
        pop de
        pop hl
        ret

hrReadFailed
        ld sp,(hrCaller)
        ld ix,(hrSavedIx)
        jp failedRead

Broken
        ld sp,(hrCaller)
        ld ix,(hrSavedIx)
        ld hl,msgHrustBroken
        jp showDecodeError
msgHrustBroken
        db "Cannot decode Hrust","."+#80

hrSavedIx       dw 0
hrCaller        dw 0
hrLength        dw 0
hrLimit         dw 0
hrOutPage       db 0
hrMappedPage    db 0
hrBuffered      db 0
hrInputBlock    dw 0
hrInputHigh     db 0
hrBlockLength   dw 0
hrDistance      dw 0
hrMatchPage     db 0
lastData        ds lastBytes
InputEnd        dw 0
BytesLeft       dw 0
WordTail        db 0
