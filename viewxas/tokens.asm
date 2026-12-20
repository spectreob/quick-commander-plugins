; SPDX-License-Identifier: MIT (see LICENSE)
; Mnemonics and operands in source token order.
Tokens
        dw token80,token81,token82,token83,token84,token85,token86,token87
        dw token88,token89,token8A,token8B,token8C,token8D,token8E,token8F
        dw token90,token91,token92,token93,token94,token95,token96,token97
        dw token98,token99,token9A,token9B,token9C,token9D,token9E,token9F
        dw tokenA0,tokenA1,tokenA2,tokenA3,tokenA4,tokenA5,tokenA6,tokenA7
        dw tokenA8,tokenA9,tokenAA,tokenAB,tokenAC,tokenAD,tokenAE,tokenAF
        dw tokenB0,tokenB1,tokenB2,tokenB3,tokenB4,tokenB5,tokenB6,tokenB7
        dw tokenB8,tokenB9,tokenBA,tokenBB,tokenBC,tokenBD,tokenBE,tokenBF
        dw tokenC0,tokenC1,tokenC2,tokenC3,tokenC4,tokenC5,tokenC6,tokenC7
        dw tokenC8,tokenC9,tokenCA,tokenCB,tokenCC,tokenCD,tokenCE,tokenCF
        dw tokenD0,tokenD1,tokenD2,tokenD3,tokenD4,tokenD5,tokenD6,tokenD7
        dw tokenD8,tokenD9,tokenDA,tokenDB,tokenDC,tokenDD,tokenDE,tokenDF
        dw tokenE0,tokenE1,tokenE2,tokenE3,tokenE4,tokenE5,tokenE6,tokenE7
        dw tokenE8,tokenE9,tokenEA,tokenEB,tokenEC,tokenED,tokenEE,tokenEF
        dw tokenF0,tokenF1,tokenF2,tokenF3,tokenF4,tokenF5,tokenF6,tokenF7
        dw tokenF8,tokenF9,tokenFA,tokenFB,tokenFC,tokenFD,tokenFE,tokenFF
token80
        db "LDI",82|#80
token81
        db "LDD",82|#80
token82
        db "LD",73|#80
token83
        db "LD",68|#80
token84
        db "CPI",82|#80
token85
        db "CPD",82|#80
token86
        db "CP",73|#80
token87
        db "CP",68|#80
token88
        db "INI",82|#80
token89
        db "IND",82|#80
token8A
        db "IN",73|#80
token8B
        db "IN",68|#80
token8C
        db "OUT",73|#80
token8D
        db "OTI",82|#80
token8E
        db "OUT",68|#80
token8F
        db "OTD",82|#80
token90
        db "RET",73|#80
token91
        db "RET",78|#80
token92
        db "NE",71|#80
token93
        db "RL",68|#80
token94
        db "RR",68|#80
token95
        db "PUS",72|#80
token96
        db "PO",80|#80
token97
        db "AD",68|#80
token98
        db "SU",66|#80
token99
        db "AD",67|#80
token9A
        db "SB",67|#80
token9B
        db "AN",68|#80
token9C
        db "O",82|#80
token9D
        db "XO",82|#80
token9E
        db "C",80|#80
token9F
        db "IN",67|#80
tokenA0
        db "DE",67|#80
tokenA1
        db "BI",84|#80
tokenA2
        db "RE",83|#80
tokenA3
        db "SE",84|#80
tokenA4
        db "RL",67|#80
tokenA5
        db "RR",67|#80
tokenA6
        db "R",76|#80
tokenA7
        db "R",82|#80
tokenA8
        db "SL",65|#80
tokenA9
        db "SR",65|#80
tokenAA
        db "SL",73|#80
tokenAB
        db "SR",76|#80
tokenAC
        db "L",68|#80
tokenAD
        db "E",88|#80
tokenAE
        db "I",78|#80
tokenAF
        db "OU",84|#80
tokenB0
        db "I",77|#80
tokenB1
        db "RS",84|#80
tokenB2
        db "DJN",90|#80
tokenB3
        db "J",80|#80
tokenB4
        db "J",82|#80
tokenB5
        db "CAL",76|#80
tokenB6
        db "RE",84|#80
tokenB7
        db "EX",88|#80
tokenB8
        db "CP",76|#80
tokenB9
        db "DA",65|#80
tokenBA
        db "RLC",65|#80
tokenBB
        db "RRC",65|#80
tokenBC
        db "RL",65|#80
tokenBD
        db "RR",65|#80
tokenBE
        db "NO",80|#80
tokenBF
        db "HAL",84|#80
tokenC0
        db "D",73|#80
tokenC1
        db "E",73|#80
tokenC2
        db "SC",70|#80
tokenC3
        db "CC",70|#80
tokenC4
        db "OR",71|#80
tokenC5
        db "EN",84|#80
tokenC6
        db "EQ",85|#80
tokenC7
        db "WOR",75|#80
tokenC8
        db "DEF",66|#80
tokenC9
        db "DEF",87|#80
tokenCA
        db "DEF",77|#80
tokenCB
        db "DEF",83|#80
tokenCC
        db "!ASS",77|#80
tokenCD
        db "!CON",84|#80
tokenCE
        db "LOADTEX",84|#80
tokenCF
        db "LOADCOD",69|#80
tokenD0
        db "B",67|#80
tokenD1
        db "D",69|#80
tokenD2
        db "H",76|#80
tokenD3
        db "I",88|#80
tokenD4
        db "I",89|#80
tokenD5
        db "S",80|#80
tokenD6
        db "A",70|#80
tokenD7
        db "(C",41|#80
tokenD8
        db 66|#80
tokenD9
        db 67|#80
tokenDA
        db 68|#80
tokenDB
        db 69|#80
tokenDC
        db 72|#80
tokenDD
        db 76|#80
tokenDE
        db "(HL",41|#80
tokenDF
        db 65|#80
tokenE0
        db "(BC",41|#80
tokenE1
        db "(DE",41|#80
tokenE2
        db "H",88|#80
tokenE3
        db "L",88|#80
tokenE4
        db "H",89|#80
tokenE5
        db "L",89|#80
tokenE6
        db 73|#80
tokenE7
        db 82|#80
tokenE8
        db "N",90|#80
tokenE9
        db 90|#80
tokenEA
        db "N",67|#80
tokenEB
        db "P",79|#80
tokenEC
        db "P",69|#80
tokenED
        db 80|#80
tokenEE
        db 77|#80
tokenEF
        db "!O",78|#80
tokenF0
        db "!OF",70|#80
tokenF1
        db "(SP",41|#80
tokenF2
        db "AF",39|#80
tokenF3
        db "??",63|#80
tokenF4
        db "??",63|#80
tokenF5
        db "??",63|#80
tokenF6
        db "??",63|#80
tokenF7
        db "??",63|#80
tokenF8
        db "??",63|#80
tokenF9
        db "??",63|#80
tokenFA
        db "??",63|#80
tokenFB
        db "??",63|#80
tokenFC
        db "??",63|#80
tokenFD
        db "??",63|#80
tokenFE
        db "??",63|#80
tokenFF
        db "??",63|#80
