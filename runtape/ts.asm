; TS-Conf's ROM copies. Nothing switches out the real ROM until the last call to QC has returned.
; All I/O addresses and the reserved pages come from ValRomRam. The game uses the 128K #7FFD span.
        module tsTape

tapeHeaderBytes equ 19          ;length on tape: flag, the 17 header bytes and parity
headerLineHigh  equ window+2+1+14
basicEditLine   equ #5C59
basicExecute    equ #12CF

romGroup        equ tr.romRam+plugin.RomRamBase
romCount        equ tr.romRam+plugin.RomRamCount
romPorts        equ tr.romRam+plugin.RomRamPorts
romPages        equ tr.romRam+plugin.RomRamPages
window          equ #C000
romBasic48      equ 3
romBasic128     equ 2
copyMode        equ #44         ;128K span, exact Page0, real ROM
playMode        equ #48         ;128K span, standard ROM mapping, write protected RAM
romLoad         equ #0556
romInternal     equ #0562
romContinue     equ #0567       ;past the keyboard IN, RRA and AND of LD-BYTES
kbdWrapper      equ #386E       ;ZX-Evo's keyboard extension in the BASIC 48 ROM
kbdExtBranch    equ #3874
romRoom         equ #3C97       ;unused bytes of the standard BASIC 48 ROM, before the font
stripeBytes     equ 128         ;a border change about every 4.4K T-states in a long copy

; Snapshot the active BASIC 48 into its reserved page with QC's pager still intact.
; The firmware may use the tape gate's padding. Keep a plain BASIC ROM for the game.
Clone48
        ld a,(tr.romRam+plugin.RomRamGroup)
        add a,romBasic48
        call tr.page
        ld hl,0
        ld de,window
        ld bc,#4000
        ldir
        ld hl,window+romLoad
        ld de,tapeSignature
        ld b,tapeSignatureEnd-tapeSignature
tapeCheck
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz tapeCheck
        call blankGate
        ret z
        call romSums
        ld ix,firmware
        ld b,2
firmwareCheck
        ld a,l
        cp (ix)
        jr nz,firmwareNext
        ld a,h
        cp (ix+1)
        jr nz,firmwareNext
        ld a,e
        cp (ix+2)
        jr nz,firmwareNext
        ld a,d
        cp (ix+3)
        jr z,firmwareFound
firmwareNext
        inc ix
        inc ix
        inc ix
        inc ix
        inc ix
        inc ix
        djnz firmwareCheck
        jr clearGate
firmwareFound
        ld l,(ix+4)
        ld h,(ix+5)
restoreBytes
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,d
        or e
        jr z,clearGate
        set 7,d
        set 6,d
        ld c,(hl)
        inc hl
        ld b,0
        ldir
        jr restoreBytes
clearGate
        ld hl,window+romRoom
        ld de,window+romRoom+1
        ld bc,#3D00-romRoom-1
        ld (hl),0
        ldir
        call romSums
        ex de,hl
        ld bc,#E4A8
        or a
        sbc hl,bc
        ret nz
        ex de,hl
        ld bc,#F1EE
        sbc hl,bc
        ret z
        ; The variant with a different lower half also has the standard upper half.
        ld bc,#3C1D-#F1EE
        or a
        sbc hl,bc
        ret

blankGate
        ld hl,window+romRoom
        ld b,gateSize
blankNext
        ld a,(hl)
        inc hl
        inc a
        jr z,blankByte
        dec a
        ret nz
blankByte
        djnz blankNext
        ret
        assert gateSize < 256

tapeSignature
        db #14,#08,#15,#F3,#3E,#0F,#D3,#FE,#21,#3F,#05,#E5,#DB,#FE,#1F,#E6,#20
tapeSignatureEnd
        assert tapeSignatureEnd-tapeSignature == romContinue-romLoad

; CRC-16/CCITT over each half of the private copy, seed #FFFF. The two
; fingerprints limit changes outside the unused area to known firmware.
; The table's high and low halves made first in tr's copyBuf (free before the file is read).
romSums
        ld hl,crcHigh
crcMake
        ld d,l
        ld e,0
        ld b,8
