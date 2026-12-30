; SPDX-License-Identifier: MIT (see LICENSE)
;
; The characters of UTF-8 that cp866 has past Cyrillic: BoxDrawing (U+2500 on, the code #DF less the place found),
; Signs (groups by the code's high byte, each its count of a low byte and its character: 0 none shown, 1 "...").
BoxDrawing
        db #91,#92,#93,#02,#24,#61,#62,#56
        db #55,#63,#51,#57,#5D,#5C,#5B,#10
        db #14,#34,#2C,#1C,#00,#3C,#5E,#5F
        db #5A,#54,#69,#66,#60,#50,#6C,#67
        db #68,#64,#65,#59,#58,#52,#53,#6B
        db #6A,#18,#0C,#88,#84,#8C,#90,#80

signHigh = 0
signsLeft = 0
        macro group highByte,count
        assert signsLeft == 0
        db highByte,count
signHigh = highByte
signsLeft = count
        endm
        macro sign code,char
        assert high code == signHigh && signsLeft != 0
        db low code,char
signsLeft = signsLeft-1
        endm
Signs
        group #00,9
        sign #00A0,#FF
        sign #00A4,#FD
        ifdef QREADER_SIGNS
        sign #00AB,#DD
        else
        sign #00AB,'"'
        endif
        sign #00AD,0
        sign #00B0,#F8
        sign #00B2,#FD
        sign #00B7,#FA
        ifdef QREADER_SIGNS
        sign #00BB,#DC
        else
        sign #00BB,'"'
        endif
        sign #00F7,#F6
        group #03,1
        sign #0301,0
        group #04,12
        sign #0401,#F0
        sign #0404,#85
        sign #0406,"I"
        sign #0407,"I"
        sign #040E,#93
        sign #0451,#F1
        sign #0454,#A5
        sign #0456,"i"
        sign #0457,"i"
        sign #045E,#E3
        sign #0490,#83
        sign #0491,#A3
        group #20,10
        ifdef QREADER_SIGNS
        sign #2013,#DE
        else
        sign #2013,"-"
        endif
        ifdef QREADER_SIGNS
        sign #2014,#DF
        else
        sign #2014,"-"
        endif
        sign #2018,"'"
        sign #2019,"'"
        sign #201C,'"'
        sign #201D,'"'
        sign #201E,'"'
        sign #2022,#F9
        sign #2026,1
        sign #2032,"'"
        group #21,1
        sign #2116,#FC
        group #22,5
        sign #2219,#F9
        sign #221A,#FB
        ifdef QREADER_SIGNS
        sign #2248,#DB
        sign #2264,#DA
        sign #2265,#D9
        else
        sign #2248,#F7
        sign #2264,#F3
        sign #2265,#F2
        endif
        group #23,2
        sign #2320,#F4
        sign #2321,#F5
        group #25,1
        sign #25A0,#FE
        group #FE,1
        sign #FEFF,0
        group #FF,1
        sign #FFFF,"?"
        assert signsLeft == 0
