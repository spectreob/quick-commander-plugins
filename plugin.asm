; SPDX-License-Identifier: MIT (see LICENSE)
;
; QC plugin interface, version 1 (QC 4.20).
;
; A plugin is a file in /SYS/QC/PLUGINS on the SD card, the Z-Controller's card or the Gotek's USB stick, or in the
; kit's QPLUGINS.SCL. QC picks it by the rules' lines, USER.INI's first, then MENU.INI's: Name[#TAG][:keys]
; [|hotkeys][;text], keys an extension (pt3; a packed file's X_Y by its X_: p_) or a length in decimal (6976),
; hotkeys V, E, H and such (README.md). A plugin that answers ReasonNotMine passes the file to the next line's.
; QC loads the plugin to At and calls its code at Entry, right past the header (At+HeaderLength), with:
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
; QC's resident has five fixed points, and PageIn and BankIn below where QC pages memory directly: the only fixed
; addresses QC promises (all else may move in later versions):
;
;   End     #5B80   the end (a plain RET of the plugin comes here)
;   Exit    #5B81   the end with the reason in A (Reason*)
;   Call    #5B84   function A (Fn*), its parameters in HL, DE, BC
;   Get     #5B87   value A (Val*) to HL
;   Put     #5B8A   value A (Val*) from HL
;
; Call, Get and Put return CF = 1 on an error, its code in A (Err*): ErrUnknown when this host hasn't the function
; or the value (a later version of the interface adds them, a smaller host lacks some: a plugin can do without them),
; ErrNoDevice when the machine lacks the device or the machine's function needed, ErrNoMemory when the memory or the
; pages needed are not there, ErrNotAllowed when the place takes no writing, ErrNoQc when QC's memory is taken. With
; ReasonError QC shows ValError's text, or its own for the last error's code.
;
; The header's version is the oldest interface version that has all the plugin uses: QC runs plugins of its own
; version and of the earlier ones it keeps (QC 4.20 runs version 1 alone); ValVersion tells the version QC gives.
; A change that breaks plugins comes with a new signature, not a new version.
;
; The screen. QC keeps a copy of its panels while the plugin runs if the plugin fits in 8960 bytes and nothing takes
; that copy's place (an unpacker's pages do); then the copy comes back after it. Without the copy QC goes by the
; header's FlagCovers: set (a picture, an animation), the panels are drawn again whole; clear, the plugin has left the
; panels on the screen but lines 19..21's columns 24..31, line 22 and line 23, and QC draws those again alone.
;
; Functions (Call). Fast ones (FnPage..FnMouse) run on the plugin's stack. Slow calls (such as FnRead and
; Get ValLongName) swap Size bytes plus the 256-byte fast resident for QC's work and back. They leave IM 1
; and spoil BC, DE and HL except for the results (IX kept).
;   FnPage          the plugin's page L at #C000: 0 the file's 16K, 1..ValPages-1 free pages (none on a 128K)
;                   Where QC doesn't page directly (ValMachineCaps without MachineDirectPaging) FnPage copies the
;                   page: up to about 0.2 s with the interrupts off, their state kept after it; esxDOS's NMI
;                   browser may wipe the pages.
;   FnPage7         page 7 (the second screen) at #C000
;                   On TS-Conf, FnPage and FnPage7 preserve the native VPage as well as the ZX screen selection.
;   FnScreenMain    the main screen shown
;   FnScreenSecond  the second screen shown (kept across FnPage and FnPrint)
;   FnKey           the key pressed since the last call, no wait: A = its code and NZ, or A = 0 and Z. Break is
;                   Edit (7); a mouse button is KeyMouse plus the buttons (Mouse*), once per click; no mouse, no
;                   clicks. Needs IY = #5C3A. Spoils BC, DE, HL.
;   FnPrint         B characters from HL at D (the line, 0..23), E (x in pixels) in QC's font (51 a line, cp866's
;                   Cyrillic); HL may point into the page at #C000. Out: HL past them. Spoils BC.
;   FnMouse         raw Kempston counters in HL (L X, H the inverted Y port). ErrNoDevice if QC found no mouse.
;   FnTrdosOut      BC port, E byte, D = 0. With native TR-DOS on ATM2/Baseconf: #FF77 or #BF77 with a video mode,
;                   #A0..#A7 (#A3 ZX, #A6 text, #A0 EGA 320x200); #BF77 also opens the palette: then BC = #vvFF,
;                   E = vv (B the value, as OUT (#FF),A) writes the palette's colour on screen now (the border's,
;                   out of the picture's lines), till #FF77. ValMachineCaps' L has bit 6 set while it is open.
;                   While it is open make no slow call (its swap's turbo writes #FF77) and leave ValTurbo alone.
;                   ErrNoDevice on other machines, under esxDOS or without native TR-DOS. ErrParameter for other
;                   ports or values. A successful write keeps the plugin paged in and enables interrupts. Park the
;                   screen data before a slow call, and restore the ZX mode before Exit.
;   FnRead          BC bytes (1..65535) from block HL of 256 bytes. D < #80 reads into consecutive plugin pages
;                   starting at D, each at #C000, and leaves the last page read selected. D >= #80 reads into
;                   the plugin's memory at D*256 and keeps the selected page. The full request rounded up to
;                   blocks must fit before ValPages or within At..At+Size-1: ErrParameter. Keep the active code
;                   and stack clear. Out: BC bytes read, HL the next block (counting any partial block, modulo
;                   65536). The last block is written whole and bytes past EOF in it are zeroed.
;                   On FAT, an even block HL and a whole number of 512-byte sectors let the driver read full sectors.
;                   Both destinations also work in TRD, SCL, TAP, and TZX folders and in esxDOS tape-in.
;                   An attached TAP is read at any offset without moving the LOAD position.
;   FnCloseRead     close the input handle used by FnRead; needed before a plugin starts another program. A later
;                   FnRead can reopen it. A normal plugin exit closes it automatically.
;                   ErrEnd: HL at or past the end. ErrRead: the medium failed or the reader is unavailable in this QC.
;                   A drive's Abort keeps the plugin screen except the menu, key bar and activity dots.
;   FnReadRam       HL is the source byte offset (0..65535), BC the number of sectors and DE the first destination
;                   sector (at least 16). Reads straight into QC's allocated RAM disk. The catalogue is the plugin's
;                   to publish. ErrParameter for a destination past the disk, ErrCancelled for Break, or ErrRead.
;                   D = ReadTapeBank instead reads a whole-block range to the bank lent by ValTapeTail.
;                   E = destination block in its 12K prefix, BC = blocks, HL = first source block.
;                   Requires an ordinary FAT file. An unavailable destination returns ErrParameter.
;   FnCreate        HL points at a 14-byte record: CreateHere/CreateReplace/CreateSized bits, name (8), extension (3),
;                   start address (word). The name and extension are space padded. Without CreateHere QC writes
;                   into the other panel, or the active one when only one place is shown. ErrNotAllowed if the
;                   destination does not support creating files. ErrExists if the name is taken without CreateReplace.
;                   With CreateSized, BC supplies the final byte length. TR-DOS can reuse a single entry's sectors
;                   with CreateReplace if the length fits. Other writers ignore CreateSized. FnClose rejects a
;                   TR-DOS result longer than BC declared. The catalogue is published on successful FnClose.
;                   When reusing sectors, FnWrite changes the original data. Cancelling leaves those writes on disk.
;   FnInput         HL: C prompt bytes followed by a B-byte space-padded field. E is a skipped inner column (#FF none).
;                   The combined width must be at most 50, B nonzero. The edited field is returned in place.
;                   Edit and Break return ErrCancelled.
;                   After return the plugin handles the answer key's release and any pending repeat.
;   FnWrite         BC bytes from working page D at #C000. D >= #80 means D*256 in the plugin's first chunk.
;                   E = 0 appends. E = 1 replaces one already written sector (BC = 256, HL its number) in QC.
;                   QHOST48 accepts E = 0.
;   FnClose         E = 0 publishes the draft and E = 1 discards it. Leaving the plugin discards an open draft.
;                   On 48K under esxDOS, a failed publication can return ErrDraft with HL pointing to a message
;                   naming the retained draft (bit 7 marks the last character). Query PanelCanWrite on a one-page host.
;                   The writer calls are slow.
; Fast paging and screen selection keep BC, DE and HL. Older QC versions return ErrUnknown for newer selectors.
; FnPrint may clobber BC' and DE'. Other fast calls keep the shadow set. Slow calls may clobber all four pairs.
; A reserved Call or Get selector can take the slow path and return ErrUnknown.
;
; Values (Get, Put): the wrong entry for a value answers ErrUnknown.
;   ValTurbo        Put only, HL=1 enables turbo, HL=0 returns to normal. Unsupported hardware succeeds with no
;                   port access. QC restores normal speed on plugin exit and suspends the request while running
;                   a slow call, including any overlay disk reads. The request belongs to the calling plugin.
;   ValVersion      the interface version QC gives (1 in QC 4.20)
;   ValError        the plugin's error text, its address in the plugin's memory (At on; ended by 0 or by a
;                   character with bit 7 set, 50 characters at most): put it before leaving with ReasonError
;   ValMusic        QC's settings for playing music (Music*): a music plugin starts with them and puts back what the
;                   user changes (QC keeps them)
;   ValPages        the plugin's pages for FnPage, 1 at least
;   ValLongName     Get alone (slow): the file's long name (FAT's; QC's own FAT's alone; the tape's own when the
;                   plugin's file is a card's or a stick's tape itself: Enter on a program inside it) copied to the
;                   plugin's 256 bytes at HL (in its memory), its characters in QC's font's codes, a 0 after them.
;                   Out: HL the characters (0: none, the 8.3 name the block's)
;   ValRamDisk      Get (slow): fill the RamDiskSize bytes at HL. Put 0 before a native run to save QC's place
;                   and release the plugin's turbo request.
;   ValControls     Get (fast): controls and settings in L (Control*); a Kempston
;                   mouse (its ports #FADF the buttons, 0 pressed, #FBDF X, #FFDF Y), its buttons swapped (the left
;                   one in bit 0, as on the ZX-Evolution; else the right one, as on a Kempston mouse), the keys' click
;                   on; H 0. Put (slow) updates ControlClick from L.
;   ValMachine      Get (fast): L machine (0 Spectrum, 1 Pentagon, 2 ZX-Evolution, 3 ATM, 4 Scorpion,
;                   5 Profi, 6 +2A/+3). H clock: bit 0 enabled, bit 1 Gluk (clear for SMUC).
;                   In Gluk mode the unlocked #EFF7 value is H AND #FC, its locked value XOR #80.
;   ValMachineCaps  Get (fast): L the machine's functions (Machine*): bits 0..5 ATM's video modes, GMX's memory,
;                   GMX's video modes, direct paging (PageIn, BankIn and a fast FnPage), TS-Conf's video modes,
;                   the second screen (FnPage7, FnScreenSecond); the header's CapsAt names those a plugin needs.
;                   With bit 2, H & #F0 is the saved ZX-mode #7EFD byte.
;   ValScreens      Get (fast): the #7FFD values as this QC pages (its ROM, the higher pages' bits): L page 7 at
;                   #C000 and the main screen shown, H page 5 at #C000 and the second screen shown. HL 0 where
;                   #7FFD alone doesn't page (Scorpion, Profi, ATM, ZX-Evolution). These two are the only values a
;                   plugin may write to #7FFD (exact multicolour: the screens swapped within a frame); FnPage or
;                   FnPage7 and FnScreenMain or FnScreenSecond put QC's paging back before any other call or Exit.
;   ValView         Get (fast) / Put (slow): L bits 0..1 line wrapping, 2..3 colour-code mode.
;                   Other settings are kept.
;   ValLook         Get (fast): attributes in L (viewer's body) and H (info line).
;   ValGate         Get (slow): 16 bytes to the plugin's memory at HL (within its Size and At..#A2FF, else
;                   ErrParameter):
;                   0 K, the plugin's pages from i0 on that a 128K program can't see (the extended ports at their
;                   base), 0: none; 1 i0, the first of them (FnPage's number; 0 with K 0); 2 the gate's kind: 0 page
;                   i0 itself comes in, 1 the page of its eight with the number the program has in, #FF no gate to
;                   the plugin's pages (the gate's code then takes in the standard page 1); 3 kind 1's number of i0
;                   in its eight, 0 or 1 (1: the eight's page 0 is not the plugin's; written at #C000..#C016 alone,
;                   taken in by the gate's code after BankIn 0), else 0; 4..10 the gate's code, LD BC,port: LD H,
;                   value: OUT (C),H, run from the program's state (any standard page in, the extended ports at their
;                   base; spoils BC and H only); 11..15 kind 1's step back, LD BC,port: LD A,base, for the plugin to
;                   follow by a jump to OUT (C),A: RET of the 48K ROM (#1E7D); else 0s. The tape's pages are i0 to
;                   i0+K-1 in this order; with kind 1 K is 8-(byte 3) at least, or one
;                   less when the last bank is reserved. The last bank takes only the head at #C000..#C016 by BankIn 7
;                   and the gate's code, after the plugin's last call to QC.
;   ValTapeTail     Get (slow): borrow the prefix of the reserved sort bank. L is its PageIn page, H the high byte
;                   of its exclusive end. The window starts at #C000. QC invalidates both sort indexes before
;                   returning the page. BC identifies the paging port (B) and encoded archive bank (C).
;                   On the 256K #1FFD layout, the tape runner may use logical entry L+1 during the loan.
;                   ErrNoDevice if there is no separate bank.
;   PageIn, BankIn  where ValMachineCaps has MachineDirectPaging alone (a plugin that calls them or writes the
;                   paging ports itself needs MachineDirectPaging in CapsAt): QC's page switch, the same as FnPage's, callable
;                   while QC is in memory (interrupts
;                   as for FnPage) and after it is never called again (interrupts off; its bytes #5B00-#5B7F and
;                   #5BBE-#5BFF in place, #5B80-#5BBD then the plugin's); the BASIC 48 ROM in, a stack out of
;                   #C000..#FFFF of 10 bytes:
;                   PageIn A the plugin's page (FnPage's) at #C000, spoils AF, BC, HL; BankIn A = 0..7 the standard
;                   128K page at #C000, the extended ports at their base, spoils AF, BC, DE, HL. While QC is in
;                   memory PageIn's page stays till a slow call (it puts back the page of the last FnPage or
;                   FnPage7); BankIn's only till the next call of QC (FnPrint too puts back the page of the last
;                   FnPage or PageIn). The second screen: FnPage7.
;   ValEntry        Get (slow): the tape's data block to start from (0 the first, TZX blocks with no data not
;                   counted): Symbol Shift+R after Enter on a program of an open tape; 0 otherwise. Read once.
;   ValFileStart   Get (slow): HL file P1 on a drive or in a TRD open on FAT, or #8000 otherwise.
;   ValPointer     Get (fast): L = X, H = Y in pixels at plugin entry. ErrNoDevice without a mouse.
;   ValPanels       Get (slow): QC's panels, a record of PanelsSize bytes to the plugin's buffer at HL (in its
;                   memory), BC its length (later versions add fields past them): Panels* below. Its mode
;                   PanelModeCommand: the plugin run by a command (the dot command .qp from BASIC), no panels:
;                   ReasonNext and ReasonPrevious end as ReasonEnd.
;   ValLaunchKey    Get (fast): L the key code, 0 for Enter. Kept through ReasonAs, reset on file advance.
;                   H: LaunchAutoText (a file reached by Enter from a text V showed: L "v", view only a text), else 0.
;                   Put (slow): L the key for ReasonKey, H = 0. A link @J, @^J or @#J means J, Caps Shift+J
;                   or Symbol Shift+J. Repeated trailing ! raise its priority for that key.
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
; a text QC's own check may not take: QC opens the text viewer. After ReasonAs, QC shows the data in
; the plugin's pages; otherwise it reads the file again. ReasonKey runs the linked plugin for the
; key put to ValLaunchKey on the same file. ReasonPrevious follows the catalogue backwards or traverses
; marked files in reverse marking order. ReasonNotMine tries the next lower-ranked link.
; Plugins cannot rely on QC's memory or an open handle surviving Exit: the host may reload QC on its return.
;
; A host runs a plugin only where ValMachineCaps has all the functions its header's CapsAt names; else it skips the
; plugin's rules. QHOST48 (QC on a 48K, from the panels or by the dot command) gives none of them: there Get
; ValScreens returns 0, FnPage7 and FnScreenSecond return ErrNoDevice, PageIn and BankIn are absent; ValPages may be 1.
;
; The kit's own (TapeRun's RunTape and DiskRun's RunDisk): FnReadRam with ReadTapeBank, ValRamDisk, ValGate, ValRomRam,
; ValTapeTail, ValEntry, BlockEsx's InTape, ReasonImageMounted, ReasonRamResize and ReasonDiskTooLarge serve QC's own
; plugins: a later QC may change them or drop them (ErrUnknown then); their numbers go to nothing else.

        module plugin

; The header, HeaderLength bytes at At, then the plugin's code (Entry: At+HeaderLength). The plugin's name and its
; description in QC's plugins' menu are its MENU.INI line's.
At              equ #8000       ;the plugin's image and its memory, Size bytes, SizeMost at most
SizeMost        equ #3F00
Signature       equ 0           ;"QCP"
VersionAt       equ 3           ;the oldest interface version with all the plugin uses (QC 4.20 runs Version alone)
FlagsAt         equ 4           ;bit 0 packed, bits 1..3 kind, bits 4, 5 covers, turbo; bits 6, 7 zero
SizeAt          equ 5           ;code, data and stack, in bytes (a word, SizeMost at most)
CapsAt          equ 7           ;the machine's functions it needs (ValMachineCaps' Machine* bits); 0 none
DevicesAt       equ 8           ;device and operating requirements (Device*); 0 none
HeaderLength    equ 9
Entry           equ At+HeaderLength ;the plugin's code
Version         equ 1
FlagPacked      equ 1<<0        ;the header, then the rest of the image packed with ZX0 (the kit's builder does it)
FlagCovers      equ 1<<4        ;the plugin's screen covers QC's panels (a picture): QC draws them again after it
FlagTurbo       equ 1<<5        ;QC requests turbo at entry and restores its startup speed on exit

; The kind (flags' bits 1..3): what Enter does with the file, for QC's own hints.
KindMask        equ %00001110
KindUnset       equ 0<<1        ;not told: QC names the plugin
KindView        equ 1<<1        ;a viewer
KindPlay        equ 2<<1        ;a player
KindRun         equ 3<<1        ;runs the file (a snapshot)
KindEdit        equ 4<<1        ;an editor
KindConvert     equ 5<<1        ;a converter, packer or unpacker
KindDetect      equ 6<<1        ;a detector: by the file's contents, else the next plugin

DeviceMouse     equ 1<<0        ;a Kempston mouse
DeviceEsxdos    equ 1<<1        ;esxDOS's card
DeviceTape      equ 1<<2        ;the tape-in
DeviceDivmmc    equ 1<<3        ;a DivMMC's card QC's own FAT reads
DeviceZc        equ 1<<4        ;a Z-Controller's card
DeviceGotek     equ 1<<5        ;a Gotek's stick
DeviceNoEsxdos  equ 1<<6        ;QC is running without active esxDOS

End             equ #5B80
Exit            equ #5B81
Call            equ #5B84
Get             equ #5B87
Put             equ #5B8A
PageIn          equ #5BBE       ;A the plugin's page (FnPage's) at #C000
BankIn          equ #5BCF       ;A = 0..7 the standard 128K page at #C000, the extended ports at their base
; PageIn and BankIn write #7FFD whole: the 48K ROM, the screen bit QC's last (FnScreenMain, FnScreenSecond), not a
; program's.

FnPage          equ 0           ;L the plugin's page at #C000 (0 the file's 16K; ValPages of them)
FnPage7         equ 1           ;page 7 (the second screen) at #C000
FnScreenMain    equ 2           ;the main screen shown
FnScreenSecond  equ 3           ;the second screen shown (FnScreenMain+1: a screen's number added to FnScreenMain)
FnKey           equ 4           ;the key pressed: A, NZ; none: Z
FnPrint         equ 5           ;B characters from HL at D (line), E (x in pixels) in QC's font
CharNameCut     equ #FC         ;QC's font's "∼" after a name cut short, as QC's own lines end one
FnMouse         equ 6           ;HL: H inverted Y, L X; ErrNoDevice if the mouse is off
FnTrdosOut      equ 11          ;write an allowed value to a port through native TR-DOS (fast)
FnRead          equ 20          ;BC bytes from block HL into page D or the plugin's buffer at D*256 (slow)
FnCreate        equ 21          ;open the output file
FnWrite         equ 22          ;append or replace bytes in the open draft
FnClose         equ 23          ;close the output file
FnCloseRead     equ 24          ;close the input file
FnReadRam       equ 25          ;read the source payload into an allocated RAM disk or loaned bank (slow)
ReadTapeBank    equ #80
FnInput         equ 26          ;edit a prompted field in line 23 (slow)

CreateHere      equ 1
CreateReplace   equ 2
CreateSized     equ 4

ValVersion      equ 0           ;Get: the interface version QC gives
ValError        equ 1           ;Put: the plugin's error text, its address (0 none)
ValPages        equ 2           ;Get: the plugin's pages for FnPage, 1 at least
ValScreens      equ 9           ;Get: #7FFD's values: L page 7 and the main screen, H page 5 and the second
ValControls     equ 10          ;Get: the controls QC found and its settings for them (Control*)
ValMachine      equ 11          ;Get: L machine, H clock flags and Gluk unlock value
ValTurbo        equ 12          ;Put: HL=1 turbo, HL=0 normal; successful also without a driver
ValMachineCaps  equ 13          ;Get: supported machine functions in L
ValGate         equ 16          ;Get: the tape's pages and the gate's code, 16 bytes at HL
ValLongName     equ 20          ;Get: the file's long name (FAT) to the plugin's 256 bytes at HL; HL its characters
ValEntry        equ 21          ;Get: the tape's data block to start from (0 the first)
ValRomRam       equ 22          ;Get: ROM-in-RAM paging record at HL, as for ValGate
RomRamCount     equ 0           ;tape pages (0 is never returned)
RomRamGroup     equ 1           ;first logical page of the ROM copies, bit 7 set with two copies (BaseConf, ATM2)
RomRamBaseConf  equ #80        ;BaseConf and ATM2 format: the two copies start at logical page 2
RomRamBase      equ 2           ;first physical page of the copies (aligned on TS-Conf)
RomRamPorts     equ 3           ;five words: Page0, Page1, Page2, Page3, MemConfig
RomRamPages     equ 13          ;physical pages by FnPage number, page 1 reserved for the loader
RomRamSize      equ RomRamPages+128
ValMusic        equ 30          ;Get/Put: QC's settings for playing music (Music*)
ValLook         equ 32          ;Get: L viewer body and H info line attributes
ValLaunchKey    equ 33          ;Get: the chain's key, Put: key for ReasonKey
ValRamDisk      equ 35
ValFileStart    equ 36
ValTapeTail     equ 37          ;Get: borrow the reserved sort bank up to H*256, by PageIn L
TapeArchiveBit  equ 7           ;ReadTapeBank E: use the tape runner's archive alias
TapeLoanAt      equ #F000       ;exclusive end of writes into the borrowed archive
TapeArchiveCopyBytes equ #0C00
TapeIndexCopyAt equ #FA00
TapeIndexCopyBytes equ #0400
ValPanels       equ 23          ;Get: QC's mode and panels, a record at HL (Panels*), BC its length
PanelsMode      equ 0           ;QC's mode: PanelModeFiles (the file menu), PanelModeBoot (the main menu)
PanelsMedium    equ 1           ;the active panel's medium (Panel*)
PanelsLetter    equ 2           ;its letter: A-D the drives (D the RAM disk too), S the SD card, G the Gotek's stick, T the
                                ;tape; an image's the medium it is on
PanelsCursor    equ 3           ;its cursor's file, a word: its number in the panel's list from 0
PanelsFiles     equ 5           ;a word: the files in the panel
PanelsMarked    equ 7           ;a word: the files marked
PanelsOtherMedium equ 9         ;the other panel's medium and letter
PanelsOtherLetter equ 10
PanelsCan       equ 11          ;what QC can do there now (PanelCan*)
PanelsSize      equ 12
PanelModeFiles  equ 0
PanelModeBoot   equ 1
PanelModeCommand equ 2          ;run by a command (.qp from BASIC): no panels
PanelDrive      equ 0           ;a TR-DOS drive (the RAM disk D too)
PanelFolder     equ 1           ;a folder of the SD card or the Gotek's stick
PanelImage      equ 2           ;an image's files (TRD, SCL, TAP)
PanelTape       equ 3           ;the tape
PanelCanMount   equ 1<<0        ;the active panel's medium mounts a disk image (CS+A..D, Space)
PanelCanTape    equ 1<<1        ;it mounts a tape (CS+T)
PanelCanRun     equ 1<<2        ;it runs a file as is (Symbol Shift+R)
PanelCanCard    equ 1<<3        ;an SD card found (S: its panel)
PanelCanTapePanel equ 1<<4      ;the tape's panel there (T)
PanelCanWrite   equ 1<<5        ;FnCreate can write in the active panel's place
PanelOtherCanWrite equ 1<<6     ;FnCreate can write in the other panel's place
PanelSinglePlace equ 1<<7       ;FnCreate defaults to the active place
RamDiskTop      equ 0           ;physical bank of track 0, or 0
RamDiskDrive    equ 1           ;drive letter minus A, #FF until formatted
RamDiskTracks   equ 2           ;current geometry
RamDiskFormat   equ 3           ;FORMAT's minimum
RamDiskLimit    equ 4           ;largest geometry divided by 16
RamDiskPorts    equ 5           ;same order as RomRamPorts, absent ports are 0
RamDiskBanks    equ RamDiskPorts+RomRamPages-RomRamPorts
RamDiskSize     equ RamDiskBanks+64
ValPointer      equ 34          ;Get: panel's pointer position at entry
LaunchAutoText  equ 1           ;ValLaunchKey H: view only if content matches
ValView         equ 31          ;text viewing modes in L (bits 0..3)

ErrUnknown      equ 1           ;CF's code in A: this QC doesn't know the function or the value
ErrParameter    equ 2           ;a wrong parameter (a page past ValPages, for instance)
ErrNoQc         equ 3           ;QC's memory (#5B00-#7FFF) not in place: the plugin took it
ErrNoMemory     equ 10          ;not enough memory
ErrNoDevice     equ 11          ;the device or machine needed is unavailable
ErrRead         equ 20          ;the medium failed, or no reading of its files for plugins
ErrEnd          equ 21          ;past the file's end or the file already in the plugin's pages
ErrFull         equ 22          ;the medium has no room for writing
ErrCancelled    equ 23          ;the user cancelled the creation or writing
ErrWrite        equ 24          ;output failed
ErrExists       equ 25          ;the output name is already in use
ErrNotAllowed   equ 26          ;the destination does not support this operation
ErrDraft        equ 27          ;publication failed, full draft retained (HL: message)

ReasonEnd       equ 0           ;back to the panels
ReasonNotMine   equ 1           ;not this plugin's file (the window as given): QC tries the next plugin, then its own
ReasonNext      equ 2           ;the next file, as Enter in QC's viewers
ReasonPrevious  equ 3           ;the previous file
ReasonError     equ 4           ;show ValError's text
ReasonText      equ 5           ;the file is a text: QC's text viewer shows it, as its key V
ReasonAs        equ 6           ;the data in the pages a file of another kind: its extension and length in the block

ReasonKey       equ 7           ;run the plugin selected by ValLaunchKey on this file
ReasonDiskTooLarge equ 10       ;the image exceeds the RAM disk; QC may choose another drive
ReasonRamResize equ 9          ;the RAM disk geometry changed, retry the launch with its banks reserved
ReasonImageMounted equ 8       ;DiskRun reports a RAM disk ready for the requested panel
ReasonWrite     equ 20          ;(later) reserved for writing the window on exit

KeyMouse        equ #80         ;FnKey's code for a click: #80 plus its buttons
MouseRight      equ 1
MouseLeft       equ 2
MouseThird      equ 4

MachineAtmVideo equ 1           ;ValMachineCaps: ATM's video modes (ATM2, Baseconf: their port by native TR-DOS)
MachineGmxMemory equ 2          ;ValMachineCaps: GMX paging is active
MachineGmxVideo equ 4           ;ValMachineCaps: GMX's video modes (Flash bank found, video planes separate)
MachineDirectPaging equ 8       ;ValMachineCaps: QC pages directly: PageIn, BankIn, a fast FnPage
MachineTsVideo  equ 16          ;ValMachineCaps: TS-Conf's video modes
MachineSecondScreen equ 32      ;ValMachineCaps: the second screen, page 7 (FnPage7, FnScreenSecond)
MachineCapsMask equ 63          ;the functions a header's CapsAt may name (bit 6 is FnTrdosOut's open palette)
ControlMouse    equ %00000001   ;ValControls: a Kempston mouse
ControlSwapped  equ %00000010   ;its left button in bit 0 (ZX-Evolution's), else its right one (a Kempston mouse's)
ControlClick    equ %00000100   ;the keys' click on
ControlPcKeyboard equ %00001000 ;a PC keyboard read (ZX Evolution's)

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
InTape          equ 3           ;RunTape: raw TAP already attached in esxDOS; use FnRead (no prefetched window)
BlockSize       equ 16          ;its byte 15 reserved, 0

        endmodule

; pluginHeader puts the plugin's header at At: size is the memory the plugin needs from At on, its stack included;
; kind is a Kind* value; flags combine FlagCovers and FlagTurbo; caps the machine's functions it needs (Machine*), 0
; none; devices its device requirements (Device*), 0 none. The plugin's code follows it (plugin.Entry).
        macro pluginHeader size,kind,flags,caps,devices
        assert (kind & ~plugin.KindMask) == 0
        assert ((flags) & ~(plugin.FlagCovers|plugin.FlagTurbo)) == 0
        assert ((caps) & ~plugin.MachineCapsMask) == 0 && ((devices) & ~#7F) == 0 && size <= plugin.SizeMost
        db "QCP",plugin.Version,kind|flags
        dw size
        db caps,devices
        assert $ == plugin.Entry
        endm
