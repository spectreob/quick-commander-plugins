; Keep the native ERS ROM mapped only for the DOS call. The temporary bridge sits in the caller's stack.
InstallAtmDos
        ld a,#3E                ;real TR-DOS, even while the shadow ports are forced
        ld (bridgeRom+dosOffset),a
        ld hl,0
        ld (bridgeSelect+dosOffset),hl
        ld a,high win0
        ld (bridgePort+dosOffset),a
        ld a,(tr.tsTape.romPages+2)
        cpl
        and #7F
        jr bridgeInstall
InstallDos
        ld a,(tr.tsTape.romPages+3)
        cpl
bridgeInstall
        ld (bridgePage+dosOffset),a
        ld hl,dosImage
        ld de,window+Dos13
        ld bc,dosImageSize
        ldir
        ld hl,window+#3D10
        ld de,window+quoteGlyph
        ld bc,8
        ldir
        ld hl,window+#3D28
        ld de,window+otherGlyphs
        ld bc,16
        ldir
        ld a,#C3
        ld (window+#3D13),a
        ld (window+#3D2F),a
        ld hl,Dos13
        ld (window+#3D14),hl
        ld hl,Dos2F
        ld (window+#3D30),hl
        ld a,#CD
        ld (window+#0B66),a
        ld hl,fontFix
        ld (window+#0B67),hl
        xor a
        ld (window+#0B69),a
        ld hl,#8ECD             ;INKEY$ reads the ULA alone too: CALL #028E, as in the plain ROM
        ld (window+#2646),hl
        ld a,#02
        ld (window+#2648),a
        ret

dosImage equ $
        disp #3901              ;#38FF, #3900 and #39FF, #3A00 stay #FF: IM 2 vectors by I = #38 and #39
Dos13
        push bc
        ld bc,#3D13
        jr dosEntry
Dos2F
        push bc
        ld bc,#3D2F
dosEntry
        push af
        push de
        push hl
        ld hl,-(bridgeSize+6)
        add hl,sp
        ld sp,hl
        ex de,hl
        ld hl,bridgeSize+6
        add hl,sp
        push bc                 ;target, below the new register frame
        ld bc,8
        ldir                    ;the four saved registers, below the native return and the bridge
        pop bc
        ld a,c
        cp #2F
        jr nz,dosTarget
        ld c,(hl)               ;#3D2F's NOP / RET takes the caller's first stack word
        inc hl
        ld b,(hl)
dosTarget
        push af                 ;Z for #3D2F: skip its consumed original stack word on return
        ld a,#2F
        ld (de),a
        inc de
        ld a,#3D
        ld (de),a
        inc de
        ld a,c
        ld (de),a
        inc de
        ld a,b
        ld (de),a
        inc de
        push de                 ;return word, calculated after placing the bridge code
        inc de
        inc de
        ld hl,bridgeStart
        ld bc,bridgeSize
        ldir
        pop hl
        pop af
        jr nz,backTargetKnown
        dec de                  ;bridgeBack is the instruction stream's final word
        ld a,high bridgeBackSkip
        ld (de),a
        dec de
        ld a,low bridgeBackSkip
        ld (de),a
backTargetKnown
        inc hl
        inc hl
        push hl
        ld de,bridgeReturn-bridgeStart
        add hl,de
        ex de,hl
        pop hl
        dec hl
        ld (hl),d
        dec hl
        ld (hl),e
        inc hl
        inc hl
        jp (hl)

bridgeStart
bridgeOpen
        ds 4                    ;BaseConf: its paging ports open for the call (putPorts)
        ld bc,win0
bridgeRom equ $+1
        ld a,rom48Real
        out (c),a
        pop hl
        pop de
        pop af
        pop bc
        ret                     ;the target's return word leads to bridgeReturn
bridgeReturn
        push af
        push bc
        ld bc,win0
        ld a,#7F
bridgeSelect
        out (c),a
bridgePort equ $+1
        ld b,high win0Page
bridgePage equ $+1
        ld a,0
        out (c),a
bridgeClose
        ds 4                    ;BaseConf: closed again
        pop bc
        pop af
        jp bridgeBack
bridgeSize equ $-bridgeStart
bridgeBackSkip
        inc sp
        inc sp
bridgeBack
        dup bridgeSize
        inc sp
        edup
        ret                     ;the original call's return word

; Substitute the three affected glyphs only when PO_CHAR uses the stock font.
fontFix
        ld bc,(#5C36)
        push af
        ld a,b
        cp #3C
        jr nz,fontReady
        ld a,c
        or a
        jr nz,fontReady
        pop af
        push af
        cp #22
        jr z,fontQuote
        cp #25
        jr c,fontReady
        cp #27
        jr nc,fontReady
        ld bc,otherGlyphs-#25*8
        jr fontReady
fontQuote
        ld bc,quoteGlyph-#22*8
fontReady
        pop af
        ret
quoteGlyph ds 8
otherGlyphs ds 16
dosImageSize equ $-Dos13
dosOffset equ dosImage-Dos13
        assert $ <= #39FF
        ent
