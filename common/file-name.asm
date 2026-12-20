; SPDX-License-Identifier: MIT (see LICENSE)
;
; The file's name in the plugin's NameText (256 bytes): the long name (plugin.ValLongName) or the 8.3 one (IX's block:
; the name, a dot, the extension; the spaces left out).

; FileName puts the file's name in NameText. In: IX the file's block. Out: B its characters (1..255). Spoils AF, C,
; DE, HL.
FileName
        push ix
        ld hl,NameText
        ld a,plugin.ValLongName
        call plugin.Get
        pop ix
        jr c,shortName          ;an earlier QC's: none such
        ld a,l                  ;(255 at most: the buffer's 256 bytes with the 0)
        ld b,a
        or a
        ret nz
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
        ret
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
