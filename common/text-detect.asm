; SPDX-License-Identifier: MIT (see LICENSE)
;
; Recognise text by extension and check ambiguous C and CFG files in their first window (an unpacker's C, in the
; pages, as a CFG: no UTF-8 needed). ACEdit's colour codes count as text, its pictures after the text's zero are
; left out.
; IX = the file block. Z for text. Spoils AF, BC, DE, HL.
TextSequencesMin equ 16

DetectText
        ld a,(ix+plugin.BlockExtension+1)
        cp "_"
        jp z,rejectedText
        ld a,(ix+plugin.BlockExtension)
        or #20
        cp "c"
        jp nz,detectedText            ;a text by its extension
        ld b,0                  ;C needs the UTF-8 check after the control codes
        ld a,(ix+plugin.BlockExtension+1)
        cp " "
        jr nz,detectCfg
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr nz,scanLengthOf
        inc b                   ;an unpacker's C: as a CFG, a zero byte binary
        jr scanLengthOf
detectCfg
        or #20
        cp "f"
        jp nz,detectedText
        ld a,(ix+plugin.BlockExtension+2)
        or #20
        cp "g"
        jr nz,detectedText
        inc b                   ;CFG needs only the control code check
scanLengthOf
        call AceTrimBlock
        or a
        jr nz,scanFull
        ld hl,-ScanSize
        add hl,de
        jr c,scanFull           ;4K and more
        ld a,b
        or a
        jr nz,scanSet           ;CFG: scan all its bytes, including any trailing zeroes
        ld hl,Window-1          ;shorter: its trailing 0s and #1As left out
        add hl,de
trimLast
        ld a,d
        or e
        jr z,rejectedText
        ld a,(hl)
        dec hl
        or a
        jr z,trimOne
        cp #1A
        jr nz,scanSet
trimOne
        dec de
        jr trimLast
scanFull
        ld de,ScanSize
scanSet                         ;DE = n
        ld a,d
        or e
        jr z,rejectedText
        bit 0,b
        jr nz,scanCount
        ld hl,-16
        add hl,de
        jr nc,rejectedText           ;under 16 bytes
        ld (scanLength),de
scanCount
        ld h,d                  ;C = the control codes let, (n-1)/64
        ld l,e
        dec hl
        add hl,hl
        add hl,hl
        ld c,h
        ld hl,Window
codeByte
        ld a,(hl)
        inc hl
        cp " "
        jr nc,codeNext
        cp 10
        jr z,codeNext
        cp 13
        jr z,codeNext
        dec a
        cp 9
        jr c,codeNext           ;1..9: TAB and ACEdit's colours
        sub 13
        cp 7
        jr c,codeNext           ;14..20: ACEdit's bright colours
        add a,14
        jr nz,codeCount
        bit 0,b
        jr nz,rejectedText           ;a zero byte in the CFG sample is binary
codeCount
        dec c
        jp m,rejectedText
codeNext
        dec de
        ld a,d
        or e
        jr nz,codeByte
        bit 0,b
        jr nz,detectedText
        call utf8
        jr nz,rejectedText
detectedText
        xor a
        ret
rejectedText
        or 1
        ret

; utf8: Z if the n bytes (scanLength) at the window are UTF-8 with SequencesMin sequences at least. Spoils AF, BC, DE,
; HL.
utf8
scanLength equ $+1
        ld de,0
        ld hl,Window
        ld c,TextSequencesMin
utf8Byte
        ld a,(hl)
        inc hl
        cp #80
        jr c,utf8Next
        cp #C2
        jr c,utf8Not            ;#80..#C1 start none
        ld b,1                  ;the bytes after the first
        cp #E0
        jr c,utf8Sequence
        inc b
        cp #F0
        jr c,utf8Sequence
        inc b
        cp #F5
        jr nc,utf8Not
utf8Sequence
        dec de
        ld a,d
        or e
        jr z,utf8End            ;cut by the scan's end
        ld a,(hl)
        inc hl
        xor #80
        cp #40
        jr nc,utf8Not
        djnz utf8Sequence
        ld a,c
        or a
        jr z,utf8Next
        dec c
utf8Next
        dec de
        ld a,d
        or e
        jr nz,utf8Byte
utf8End
        ld a,c
        or a                    ;Z: SequencesMin and more
        ret
utf8Not
        or #FF                  ;NZ
        ret

; ACEdit's text ends with a zero followed by 288-byte picture rows. Require a reference to an existing row
; at the start of at least one line. A:DE = the file's length (AceTrimBlock gets it from IX).
; Out: CF and DE = the text's length on success. Keeps A, BC.
AceTrimBlock
        ld e,(ix+plugin.BlockLength)
        ld d,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
AceTrim
        or a
        ret nz
        push bc
        push de
        ld b,d
        ld c,e
        ld a,d
        cp high #4000
        jr c,aceTrimScan
        ld bc,#4000
aceTrimScan
        ld a,b
        or c
        jr z,aceTrimNot
        ld hl,Window
        xor a
        cpir
        jr nz,aceTrimNot
        ld bc,-Window
        add hl,bc
        ex de,hl                ;DE = the offset after the zero
        pop hl
        push hl
        call AceRows
        jr nz,aceTrimNot
        ld c,a                  ;picture row count
        ld hl,Window
aceReference
        ld a,(hl)
        cp #FF
        jr nz,aceTextByte
        inc hl
        ld a,(hl)
        sub #80
        jr c,aceTextNext
        cp c
        jr c,aceTrimFound
aceTextNext
        ld a,(hl)
aceTextByte
        inc hl
        or a
        jr z,aceTrimNot
        cp 13
        jr z,aceReference
        cp 10
        jr nz,aceTextNext
        jr aceReference
aceTrimFound
        pop hl
        dec de
        pop bc
        xor a
        scf
        ret
aceTrimNot
        pop de
        pop bc
        xor a
        ret

; Z when the bytes from offset DE to length HL are a whole number of ACEdit's picture rows, A of them. Spoils BC, HL.
AceRows
        xor a
        sbc hl,de
        ld bc,288
aceRowsNext
        inc a
        sbc hl,bc
        ret z
        jr nc,aceRowsNext
        ret
