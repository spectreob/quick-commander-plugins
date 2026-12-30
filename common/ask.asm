; SPDX-License-Identifier: MIT (see LICENSE)
;
; Line 23 over the panels, as QC's own messages and questions have it: the whole line cleared and coloured, so nothing
; of the key bar stays under the text.
; Include it once. It includes view-mouse.asm and wait-page.asm.
LineGrey        equ 7           ;a message, and a question answered
askDark         equ 1           ;a question by turns: blue on black
askBright       equ #45         ;and bright cyan on black
askFrames       equ 20          ;of each
askYesNoAt      equ 256-6*5     ;the answers at the line's end, in QC's 5-pixel font
askNoFrom       equ askYesNoAt+3*5-1 ;"No" with half of the space before it
AskKey          equ askKey      ;the wait for the answer: the HALT of each frame
AskMost         equ 44          ;a question's characters: a space at least before the answers

; Ask a question on line 23 and wait for the answer: Y or Enter yes, any other key no; the left button on Yes or No,
; nowhere else; the right button no. A key or a button still down from the command is no answer.
; In: HL the question, B its characters, AskMost at most. Out: Z for yes. Keeps IX. Spoils AF, BC, DE, HL.
Ask
        call LineShow
        ld hl,askYesNo
        ld de,23*256+askYesNoAt
        ld b,askYesNoSize
        ld a,plugin.FnPrint
        call plugin.Call
        ld a,askBright
        call LineColour
        push ix
        call AskKeysUp
        ld a,plugin.FnKey       ;discard a key queued before the question was visible
        call plugin.Call
        ld a,plugin.FnKey       ;the key takes priority over a pressed mouse button
        call plugin.Call
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,askPointer
        ld (MousePlace),hl
askPointer
        call MouseInit
        ld c,askBright
        jr askDelay
askTurn
        ld a,c
        xor askDark^askBright
        ld c,a
        call LineColour
askDelay
        ld b,askFrames
askFrame
        push bc
        call MousePoll
        call MousePointer
        call WaitPageIn
askKey
        halt
        call MousePointer       ;off the screen again
        ld a,plugin.FnKey
        call plugin.Call
        call nz,askAnswer
        pop bc
        jr nz,askDone
        djnz askFrame
        jr askTurn
askDone
        call WaitPageOut
        ld c,a
        ld a,LineGrey
        call LineColour
        ld a,c
        cp "Y"
        pop ix
        ret

; askAnswer: key A as an answer. Out: NZ, A "Y" for yes; Z: a click that answers nothing. Spoils C, HL.
askAnswer
        ld c,a
        and #F8
        cp plugin.KeyMouse
        ld a,c
        jr z,askClick
        cp 13
        jr z,askYes
        and #DF
        cp "Y"
        jr z,askYes
askNo
        ld a,"N"
        or a
        ret
askYes
        ld a,"Y"
        or a
        ret
askClick
        rrca
        jr c,askNo
        assert plugin.MouseRight == 1 && plugin.MouseLeft == 2
        and plugin.MouseLeft>>1
        ret z
        ld hl,(MousePlace)
        ld a,h
        cp 23*8
        jr c,askNothing
        ld a,l
        cp askYesNoAt
        jr c,askNothing
        cp askNoFrom
        jr c,askYes
        jr askNo
askNothing
        xor a
        ret

; AskKeysUp waits until no key is down. One half-row at a time: a PC keyboard's controller answers a read of several
; wrong. Spoils AF, BC.
AskKeysUp
        ld bc,#FEFE
askRow
        in a,(c)
        cpl
        and #1F
        jr nz,AskKeysUp
        rlc b
        jr c,askRow
        ret

        ifdef ASK_SOURCE_AGAIN
; LoadingAgain is RunLoading through the host: the source's card checks its identity before the next FnRead, as it
; may have been changed at the question. QHOST48 has no such call.
LoadingAgain
        ld hl,runLoading
        ld bc,runLoadingSize
        ld e,plugin.PromptLine
        ld a,plugin.FnPrompt
        call plugin.Call
        ret nc
        endif
; RunLoading shows that the file is being read. Keeps IX. Spoils AF, BC, DE, HL.
RunLoading
        ld hl,runLoading
        ld b,runLoadingSize
; LineShow: B characters from HL alone on line 23, grey. Keeps IX. Spoils AF, BC, DE, HL.
LineShow
        push hl
        ld hl,#50E0
lineClear
        ld (hl),0
        inc l
        jr nz,lineClear
        ld l,#E0
        inc h
        bit 3,h
        jr z,lineClear          ;8 pixel rows, up to #5700
        pop hl
        ld a,LineGrey
        push bc
        call LineColour
        pop bc
        ld de,23*256
        ld a,plugin.FnPrint
        jp plugin.Call

; LineColour: line 23's attributes A. Keeps C, DE, HL. Spoils B.
LineColour
        push hl
        ld hl,#5AE0
        ld b,32
lineCell
        ld (hl),a
        inc l
        djnz lineCell
        pop hl
        ret

askYesNo        db "Yes No"
askYesNoSize    equ $-askYesNo
runLoading      db "Loading..."
runLoadingSize  equ $-runLoading

        include "../common/view-mouse.asm"
        include "../common/wait-page.asm"
