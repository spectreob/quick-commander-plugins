; A word in a port record supplies the port for a physical page.
        macro physicalPage port, value
        ld bc,(port)
        out (c),value
        endm
