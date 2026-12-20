; TR-DOS 5.04T controller instructions and sector loops.
; The I/O map follows Wild Commander's emutrap and sector loops.
        macro ioSite address, opcode, operand
        assert address+2 >= #3A
        assert address+2 < dispatch || address+2 >= residentEnd
        assert address+2 < escape-1 || address+2 > escape+2
        dw address
        db opcode,operand
        endm
romSites

        ioSite #02BE,#D3,#FF
        ioSite #1E3A,#D3,#3F
        ioSite #1FDD,#DB,#1F
        ioSite #1FF3,#D3,#FF
        ioSite #2000,#D3,#1F
        ioSite #2076,#DB,#1F
        ioSite #2085,#D3,#3F
        ioSite #208D,#D3,#5F
        ioSite #2093,#D3,#1F
        ioSite #2099,#DB,#1F
        ioSite #20B1,#DB,#FF
        ioSite #20B8,#ED,#51
        ioSite #2740,#DB,#1F
        ioSite #2748,#D3,#7F
        ioSite #2A53,#ED,#79
        ioSite #2D75,#D3,#5F
        ioSite #2D80,#D3,#1F
        ioSite #2D87,#DB,#1F
        ioSite #2F0C,#D3,#FF
        ioSite #2F1D,#D3,#5F
        ioSite #2F28,#D3,#1F
        ioSite #2F2F,#DB,#1F
        ioSite #2F3C,#D3,#FF
        ioSite #2F4D,#D3,#FF
        ioSite #2F50,#D3,#7F
        ioSite #2F57,#D3,#1F
        ioSite #2F59,#DB,#FF
        ioSite #2FB1,#D3,#FF
        ioSite #2FC3,#D3,#1F
        ioSite #3D4D,#D3,#FF
        ioSite #3D9A,#D3,#1F
        ioSite #3DA6,#DB,#FF
        ioSite #3DB5,#DB,#1F
        ioSite #3DBA,#DB,#1F
        ioSite #3DD5,#D3,#FF
        ioSite #3E30,#DB,#1F
        ioSite #3E3A,#DB,#1F
        ioSite #3E44,#D3,#7F
        ioSite #3E4C,#D3,#7F
        ioSite #3E50,#DB,#3F
        ioSite #3E78,#DB,#3F
        ioSite #3E7E,#D3,#3F
        ioSite #3E87,#DB,#3F
        ioSite #3E95,#D3,#3F
        ioSite #3EB5,#DB,#1F
        ioSite #3EBC,#DB,#3F
        ioSite #3EC9,#D3,#1F
        ioSite #3ECE,#DB,#FF
        ioSite #3EDF,#D3,#1F
        ioSite #3EF3,#ED,#60
        ioSite #3EF5,#DB,#FF
        ioSite #3EFE,#DB,#7F
        ioSite #3F1B,#D3,#5F
        ioSite #3F25,#D3,#1F
        ioSite #3F33,#DB,#1F
        ioSite #3F4D,#D3,#1F
        ioSite #3F55,#DB,#3F
        ioSite #3F5A,#DB,#5F
        ioSite #3F69,#DB,#3F
        ioSite #3F72,#DB,#5F
        ioSite #3FBC,#DB,#FF
        ioSite #3FCA,#DB,#FF
        ioSite #3FD1,#ED,#A3
        ioSite #3FD7,#DB,#FF
        ioSite #3FE5,#DB,#FF
        ioSite #3FEC,#ED,#A2
siteCount equ ($-romSites)/4
