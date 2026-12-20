; SPDX-License-Identifier: MIT (see LICENSE)
;
; With one output bank, keep the bytes evicted from it in a circular buffer. A match can
; read the output bank or the older part in the ring. Both use the same virtual positions.
zxHistoryAt     dw 0
zxEvictTo       dw 0
zxHistoryLimit  dw 0
zxHalfCopy      equ 94          ;leave enough space for both renderers' history

zxMatchSingle
        ld hl,(zxDistance)
        ld bc,Window
        or a
        sbc hl,bc               ;negative for an offset beyond the output bank
        jr nc,zxSingleWindow
        ld a,(zxOutPage)
        dec a
        jr nz,zxSingleSeen
        push hl
        add hl,de
        ld a,h
        pop hl
        cp high Window
        jp c,zxFallback         ;before the first byte of the stream
zxSingleSeen
        ; If the copy reaches the newest byte of the ring, the next iteration reads the
        ; following byte after it has moved out of the window.
        ld bc,zxHalfCopy
        ld a,h
        inc a
        jr nz,zxMatchQuota
        xor a
        sub l
        jr z,zxMatchQuota
        cp c
        jr nc,zxMatchQuota
        ld c,a
zxMatchQuota
        push bc
        ld bc,(zxHistoryLimit)
        add hl,bc
        jp nc,zxTooFar           ;older than the ring
        ld bc,(zxHistoryAt)
        add hl,bc
        push de
        call zxWrapHistory
        pop de
        pop bc
        call zxHistoryPart
        call zxLimitEviction
        call zxChunk
        push bc
        push de
        bit 6,h
        call nz,zxShadowPage
        ld de,ZxCopy
        ldir
        call zxMapCurrent
        pop de
        pop bc
        ld hl,ZxCopy
        jr zxSingleWrite
zxSingleWindow
        add hl,de
        set 7,h
        set 6,h
        xor a
        sub l
        ld c,a
        ld a,0
        sbc a,h
        ld b,a
        call zxLimitEviction
        call zxChunk
zxSingleWrite
        call zxEvict
        ldir
        jp zxMatchFinishChunk

; Limit a write to the space left in the current segment of the eviction ring.
; Only the first page of the file can be written without evicting older bytes.
zxLimitEviction
        ld a,(slotCount)
        cp 2
        ret nc
        ld a,(zxOutPage)
        or a
        ret z
        push hl
        ld hl,zxHalfCopy
        call shortenCount
        ld hl,(zxHistoryAt)
        call zxHistoryPart
        ld (zxEvictTo),hl
        pop hl
        ret

; Map a ring offset to an address and limit BC to the bytes before its segment ends.
zxHistoryPart
        push de
        push ix
        ld ix,zxHistorySegments
zxHistoryFind
        ld e,(ix+0)
        ld d,(ix+1)
        or a
        sbc hl,de
        jr c,zxHistoryFound
        inc ix
        inc ix
        inc ix
        inc ix
        jr zxHistoryFind
zxHistoryFound
        ld e,l
        ld d,h
        ld hl,0
        or a
        sbc hl,de
        call shortenCount
        ex de,hl
        ld e,(ix+2)
        ld d,(ix+3)
        add hl,de
        pop ix
        pop de
        ret

; Save BC bytes from the destination before replacing them. The second half of ZxCopy
; bridges the paging switch. The first can still hold a far match.
zxEvict
        ld a,(slotCount)
        cp 2
        ret nc
        ld a,(zxOutPage)
        or a
        ret z
        push hl
        push de
        push bc
        ld h,d
        ld l,e
        ld de,(zxEvictTo)
        bit 6,d
        jr nz,zxEvictShadow
        ldir
        jr zxEvictDone
zxEvictShadow
        push de
        ld de,ZxCopy+zxHalfCopy
        ldir
        call zxShadowPage
        pop de
        pop bc
        push bc
        ld hl,ZxCopy+zxHalfCopy
        ldir
        call zxMapCurrent
zxEvictDone
        pop bc
        ld hl,(zxHistoryAt)
        add hl,bc
        call zxWrapHistory
        ld (zxHistoryAt),hl
        pop de
        pop hl
        ret

zxWrapHistory
        ld de,(zxHistoryLimit)
        or a
        sbc hl,de
        ret nc
        add hl,de
        ret

zxShadowPage
        ifdef TS_VIEW
        jp tsShadowPage
        else
        ld a,plugin.FnPage7
        jp plugin.Call
        endif

zxHistoryColdSize equ Font64-ZxAfterMouse+ZxCopy-Start+viewModeSetup-ZxCopy-2*zxHalfCopy
zxHistoryGapSize equ LineBuffer-ImageEnd+digitTable-RowStartsEnd
        ifdef TS_VIEW
zxHistoryFontSize equ GmxFontEnd-GmxFont
        else
zxHistoryFontSize equ 0
        endif
zxHistoryDumpSize equ zxShadowSize+ZxInactiveEnd-hrProbe+zxHistoryGapSize+zxHistoryColdSize+zxHistoryFontSize+256-64
zxHistoryTextSize equ zxHistoryDumpSize+BlockStarts-digitTable+nextPage-dumpToText

zxSizeHistory
        ld hl,zxHistoryDumpSize
        ld a,(dumpMode)
        or a
        jr nz,zxHistorySized
        ld hl,zxHistoryTextSize
zxHistorySized
        ld (zxHistoryLimit),hl
        ret

zxHistorySegments
        dw zxShadowSize,#DB00
        dw ZxInactiveEnd-hrProbe,ZxInactiveEnd
        dw LineBuffer-ImageEnd,LineBuffer
        dw digitTable-RowStartsEnd,digitTable
        dw Font64-ZxAfterMouse,Font64
        dw ZxCopy-Start,ZxCopy
        dw viewModeSetup-ZxCopy-2*zxHalfCopy,viewModeSetup
        ifdef TS_VIEW           ;the font is in video RAM before opening a packed file
        dw GmxFontEnd-GmxFont,GmxFontEnd
        endif
        dw 256-64,BlockStarts+256 ;only slot 0 has block hints in the single-bank stream
        dw BlockStarts-digitTable,BlockStarts
        dw nextPage-dumpToText,nextPage
        ifndef GMX_VIEW
        ifndef ATM_VIEW         ;both the ATM and GMX viewers require the multi-bank text cache at entry
        assert pageSize+zxHistoryTextSize >= 23358 && pageSize+zxHistoryDumpSize >= 23018
        endif
        endif
