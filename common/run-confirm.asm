; SPDX-License-Identifier: MIT (see LICENSE)
;
; Confirm a run on line 23, or accept Symbol Shift+R at once. Returns Z for yes. Keeps IX.
runNameMost     equ AskMost-runQuestionSize-1 ;the name's characters, "?" after it
RunConfirm
        ld a,plugin.ValLaunchKey
        call plugin.Get
        ld a,l
        cp "<"
        ret z
        call FileName
        ld a,b
        cp runNameMost+1
        jr c,runNameFits
        ld a,plugin.CharNameCut
        ld (NameText+runNameMost-1),a
        ld a,runNameMost
runNameFits
        ld e,a
        ld d,0
        ld hl,NameText
        add hl,de
        ld (hl),"?"
        add a,runQuestionSize+1
        ld b,a
        ld hl,runQuestion
        jp Ask

        include "../common/ask.asm"
        include "../common/file-name.asm"
        macro RunConfirmName
runQuestion     db "Run "
runQuestionSize equ $-runQuestion
        endm
        ifndef RUN_CONFIRM_REUSE_INPUT
        RunConfirmName
NameText        ds 256,0
        endif
