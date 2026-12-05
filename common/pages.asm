; SPDX-License-Identifier: MIT (see LICENSE)
;
; A file past the window in the plugin's pages: QC gives the file's first 16K at #C000 (page 0); the plugin reads the
; rest it wants into its pages 1..ValPages-1 (FnRead), then pages them in as it plays (FnPage). A 128K has page 0
; alone. ReasonAs's data (BlockEsx InPages: a transparent unpacker's, a detector's) are in the pages already, its 16K k
; in page k: ReadFrom pages in those asked for where they lie, FnRead has none of them. The files of common/ have no
; module of their own: a plugin includes them in its module.

; HasPages: NC if the plugin has A pages at least (ValPages; an earlier QC's error: CF); the file's place noted for
; ReadFrom (IX its block: BlockEsx). Spoils AF, E, HL.
HasPages
        ld e,a
        ld a,(ix+plugin.BlockEsx)
        ld (FileEsx),a
        ld a,plugin.ValPages
        call plugin.Get
        ret c
        ld a,h
        or a
        ret nz                  ;256 and more (NC: OR's)
        ld a,l
        cp e
        ret

; ReadFrom reads BC of the file's bytes from its byte HL on into the plugin's page D, where they lie from #C000 plus
; HL's low byte (FnRead: slow; the whole 256-byte blocks; HL's low byte and BC #4000 at most together), page D in. A
; file in the pages (HasPages noted it) is there already: a 16K k from its first block is page k's (the reads asked
; for then: MYM's Load), page D in. Out: HL their place; CF and A QC's error. Spoils AF, BC, DE (IX kept).
ReadFrom
        ld a,(FileEsx)
        cp plugin.InPages
        jr z,readPaged
        push hl
        ld a,c
        add a,l
        ld c,a
        jr nc,readCount
        inc b                   ;the bytes from the first block's start
readCount
        ld l,h
        ld h,0                  ;the first block
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        ret c
        ld h,#C0
        ret
readPaged
        ld a,d
        call PageIn
        ld h,#C0                ;(NC: FnPage's)
        ret

; PageIn pages the plugin's page A in at #C000 (FnPage, fast). Keeps BC, DE, HL; spoils AF.
PageIn
        push hl
        ld l,a
        ld a,plugin.FnPage
        call plugin.Call
        pop hl
        ret

FileEsx                         ;the file's block's BlockEsx (HasPages'): InPages, the file in the pages
        db 0
