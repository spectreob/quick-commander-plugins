; SPDX-License-Identifier: MIT (see LICENSE)
;
; The transparent unpackers' common part (UnHrust, UnZX0): a file of an extension X_Y (the packer's X, the data's type
; Y: QC's P gives z_Y, QC 3.11's h p_Y; on FAT SONG.Z_M) buffered in the plugin's memory (Buffer and BufferSize,
; or portions with FnRead), unpacked into the plugin's pages, a file's 16Ks (page 0 the
; window at #C000, then pages 1..; ValPages, 4 at most: 64K less a byte; a 128K the window alone), and given to QC as a
; file of type Y (ReasonAs: QC's plugins of Y take it); a broken stream's window put back, the file QC's
; (ReasonNotMine). The output: DE its address in page OutPage (0 at a page's end when no page is past it); a match
; from an earlier page copied by places (CopyFar: ../common/move.asm through Bounce, the plugin's 256 bytes). The
; plugin's module includes ../common/pages.asm and ../common/move.asm too. The files of common/ have no module of
; their own: a plugin includes them in its module.

Window          equ #C000       ;the file's 16K, the data unpacked there on (the plugin's page 0)
WindowSize      equ #4000

        ifndef StreamInput
; Taken checks the file of the block at IX for an unpacker: a type in its extension's third character (not a space),
; its length 1..BufferSize (the whole file in the window, then in the buffer); the pages the output may take noted
; (PagesMost), the output at page 0. Out: NC, BC = the length; CF: not the unpacker's. Spoils AF, HL.
Taken
        endif
; WithType saves the block and checks it has a third extension character, or (with StreamInput) a type alone (TR-DOS's
; p of some disks: Given gives its data as code). CF: neither.
WithType
        ld (blockAt),ix
        ld a,(ix+plugin.BlockExtension+2)
        cp " "+1
        ifdef StreamInput
        ret nc
        ld a,(ix+plugin.BlockExtension+1)
        cp " "+1
        ccf                     ;a space: a type alone, NC
        ret
        else
        ret c                   ;no type to give the data
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,takenNot
        ld c,(ix+plugin.BlockLength)
        ld b,(ix+plugin.BlockLength+1)
        ld (FileLength),bc
        ld a,b
        or c
        jr z,takenNot
        endif

; WithPages starts the output in page 0 and notes how many pages it can use. Keeps BC and IX.
WithPages
        xor a
        ld (OutPage),a
        ld a,plugin.ValPages
        call plugin.Get
        ld a,1
        jr c,pagesSet           ;an earlier QC's: the window alone
        ld a,h
        or a
        ld a,pagesLimit
        jr nz,pagesSet
        ld a,l
        cp pagesLimit
        jr c,pagesSet
        ld a,pagesLimit
pagesSet
        ld (PagesMost),a
        ifndef StreamInput
        ld hl,BufferSize
        or a
        sbc hl,bc               ;CF past the buffer
        endif
        ret
        ifndef StreamInput
takenNot
        scf
        ret
        endif
pagesLimit      equ 4           ;a place a word: 64K

; Kept copies the file (FileLength bytes) from the window to Buffer. Spoils BC, DE, HL.
Kept
        ld hl,Window
        ld de,Buffer
        ld bc,(FileLength)
        ldir
        ret

; RestoreKept: the window (page 0) put back from Buffer, the file QC's.
        ifndef StreamInput
Broken
        endif
RestoreKept
        xor a
        call PageIn
        ld hl,Buffer
        ld de,Window
        ld bc,(FileLength)
        ldir
; NotMine: the file QC's (ReasonNotMine), the window as given.
NotMine
        ifdef HRUST_WRITER
        jp un.NotPacked
        else
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
        endif

; Given gives the data in the pages from #C000 of page 0 on, BC bytes (1..65535), to QC as a file of the type the
; extension's third character names (none: C, code, its text or music the detectors' of C) (ReasonAs): the type and
; two spaces to the block's extension, BC to its length; page 0 in.
Given
        ifdef HRUST_WRITER
        jp un.WriteBlock
        else
        xor a
        call PageIn
        ld ix,(blockAt)
        ld (ix+plugin.BlockLength),c
        ld (ix+plugin.BlockLength+1),b
        ld (ix+plugin.BlockLength+2),0
        ld a,(ix+plugin.BlockExtension+2)
        cp " "+1
        jr nc,givenType
        ld a,"C"
givenType
        ld (ix+plugin.BlockExtension),a
        ld a," "
        ld (ix+plugin.BlockExtension+1),a
        ld (ix+plugin.BlockExtension+2),a
        ld a,plugin.ReasonAs
        jp plugin.Exit
        endif

; Put writes BC bytes (1 at least) from HL (the plugin's memory) to the output, page by page. Out: HL and the output
; past them. Keeps AF; spoils BC.
Put
        push af
putNext
        ld (putLeft),bc
        push hl
        ld hl,0
        or a
        sbc hl,de
        ld b,h
        ld c,l                  ;the page's room
        ld hl,(putLeft)
        or a
        sbc hl,bc
        jr nc,putRoom           ;the room whole, HL the rest
        ld bc,(putLeft)
        ld hl,0
putRoom
        ld (putLeft),hl
        pop hl
        ldir
        ld a,d
        or e
        call z,OutPageNext
        ld bc,(putLeft)
        ld a,b
        or c
        jr nz,putNext
        pop af
        ret

; OutPageNext: the output at its page's end (DE 0): the next page in, DE #C000; none past it (PagesMost), DE left 0.
; Keeps BC, HL; spoils AF.
OutPageNext
        ld a,(OutPage)
        inc a
        push hl
        ld hl,PagesMost
        cp (hl)
        pop hl
        ret nc
        ld (OutPage),a
        call PageIn
        ld d,high Window
        ret

; OutAt: HL the output's place (its byte in the data: OutPage's 16Ks and DE's offset in its page). Keeps BC, DE;
; spoils AF.
OutAt
        ld a,(OutPage)
        rrca
        rrca
        add a,d
        add a,#40               ;DE less #C000 (DE 0: the page's end, #4000)
        ld h,a
        ld l,e
        ret

; CopyFar copies a match of BC bytes (1 at least) from HL back (HL the offset, negative) to the output by places
; (Forward: a page and another through Bounce), within the pages (the caller's check: UnZX0's room, UnHrust's data's
; end); a match from before the data Broken. Out: the output past it, its page in. Keeps A (UnZX0's bits); spoils F, BC,
; HL.
CopyFar
        push af
        push hl
        call OutAt
        ex de,hl                ;DE the output's place
        pop hl
        add hl,de               ;the match's
        jp nc,Broken            ;before the data
        call Forward
        dec de                  ;the last byte's place: its page in (Forward's)
        ld a,d
        rlca
        rlca
        and 3
        ld (OutPage),a
        ld a,d
        or high Window
        ld d,a
        inc de
        ld a,d
        or e
        call z,OutPageNext
        pop af
        ret

blockAt                         ;the file's block (IX at the entry)
        dw 0
FileLength                      ;the file's length: the window's bytes, the buffer's
        dw 0
putLeft                         ;Put's bytes still to write
        dw 0
OutPage                         ;the output's page
        db 0
PagesMost                       ;the pages the output may take: ValPages, pagesLimit at most
        db 0
