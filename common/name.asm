; SPDX-License-Identifier: MIT (see LICENSE)
;
; The file's name on line 22 for a music plugin's ShowFormat (its format's 8 characters first): the long name
; (plugin.ValLongName to the plugin's NameText, 256 bytes) or the 8.3 one (IX's block: the name, a dot, the
; extension; the spaces left out), 43 characters at most (the line's rest).

; ShowFileName prints the file's name at line 22 past the format. In: IX the file's block. Spoils AF, BC, DE, HL.
ShowFileName
        push ix
        ld hl,NameText
        ld a,plugin.ValLongName
        call plugin.Get
        pop ix
        jr c,shortName          ;an earlier QC's: none such
        ld a,l                  ;(255 at most: the buffer's 256 bytes with the 0)
        or a
        jr z,shortName
        ld b,a
        cp 51-8
        jr c,namePrinted
        ld b,51-8               ;line 22's rest
namePrinted
        ld hl,NameText
        ld de,22*256+8*CharWidth
        jp Print
shortName                       ;the block's name and extension, the spaces left out
        ld de,NameText
        push ix
        pop hl
        ld b,8
        call nameCopy
        ld a,"."
        ld (de),a
        inc de
        ld b,3
        call nameCopy
        ld a,e
        sub low NameText
        ld b,a
        jr namePrinted
; nameCopy copies B characters from HL to DE but spaces. Spoils AF, B, HL.
nameCopy
        ld a,(hl)
        inc hl
        cp " "
        jr z,nameSpace
        ld (de),a
        inc de
nameSpace
        djnz nameCopy
        ret