crcBit
        sla e
        rl d
        jr nc,crcNext
        ld a,d
        xor #10
        ld d,a
        ld a,e
        xor #21
        ld e,a
crcNext
        djnz crcBit
        ld (hl),d
        inc h
        ld (hl),e
        dec h
        inc l
        jr nz,crcMake
        ld hl,window
        call halfSum
        push de
        call halfSum
        pop hl
        ret
halfSum
        ld de,#FFFF
        ld bc,#2000
romByte
        ld a,(hl)
        xor d
        inc hl
        exx
        ld l,a
        ld h,high crcHigh
        ld a,(hl)
        exx
        xor e
        ld d,a
        exx
        inc h
        ld a,(hl)
        exx
        ld e,a
        dec bc
        ld a,b
        or c
        jr nz,romByte
        ret

; Evo firmware variants with DOS hooks in the former padding. Restore the
; entry points that refer to them before installing the tape gate.
firmware
        dw #B306,#DC0B,restore08
        dw #F4FF,#DA33,restore28
restore08
        dw #0008
        db 8,#2A,#5D,#5C,#22,#5F,#5C,#18,#43
        dw #0013
        db 2,#FF,#FF
        dw #005F
        db 4,#FF,#FF,#FF,#FF
        dw #0066
        db 14,#F5,#E5,#2A,#B0,#5C,#7C,#B5,#20,#01,#E9,#E1,#F1,#ED,#45
        dw #0EAC
        db 3,#F3,#06,#B0
        dw #15BE
        db 2,#F4,#09
        dw 0
restore28
        dw #0008
        db 8,#2A,#5D,#5C,#22,#5F,#5C,#18,#43
        dw #0014
        db 4,#FF,#FF,#FF,#FF
        dw #0569
        db 2,#4F,#BF
        dw #0EAD
        db 2,#06,#B0
        dw #0EF4
        db 4,#78,#FE,#03,#9F
        dw #11D8
        db 2,#00,#00
        dw #128C
        db 2,#DF,#0E
        dw #15BE
        db 2,#F4,#09
        dw #3BE1
        db 6,#00,#00,#00,#00,#00,#00
        dw 0

Prepare
        ld hl,(romPorts)
        ld (romPort0),hl
        ld (resetPage+logicOffset),hl
        ld (reset128Page+reset128Offset),hl
        ld hl,(romPorts+2)
        ld (logicPort1+logicOffset),hl
        ld hl,(romPorts+4)
        ld (gatePort+gateOffset),hl
        ld (logicPort2+logicOffset),hl
        ld (resetPage2+logicOffset),hl
        ld hl,(romPorts+6)
        ld (romPort3),hl
        ld (bootPort3+bootOffset),hl
        ld (logicPort3+logicOffset),hl
        ld hl,(romPorts+8)
        ld (romPortMode),hl
        ld (resetMode+logicOffset),hl
        ld (reset128Mode+reset128Offset),hl
        ld (bootPortMode+bootOffset),hl
        ld a,(romPages+1)
        ld (gateBank+gateOffset),a
        ld a,(romCount)
        ld (logicCount+logicOffset),a
        ld a,1
        call tr.page
        ld hl,logicImage
        ld de,window
        ld bc,logicSize
        ldir
; Store only the tape pages' physical numbers, in order (skip the four reserved copies).
        ld de,window+logicPages-Logic
        ld a,(tr.romRam+plugin.RomRamGroup)
        sub 2
        ld c,a
        ld hl,romPages+2
        jr z,copyRest
        ldir
copyRest
        ld bc,4
        add hl,bc
        ld a,(romCount)
        ld b,a
        ld a,(tr.romRam+plugin.RomRamGroup)
        sub 2
        neg
        add a,b
        jr z,pagesCopied
        ld c,a
        ld b,0
        ldir
pagesCopied
        call selectBootCommand
; Read the other three original ROMs. The checked BASIC 48 copy is already in its page.
        ld bc,(romPortMode)
        ld a,copyMode
        out (c),a
        ld e,0
        ld a,(romGroup)
        ld d,a
