; SPDX-License-Identifier: MIT (see LICENSE)
;
; The HTML parser's startup image has already served its purpose. Use that
; fixed area as the transfer buffer before the font tail takes its new contents.

copyLinkBank
        ld hl,(FontHeadingsEnd)
        ld de,LinkSignature
        or a
        sbc hl,de
        jp nz,fontBadFile
        ld a,plugin.ValPages
        call plugin.Get
        ld a,l
        cp LinkBank+1
        ld hl,FontHeadingsEnd
        ld bc,LinkPayloadSize
        ifdef READER_WIDE
        ret c
        else
        jr nc,linkCopyReady
        ; With three pages only, borrow the optional panels copy. QC checks
        ; its sum and redraws the panels when the reader closes.
        ld hl,(FontHeadingsEnd+LinkPayloadSize)
        ld de,LinkFallbackSignature
        or a
        sbc hl,de
        jp nz,fontBadFile
        ld hl,LinkFallback+LinkEntryOffset
        ld (linkHooksImage+linkBankEntry-linkHooksAt),hl
        ld a,ChecksPage
        ld (linkHooksImage+linkBankNumber-linkHooksAt),a
        ld hl,FontHeadingsEnd+LinkPayloadSize
        ld bc,LinkFallbackSize
linkCopyReady
        endif
        ld de,PagesImage
        ldir
        ifdef READER_WIDE
        ld l,LinkBank
        else
        ld a,(linkHooksImage+linkBankNumber-linkHooksAt)
        ld l,a
        endif
        xor a
        call plugin.Call
        ifndef READER_WIDE
        ld a,l
        endif
        ld hl,PagesImage
        ld de,LinkPage
        ld bc,LinkPayloadSize
        ifndef READER_WIDE
        cp ChecksPage
        jr nz,linkCopyCode
        ld de,LinkFallback
        ld bc,LinkFallbackSize
linkCopyCode
        endif
        ifndef READER_WIDE
        push de
        endif
        ldir
        ifdef READER_WIDE
        ld de,LinkPage+LinkEnvOffset
        else
        pop hl
        push hl
        ld de,LinkEnvOffset
        add hl,de
        ex de,hl
        endif
        ld hl,linkEnvImage
        ld bc,linkEnvEnd-linkEnvImage
        ldir
        ifdef READER_WIDE
        ld hl,0
        ld (LinkPage+LinkFocusOffset),hl
        ld (linkDisabled),hl
        else
        pop hl
        ld a,h
        cp high LinkFallback
        jr nz,linkInitFocus
        push hl
        ld hl,linkClipImage
        ld de,LinkFallback+LinkClipOffset
        ld bc,6
        ldir
        pop hl
linkInitFocus
        ld de,LinkFocusOffset
        add hl,de
        xor a
        ld (hl),a
        inc hl
        ld (hl),a
        ld (linkHooksImage+linkDisabled-linkHooksAt),a
        ld (linkHooksImage+linkDisabled-linkHooksAt+1),a
        endif
        ld a,1
        jp mapPage

linkEnvImage
        linkPatch formatClassLine,#C3,linkLineHook
        linkPatch linkSpanPatch,#C4,linkSpanHook
        ifdef READER_WIDE
        linkPatch linkTablePatch,#CD,formatClassLine
        else
        linkPatch linkTablePatch,#CD,wrapRestoreHeader
        endif
        linkPatch linkMdOpenPatch,#CD,linkMdOpenHook
        linkPatch linkMdClosePatch,#CD,linkMdCloseHook
        linkPatch linkHtmlPatch,#CD,linkHtmlHook
        dw linkKeySetup,keyTable,linkFocusedKey,MousePlace,baseY,itemY,itemHeight
        dw formatLow,lineOff+2,linkClose,linkSkip,coding
        db TextRows
        ifdef READER_TS
        db 1
        else
        ifdef READER_WIDE
        db 2
        else
        db 0
        endif
        endif
linkEnvEnd
        assert linkEnvEnd-linkEnvImage == LinkPatchSize*LinkPatchCount+12*2+2

        ifndef READER_WIDE
linkClipImage
        dw linkViewport,linkClipViewport,linkClipTop
placeLinkHooks
        ld hl,linkHooksImage
        ld de,linkHooksAt
        ld bc,linkHooksEnd-linkHooksAt
        ldir
        ret
linkHooksImage
linkHooksAt equ textLength+3
        disp linkHooksAt
        linkHooks
linkHooksEnd
        ent
        assert linkHooksEnd <= linkHooksCopied
        endif
