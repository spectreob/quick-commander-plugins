; SPDX-License-Identifier: MIT (see LICENSE)
;
; The example to begin a plugin with: prints the file's name in the bottom line and waits for a key. hello.c is the same
; plugin in C, step by step.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module hello

LineLength      equ 51          ;characters in a line of QC's font
StackRoom       equ 96

        org plugin.At
        pluginHeader Size,plugin.KindUnset,0,0,0,0
        ; the whole bottom line, so nothing of QC's is left in it
        ld hl,line
        ld de,line+1
        ld bc,LineLength-1
        ld (hl)," "
        ldir
        ; the file's name and extension
        ld hl,title
        ld de,line+1
        ld bc,titleEnd-title
        ldir
        push ix                 ;the file's block, its name is first
        pop hl
        ld de,line+7
        ld bc,plugin.BlockExtension-plugin.BlockName
        ldir
        ld de,line+16           ;HL is at the extension
        ld bc,plugin.BlockLength-plugin.BlockExtension
        ldir
        ; line 23 from its left edge
        ld hl,line
        ld b,LineLength
        ld de,23*256
        ld a,plugin.FnPrint
        call plugin.Call
        ; its colours: bright white on black
        ld hl,#5AE0
        ld de,#5AE1
        ld bc,31
        ld (hl),#47
        ldir
        ; wait for a key, looking once a frame
wait
        ld a,plugin.FnKey
        call plugin.Call
        ret nz                  ;as plugin.Exit with ReasonEnd
        halt
        jr wait

title           db "File:"
titleEnd
codeEnd
line            equ codeEnd     ;the memory after the code, not in the file
Size            equ line+LineLength+StackRoom-plugin.At
        savebin "HELLO",plugin.At,codeEnd-plugin.At
        endmodule
