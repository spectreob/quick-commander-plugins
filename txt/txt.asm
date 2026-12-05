; SPDX-License-Identifier: MIT (see LICENSE)
;
; _TX detects texts and opens QC's text viewer. Its links include text formats whose lines may exceed
; the 256-byte limit of QC's built-in check. A linked extension other than C or CFG is treated as text.
; CFG checks the first 4K for binary control codes without requiring UTF-8 or line ends.
; C checks the first 4K, allowing up to (n-1)/64 control codes (0 and 11..31 except CR; TAB and the ACEdit
; colours 1..9 are allowed). Trim trailing 0 and #1A bytes from a shorter file. Require at least 16 UTF-8
; sequences and validate all bytes from #80 on; allow a sequence cut by the window boundary.
; ReasonText opens the text viewer as V does. It chooses the encoding. ReasonNotMine lets QC continue
; with the original window.
;
; Build: just build in the plugins' folder, or sjasmplus txt/txt.asm (writes the file _TX).
        device ZXSPECTRUM128
        include "../plugin.asm"
        module txt

Window          equ #C000       ;the file's first 16K
ScanSize        equ 4096        ;the bytes looked at, as QC's check
SequencesMin    equ 16          ;a code file's UTF-8 sequences wanted
StackRoom       equ 32          ;our calls and the ROM's interrupt

        org plugin.At
        pluginHeader Size
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockExtension)
        or #20
        cp "c"
        jp nz,isText            ;a text by its extension
        ld b,0                  ;C needs the UTF-8 check after the control codes
        ld a,(ix+plugin.BlockExtension+1)
        cp " "
        jr z,scanLengthOf
        or #20
        cp "f"
        jp nz,isText
        ld a,(ix+plugin.BlockExtension+2)
        or #20
        cp "g"
        jr nz,isText
        inc b                   ;CFG needs only the control code check
scanLengthOf
        ld e,(ix+plugin.BlockLength)
        ld d,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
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
        jr z,notMine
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
        jr z,notMine
        bit 0,b
        jr nz,scanCount
        ld hl,-16
        add hl,de
        jr nc,notMine           ;under 16 bytes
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
        inc a
        jr nz,codeCount
        bit 0,b
        jr nz,notMine           ;a zero byte in the CFG sample is binary
codeCount
        dec c
        jp m,notMine
codeNext
        dec de
        ld a,d
        or e
        jr nz,codeByte
        bit 0,b
        jr nz,isText
        call utf8
        jr nz,notMine
isText
        ld a,plugin.ReasonText
        jp plugin.Exit
notMine
        ld a,plugin.ReasonNotMine
        jp plugin.Exit

; utf8: Z if the n bytes (scanLength) at the window are UTF-8 with SequencesMin sequences at least. Spoils AF, BC, DE,
; HL.
utf8
scanLength equ $+1
        ld de,0
        ld hl,Window
        ld c,SequencesMin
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

        endmodule
CodeEnd

Size            equ CodeEnd+txt.StackRoom-plugin.At

        savebin "_TX",plugin.At,CodeEnd-plugin.At
