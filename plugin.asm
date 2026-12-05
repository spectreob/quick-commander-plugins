; SPDX-License-Identifier: MIT (see LICENSE)
;
; QC plugin interface, draft version 0 (QC 4.10).
;
; A plugin is a file in /SYS/QC/PLUGINS on the SD card or the Gotek's USB stick. Its name tells QC which files it
; handles: an extension (PT3; a packed file's X_Y, the packer's X and the data's type Y, by its X_: P_) or a file
; length in decimal (6976). QC loads the plugin to At and calls Entry with:
;
;   IX      the file's block: name (8 bytes), extension (3), length (3 bytes, #FFFFFF for 16M and more), whether
;           esxDOS can open the file by name, the #7FFD value for #C000 (see Block* below)
;   #C000   the first min(length, 16384) bytes of the file
;   SP      At+Size, with End on top of the stack, so a plain RET finishes the plugin
;   IM 1, interrupts on, the BASIC 48 ROM paged in, IY = #5C3A
;
; The plugin may use At..At+Size-1 (16128 bytes at most: 16K less QC's 256 under At), the screen, the second screen
; (page 7, #C000-#DAFF, through FnPage7) and its pages (FnPage). Memory from #5B00 to #7FFF belongs to QC, and so does
; #BF00-#BFFF: leave it alone, or put back every byte you borrowed before you call QC or leave; #5B00-#5CFF only with
; the interrupts off (the ROM's interrupt writes the system variables). With #5B00-#5BFF and #7F00-#7FFF back first,
; FnPage and FnPage7 work before the rest is back. Do not write to At+Size..#BEFF: it is QC's live memory.
;
; QC's resident has five fixed points, the only fixed addresses QC promises (all else may move in later versions):
;
;   End     #5B80   the end (a plain RET of the plugin comes here)
;   Exit    #5B81   the end with the reason in A (Reason*)
;   Call    #5B84   function A (Fn*), its parameters in HL, DE, BC
;   Get     #5B87   value A (Val*) to HL
;   Put     #5B8A   value A (Val*) from HL
;
; Call, Get and Put return CF = 1 on an error, its code in A (Err*): ErrUnknown when this QC doesn't know the function
; or the value (a later version of the interface adds them; a plugin can do without them on an earlier QC), ErrNoQc
; when QC's memory is taken. With ReasonError QC shows ValError's text, or its own for the last error's code.
;
; The screen. QC keeps a copy of its panels while the plugin runs if the plugin fits in 8960 bytes and nothing takes
; that copy's place (an unpacker's pages do); then the copy comes back after it. Without the copy QC goes by the
; header's FlagCovers: set (a picture, an animation), the panels are drawn again whole; clear, the plugin has left the
; panels on the screen but lines 19..21's columns 24..31, line 22 and line 23, and QC draws those again alone.
;
; Functions (Call). Fast ones (FnPage..FnPrint) run at once, the plugin's stack under them; the slow ones (FnRead, and
; Get's ValLongName and ValControls) swap Size bytes plus the 256-byte fast resident for QC's work and back.
; They leave IM 1 and spoil BC, DE and HL except for the results (IX kept).
;   FnPage          the plugin's page L at #C000: 0 the file's 16K, 1..ValPages-1 free pages (none on a 128K)
;   FnPage7         page 7 (the second screen) at #C000
;   FnScreenMain    the main screen shown
;   FnScreenSecond  the second screen shown (kept across FnPage and FnPrint)
;   FnKey           the key pressed since the last call, no wait: A = its code and NZ, or A = 0 and Z. Break is
;                   Edit (7); a mouse button is KeyMouse plus the buttons (Mouse*), once per click; no mouse, no
;                   clicks. Needs IY = #5C3A. Spoils BC, DE, HL.
;   FnPrint         B characters from HL at D (the line, 0..23), E (x in pixels) in QC's font (51 a line, cp866's
;                   Cyrillic); HL may point into the page at #C000. Out: HL past them. Spoils BC.
;   FnRead          BC bytes (1..65535) from block HL of 256 bytes. D < #80 reads into consecutive plugin pages
;                   starting at D, each at #C000, and leaves the last page read selected. D >= #80 reads into
;                   the plugin's memory at D*256 and keeps the selected page. The full request rounded up to
;                   blocks must fit before ValPages or within At..At+Size-1: ErrParameter. Keep the active code
;                   and stack clear. Out: BC bytes read, HL the next block (counting any partial block, modulo
;                   65536). The last block is written whole and bytes past EOF in it are zeroed.
;                   On FAT, an even block HL and a whole number of 512-byte sectors let the driver read full sectors.
;                   ErrEnd: HL at or past the end; ErrRead: the medium failed (a drive's Abort leaves the plugin's
;                   screen except line 23, menu and key bar, and lines 19-20's columns 24-31), or has no reading
;                   (a tape's file or an image's on the SD card: 4.10 reads a drive's and a card's or a stick's
;                   folder's files).
; The others keep BC, DE, HL. Call and Get/Put selectors for 4.11 or later are reserved here and answer ErrUnknown.
; FnPrint may clobber BC' and DE'. Other fast calls keep the shadow set. Slow calls may clobber all four pairs.
; A reserved Call or Get selector can take the slow path and return ErrUnknown.
;
; Values (Get, Put): the wrong entry for a value answers ErrUnknown.
;   ValVersion      the interface version QC gives (0 in QC 4.10)
;   ValError        the plugin's error text, its address in the plugin's memory (At on; ended by 0 or by a
;                   character with bit 7 set, 50 characters at most): put it before leaving with ReasonError
;   ValMusic        QC's settings for playing music (Music*): a music plugin starts with them and puts back what the
;                   user changes (QC keeps them)
;   ValPages        the plugin's pages for FnPage, 1 at least
;   ValLongName     Get alone (slow): the file's long name (FAT's; QC's own FAT's alone) copied to the plugin's 256
;                   bytes at HL (in its memory), its characters in QC's font's codes, a 0 after them. Out: HL the
;                   characters (0: none, the 8.3 name the block's)
;   ValControls     Get alone (slow): the controls QC found and its settings for them, L's bits (Control*): a Kempston
;                   mouse (its ports #FADF the buttons, 0 pressed, #FBDF X, #FFDF Y), its buttons swapped (the left
;                   one in bit 0, as on the ZX-Evolution; else the right one, as on a Kempston mouse), the keys' click
;                   on; H 0
;
; Reasons (Exit, A; Reason*). ReasonAs: the data in the plugin's pages are a file of another kind (a detector's
; answer: a module found in a game's code, put at #C000; a transparent unpacker's data), laid as a file's 16Ks: its
; byte N in page N/16384 (FnPage) at #C000 plus N mod 16384, the first 16K the window (page 0). Before leaving, the
; plugin writes their extension, 3 characters, to its block at IX+BlockExtension and their length, 1..ValPages*16384
; and 65535 at most (3 bytes), at IX+BlockLength (these 6 bytes of the block are the plugin's to write; QC reads them
; back, A alone at Exit). QC runs its plugins' chain again for those data as a file of that extension (the
; extension's keys, the length's key by the new length), the pages as the plugin left them, the block the file's name
; with the new extension and length, BlockEsx InPages; FnRead then answers ErrEnd (the data are the pages alone). No
; plugin takes them (none, or all ReasonNotMine): QC resumes the original file's handler. ReasonText: the file is
; a text QC's own check may not take (a detector's answer): QC's text viewer shows it as its key V does (QC takes V as
; pressed): the file as it is on its medium (the cursor's: any length, a packed one unpacked; past ReasonAs the file,
; not the pages' data).
        module plugin

At              equ #8000       ;the plugin's image and its memory, Size bytes, SizeMost at most
SizeMost        equ #3F00
Signature       equ 0           ;"QCP"
VersionAt       equ 3           ;the interface version the plugin needs, exactly Version in QC 4.10
FlagsAt         equ 4           ;bit 0: FlagPacked on disk; bit 4: FlagCovers; the others reserved
SizeAt          equ 5           ;code, data and stack, in bytes (a word)
Version         equ 0
FlagPacked      equ 1<<0        ;disk header followed by the whole plugin image packed with ZX0
FlagCovers      equ 1<<4        ;the plugin's screen covers QC's panels (a picture): QC draws them again after it
Entry           equ At+7        ;the code starts right after the header

End             equ #5B80
Exit            equ #5B81
Call            equ #5B84
Get             equ #5B87
Put             equ #5B8A

FnPage          equ 0           ;L the plugin's page at #C000 (0 the file's 16K; ValPages of them)
FnPage7         equ 1           ;page 7 (the second screen) at #C000
FnScreenMain    equ 2           ;the main screen shown
FnScreenSecond  equ 3           ;the second screen shown (FnScreenMain+1: a screen's number added to FnScreenMain)
FnKey           equ 4           ;the key pressed: A, NZ; none: Z
FnPrint         equ 5           ;B characters from HL at D (line), E (x in pixels) in QC's font
FnMouse         equ 6           ;(4.11) HL: H inverted Y, L X; ErrNoDevice if the mouse is off
FnLeave         equ 10          ;(4.11) give the machine to the plugin, no return on success
FnRead          equ 20          ;BC bytes from block HL into page D or the plugin's buffer at D*256 (slow)
FnCreate        equ 21          ;(4.11) open the output file
FnWrite         equ 22          ;(4.11) append BC bytes from page D at #C000 after FnCreate
FnClose         equ 23          ;(4.11) close the output file

ValVersion      equ 0           ;Get: the interface version QC gives
ValError        equ 1           ;Put: the plugin's error text, its address (0 none)
ValPages        equ 2           ;Get: the plugin's pages for FnPage, 1 at least
ValControls     equ 10          ;Get: the controls QC found and its settings for them (Control*)
ValMachine      equ 11          ;(4.11) the machine QC found
ValLongName     equ 20          ;Get: the file's long name (FAT) to the plugin's 256 bytes at HL; HL its characters
ValMusic        equ 30          ;Get/Put: QC's settings for playing music (Music*)
ValView         equ 31          ;(4.11) text viewing modes in L (bits 0..3)

ErrUnknown      equ 1           ;CF's code in A: this QC doesn't know the function or the value
ErrParameter    equ 2           ;a wrong parameter (a page past ValPages, for instance)
ErrNoQc         equ 3           ;QC's memory (#5D00-#7FFF) not in place: the plugin took it
ErrNoMemory     equ 10          ;(4.11) not enough memory
ErrNoDevice     equ 11          ;(4.11) the device or machine needed is unavailable
ErrRead         equ 20          ;the medium failed, or no reading of its files for plugins
ErrEnd          equ 21          ;past the file's end or the file already in the plugin's pages
ErrFull         equ 22          ;(4.11) the medium has no room for writing
ErrCancelled    equ 23          ;(4.11) the user cancelled the creation or writing

ReasonEnd       equ 0           ;back to the panels
ReasonNotMine   equ 1           ;not this plugin's file (the window as given): QC tries the next plugin, then its own
ReasonNext      equ 2           ;the next file, as Enter in QC's viewers
ReasonPrevious  equ 3           ;(4.11) the previous file
ReasonError     equ 4           ;show ValError's text
ReasonText      equ 5           ;the file is a text: QC's text viewer shows it, as its key V
ReasonAs        equ 6           ;the data in the pages a file of another kind: its extension and length in the block

ReasonDump      equ 7           ;(4.11) show a dump in QC's viewer
ReasonWrite     equ 20          ;(later) reserved for writing the window on exit

KeyMouse        equ #80         ;FnKey's code for a click: #80 plus its buttons
MouseRight      equ 1
MouseLeft       equ 2
MouseThird      equ 4

ControlMouse    equ %00000001   ;ValControls: a Kempston mouse
ControlSwapped  equ %00000010   ;its left button in bit 0 (ZX-Evolution's), else its right one (a Kempston mouse's)
ControlClick    equ %00000100   ;the keys' click on

MusicFast       equ %00000010   ;f: three frames' music in one
MusicOrder      equ %00110000   ;c: the order of the channels, 0 ABC, #10 ACB, #20 BAC
MusicNoLoop     equ %01000000   ;l: no looping, the next file at the song's end

; The file's block at IX
BlockName       equ 0
BlockExtension  equ 8           ;a TR-DOS file: its type, then spaces
BlockLength     equ 11
BlockEsx        equ 14          ;1: the file is on esxDOS's card and esxDOS's current folder is the file's, so a plugin
                                ;may open it by name through esxDOS (RST 8, the name in IX, port #E3 left alone); 0: it
                                ;may not (another medium, an image's file); InPages: the file the plugin's pages
                                ;(ReasonAs's data: its 16K k in page k), no FnRead
InPages         equ 2
BlockWindow     equ 15          ;the #7FFD value that pages the file's 16K at #C000; 0 if #7FFD alone can't do it
                                ;(Scorpion, Profi, ATM, ZX-Evolution)
BlockSize       equ 16

        endmodule

; pluginHeader puts the plugin's header at At: size is the memory the plugin needs from At on, its stack included;
; pluginHeaderCovers so for a plugin whose screen covers QC's panels (FlagCovers).
        macro pluginHeader size
        db "QCP",plugin.Version,0
        dw size
        endm
        macro pluginHeaderCovers size
        db "QCP",plugin.Version,plugin.FlagCovers
        dw size
        endm
