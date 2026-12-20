; SPDX-License-Identifier: MIT (see LICENSE)
;
; ALASM source conversion and token table by Znahar and Spectre.
; SourceNext refills the input and PutByte supplies the output.

labelColour     equ 6
codeColour      equ 8
jumpColour      equ 3
directiveColour equ 2
operandColour   equ 7
commentColour   equ 4

BuildTokenTable
        ld hl,tokens
        ld de,TokenPointers

entry
        ld a,(hl)
        cp " "
        ld b,1
        jr nc,entryTokens
        ld b,a
entryTokens
        ld a,l
        ld (de),a
        inc d
        ld a,h
        ld (de),a
        dec d
        inc e
        jr z,tokenTableDone
        djnz entryTokens
entryByte
        ld a,(hl)
        inc hl
        cp " "
        jr c,entry
        rla
        jr nc,entryByte
        jr entry
tokenTableDone
        ret

; Registers: HL = the source in the input buffer, DE = the text in the window, C = the bytes of the line left, B = the
; flags (bit 0: the mnemonic is put, 1: raw text to the line's end, 2: at the mnemonic's column, no padding), LX =
; the text's low byte at the line's start (the column = E - LX), HX = the colour the line starts with, put right
; before its end: labelColour once a label is put, else the mnemonic's, or commentColour for a
; comment line; D (none) till then.

; padTo puts spaces up to column C, unless at the mnemonic's column (B bit 2). Spoils A.
padTo
        bit 2,b
        ret nz
padSpace
        ld a,e
        sub lx
        cp c
        ret nc
        ld a," "
        call PutByte
        jr padSpace

; putToken puts the text of token A from tokens (TokenPointers; an operand keeps bit 7, a mnemonic loses it), padded
; with spaces up to column 8 unless at the mnemonic's column. The mnemonic in its colour: after a label its code in
; place of the last space before it (padded up to column 7; spaces put one less), right after the label if no space is
; there, else the line's colour; after it operandColour's code in place of a space, unless its comment follows at once.
putToken
        push hl
        push bc
        ld h,high TokenPointers
        ld l,a
        bit 0,b
        jr nz,tokenAt
        res 7,l
tokenAt
        ld a,(hl)
        inc h
        ld h,(hl)
        ld l,a                  ;HL = its text
        bit 0,b
        jr nz,operandToken
        push hl
mnemonicEnd                     ;its last letter: its colour (tokens)
        ld a,(hl)
        inc hl
        cp " "
        jr c,mnemonicPlain      ;an unknown token's skip
        rla
        jr nc,mnemonicEnd
        add a,a                 ;CF = its bit 6, S = its bit 5
        ld c,jumpColour
        jr nc,mnemonicColour
        ld c,directiveColour
        jp m,mnemonicColour
mnemonicPlain
        ld c,codeColour
mnemonicColour
        pop hl
        ld a,hx
        cp labelColour
        jr z,afterLabel
        ld hx,c                 ;no label: the line's colour
operandToken
        ld c,8
        call padTo
        jr tokenText

afterLabel
        ld a,c
        push af
        ld c,7
        call padTo
        pop af
        call PutByte            ;the mnemonic's colour
tokenText                       ;(an unknown token's is empty: its skip's byte)
        ld a,(hl)
        cp " "
        jr c,tokenDone
        inc hl
        cp #80                  ;C: not its last character
        jr c,tokenChar
        bit 0,b
        jr nz,tokenChar         ;an operand's as it is
        and #1F
        or #40                  ;a mnemonic's letter without its colour (NC)
tokenChar
        res 7,a
        call PutByte            ;(keeps the carry)
        jr c,tokenText
tokenDone

        pop bc
        pop hl
        bit 0,b
        ret nz
        set 0,b
        ld a,(hl)
        cp ";"
        ret z
        ld a,operandColour
        jp PutByte
lineEnd
        ld a,hx                 ;the line's colour, if it has one
        cp 8+1
        call c,PutByte
        ld a,#D
        call PutByte

ConvertLine
        ld a,(hl)
        call CheckSourceLine
        inc l
        call z,SourceNext
        or a
        jp z,ConvertDone        ;the end marker
        ld b,0
        ld c,a
        push de
        pop ix                  ;LX = the line's start, HX = D: no colour

lineStart
        res 2,b
lineChar
        dec c
        jr z,lineEnd
        ld a,(hl)
        inc l
        call z,SourceNext
        cp #80
        jr nc,token
        cp #10
        jr c,spaces
        jr z,russian
        cp ";"
        jr z,comment
        cp '"'
        jr z,quoted
        bit 0,b
        jr nz,plainChar
        bit 2,b
        jr nz,plainChar
        ld hx,labelColour       ;before the mnemonic, no spaces before it: a label
