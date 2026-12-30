; SPDX-License-Identifier: MIT (see LICENSE)
;
; Sprite viewer by Znahar and Spectre. File bytes form a bitmap of 1..32 bytes per row.
        device ZXSPECTRUM128
        include "../plugin.asm"
        module sprite

Window          equ #C000
WindowSize      equ #4000
MaxWidth        equ 32
Rows            equ 23*8
CacheSize       equ #1A00
Screen          equ #4000
Attributes      equ #5800
StackRoom       equ 80
Right           equ 9
Left            equ 8
Up              equ 11
EndKey          equ #C8
HomeKey         equ #C7

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0
Start
        assert Start == plugin.Entry
        ld a,(ix+plugin.BlockEsx)
        ld (inputType),a
        ld l,(ix+plugin.BlockLength)
        ld h,(ix+plugin.BlockLength+1)
        ld a,(ix+plugin.BlockLength+2)
        or a
        jr z,lengthSet
        ld hl,#FFFF
lengthSet
        ld a,h
        or l
        jp z,done
        ld (fileLength),hl
        ld (viewLength),hl
        ld de,-MaxWidth*Rows
        add hl,de
        jr c,screenInit         ;the window full of the file
        ld hl,(fileLength)      ;a short file: zeros past its end to the window's #E000
        ld de,Window
        add hl,de
        xor a
padShort
        ld (hl),a
        inc hl
        bit 5,h
        jr z,padShort
screenInit
        ld a,plugin.ValControls
        call plugin.Get
        jr c,controlsSet
        ld a,l
        and plugin.ControlClick
        ld (Click),a
controlsSet
        call MouseInit
        call ClockInit
        ld a,plugin.ValLook
        call plugin.Get
        jr nc,paletteReady
        ld hl,#3007
paletteReady
        ld a,h
        ld (infoColour),a
        ld a,l
        ld hl,Attributes
        ld de,Attributes+1
        ld bc,Rows/8*32-1
        ld (hl),a
        ldir
        ld h,d
        ld l,e
        inc de
        ld a,(infoColour)
        ld (hl),a
        ld bc,31
        ldir
        ld a,MaxWidth
        call setWidth
        jp spriteBegin

keyLoop
        call WaitPageIn
        ei
        push ix
        call MousePoll
        call MousePointer
        pop ix
waitKey
        halt
        push ix
        call MousePointer
        pop ix
        ld a,(clockFrames)
        dec a
        ld (clockFrames),a
        call z,showClock
        ld a,plugin.FnKey
        call plugin.Call
        call z,mouseRepeat
        or a
        jr z,keyLoop
        call WaitPageOut
        bit 7,a
        call nz,mouseKey
        or a
        jr z,keyLoop
        push af
        call Beep
        pop af
        ld hl,keyTable
keySearch
        ld c,(hl)
        inc hl
        inc c
        dec c
        jp z,eightDown
        cp c
        jr z,keyCall
        inc hl
        inc hl
        jr keySearch
keyCall
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        jp (hl)
keyTable
        db Up
        dw eightUp
        db "q"
        dw eightUp
        db "7"
        dw lineUp
        db "6"
        dw lineDown
        db Left
        dw narrower
        db "o"
        dw narrower
        db Right
        dw wider
        db "p"
        dw wider
        db "5"
        dw backByte
        db "8"
        dw nextByte
        db "0"
        dw nextFile
        db 13
        dw nextFile
        db 7
        dw done
        db EndKey
        dw spriteEnd
        db HomeKey
        dw spriteBegin
        db "V"
        dw switchView
        db "h"
        dw switchView
        db "s"
        dw toggleClick
        db plugin.KeyMouse|plugin.MouseRight
        dw done
        db 0

mouseRepeat
        ld a,(MouseHeld)
        or a
        ret z
        ld bc,#FADF
        in a,(c)
        cpl
        and 7
        jr nz,mouseAction
        ld (MouseHeld),a
        ret
mouseKey
        cp plugin.KeyMouse|plugin.MouseRight
        ret z
        cp plugin.KeyMouse|plugin.MouseLeft
        ret c                   ;extended keyboard codes
        cp plugin.KeyMouse+8
        ret nc
        ld (MouseHeld),a
