; Private handover between the kit's AY player and the 48K host.
        module ayHost
SaveState       equ #F8
State           equ #4B00
System          equ #4C00
Font            equ #4D00
FileName        equ State+#3A
Folder          equ State+#7C
HostAt          equ #809A
HostLength      equ #2000
Trailer         equ HostAt+HostLength-6
Tag             equ "A"|"Y"<<8
        endmodule