romCopy
        push de
        physicalPage romPort0,e
        physicalPage romPort3,d
        ld hl,0
        ld de,window
        ld bc,#4000
        ldir
        pop de
        inc d
        inc e
        ld a,e
        cp romBasic48
        jr nz,romCopy
        physicalPage romPort3,d
; W3 is the BASIC 48 copy. Keep the ROM's original #0556 prologue and the SA/LD-RET exit.
        ld hl,gateImage
        ld de,window+romRoom
        ld bc,gateSize
        ldir
        ld hl,window+romLoad
        ld de,window+nativeLoad
        ld bc,romContinue-romLoad
        ldir
        ld hl,hookImage
        ld de,window+romLoad
        ld bc,hookSize
        ldir
        ld hl,GateReset
        call putJump
        call tapeKeyboard
; Choose BASIC 128 only when the ROM matches the existing RunTape test.
        ld a,(romGroup)
        add a,romBasic128
        physicalPage romPort3,a
        ld bc,(romPort0)
        ld a,romBasic128
        out (c),a
        call tr.check128
        jr nz,choose48
        ld hl,reset128Image
        ld de,window+Reset128
        ld bc,reset128Size
        ldir
        ld hl,Reset128
        call putJump
        ld a,(tr.want128)
        or a
        jr z,choose48
        ld hl,boot128Ready
        ld (window+#0241),hl    ;target of the jump at the last ROM 1 call
        ld a,#C3
        ld (window+#0240),a
        xor a
        jr bootROM
choose48
        ld a,1
bootROM
        ld (bootRomBit+bootOffset),a
        ld a,(romGroup)
        physicalPage romPort0,a
        ld hl,bootImage
        ld de,#5B00
        ld bc,bootSize
        ldir
        jp #5B00
; The first BASIC program is the one requested. If LOAD will only place it in memory, start it with RUN.
; Inspect the prepared header in place, keeping its bytes and checksum for LD-BYTES.
selectBootCommand
        ld a,(window+logicPages-Logic)
        physicalPage romPort3,a
selectBootHeader
        ld hl,(window)
        ld de,tapeHeaderBytes
        or a
        sbc hl,de
        ret nz
        ld hl,(window+2)        ;flag and type: both zero for a BASIC header
        ld a,h
        or l
        ret nz
        ld a,(headerLineHigh)
        and #C0                 ;ROM's LD-PROG skips auto-start when either high bit is set
        ret z
        ld a,5
        ld (boot48LineSize+boot48Offset),a
        ld a,":"
        ld (boot48Command+3+boot48Offset),a
        ret

putJump
        ld a,#C3
        ld (window),a
        ld (window+1),hl
        ret
romPort0        dw 0
romPort3        dw 0
romPortMode     dw 0

; The Evo keyboard wrapper calls an extension through AY before the normal ULA scanner.
; Games use the same printer buffer for code. Use the ULA scan alone in the matching ROM copy.
tapeKeyboard
        ld hl,window+kbdWrapper
        ld de,kbdSignature
        ld b,kbdSignatureEnd-kbdSignature
kbdCheck
        ld a,(de)
        cp (hl)
        ret nz
        inc hl
        inc de
        djnz kbdCheck
        ld a,#18                ;skip the extension, retaining KEYBOARD's ULA scan
        ld (window+kbdExtBranch),a
        ret
kbdSignature
        db #DD,#E5,#FD,#CB,#01,#66,#28,#03,#CD,#42,#3A,#CD,#BF,#02,#DD,#E1,#C9
kbdSignatureEnd

; The shared prologue still sets AF' as in the original ROM. A clear carry in AF' is the real VERIFY.
hookImage       equ $
        disp romLoad
        inc d
        ex af,af'
        dec d
        jp gateFull
        ds romInternal-$
        nop                     ;both #0562 and #0563 are legal entrances
        jp gateLow
hookSize        equ $-romLoad
        ent

gateImage       equ $
        disp romRoom
gateFull
        ex af,af'
        jr nc,verifyFull
        ex af,af'
        di
        ld hl,tr.tapestub.SA_LD_RET
        push hl
        xor a                   ;from the full LD-BYTES entry, wait for BREAK at the end
        jr gateEnter
verifyFull
        ex af,af'
        jp nativeLoad+3         ;the original #0556 prologue has already run
gateLow
        ex af,af'
        jr nc,verifyLow
        ex af,af'
        di
        or 1                    ;from an internal entrance, return NC immediately at the end
        jr gateEnter
verifyLow
        ex af,af'
        jp nativeLoad+romInternal-romLoad
; BC and HL are restored after W2. The normal pushes are made on the game's stack before any mapping changes.
gateEnter
        push bc
        push hl
        push af
        ld bc,(gatePort)
gateRead2
        in a,(c)
        ld h,a                  ;the game's W2
        pop af
        ld a,h
gateBank equ $+1
        ld h,0
        out (c),h
        ld hl,0
        add hl,sp               ;the entry's Z is preserved
        jp Logic
GateReturn
        out (c),a
        pop hl
        pop bc
        ex af,af'
        ret
gatePort        dw 0
GateReset
        di
        ld bc,(gatePort)
        ld a,(gateBank)
        out (c),a
        jp LogicReset
nativeLoad
        ds romContinue-romLoad
        jp romContinue
gateEnd
        assert gateEnd <= #3D00 ;do not overwrite the BASIC font or the DOS entry points
        ent
gateSize        equ gateEnd-romRoom
gateOffset      equ gateImage-romRoom

; Same reset entry in BASIC 128. Its #0556 and #05xx mean other things.
reset128Image   equ $
        disp #00C7           ;the original cold start's RAM test (boot128 enters after it)
Reset128
        di
        ld hl,reset128Code
        ld de,#5B00
        ld bc,reset128End-reset128Code
        ldir
        jp #5B00
reset128Code
reset128Page equ $+1
        ld bc,0
        xor a
        out (c),a
reset128Mode equ $+1
        ld bc,0
        ld a,#40
        out (c),a
        rst 0
reset128End
        ent
reset128Offset  equ reset128Image-Reset128
reset128Size    equ reset128End-Reset128

; Copy a launcher into W1; it stays there only until W2 has the ordinary BASIC start code.
bootImage       equ $
        disp #5B00
bootStart
bootPort3 equ $+1
        ld bc,0
        ld d,0
clearBank
        ld a,d
        cp 2
        jr z,skipBank
        cp 5
        jr z,skipBank
        out (c),a
        push bc
        push de
        ld hl,window
        ld de,window+1
        ld bc,#3FFF
        ld (hl),l
        ldir
        pop de
        pop bc
skipBank
        inc d
        bit 3,d
        jr z,clearBank
        xor a
        out (c),a               ;program page 0
bootPortMode equ $+1
        ld bc,0
bootRomBit equ $+1
        ld a,1
        or playMode
        out (c),a
        and 1
        ld hl,boot128Image
        ld bc,boot128Size
        jr z,bootCopy
        ld hl,boot48Image
        ld bc,boot48Size
bootCopy
        ld de,#8000
        ldir
        jp #8000
bootEnd
        ent
bootOffset      equ bootImage-bootStart
bootSize        equ bootEnd-bootStart

boot48Image     equ $
        disp #8000
boot48
        xor a
        ld hl,#5B00
        ld de,#5B01
        ld bc,#24FF
        ld (hl),a
        ldir
        ld hl,tr.tapestub.InitFrom
        ld de,initCopy
        ld bc,tr.tapestub.InitEditor-tr.tapestub.InitFrom
        ldir
        ex de,hl
        ld (hl),#C3
        inc hl
        ld (hl),low boot48Load
        inc hl
        ld (hl),high boot48Load
        ld a,#3F
        ld i,a
        ld a,7
        out (#FE),a
        ld hl,#FFFF
        jp initCopy
boot48Load
        call tr.tapestub.CLS_LOWER
        ld hl,(basicEditLine)
boot48LineSize equ $+1
        ld bc,3                 ;the command grows by two bytes for LOAD "": RUN
        push bc
        call tr.tapestub.MAKE_ROOM
        pop bc
        ld de,(basicEditLine)
        ld hl,boot48Command
        inc c                   ;include the line's final ENTER
        ldir
        jp basicExecute
boot48Command
        db #EF,'"','"',#0D,#F7,#0D ;LOAD "", ENTER or colon, RUN, ENTER
boot48End
initCopy        equ boot48End
        ent
boot48Size      equ boot48End-boot48
boot48Offset    equ boot48Image-boot48

boot128Image    equ $
        disp #8000
boot128
        xor a
        ld hl,#5B00
        ld de,#5B01
        ld bc,#24FF
        ld (hl),a
        ldir
        ld hl,(tr.tapestub.ROM0Image+4)
        ld de,#5B00
        ld bc,(tr.tapestub.ROM0Image+7)
        ldir
        ld iy,tr.tapestub.ERR_NR
        ld sp,#5BFF
        jp tr.tapestub.ROM0Image+11
boot128Ready
        di
        ld hl,(tr.tapestub.RAMTOP)
        inc hl
        ld sp,hl
        xor a
        ld (tr.tapestub.BANK_M),a
        ld bc,#7FFD
        out (c),a
        ei
        ld (iy+tr.tapestub.DF_SZ-tr.tapestub.ERR_NR),2
        set 5,(iy+tr.tapestub.TV_FLAG-tr.tapestub.ERR_NR)
        ld hl,#5BFF
        ld (tr.tapestub.OLDSP),hl
        call tr.tapestub.SwapStack
        ld a,#38
        ld (tr.tapestub.EditorAttr1),a
        ld (tr.tapestub.EditorAttr2),a
        call tr.tapestub.EditorScreen
        ld a,2
        rst #28
        dw tr.tapestub.CHAN_OPEN
        ld hl,tr.tapestub.MenuFlags
        res 1,(hl)
        ld hl,tr.tapestub.TV_FLAG
        set 0,(hl)
        ld de,tr.tapestub.CancelText
        call tr.tapestub.PrintString
        res 0,(hl)
        set 6,(hl)
        ld a,7
        ld (tr.tapestub.EditorMode),a
        ld bc,0
        call tr.tapestub.PrintAt
        jp tr.tapestub.TapeLoaderRun
boot128End
        ent
boot128Size     equ boot128End-boot128

; W2: the service routine, its data and stack. W3 holds the tape while W1 gives access to the
; game's three RAM windows. ROM stays mapped and #7FFD is untouched. I, IY, IM and the other
; register bank are unchanged. Only the normal pushes on the game's stack are made before W2 switches.
logicImage      equ $
        disp #8000
Logic
        ld (game2),a
        ld (gameStack),hl
        ld sp,logicStack
        ld a,0
        jr nz,logicEntry
        inc a
logicEntry
        ld (waitAtEnd),a
        ld a,#05
        ld (mapped1),a
        ex af,af'
        ld (flag),a
        ld a,(atmMode)
        or a
        jr nz,game3Known        ;ATM2 leaves the game's W3 mapped throughout
        ld bc,(logicPort3)
        bit 7,b
        jr z,readTsGame3
        ld a,#0A                ;BaseConf: the game's #7FFD, the configuration's register #0A
logicConfig     equ $+1
        in a,(#BE)              ;(#BD on the newer firmware: base.asm's Prepare)
        and 7
        jr game3Known
readTsGame3
        in a,(c)
game3Known
        ld (game3),a
        ld a,(ended)
        or a
        jp nz,endTape
        ld a,(tapeIndex)
        call selectTape
        ld hl,(tapePosition)
        call tapeByte
        ld c,a
        call tapeByte
        ld b,a
        or c
        jp z,endTape
        dec bc                  ;unread bytes after the flag
        ld (left),bc
        call tapeByte
        ld (sum),a
        ld bc,flag
        push hl
        ld h,b
        ld l,c
        cp (hl)
        pop hl
        jp nz,loadFailed
; W3 holds the source. Mirror the destination's page at W1 and transfer straight to it.
; Split at the end of the request, block, stripe or destination window, including wrap to ROM.
loadNext
        ld a,d
        or e
        jp z,loadParity
        ld bc,(left)
        ld a,b
        or c
        jp z,loadFailed
        call atMost
        push de                 ;the request still to fill
        call tapePiece
        push hl
        push ix
        pop hl
        ld a,h
        cpl
        and #3F
        ld d,a
        ld a,l
        cpl
        ld e,a
        inc de                  ;bytes up to the next destination window
        call atMost
        ex de,hl
        pop hl
        push bc                 ;LDI consumes BC
        ld a,d
        cp #40
        jr c,loadRom            ;ignore writes to ROM, count every byte in the XOR
        ld a,(atmMode)
        or a
        jr nz,loadAtm
        ld a,d
        cp #80
        ld a,5
        jr c,loadPage
        bit 6,d
        ld a,(game2)
        jr z,loadPage
        ld a,(game3)
loadPage
        call mapWindow1
        res 7,d
        set 6,d                 ;the destination's offset in W1
        bit 0,c                 ;finish one odd byte before the pairs
        ld a,(sum)
        jr z,copyPair
        xor (hl)                ;sum the original tape byte before it goes to the game
        ldi
        jp po,pieceDone
copyPair
        xor (hl)
        ldi
        xor (hl)
        ldi
        jp pe,copyPair
        jr pieceDone
; ATM2 cannot read the #7FFD latch. Keep W3 intact. If the destination
; is W1 or W2, buffer a stripe before borrowing W1 for the destination.
loadAtm
        ld a,5
        bit 7,d
        jr z,atmMirror
        bit 6,d
        jr nz,atmCopy
        ld a,2
atmMirror
        push af
        push de
        ld de,atmBuffer
        push bc
        ld a,(sum)
atmStaging
        xor (hl)
        ldi
        jp pe,atmStaging
        ld (sum),a
        pop bc
        pop de
        pop af
        push hl
        call mapWindow1
        res 7,d
        set 6,d
        ld hl,atmBuffer
        ldir
        call atmSource
        pop hl
        ld a,(sum)
        jr pieceDone
atmCopy
        ld a,(sum)
atmDirect
        xor (hl)
        ldi
        jp pe,atmDirect
        jr pieceDone
loadRom
        ld b,c                  ;a stripe is at most 128 bytes
        ld a,(sum)
sumByte
        xor (hl)
        inc hl
        djnz sumByte
pieceDone
        ld (sum),a
        pop bc
        add ix,bc
        call consume
        pop de
        ex de,hl
        or a
        sbc hl,bc
        ex de,hl
        call tapeOn
        jp loadNext
loadParity
        ld bc,(left)
        ld a,b
        or c
        jr z,loadFailed
        call tapeByte
        push af
        ld bc,1
        call consume             ;skip the parity byte even when it is wrong
        pop af
        ld c,a
        ld a,(sum)
        xor c
        jp nz,loadFailed
        scf
        jr skipBlock
loadFailed
        or a                    ;NC
skipBlock
        push af
        push de
skipNext
        ld bc,(left)
        ld a,b
        or c
        jr z,skipDone
        call tapePiece
        add hl,bc
        call consume
        call tapeOn
        jr skipNext
skipDone
        pop de
blockDone
        ld (tapePosition),hl
        ld a,l
        and stripeBytes-1
        call nz,flashBorder     ;the final partial stripe
        pop af
        ld hl,GateReturn
        jr done
endTape
        ld a,1
        ld (ended),a
        ld a,(waitAtEnd)
        or a
        jr z,endReturn
        call restoreWindow3
WaitBreak
        ld a,#7F
        in a,(#FE)
        rra
        jr c,WaitBreak
endReturn
        xor a
        ld hl,GateReturn
done
        ex af,af'
        ld a,5
        call mapWindow1
        call restoreWindow3
        ld a,(game2)
        ld bc,(logicPort2)
        push af
        ld a,(atmMode)
        or a
        jr z,normalWindow2
        pop af
        cpl
        and #7F
        jr restoreTsWindow2
normalWindow2
        pop af
        bit 7,b
        jr z,restoreTsWindow2
        cpl
restoreTsWindow2
        ld sp,(gameStack)
        jp (hl)                 ;the ROM restores W2 before using the game's stack

; Subtract the piece length from the unread part of the block. Keep BC, DE and the tape pointer HL.
consume
        push hl
        ld hl,(left)
        or a
        sbc hl,bc
        ld (left),hl
        pop hl
        ret

; Limit a piece to the next stripe. It also stops at the end of a tape page.
tapePiece
        xor a
        sub l
        and stripeBytes-1
        jr nz,stripeLeft
        ld a,stripeBytes
stripeLeft
        ld e,a
        ld d,0
atMost
        ld a,b
        cp d
        ret c
        jr nz,takeLimit
        ld a,c
        cp e
        ret c
takeLimit
        ld b,d
        ld c,e
        ret

; Length, flag and parity are single bytes. Advance W3 at the same boundaries as for a piece.
tapeByte
        ld a,(hl)
        inc hl
        push af
        push bc
        call tapeOn
        pop bc
        pop af
        ret
tapeOn
        ld a,l
        and stripeBytes-1
        ret nz
        call flashBorder
        ld a,(atmMode)
        or a
        jr z,normalTapeEnd
        ld a,h
        cp #80
        ret nz
        ld h,#40
        jr tapeWrap
normalTapeEnd
        ld a,h
        or l
        ret nz
        ld h,high window
tapeWrap
        ld a,(tapeIndex)
        inc a
        jr selectTape
flashBorder
borderAt equ $+1
        ld a,0
        inc a
        and 7                   ;keep MIC and the speaker clear during LOAD, as in v1
        ld (borderAt),a
        out (#FE),a
        ret
selectTape
        ld (tapeIndex),a
logicCount equ $+1
        cp 0
        ret nc
        ld bc,logicPages
        add a,c
        ld c,a
        ld a,(bc)
        ld b,a
        ld a,(atmMode)
        or a
        ld a,b
        jr z,tapeWindow3
        ld (atmTapeBank),a
atmSource
        ld a,(atmTapeBank)
        jr mapWindow1
tapeWindow3
        ld bc,(logicPort3)
        bit 7,b
        jr z,writeWindow3
        push af
        ld b,#FF
        ld a,#7F
        out (c),a
        ld b,#F7
        pop af
        cpl
writeWindow3
        out (c),a
        ret
restoreWindow3
        ld a,(atmMode)
        or a
        ret nz
        ld bc,(logicPort3)
        ld a,(game3)
        bit 7,b
        jr z,writeWindow3
        ld b,#FF
        ld a,#FF
        jr writeWindow3

mapWindow1
        push hl
        ld hl,mapped1
        cp (hl)
        jr z,window1Ready
        ld (hl),a
        push bc
        ld bc,(logicPort1)
        push af
        ld a,(atmMode)
        or a
        jr z,normalWindow1
        pop af
        cpl
        and #7F
        jr writeWindow1
normalWindow1
        pop af
        bit 6,b
        jr z,writeWindow1
        cpl
writeWindow1
        out (c),a
        pop bc
window1Ready
        pop hl
        ret

LogicReset
        ld hl,resetImage
        ld de,#5B00
        ld bc,resetSize
        ldir
        jp #5B00
resetImage
resetPage2 equ $+1
        ld bc,0
        ld a,2
        out (c),a
resetPage equ $+1
        ld bc,0
        xor a
        out (c),a
resetMode equ $+1
        ld bc,0
        ld a,#41
        out (c),a
        rst 0
        ds 2
resetSize       equ $-resetImage

logicPort1      dw 0
logicPort2      dw 0
logicPort3      dw 0
atmMode         db 0
atmTapeBank     db 0
gameStack       dw 0
game2           db 2
game3           db 0
mapped1         db 5
waitAtEnd       db 0
ended           db 0
flag            db 0
sum             db 0
left            dw 0
tapeIndex       db 0
tapePosition    dw window
logicEnd
logicPages      equ (logicEnd+255)&#FF00
atmBuffer       equ #BE00
logicStack      equ #BFFE
        assert logicPages+128 <= atmBuffer && atmBuffer+stripeBytes < logicStack
        ent
logicSize       equ logicEnd-Logic
logicOffset     equ logicImage-Logic

; The CCITT table's high and low halves (romSums'), each on a page of its own.
crcHigh         equ tr.copyBuf
        assert tr.CopySize >= #200 && low crcHigh == 0

        endmodule
