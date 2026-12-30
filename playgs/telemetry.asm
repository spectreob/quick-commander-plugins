; SPDX-License-Identifier: MIT (see LICENSE)
;
; MOD telemetry, past the key check. Issue one command at most, then wait for its reply in the same frame, ReplyReads
; at most: the card mixes no music from a packet's command until its first byte is read. A later reply is taken on the
; next frames. Once a packet starts, drain its tail in the same frame.

FirstPoll       equ 5
ReplyFrames     equ 5           ;the command's frame among them
ReplyReads      equ 600         ;a frame's reads of the state, 58 T-states each: half a frame at 3.5 MHz
PacketRest      equ 2           ;telemetryDelay past a packet: one frame with no command
PacketPolls     equ 80          ;short wait for each byte of a packet whose first byte was ready

updateView
        ld a,(paused)
        or a
        ret nz
        ld a,(loadCommand)
        cp #30
        jp nz,waveFrame
pollTelemetry
        ld a,(telemetryWait)
        or a
        call nz,telemetryReceive
        ld a,(analyzerShown)
        or a
        call nz,animateAnalyzer
        ld a,(telemetryWait)
        or a
        ret nz
        ld hl,telemetryDelay
        ld a,(hl)
        or a
        jr z,selectTelemetry
        dec (hl)
        ret nz
selectTelemetry
        ld a,(positionLength)
        ld e,a
        ld a,(barsEnabled)
        or e
        ret z
        ld a,(telemetryNext)
        cp #63
        jr nc,selectAnalyzer
        ld b,a
        ld a,e
        or a
        jr z,selectNotes
        ld a,b
        cp #60
        jr z,issueTelemetry
        ld a,(rowsEnabled)
        or a
        ld a,b
        jr nz,issueTelemetry
selectNotes
        ld a,#63
selectAnalyzer
        ld b,a
        ld a,(barsEnabled)
        or a
        ld a,b
        jr nz,issueTelemetry
        ld a,#60

issueTelemetry
        push af
        in a,(ports.Command)
        bit 0,a
        jr z,telemetryFree
        pop af                  ;keep the old packet's count until its command is accepted
        ret
telemetryFree
        call discardTelemetry   ;an old reply, before issuing another command
        in a,(ports.Command)
        rla
        jr nc,telemetryIssue
        in a,(ports.Data)      ;the one-byte answer from play or continue
telemetryIssue
        pop af
        ld (telemetryCommand),a
        ld b,a
        inc a
        cp #65
        jr nz,telemetryAdvance
        ld a,#60
telemetryAdvance
        ld (telemetryNext),a
        ld c,1
        ld a,b
        cp #63
        jr c,telemetrySize
        ld c,4
telemetrySize
        ld a,c
        ld (telemetryBytes),a
        ld a,ReplyFrames
        ld (telemetryWait),a
        ld a,b
        out (ports.Command),a
telemetryReceive
        ld bc,ReplyReads
telemetryPending
        in a,(ports.Command)
        and #81
        cp #80
        jr z,telemetryReady
        dec bc
        ld a,b
        or c
        jr nz,telemetryPending
        ld hl,telemetryWait
        dec (hl)
        ret nz
        scf
        jr telemetryReceived
telemetryReady
        call readTelemetry
telemetryReceived
        ld a,0
        ld (telemetryWait),a
        ld a,(telemetryCommand)
        jr c,telemetryFailed
        sub #60
        ld b,a
        ld a,(telemetryReply)
        jp z,positionReply
        dec b
        jp z,rowReply
        dec b
        jp z,checkRow
; Without all the position queries between the packets, leave the card a frame after each: at a faster clock the wait
; above covers less of the frame, and a slow reply holds the card till the next one.
        ld a,(positionLength)
        or a
        jr z,restCard
        ld a,(rowsEnabled)
        or a
        jr nz,packetReceived
restCard
        ld a,PacketRest
        ld (telemetryDelay),a
packetReceived
        djnz levelsReply        ;#64
        ld hl,telemetryReply
        ld de,channelNotes
        ld bc,4
        ldir
        ret

