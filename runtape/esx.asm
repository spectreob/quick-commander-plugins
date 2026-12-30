; esxDOS or ProfROM keeps the TAP open for LOAD. Probe a separate FnRead stream and
; stop at the first 128K instruction or at the first lock to 48K.
esxChunk        equ #4000
esxOverlap      equ #200

esxTape
        call profAlone          ;esxDOS has put the tape at the program's block itself
        jr nc,esxPlace
        call profAttached
        jr esxProbe
; esxPlace: esxDOS does not tell the block its tape is at. The panel does: the tape's file in a folder is the tape from
; its start, in the tape's own list only the first file is.
esxPlace
        ld hl,profPanels
        ld a,plugin.ValPanels
        call plugin.Get
        ld hl,(profPanels+plugin.PanelsCursor)
        ld a,(profPanels+plugin.PanelsMedium)
        cp plugin.PanelFolder
        jr z,esxProbe
        cp plugin.PanelImage
        jr nz,esxFirst
        dec hl                  ;".." before it
esxFirst
        ld a,h
        or l
        jr z,esxProbe
esxLater
        xor a
        ld (esxBasicOn),a
esxProbe
        di
        call basic128
        ei
        jr nz,esxDecline
        ld hl,textDetecting
        call statusShown
esxFrom equ $+1
        ld hl,0                 ;the program's block's sector (profPassed)
        call esxReadOne
        jr c,esxDecline
        push hl
        push bc
        ld a,(esxFromLow)       ;a program before it in that sector
        or a
        jr z,esxFromOn
        ld b,a
        ld hl,#C000
esxFromClear
        ld (hl),0
        inc l
        djnz esxFromClear
esxFromOn
        pop bc
        pop hl
esxBasicOn equ $+1
        ld a,1
        or a
        call nz,esxBasic
        jr esxGot
esxRead
        call esxReadOne
        jr c,esxDecline
esxGot
        ld a,b
        cp high (esxChunk-esxOverlap)
        jr c,esxLast
        jr nz,esxMore
        ld a,c
        cp 6
        jr nc,esxMore
esxLast
        ld a,b
        or a
        jr nz,esxPad
        ld a,c
        cp 2
        jr c,esxDecline
esxPad
        push bc
        ld hl,#C000
        add hl,bc
        ld b,6
        xor a
esxTail
        ld (hl),a
        inc hl
        djnz esxTail
        pop bc
        dec bc
        call esxScan
        jr z,esxFound
esxDecline
        ld a,(profServes)       ;esxDOS starts a 48K program itself, ProfROM does not
        or a
        jp nz,profStart48
        ld a,plugin.ReasonNotMine
        jp plugin.Exit
esxMore
        ld de,(esxChunk-esxOverlap)/256
        add hl,de               ;next request starts at the overlap, on a sector boundary
        jr c,esxDecline
        push hl
        ld bc,esxChunk-esxOverlap
        call esxScan
        pop hl
        jr nc,esxRead            ;no paging instruction
        jr nz,esxDecline        ;first instruction locks to 48K
esxFound
        ld a,(esxOnly48)
        or a
        jr nz,esxDecline
        call esxClosed
esxLaunch
        call copyPiece
        ld a,tapestub.HookPass
        ld (tapestub.StartPiece+tapestub.StartAtImage+tapestub.HookJr-tapestub.PinAt),a
        ld a,2                  ;mode 3, with no gate: esxDOS sees ROM 1's LOAD
        jp launchAll

; esxReadOne: the file's piece from its sector HL in the window, BC its bytes. CF: none. Keeps HL.
esxReadOne
        push hl
        ld bc,esxChunk
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        ret

; esxClosed ends QC's calls (esxDOS's file closed, the normal speed) and leaves the streams with no gate. The interrupts
; off. Spoils AF, DE, HL; BC 0.
esxClosed
        ld a,(profServes)
        or a
        ld a,plugin.FnCloseRead
        call z,plugin.Call
        ld hl,0
        ld a,plugin.ValTurbo
        call plugin.Put
        di
        call NeoGsSound
        xor a
        call plugin.BankIn      ;the extended ports at their base: the program's page 7 is the one shown
        ld hl,tapestub.StartGate+tapestub.StartAtImage
        ld de,tapestub.StartGate+tapestub.StartAtImage+1
        ld bc,tapestub.GateRoom-1
        ld (hl),b
        ldir
        ret

; BC candidate bytes in the window, followed by at least six readable bytes.
; CF and Z: 128K, CF and NZ: lock to 48K, NC and NZ: no candidate.
esxScan
        push bc
        call esxPaging
        pop bc
        ret c
        ld hl,#C000
esxSave
        ld a,saveToken
        cpir
        jr nz,esxNone
        ld a,(hl)
        cp "!"
        jr nz,esxSaveOn
        inc hl
        ld a,(hl)
        dec hl
        cp #22
        jr z,esxYes             ;SAVE !": BASIC 128's disk
esxSaveOn
        ld a,b
        or c
        jr nz,esxSave
        jr esxNone
; esxPaging: esxScan's by the code's paging alone.
esxPaging
        ld hl,#C001
esxSearch
        ld a,#FD
        cpir
        jr nz,esxNone
        dec hl
        dec hl
        ld a,(hl)
        inc hl
        inc hl
        cp #D3
        jr z,esxYes             ;OUT (#FD),A
        dec a
        jr nz,esxAgain
        ld a,(hl)
        cp #7F
        jr nz,esxAgain
        push hl
        inc hl
        ld a,(hl)
        cp #3E
        jr nz,esxPlain
        inc hl
        bit 5,(hl)
        jr z,esxPlain
        inc hl
        ld a,(hl)
        cp #ED
        jr nz,esxPlain
        pop hl
        or 1
        scf
        ret
esxAgain
        ld a,b
        or c
        jr nz,esxSearch
esxNone
        or 1
        ret
esxPlain
        pop hl
esxYes
        xor a
        scf
        ret

; esxBasic: what the program's loader, in the first piece read, does in BASIC. The port's number: it pages by itself,
; BASIC 48 with the ports of the 128K open (profPort). The printer buffer's: its code lies on BASIC 128's own, only
; BASIC 48 will do (esxOnly48), its ports open too. BC the bytes in the window. Keeps BC, HL.
esxBasic
        ld a,b
        or c
        ret z
        push hl
        ld de,textBuffer
        call esxText
        jr nz,esxPort
        ld a,1
        ld (esxOnly48),a
        jr esxOpen
esxPort
        ld de,textPort
        call esxText
        jr nz,esxBasicDone
esxOpen
        ld a,basicPage
        ld (profPort),a
esxBasicDone
        pop hl
        ret
; esxText: Z if the BC bytes in the window have the five of DE: a number's digits, a piece of code. Keeps BC.
esxText
        push bc
        ld hl,#C000
esxDigit
        ld a,(de)
        cpir
        jr nz,esxTextDone
        push hl
        push de
        push bc
        ld b,4
esxDigitNext
        inc de
        ld a,(de)
        cp (hl)
        jr nz,esxOther
        inc hl
        djnz esxDigitNext
esxOther
        pop bc
        pop de
        pop hl
        jr z,esxTextDone
        ld a,b
        or c
        jr nz,esxDigit
        inc a
esxTextDone
        pop bc
        ret
esxOnly48       db 0
esxFromLow      db 0            ;the program's block's place in its sector
textPort        db "32765"
textBuffer      db "23296"
textDetecting
        db "Detecting "
        assert $-textDetecting == textPreparingSize
