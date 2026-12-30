; SPDX-License-Identifier: MIT (see LICENSE)

; screenSetup colours the text and the line below, clears the pixels and shows the file's name.
screenSetup
        ld ix,block
        call FileName           ;the long name or the 8.3 one, cut to its field (a slow call: before the clearing)
        ld a,b
        cp NameMost
        jr c,nameFits
        ld b,NameMost
nameFits
        push bc
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,lookSet
        ld hl,#3007
lookSet
        ld a,h
        ld (infoColour),a
        ld hl,#4000
        ld de,#4001
        ld bc,#17FF
        ld (hl),l
        call fillScreenBlocks   ;the pixels (the first page then drawn behind the curtain shows a clean sheet)
        ld hl,#5800
        ld de,#5801
        ld bc,StatusRow*32-1
        ld (hl),TextColour
        call fillScreenBlocks
        ld a,(infoColour)
        ld (de),a
        ld h,d
        ld l,e
        inc de
        call Ldi31
        pop bc
        ld hl,NameText
        ld de,StatusRow*256+5
        jp print

; makeRows fills the screen rows' addresses (RowLow, RowHigh).
makeRows
        ld hl,RowLow+ClipBias
        ld de,#4000
        ld b,192/8
makeRowCell
        ld c,8
makeRow
        ld (hl),e
        inc h
        ld (hl),d
        dec h
        inc l
        inc d
        dec c
        jr nz,makeRow
        ld a,e
        add a,32
        ld e,a
        jr c,makeRowNext
        ld a,d
        sub 8
        ld d,a
makeRowNext
        djnz makeRowCell
        ret
