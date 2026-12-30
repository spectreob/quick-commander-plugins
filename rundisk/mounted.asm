; SPDX-License-Identifier: MIT (see LICENSE)
;
; The image ProfROM has in a drive QC has just found no disk in. TR-DOS programs see the image, QC reads the drive
; itself: a question on line 23, as QC's own ones, tells the image's place and opens the file or takes the image out of
; the drive. QC runs this plugin with the drive's key when ProfROM names an image there, and the key is never refused:
; with no image after all it gives QC's own message. The panels stay on the screen, the list of drives with its cursor.
mountedOut      equ #40         ;+the drive: the image out, the settings saved
mountedRecord   equ #10         ;+the drive: what is mounted there, 22 bytes to HL
mountedKind     equ 0           ;its fields: the kind (mountedFile a FAT's file, 0 nothing)
mountedDevice   equ 21          ;and the device: bit 2 the second hard disk, bit 3 a card
mountedDeviceOld equ 5          ;its place where the last byte is #FF (the ROM's settings sector has it so)
mountedFile     equ 5
mountedKinds    equ #1F
mountedAsk      equ 1           ;B: the image's path to DE
mountedChars    equ 49          ;a message's characters
mountedMost     equ 40          ;the question's characters: a space at least before the answers
mountedOpenAt   equ 256-10*5    ;"Open Eject" at the line's end, in QC's 5-pixel font
mountedEjectAt  equ 256-5*5     ;"Eject"
mountedEjectFrom equ mountedEjectAt-2 ;with half of the space before it
mountedBright   equ #45         ;line 23 by turns, as QC's: bright cyan
mountedDark     equ 1           ;and blue on black
mountedFrames   equ 20          ;of each
mountedListKey  equ #28         ;a key's cell in the list of drives, a row a drive from line 1
mountedListStep equ 13          ;from the left panel's cells to the right one's
mountedListName equ 32          ;the image's name there: its x from the panel's first cell
mountedListChars equ 8

; mounted: C the driveKeys left past the pressed one.
mounted
        ld a,driveKeysSize-1
        sub c
        and 3
        ld (profDrive),a
        add a,"A"
        ld (mountedOutLetter),a
        call profTest
        jr c,mountedNone
        ld hl,mountedPath
        ld de,mountedPath+1
        ld bc,mountedPathSize-1
        ld (hl),0
        ldir
        ld h,b                  ;the ROM finds its own page by a word here
        ld l,b
        ld (window+1),hl
        call mountedAskRom
        jr c,mountedNone
        ld a,(mountedPath)
        or a
        jr z,mountedNone
        ld a,(mountedAbout+mountedKind)
        and mountedKinds
        jr nz,mountedOpened
        call profRestore        ;after a reset the ROM has the path alone till TR-DOS chooses the drive: opened
        call mountedAskRom      ;as it does; a file gone from the card stays closed
        jr c,mountedNone
mountedOpened
        call mountedParts
        jr nc,mountedShown
; mountedNone: QC's own message for an empty drive, flashed till a key or a mouse button.
mountedNone
        ld hl,mountedNoDisk
        ld b,mountedNoDiskSize
        call LineShow
        call mountedAsked
mountedLeave
        xor a
        jp plugin.Exit

mountedShown
        call mountedHereIs
        call mountedQuestion
        call mountedAsked
mountedAnswer
        ld c,a
        and #F8
        cp plugin.KeyMouse
        ld a,c
        call z,mountedClick
        jr nz,mountedAnswered
        call mountedAgain
        jr mountedAnswer
mountedAnswered
        ld c,a
        ld a,LineGrey
        call LineColour
        ld a,c
        cp 13
        jr z,mountedOpen
        and #DF
        cp "O"
        jr z,mountedOpen
        cp "E"
        jr z,mountedTakeOut
        jr mountedLeave

; mountedAsked: line 23's text flashes till a key or a mouse button, A. The command's own key and button are up first, the
; pointer is where it was in the panels. mountedAgain: on after a click that answers nothing.
mountedAsked
        ld a,mountedBright
        call LineColour
        call AskKeysUp
        ld a,plugin.FnKey       ;a key queued before the text was visible
        call plugin.Call
        ld a,plugin.FnKey       ;the key takes priority over a pressed mouse button
        call plugin.Call
        ld a,plugin.ValPointer
        call plugin.Get
        jr c,mountedPointer
        ld (MousePlace),hl
mountedPointer
        call MouseInit
mountedAgain
        ld c,mountedDark
mountedTurn
        ld a,c
        xor mountedBright^mountedDark
        ld c,a
        call LineColour
        ld b,mountedFrames
mountedFrame
        push bc
        call MousePoll
        call MousePointer
        call WaitPageIn
mountedKey                      ;the wait for the key
        halt
        call MousePointer       ;off the screen again
        ld a,plugin.FnKey
        call plugin.Call
        pop bc
        jp nz,WaitPageOut       ;(keeps the key and NZ)
        djnz mountedFrame
        jr mountedTurn

mountedOpen
        ld a,(mountedHere)
        or a
        jr z,mountedLeave
        ld hl,mountedSearch     ;the folder's rows are read one by one, seconds in a long one
        ld b,mountedSearchSize
        call LineShow
        ld hl,mountedLink
        ld bc,(mountedLinkLength)
        ld e,0
        ld a,plugin.FnFindLink
        call plugin.Call
        jp c,readError
        ld a,plugin.ReasonOpenLink
        jp plugin.Exit

mountedTakeOut
        ld a,(profDrive)
        or mountedOut
        ld b,0
        call profService
        call nc,mountedStays
        jr c,mountedRefuses
        call mountedUnlist
        ld hl,mountedTold
        jp tell
mountedRefuses
        call profRestore        ;as the settings still have it
        ld hl,mountedRefused
        jp tell

; mountedStays: CF if the ROM's settings still have an image in drive profDrive: the ROM tells nothing of a refused
; write of them.
mountedStays
        call profRestore        ;as the settings have it, refused for a drive with nothing there
        xor a
        ld de,profBuffer
        ld (de),a
        call mountedAskTo
        ld a,(profBuffer)
        cp 1
        ccf
        ret

; mountedClick: a mouse button as a key. Out: Z for a click that answers nothing, else A the key. Spoils BC, HL.
mountedClick
        rrca
        assert plugin.MouseRight == 1 && plugin.MouseLeft == 2
        ld c,7                  ;Edit
        jr c,mountedClickDone
        and plugin.MouseLeft>>1
        ret z
        ld hl,(MousePlace)
        ld a,h
        cp 23*8
        jr c,mountedClickNothing
        ld a,l
        cp mountedEjectFrom
        ld c,"E"
        jr nc,mountedClickDone
        cp mountedOpenAt
        jr c,mountedClickNothing
        ld a,(mountedHere)
        or a
        ret z
        ld c,13
mountedClickDone
        ld a,c
        or a
        ret
mountedClickNothing
        xor a
        ret

; mountedUnlist: the image's name out of the drive's row in a list of drives on the screen, in either panel. A byte of
; QC's copy of the screen, at the last page's end, is changed: QC takes the copy for lost and keeps the screen as it is.
mountedUnlist
        ld a,plugin.ValPages
        call plugin.Get
        dec l
        ld a,plugin.FnPage
        call plugin.Call
        ld hl,#FFFF
        inc (hl)
        ld e,mountedListName
        call mountedUnlistAt
        ld e,mountedListStep*8+mountedListName
mountedUnlistAt
        ld a,(profDrive)
        inc a
        ld d,a                  ;the drive's line
        rrca
        rrca
        rrca
        ld l,a                  ;(lines 1..4: H the attributes' first part)
        ld a,e
        sub mountedListName
        rrca
        rrca
        rrca
        add a,l
        ld l,a
        ld h,#58
        ld a,(hl)
        cp mountedListKey
        ret nz
        ld hl,mountedBlanks
        ld b,mountedListChars
        ld a,plugin.FnPrint
        jp plugin.Call

; mountedAskRom: what the ROM has in drive profDrive to mountedAbout, its path to mountedPath. CF: no answer.
mountedAskRom
        ld de,mountedPath
; mountedAskTo: the path to DE.
mountedAskTo
        ld a,(profDrive)
        or mountedRecord
        ld b,mountedAsk
        ld hl,mountedAbout
        jp profService

; mountedParts: mountedCard bit 3 for an image of a card's, mountedName the last part of the ROM's path in mountedPath,
; "/GAMES/GAME.TRD". CF: no image.
mountedParts
        ld a,(mountedAbout+mountedDevice)
        inc a
        jr nz,mountedDeviceKnown
        ld a,(mountedAbout+mountedDeviceOld)
        inc a
mountedDeviceKnown
        dec a
        ld (mountedCard),a
        ld hl,mountedPath
        ld a,(hl)
        or a
        scf
        ret z
        ld (mountedName),hl
mountedPart
        ld a,(hl)
        or a
        ret z
        inc hl
        cp "/"
        jr nz,mountedPart
        ld (mountedName),hl
        jr mountedPart

; mountedQuestion: the image's place and the answers on line 23, Open if the file's folder is the panel's.
mountedQuestion
        call mountedMessages
        ld hl,mountedIs
        ld de,mountedLine
        call mountedCopyAll
        ld hl,(mountedName)
        ld a,(mountedAbout+mountedKind)
        and mountedKinds
        cp mountedFile
        jr nz,mountedPlaced     ;an image of the ROM's own partition: no file for QC
        ld hl,mountedOnCard
        ld a,(mountedCard)
        bit 3,a
        jr nz,mountedMedium
        ld hl,mountedOnDisk
mountedMedium
        call mountedCopyAll
        ld hl,mountedPath
        call mountedLength
        sub mountedPathMost
        jr c,mountedPlaced
        jr z,mountedPlaced
        add a,3                 ;the path's end past "..."
        ld c,a
        ld b,0
        add hl,bc
        ld a,"."
        dup 3
        ld (de),a
        inc de
        edup
mountedPlaced
        ld b,mountedMost-mountedIsSize
        call mountedCopy
        ld hl,mountedLine
        call mountedLength
        ld b,a
        call LineShow
        ld hl,mountedOpenText
        ld de,23*256+mountedOpenAt
        ld b,mountedOpenSize
        ld a,(mountedHere)
        or a
        jr nz,mountedAnswers
        ld hl,mountedEjectText
        ld e,mountedEjectAt
        ld b,mountedEjectSize
mountedAnswers
        ld a,plugin.FnPrint
        jp plugin.Call

; mountedMessages: the lines telling that the image is out or stays.
mountedMessages
        ld de,mountedTold
        ld hl,(mountedName)
        ld b,mountedToldName
        call mountedCopy
        ld hl,mountedOutOf
        call mountedCopyAll
        ld de,mountedRefusedName
        ld hl,(mountedName)
        ld b,mountedToldName
        call mountedCopy
        ld hl,mountedDot
; mountedCopyAll: the text HL to DE with its 0, DE at the 0. mountedCopy: B characters of it at most.
mountedCopyAll
        ld b,mountedChars
mountedCopy
        ld a,(hl)
        ld (de),a
        or a
        ret z
        inc hl
        inc de
        djnz mountedCopy
        xor a
        ld (de),a
        ret

; mountedLength: A the characters of the text HL, which stays. Spoils BC.
mountedLength
        push hl
        xor a
        ld b,a
        ld c,a
        cpir
        sbc hl,hl
        sbc hl,bc
        ld a,l
        dec a
        pop hl
        ret

; mountedHereIs: mountedHere not 0 and the file's name as a link if its folder is the active panel's: Enter looks for it
; there. The same folder on another partition of the hard disks isn't told apart: QC mounts from HD1 alone.
mountedHereIs
        ld a,(mountedAbout+mountedKind)
        and mountedKinds
        cp mountedFile
        ret nz
        ld hl,profPanels
        ld a,plugin.ValPanels
        call plugin.Get
        ret c
        ld a,(profPanels+plugin.PanelsMedium)
        cp plugin.PanelFolder
        ret nz
        call ProfStorage
        ret c
        ld a,(mountedCard)
        bit 3,a
        ld a,ProfZcStorage
        jr nz,mountedStorage
        bit 2,h
        assert plugin.TagFixedStorage == 1<<2
        ret z
        ld a,plugin.TagPanelExternal
mountedStorage
        cp c
        ret nz
        ld hl,mountedPanel
        ld a,plugin.ValFolder
        call plugin.Get
        ret c
        ld hl,mountedPanel
        ld de,mountedPath
mountedFolder
        ld a,(hl)
        or a
        jr z,mountedFolderEnd
        call mountedUpper
        ld c,a
        ld a,(de)
        call mountedUpper
        cp c
        ret nz
        inc hl
        inc de
        jr mountedFolder
mountedFolderEnd
        ld hl,(mountedName)
        sbc hl,de               ;(NC)
        ret nz
        ex de,hl                ;the name as a link: "%" and "#" are its own signs
        ld de,mountedLink
        ld b,mountedLinkSize/3
mountedLinkChar
        ld a,(hl)
        inc hl
        or a
        jr z,mountedLinkEnd
        cp "%"
        jr z,mountedLinkCode
        cp "#"
        jr nz,mountedLinkPut
mountedLinkCode
        ld c,a
        ld a,"%"
        ld (de),a
        inc de
        ld a,"2"
        ld (de),a
        inc de
        ld a,c
        add a,"3"-"#"
        assert "%"-"#" == "5"-"3"
mountedLinkPut
        ld (de),a
        inc de
        djnz mountedLinkChar
        ret                     ;too long
mountedLinkEnd
        ld hl,-mountedLink
        add hl,de
        ld (mountedLinkLength),hl
        ld a,1
        ld (mountedHere),a
        ret
mountedUpper
        cp "a"
        ret c
        cp "z"+1
        ret nc
        and #DF
        ret

driveKeys       db "1234!@#$"   ;the last four are Symbol Shift+1..4
driveKeysSize   equ $-driveKeys
        assert driveKeysSize == 8
mountedNoDisk   db "No Disk."
mountedNoDiskSize equ $-mountedNoDisk
mountedSearch   db "Searching..."
mountedSearchSize equ $-mountedSearch
mountedIs       db "Mounted "
mountedIsSize   equ $-mountedIs
                db 0
mountedOnCard   db "SD1:",0
mountedOnDisk   db "HDD:",0
mountedPathMost equ mountedMost-mountedIsSize-(mountedOnDisk-mountedOnCard-1)
mountedOpenText db "Open "
mountedEjectText db "Eject"
mountedOpenSize equ $-mountedOpenText
mountedEjectSize equ $-mountedEjectText
        assert mountedOpenSize == (256-mountedOpenAt)/5 && mountedEjectSize == (256-mountedEjectAt)/5
mountedBlanks   ds mountedListChars," "
mountedOutOf    db " is ejected from drive "
mountedOutLetter db "A"
mountedDot      db ".",0
mountedToldName equ 50-(mountedDot+1-mountedOutOf)
mountedRefused  db "ProfROM can't eject "
mountedRefusedName ds mountedToldName+2,0
mountedCard     db 0
mountedHere     db 0            ;not 0: Enter looks for the file in the panel's folder
mountedLinkLength dw 0
mountedName     dw 0
mountedAbout    ds 22,0