mouseAction
        ld hl,(MousePlace)
        ld a,h
        cp Rows
        jr c,mouseSprite
        ld a,l
        rrca
        rrca
        and #3F
        cp 15
        ld a,13
        ret c
        ld a,0
        ret z
        ld a,l
        and #FC
        cp 42*4
        jr z,noMouseKey
        cp 47*4
        jr z,noMouseKey
        cp 52*4
        ld a,1
        ret nz
        jr noMouseKey
mouseSprite
        ld a,l
        cp 40
        ld a,Left
        ret c
        ld a,l
        cp 216
        ld a,Right
        ret nc
        ld a,h
        cp 96
        ld a,Up
        ret c
        ld a,1                   ;a click below the middle steps down
        ret
noMouseKey
        xor a
        ret

switchView
        ld l,a
        ld h,0
        ld a,plugin.ValLaunchKey
        call plugin.Put
        jr c,done
        ld a,plugin.ReasonKey
        jp plugin.Exit
nextFile
        ld a,plugin.ReasonNext
        jp plugin.Exit
done
        jp plugin.End

toggleClick
        ld a,(Click)
        xor plugin.ControlClick
        ld (Click),a
        ld l,a
        ld h,0
        ld a,plugin.ValControls
        call plugin.Put
        jp keyLoop
        include "../common/click.asm"

spriteBegin
        ld hl,0
        jr showSprite
spriteEnd
        ld hl,(lastAddress)
        jr showSprite
backByte
        ld hl,(Address)
        ld de,1
        jr moveUp
eightUp
        ld b,8
        jr stepUp
lineUp
        ld b,1
stepUp
        call step
moveUp
        or a
        sbc hl,de
        jr c,spriteBegin
        jr showSprite
nextByte
        ld hl,(Address)
        inc hl
        jr clamp
eightDown
        ld b,8
        jr stepDown
lineDown
        ld b,1
stepDown
        call step
        add hl,de
        jr c,spriteEnd
clamp
        ld de,(lastAddress)
        or a
        sbc hl,de
        jr nc,spriteEnd
        add hl,de
showSprite
        ld (Address),hl
        call dataAt
        jr c,shortView
        call drawSprite
        call infoLine
        jp keyLoop
shortView
        ld hl,WindowSize
        ld (viewLength),hl
        ld a,(Width)
        call setWidth
        jr spriteEnd

step
        ld hl,0
        ld a,(Width)
        ld e,a
        ld d,0
stepLine
        add hl,de
        djnz stepLine
        ex de,hl
        ld hl,(Address)
        ret
narrower
        ld a,-2
        jr resize
wider
        xor a
resize
        ld hl,Width
        add a,(hl)
        and MaxWidth-1
        inc a
        call setWidth
        ld hl,(Address)
        jr clamp
setWidth
        ld (Width),a
        ld b,a
        ld hl,(viewLength)
        ld de,Rows
        or a
measure
        sbc hl,de
        jr c,zeroLast
        djnz measure
        ld (lastAddress),hl
        ret
zeroLast
        ld hl,0
        ld (lastAddress),hl
        ret

; Use the initial window until a row reaches its end. Subsequent reads target the plugin's aligned cache.
dataAt
        push hl
        ld a,(Width)
        ld b,a
        ld de,Rows
        xor a
roomRows
        add hl,de
        jr c,cacheCheck
        djnz roomRows
        ld de,-WindowSize-1
        add hl,de
        jr c,cacheCheck
        pop hl
        ld de,Window
        add hl,de
        or a
        ret
cacheCheck
        pop hl
        push hl
        ld de,(cacheStart)
        or a
        sbc hl,de
        jr c,readCache
        ld de,CacheSize-MaxWidth*Rows+1
        or a
        sbc hl,de
        jr nc,readCache
        ld a,(cached)
        or a
        jr nz,cacheAt
