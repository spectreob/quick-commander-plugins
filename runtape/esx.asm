; esxDOS keeps the TAP open for LOAD. Probe a separate FnRead stream and
; stop at the first 128K instruction or at the first lock to 48K.
esxChunk        equ #4000
esxOverlap      equ #200

esxTape
        di
        call basic128
        ei
        jr nz,esxDecline
        ld hl,textDetecting
        call statusShown
        ld hl,0
esxRead
        push hl
        ld bc,esxChunk
        ld d,0
        ld a,plugin.FnRead
        call plugin.Call
        pop hl
        jr c,esxDecline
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
        ld a,plugin.FnCloseRead
        call plugin.Call
        di
esxLaunch
        ld hl,tapestub.StartGate+tapestub.StartAtImage
        ld de,tapestub.StartGate+tapestub.StartAtImage+1
        ld bc,tapestub.GateRoom-1
        ld (hl),b
        ldir
        call copyPiece
        ld a,tapestub.HookPass
        ld (tapestub.StartPiece+tapestub.StartAtImage+tapestub.HookJr-tapestub.PinAt),a
        ld a,2                  ;mode 3, with no gate: esxDOS sees ROM 1's LOAD
        jp launchAll

; BC candidate bytes in the window, followed by at least six readable bytes.
; CF and Z: 128K, CF and NZ: lock to 48K, NC and NZ: no candidate.
esxScan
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

textDetecting
        db "Detecting "
        assert $-textDetecting == textPreparingSize
