; SPDX-License-Identifier: MIT (see LICENSE)
;
; Try the text viewer on a C file only if its first window looks like text; an unpacker's data in the pages go to it
; as a TXT.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module dt

Window          equ #C000
ScanSize        equ 4096
StackRoom       equ 96

        org plugin.At
        pluginHeader Size,plugin.KindDetect,0,0,0,0
Start
        assert Start == plugin.Entry
        call DetectText
        jr nz,decline
        ld a,(ix+plugin.BlockEsx)
        cp plugin.InPages
        jr z,unpackedText
        call SingleSpectrum
        jr c,diskText
        jr nz,diskText
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr nz,decline
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld de,#4001
        sbc hl,de
        jr c,unpackedText
        jr decline
diskText
        ld hl,"V"
        ld a,plugin.ValLaunchKey
        call plugin.Put
        ld a,plugin.ReasonText
        jr c,leave
        ld a,plugin.ReasonKey
leave
        jp plugin.Exit
decline
        ld a,plugin.ReasonNotMine
        jr leave
; An unpacker's data stay in the pages for the text viewer: read again, they would be unpacked again.
unpackedText
        ld (ix+plugin.BlockExtension),"T"
        ld (ix+plugin.BlockExtension+1),"X"
        ld (ix+plugin.BlockExtension+2),"T"
        ld a,plugin.ReasonAs
        jr leave

        include "../common/text-detect.asm"
        include "../common/single-screen.asm"
ImageEnd
        endmodule

Size            equ dt.ImageEnd-plugin.At+dt.StackRoom
        assert Size <= plugin.SizeMost
        savebin "FINDTYPE",plugin.At,dt.ImageEnd-plugin.At