readCache
        pop hl
        push hl
        ld l,0
        res 0,h
        ld (cacheStart),hl
        ld a,(inputType)
        cp plugin.InPages
        jr z,copyPages
        ld l,h
        ld h,0
        ld bc,CacheSize
        ld d,high Cache
        ld a,plugin.FnRead
        call plugin.Call
        jr c,readFailed
        jr cacheReady
copyPages
        ld de,Cache
        ld bc,(viewLength)
        push hl
        or a
        sbc hl,bc
        ex de,hl
        ld hl,0
        or a
        sbc hl,de
        ld b,h
        ld c,l
        pop hl
        ld a,b
        cp high CacheSize
        jr c,copyWindow
        ld bc,CacheSize
copyWindow
        ld de,Cache
        call Fetch
        xor a
        call PageIn
cacheReady
        ld a,1
        ld (cached),a
cacheAt
        pop hl
        ld de,(cacheStart)
        or a
        sbc hl,de
        ld de,Cache
        add hl,de
        or a
        ret
readFailed
        pop hl
        scf
        ret

drawSprite
        ld de,Screen
        ld a,Rows
pixelRow
        push af
        push de
        ld a,(Width)
        ld c,a
        ld b,0
        ldir
        sub MaxWidth
        jr z,rowDone
        neg
        ld b,a
        xor a
clearRow
        ld (de),a
        inc e
        djnz clearRow
rowDone
        pop de
        inc d
        ld a,d
        and 7
        jr nz,nextRow
        ld a,e
        add a,32
        ld e,a
        jr c,nextRow
        ld a,d
        sub 8
        ld d,a
nextRow
        pop af
        dec a
        jr nz,pixelRow
        ret

infoLine
        ld hl,#50E0
        ld de,#50E1
        ld b,8
clearInfo
        push bc
        push hl
        push de
        ld (hl),0
        ld bc,31
        ldir
        pop de
        pop hl
        pop bc
        inc d
        inc h
        djnz clearInfo
        push ix
        pop hl
        ld de,infoName
        ld bc,8
        ldir
        inc de
        ld c,3
        ldir
        ld hl,infoName
        ld de,23*256+1
        ld b,12
        call print
        ld hl,(fileLength)
        call number
        ld hl,infoSize
        ld de,23*256+#55
        ld b,16
        call print
        ld hl,(Address)
        call number
        ld hl,digits
        ld de,23*256+#42
        ld b,5
        call print
showClock
        ld a,16
        ld (clockFrames),a
        ld de,23*256+#D5
        jp ClockDraw
print
        ld a,plugin.FnPrint
        jp plugin.Call

; Five decimal digits, with leading zeroes suppressed to spaces.
number
        di
        push ix
        push iy
        ld ix,digits
        ld iy,divisors
        ld b,5
        ld c," "               ;leading digits not printed yet
nextDigit
        ld e,(iy+0)
        ld d,(iy+1)
        inc iy
        inc iy
        ld a,"0"-1
subtract
        inc a
        or a
        sbc hl,de
        jr nc,subtract
        add hl,de
        cp "0"
        jr nz,haveDigit
        ld a,b
        dec a
        ld a,c
        jr nz,emitDigit
        ld a,"0"
        jr emitDigit
haveDigit
        ld c,"0"
emitDigit
        ld (ix),a
        inc ix
        djnz nextDigit
        pop iy
        pop ix
        ei
        ret

divisors        dw 10000,1000,100,10,1
infoName        db "        .   "
infoSize        db "% of "
digits          db "     "
                db " bytes"
Address         dw 0
Width           db 32
lastAddress     dw 0
fileLength      dw 0
viewLength      dw 0
Click           db 0
inputType       db 0
cacheStart      dw 0
cached          db 0

        include "../common/pages.asm"
        include "../common/move.asm"
infoColour      db 0
clockFrames     db 16
        include "../common/clock.asm"
        include "../common/view-mouse.asm"
        include "../common/wait-page.asm"
Image
        align 256
Bounce          equ $
        ds 256
Cache           equ $
        ds CacheSize
Size            equ $+StackRoom-plugin.At
        assert Size <= plugin.SizeMost
        savebin "VIEWSPR",plugin.At,Image-plugin.At
        endmodule
