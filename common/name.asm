; SPDX-License-Identifier: MIT (see LICENSE)
;
; The file's name on line 22 for a music plugin's ShowFormat (its format's 8 characters first): FileName's (the long
; name or the 8.3 one), 43 characters at most (the line's rest).

; ShowFileName prints the file's name at line 22 past the format. In: IX the file's block. Spoils AF, BC, DE, HL.
ShowFileName
        call FileName
        ld a,b
        cp 51-8
        jr c,namePrinted
        ld b,51-8               ;line 22's rest
namePrinted
        ld hl,NameText
        ld de,22*256+8*CharWidth
        jp Print
        include "file-name.asm"
