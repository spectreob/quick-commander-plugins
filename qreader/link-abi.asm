; SPDX-License-Identifier: MIT (see LICENSE)
;
; The font trailer and reader share this interface. The reader fills in the
; addresses for its renderer and the two parsers after loading the trailer.

LinkSignature   equ #014C       ;L and the version of the font trailer
LinkFallbackSignature equ #814C ;the scanner assembled inside the screen copy
LinkPage        equ #C000
LinkFallback    equ #E500
LinkEntryOffset equ 4
LinkEnvOffset   equ #18
LinkStateOffset equ #500
LinkFocusOffset equ LinkStateOffset+3
LinkClipOffset  equ #4F0
LinkTab         equ 0
LinkClick       equ 1
LinkFinish      equ 2
LinkBlur        equ 3
LinkTake        equ 4
LinkLine        equ 5
LinkMdOpen      equ 6
LinkMdClose     equ 7
LinkHtmlTag     equ 8
LinkSpan        equ 9
LinkRestore     equ 10
LinkPatchSize   equ 5
LinkPatchCount  equ 6
LinkPayloadSize equ 1092        ;available in the 640-dot font page
LinkFallbackSize equ #500
LinkTransfer    equ #A000
LinkTargetMost  equ 765         ;255 bytes can each be escaped
        macro linkPatch at,opcode,target
        dw at
        db opcode
        dw target
        endm