plainChar
        call PutByte
        jr lineChar

token
        inc a
        jr z,atMnemonic         ;#FF: nothing, the mnemonic's column
        dec a
        call putToken
        jr lineStart

russian
        set 1,b
        jr rawText

comment                         ;commentColour: the whole line if the comment starts it, else from here on
        set 1,b
        ld a,lx
        sub e
        ld a,commentColour
        jr nz,commentAfterCode
        ld hx,a
commentAfterCode
        call nz,PutByte
        ld a,";"
quoted
        call PutByte
rawText                         ;to the line's end (bit 1) or to the closing '"', the control codes and #FF dropped
        dec c
        jr z,lineEnd
        ld a,(hl)
        inc l
        call z,SourceNext
        inc a
        cp " "+1
        jr c,rawText            ;#FF or a control code
        dec a
        call PutByte
        bit 1,b
        jr nz,rawText
        cp '"'
        jr nz,rawText
        jr lineStart

spaces                          ;A = 1..#F spaces, one less before a comment or a label's mnemonic (their codes there;
                                ;a mnemonic after #FF too)
        push bc
        ld c,a
        ld a,(hl)
        cp ";"
        jr z,spaceLess
        bit 0,b
        jr nz,spacesSet         ;the mnemonic is put
        cp #80
        jr c,spacesSet          ;not a token
        ld a,hx
        cp labelColour
        jr nz,spacesSet
spaceLess
        dec c
spacesSet
        ld b,c
        inc b
        ld a," "
        jr spaceCount
spaceOn
        call PutByte
spaceCount
        djnz spaceOn
        pop bc
atMnemonic
        set 2,b
        jp lineChar

; tokens: the mnemonics and directives (#80..#E6 less #80), then the operands (#9F..#A4, #D0..#D3, #E0..#FA), as
; AL2TXT had them (RUN added), each a text with bit 7 set in its last character; a mnemonic's last letter tells its
; colour: bit 5 set for a directive, otherwise bit 6 clear for a jump or set for an instruction.
; The skips 9..31 count the tokens between. The last skip goes past #FF; an unknown token has no text.
directive = #80+#20             ;a directive's last letter: bits 7 and 5 set
jump = #80-#40                  ;a jump's: bit 7 set, bit 6 clear
tokens
        db "INCLUD","E"+directive,"INCBI","N"+directive,"MACR","O"+directive,"LOCA","L"+directive
        dc "RLCA","RRCA","HALT"
        db "CAL","L"+jump
        dc "PUSH"
        db "RET","N"+jump,"RET","I"+jump,"DJN","Z"+jump
        dc "OUTI","OUTD","LDIR","CPIR","INIR","OTIR","LDDR","CPDR","INDR","OTDR"
        db "D","D"+directive,"DEF","B"+directive,"DEF","W"+directive,"DEF","S"+directive,"DIS","P"+directive
        db "END","M"+directive,"EDU","P"+directive,"END","L"+directive,"MAI","N"+directive,"ELS","E"+directive
        db "DISPLA","Y"+directive
        dc "EXA"
        db "D","B"+directive,"D","W"+directive,"D","S"+directive
        dc "NOP","INC","DEC","RLA","RRA","DAA","CPL","SCF","CCF","ADD","ADC","SUB","SBC","AND","XOR"
        db "RE","T"+jump
        dc "POP"
        db "RS","T"+jump
        dc "EXX","RLC","RRC","SLA","SRA","SLI","SRL","BIT","RES","SET"
        dc "OUT","NEG","RRD","RLD","LDI","CPI","INI","LDD","CPD","IND"
        db "OR","G"+directive,"EQ","U"+directive,"EN","T"+directive,"IN","F"+directive,"DU","P"+directive
        db "IF","N"+directive,"REPEA","T"+directive,"UNTI","L"+directive,"I","F"+directive
        dc "LD"
        db "J","R"+jump,"J","P"+jump
        dc "OR","CP","EX","DI","EI","IN","RL","RR","IM"
        db "ENDI","F"+directive
        dc "EXD"
        db "JN","Z"+jump,"J","Z"+jump,"JN","C"+jump,"J","C"+jump,"RU","N"+directive
        db #19

        db #1F,"(BC",169,"(DE",169,"(HL",169
        db "(SP",169,"(IX",169,"(IY",169
        db #14,#17,"(C",169,"(I",216,"(I",217
        db "AF",167,#C,"B",195,"D",197
        db "H",204,"A",198,"I",216,"I",217
        db "S",208,"N",218,"N",195,"P",207
        db "P",197,"H",216,"L",216,"H",217
        db "L",217,194,195,196,197,200,204
        db 193,208,205,218,210,201,9