telemetryFailed
        ld hl,telemetryDelay
        ld (hl),ReplyFrames     ;allow a late reply to arrive before the next optional command
        cp #60
        jp z,disablePosition
        cp #63
        jp c,disableRows
        xor a
        ld (barsEnabled),a
        jp restoreAnalyzer

; Cancel the sample at a key. An already available late reply is drained before the control command.
cancelTelemetry
        ld a,#60
        ld (telemetryNext),a
discardTelemetry
        xor a
        ld (telemetryWait),a
        ld a,(telemetryBytes)
        or a
        ret z
        in a,(ports.Command)
        rla
        call c,readTelemetry
        xor a
        ld (telemetryBytes),a
        ret

; The first byte is ready. Read the rest as it becomes available, bounded by PacketPolls per byte.
readTelemetry
        ld a,(telemetryBytes)
        ld b,a
        ld hl,telemetryReply
telemetryByte
        in a,(ports.Data)
        ld (hl),a
        inc hl
        djnz telemetryTail
        xor a
        ld (telemetryBytes),a
        ret
telemetryTail
        ld c,PacketPolls
telemetryPoll
        in a,(ports.Command)
        rla
        jr c,telemetryByte
        dec c
        jr nz,telemetryPoll
        ld a,b
        ld (telemetryBytes),a
        scf
        ret

; Four notes and their volumes. MOD's periods 856..113 are notes #24..#47 in GS.
; Fold 36 notes into 23 bands, the top one of 3 notes. The larger value wins when channels share a band.
levelsReply
        ld a,(analyzerShown)
        or a
        call z,showAnalyzer
        ld de,channelNotes
        ld hl,telemetryReply
        ld b,4
analyzeNote
        ld a,(de)
        inc de
        and #7F
        sub #24
        cp 36
        jr nc,nextNote
        push bc
        push de
        push hl
        ld e,a
        ld a,(hl)
        and #7F
        jr z,levelDone
        cp 65
        jr nc,levelDone
        add a,3
        srl a
        srl a
        ld b,a
        srl a
        srl a
        srl a
        neg
        add a,b
        ld b,a                   ;height 1..14
        ld a,e
        inc a
foldNote
        sub 3
        jr c,bandFound
        dec e
        jr foldNote
bandFound
        ld a,e
        cp BarsShown
        jr c,bandShown
        ld a,BarsShown-1
bandShown
        add a,a
        add a,a
        ld l,a
        ld h,high Bars
        ld a,b
        cp (hl)
        jr c,levelDone
        ld (hl),a
        inc l
        cp (hl)
        jr c,levelDone
        jr z,levelDone
        add a,2
        ld (hl),a
        inc l
        ld (hl),PeakHold
levelDone
        pop hl
        pop de
        pop bc
nextNote
        inc hl
        djnz analyzeNote
        ret

animateAnalyzer
        call ClearDots
        jp DrawBars

showAnalyzer
        ld a,1
        ld (analyzerShown),a
        ld hl,Bars
        ld (hl),0
        ld de,Bars+1
        ld bc,255
        ldir
        jr swapAnalyzer
restoreAnalyzer
        ld a,(analyzerShown)
        or a
        ret z
        xor a
        ld (analyzerShown),a
swapAnalyzer
        ld de,AnalyzerSaved
        ld hl,Line19+AnalyzerCell
        call swapAnalyzerLine
        ld hl,Line20+AnalyzerCell
swapAnalyzerLine
        ld a,8
swapAnalyzerRow
        push af
        push hl
        ld b,PositionWidth
swapAnalyzerByte
        ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz swapAnalyzerByte
        pop hl
        inc h
        pop af
        dec a
        jr nz,swapAnalyzerRow
        ret

telemetryNext    db #60
telemetryCommand db 0
telemetryBytes   db 0
telemetryWait    db 0
telemetryDelay   db FirstPoll
rowsEnabled      db 1
barsEnabled      db 1
analyzerShown    db 0
telemetryReply   ds 4
channelNotes     ds 4
