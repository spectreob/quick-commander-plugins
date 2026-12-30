; SPDX-License-Identifier: MIT (see LICENSE)
;
; QC plugin interface, version 2 (QC 4.30).
;
; A plugin is a file in /SYS/QC/PLUGINS on the SD card, the Z-Controller's card or the Gotek's USB stick, or in the
; kit's QPLUGINS.SCL. QC picks it by the rules' lines, USER.INI's first, then MENU.INI's: Name[#TAG][:keys]
; [|hotkeys][;text], keys an extension (pt3; a packed file's X_Y by its X_: p_) or a length in decimal (6976),
; hotkeys V, E, H and such (README.md). A plugin that answers ReasonNotMine passes the file to the next line's.
; QC loads the plugin to At and calls its code at Entry, right past the header (At+HeaderLength), with:
;
;   IX      the file's block: name (8 bytes), extension (3), length (3 bytes, #FFFFFF for 16M and more), whether
;           esxDOS can open the file by name (see BlockEsx below), and one reserved zero byte
;   #C000   the first min(length, 16384) bytes of the input file, if the rule takes a file
;   SP      At+Size-2, with End on top of the stack, so a plain RET finishes the plugin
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
; or the value (a later version of the interface adds them, QHOST48 lacks some: a plugin can do without them),
; ErrNoDevice when the machine lacks the device or the machine's function needed, ErrNoMemory when the memory or the
; pages needed are not there, ErrNotAllowed when the place takes no writing, ErrNoQc when QC's memory is taken. With
; ReasonError QC shows ValError's text, or its own for the last error's code.
;
; QC 4.30 loads version 2, which ValVersion returns. An incompatible header, including an unsupported version or
; too many required pages, is rejected before loading the body. The next eligible rule can still take the file.
; A plugin whose rule takes no file must not rely on the contents of the window, or use FnRead for its own files.
;
; The screen. QC can keep a copy of its panels while the plugin runs. A Size of at most 8960 bytes leaves space
; for it, though work on the pages can overwrite the copy. Without the copy QC goes by the
; header's FlagCovers: set (a picture, an animation), the panels are drawn again whole; clear, the plugin has left the
; panels on the screen but the info panel's bottom (lines 19..21, cells InfoCell..31), line 22 and line 23, and QC draws
; those again alone.
;
; Functions (Call). Fast ones (FnPage..FnMouse) run on the plugin's stack. Slow calls (such as FnRead and
; Get ValLongName) swap Size bytes plus the 256-byte fast resident for QC's work and back on the full host.
; They return with interrupts enabled in IM 1. Treat AF, BC, DE, HL and their shadow pairs as scratch except for
; the documented results, including on failure. Call, Get and Put preserve SP, IX and IY.
;   FnPage          the plugin's page L at #C000: 0 the file's 16K, 1..ValPages-1 additional work pages.
;                   ErrParameter when L >= ValPages. The selected page stays unchanged on that error.
;                   Where QC doesn't page directly (ValMachineCaps without MachineDirectPaging) FnPage copies the
;                   page: up to about 0.2 s with the interrupts off, their state kept after it; esxDOS's NMI
;                   browser may wipe the pages.
;   FnPage7         page 7 (the second screen) at #C000
;                   On TS-Conf, FnPage and FnPage7 preserve the native VPage as well as the ZX screen selection.
;   FnScreenMain    the main screen shown
;   FnScreenSecond  the second screen shown (kept across FnPage and FnPrint)
;   FnKey           the key pressed since the last call, no wait: A = its code and NZ, or A = 0 and Z. Break is
;                   Edit (7) after all keys have been released. A click is KeyMouse plus the buttons (Mouse*),
;                   once per click. Needs IY = #5C3A. Spoils BC, DE, HL.
;   FnPrint         B characters from HL at D (the line, 0..23), E (x in pixels) in QC's font (51 a line, cp866's
;                   Cyrillic); HL may point into the page at #C000. Keep the text within the selected line.
;                   B = 0 does nothing. With B nonzero, D >= 24 returns ErrParameter. On success HL is past the
;                   text. DE is kept, BC may change.
;   FnMouse         raw Kempston counters in HL (L X, H the inverted Y port). ErrNoDevice if QC found no mouse.
;                   BC may change.
;   FnTrdosOut      BC port, E byte, D = 0. With native TR-DOS on ATM2/BaseConf: #FF77 or #BF77 with a video mode,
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
;                   65536). The last block is written whole and bytes past EOF in it are zeroed. QHOST48 rounds BC
;                   up to a block first and clears that whole destination before reading. The rounded byte count
;                   must fit in page 0 or the declared buffer. Returned BC can exceed the request, up to EOF.
;                   On FAT, an even block HL and a whole number of 512-byte sectors let the driver read full sectors.
;                   Both destinations also work in TRD, SCL, TAP, and TZX folders and in esxDOS tape-in.
;                   An attached TAP is read at any offset without moving the LOAD position.
;                   ErrEnd: no bytes because the starting block is at or past EOF, or the input is InPages.
;                   ErrParameter: BC = 0 or the rounded request exceeds the destination. On QHOST48 the buffer
;                   can be cleared even on ErrEnd. ErrRead: the medium failed or the reader is unavailable.
;                   A drive's Abort keeps the plugin screen except the menu, key bar and activity dots.
;   FnCloseRead     close the input handle used by FnRead; needed before a plugin starts another program. A later
;                   FnRead can reopen it. A normal plugin exit closes it automatically. QHOST48 can return ErrRead
;                   if closing the source fails.
;   FnLoadAsset     load an 8.3 member or file from the plugin's source. HL points to the 11-byte space-padded
;                   name in the first chunk. QC converts it to upper case. A first byte <= #20, any byte below #20
;                   or any of ./:*?\ gives ErrParameter. D is a page below ValPages and BC is a nonzero limit.
;                   On success, HL and BC hold the exact byte count (0 for an empty file). The page on entry
;                   is restored. ErrRead means a missing file, an SCL member longer than its sectors or an I/O
;                   error. ErrParameter also means a file exceeding BC or one page. ErrUnknown means QHOST48.
;   FnSettings      HL points to 14 bytes in the first chunk: an uppercase, space-padded 8-byte name and 6 data
;                   bytes. BC = 0 reads, B = 1 and C = 1..6 save. HL returns the length on success. A failed
;                   read leaves the data unchanged. The RAM disk D is read before CMOS. ErrEnd means no record,
;                   ErrFull means no room, ErrWrite means CMOS failed to confirm a write. ErrNotAllowed means
;                   no usable store or no fourth overlay bank. ErrRead means the service code failed its check.
;                   ErrUnknown means QHOST48.
;   FnFindLink      HL and BC give the address and byte count of a link in the first chunk. E = 0 for cp866,
;                   nonzero for UTF-8. QC strips the query and fragment, decodes %XX and looks up a local file in the
;                   active panel's folder, folding Latin and Cyrillic case. The decoded name may be 255 bytes.
;                   An invalid or missing name returns ErrNotFound. An I/O error returns ErrRead. The cursor
;                   and the plugin's input stay in place. After success, ReasonOpenLink moves the cursor and
;                   opens the file through the panel's Enter action. A new search replaces the previous result.
;                   ErrNotAllowed means the fourth overlay bank is unavailable. QHOST48 returns ErrUnknown.
;                   An invalid buffer range returns ErrParameter. Use ReasonOpenLink only after success.
;   FnSector        HL is the first 256-byte sector (0..4095), BC the byte count (256..65280, a multiple of 256).
;                   The data lie in work page D at #C000 and, past 16K, in the consecutive pages after it.
;                   E combines SectorWrite and SectorOther (zero reads the active drive); other bits must be zero.
;                   A write touching track 0 must write exactly its 16 sectors. Write it after the other tracks.
;                   Calls use the drive's normal Retry, Abort and Ignore. On a read, clear the buffer before calling
;                   if sectors with no transferred bytes should contain zeros. A failed transfer can leave bytes.
;                   CF marks ErrRead, ErrWrite, ErrCancelled, ErrParameter or ErrNotAllowed. No partial count.
;                   A drive panel A..D and the fourth overlay bank are required. Writes refresh the catalogue on
;                   exit. QHOST48 returns ErrNotAllowed.
;   FnFile          H is FileOpen, FileClose, FileRead, FileWrite, FileSeek, FileCopy, FileUnlink, FileRename or
;                   FileChDir. There are two handles (0 and 1), separate from FnRead. A draft and these handles
;                   cannot be open at the same time.
;                   For a name, L is FileHere, FileOther or FileGotek. IX points to the zero-terminated name or
;                   path, DE to the new name for FileRename. Use absolute paths to address a panel's volume.
;                   FileOpen takes mode B (FileReadOnly or FileNew) and returns a handle in L. Pass that handle
;                   in L to FileClose, FileRead, FileWrite and FileSeek. FileRead and FileWrite take a nonzero
;                   byte count in BC and IX at the buffer. FileRead returns the actual count in BC (0 at EOF).
;                   FileSeek takes an absolute byte offset in BC:DE and clamps it to EOF on native FAT.
;                   FileCopy takes the source handle in L, destination in E and BC bytes (a multiple of 256)
;                   up to the total work-page capacity. It uses work pages from 0. On error the file positions
;                   can advance. FileWrite with IX = 0 extends the Gotek file in whole 512-byte blocks while
;                   leaving the existing data of those blocks in place. Use it for free space inside an image.
;                   For the normal form, each name, including NUL, and each data buffer fits in the plugin's
;                   first chunk or its selected work page. Keep them clear of active code and stack. Close an
;                   output handle and check its result before exiting. The host gives the panel its folder back
;                   and closes remaining handles on exit. CF marks ErrNotFound (no such
;                   file or folder), ErrExists (the name is taken), ErrFull (no room on the volume or no handle
;                   left), ErrNotAllowed (a read-only file to write, rename or erase), ErrCancelled, ErrParameter or
;                   ErrRead (any other failure of the volume). Empty file names generally give ErrNotFound.
;                   ErrParameter also covers an unknown mode, a closed/foreign handle or an invalid place.
;                   Requires a native FAT volume (e.g. Z-Controller or Gotek). FileHere and FileOther cannot
;                   open a drive, tape or the primary esxDOS card. QHOST48 and hosts without this service
;                   return ErrUnknown. Do not rely on FnFile to refresh the catalogue after changing file names.
;   FnGotekSelect   HL and BC give the name, including extension and excluding the terminator, in the first chunk.
;                   L returns GotekSelected, GotekRefused (a different name) or GotekNoReply. E = 1 records a
;                   pending return before the command. Requires a Gotek already found by QC. The kit's own.
;   FnPrompt        HL and BC give text of 1..50 characters in the first chunk. E selects PromptLine (display),
;                   PromptYesNo (add the question and return the key in L), or PromptFlash (dismiss with a key).
;                   With PromptYesNo use at most 44 characters: the question mark and "Yes No" share the line.
;                   After any of them the source's card checks its identity before the next read.
;                   ErrParameter for an invalid mode, width or buffer. QHOST48 returns ErrUnknown.
;   FnReadRam       HL is the source byte offset (0..65535), BC the number of sectors and DE the first destination
;                   sector (at least 16). Reads straight into QC's allocated RAM disk. The catalogue is the plugin's
;                   to publish. ErrParameter for a destination past the disk, ErrCancelled for Break, or ErrRead.
;                   D = ReadTapeBank instead reads a whole-block range to the bank lent by ValTapeTail.
;                   E = destination block, BC = count of 256-byte blocks, HL = first source block. E + BC is at most 47,
;                   ignoring TapeArchiveBit in E, which selects the archive alias. Requires a native FAT file.
;                   An unavailable destination returns ErrParameter.
;   FnCreate        HL points at a 14-byte record: CreateHere/CreateReplace/CreateSized bits, name (8), extension (3),
;                   start address (word). The name is nonempty, and both fields are space padded. Use an 8.3
;                   name without a path on FAT. Bits 3..7 of the flags are zero. Without CreateHere QC writes
;                   into the other panel, or the active one when only one place is shown. ErrNotAllowed if the
;                   destination does not support creating files. ErrExists if the name is taken without CreateReplace.
;                   With CreateSized, BC supplies the final byte length. TR-DOS can reuse a single entry's sectors
;                   with CreateReplace if the length fits. A folder's writer takes CreateSized as the source file's
;                   own save and returns ErrParameter if its panel name is only short for a long one. A space
;                   inside a folder's name is ErrParameter too. FnClose rejects a TR-DOS result longer than BC
;                   declared. The catalogue is published on successful FnClose.
;                   When reusing sectors, FnWrite changes the original data. Cancelling leaves those writes on disk.
;                   CreateHere with CreateSized puts QC's cursor on the published TR-DOS file. On the full
;                   host, Size must be below #3E00 for the writer frame (ErrNoMemory otherwise).
;                   QHOST48 writes in the active esxDOS folder, when PanelCanWrite is set.
;   FnInput         HL: C prompt bytes followed by a B-byte space-padded field. E is a skipped inner column (#FF none).
;                   The combined width must be at most 50, B nonzero. A skipped column is indexed from 0 and
;                   cannot be the last one. QHOST48 also rejects column 0. QC returns ErrParameter for an invalid
;                   argument. Edit and Break return ErrCancelled. After success the edited field is in place.
;                   After return the plugin handles the answer key's release and any pending repeat.
;   FnWrite         BC nonzero bytes from working page D at #C000. D >= #80 means D*256 in the plugin's first
;                   chunk, or anywhere within Size on QHOST48.
;                   E = 0 appends. A folder draft can take up to 65535 bytes from consecutive work pages from D,
;                   a TR-DOS one a page's: ErrParameter for more, the draft as it was.
;                   E = 1 replaces one complete written sector (BC = 256, HL its number from 0). A sector not
;                   yet fully written gives ErrParameter and leaves the draft open.
;                   E = WriteOffset appends to a folder draft from offset HL (0..16383) in work page D, then the
;                   following work pages.
;                   E = WriteExtend extends a folder draft by BC blocks of 512 bytes (1..65535) from an end aligned
;                   to 512 bytes. QC may clear work page 0. The Gotek allocates blocks without changing their
;                   contents, the other volumes get zeros. On ErrCancelled, close to discard. After extending,
;                   extend again or close the draft. A TR-DOS draft returns ErrNotAllowed for WriteExtend.
;                   QHOST48 takes E = 0 alone, a page at a time: ErrParameter for the rest, the draft as it was.
;   FnClose         E = 0 publishes the draft and E = 1 discards it. Leaving the plugin discards an open draft.
;                   E = 2 publishes a BASIC program of 65280 bytes at most in a TR-DOS entry with START in HL (the
;                   program and its variables) and LENGTH in IX (the program). Elsewhere it is ErrParameter with
;                   the draft still open: call again with E = 0.
;                   On 48K under esxDOS, a failed publication can return ErrDraft with HL pointing to a message
;                   naming the retained draft (bit 7 marks the last character). Query PanelCanWrite on a one-page host.
;                   The writer calls are slow.
; Fast paging and screen selection keep BC, DE and HL. On the full host, fast Get values (ValVersion, ValPages,
; ValScreens, ValControls, ValMachine, ValMachineCaps, ValEntry, ValMusic, ValView, ValLook, ValLaunchKey and
; ValPointer) keep BC and DE. On error read CF and A before using any other result, except for FnClose's ErrDraft.
; FnPrint may clobber BC' and DE'. Other ordinary fast calls keep the shadow set. Slow calls may clobber all four pairs.
; Use only the documented selectors. An unsupported service can take the slow path and return ErrUnknown.
;
; Values (Get, Put): the wrong entry for a value answers ErrUnknown.
;   ValTurbo        Put only. HL=0 selects startup speed, HL=1 maximum speed, HL=2 3.5 MHz.
;                   With no driver the request succeeds without port access.
;                   QC restores the startup speed on exit and suspends the 3.5 MHz request during slow calls.
;                   Maximum speed stays active on a card or esxDOS tape and is suspended on a drive or Gotek.
;   ValVersion      the interface version QC gives (2 in QC 4.30)
;   ValError        the plugin's error text, its address in the plugin's memory (At on; ended by 0 or by a
;                   character with bit 7 set, 50 characters at most): put it before leaving with ReasonError.
;                   HL = 0 clears it. QHOST48 checks the address against Size and can return ErrParameter.
;   ValMusic        QC's settings for playing music (Music*): a music plugin starts with them and puts back what the
;                   user changes (QC keeps them)
;   ValPages        the plugin's pages for FnPage, at least 1. Page 0 counts. A stock 128K with the floppy overlay
;                   set has two; with the full overlay set in RAM it has one. Loading overlays from a compatible
;                   system QC.OVR on a card gives three. QHOST48 always has one.
;   ValLongName     Get alone (slow): the file's long name (FAT's; QC's own FAT's alone; the tape's own when the
;                   plugin's file is a card's or a stick's tape itself: Enter on a program inside it) copied to the
;                   plugin's 256 bytes at HL (in its memory), its characters in QC's font's codes, a 0 after them.
;                   Out: HL the characters (0: none, the 8.3 name the block's)
;   ValFolder       Get alone (slow): the path of the card's or the stick's folder the file lies in, copied to the
;                   plugin's 256 bytes at HL (in its memory), a 0 after it. "/" first and last ("/" the root), 127
;                   characters at most, 8.3 names in capitals; on a card QC works with by esxDOS's calls alone the
;                   names esxDOS gives, long ones too. A tape's own file (as for ValLongName): the tape's folder.
;                   Out: HL the characters. ErrParameter, the buffer as it was: a drive's file or one inside an image
;                   or a tape (no folder), a buffer out of the plugin's memory. The card or the stick: ValPanels'
;                   PanelsLetter, S or G. QHOST48 answers ErrUnknown.
;   ValRamDisk      Get (slow): fill the RamDiskSize bytes at HL. Put 0 before a native run to save QC's place
;                   and release the plugin's turbo request.
;   ValControls     Get (fast): controls and settings in L (Control*); a Kempston
;                   mouse (its ports #FADF the buttons, 0 pressed, #FBDF X, #FFDF Y), its buttons swapped (the left
;                   one in bit 0, as on the ZX-Evolution; else the right one, as on a Kempston mouse), the keys' click
;                   on; H 0. Put (slow) updates ControlClick from L. QHOST48 supports Get only.
;                   Mask #FADF with #07 to read the buttons. Bits 4–7 may change as the wheel turns.
;   ValMachine      Get (fast): L machine (0 Spectrum, 1 Pentagon, 2 ZX-Evolution, 3 ATM, 4 Scorpion,
;                   5 Profi, 6 +2A/+3). H clock: bit 0 enabled, bit 1 Gluk (clear for SMUC).
;                   In Gluk mode the unlocked #EFF7 value is H AND #FC, its locked value XOR #80.
;   ValMachineCaps  Get (fast): L the machine's functions (Machine*): bits 0..5 ATM's video modes, GMX's memory,
;                   GMX's video modes, direct paging (PageIn, BankIn and a fast FnPage), TS-Conf's video modes,
;                   the second screen (FnPage7, FnScreenSecond); the header's CapsAt names those a plugin needs.
;                   Bits 0, 2 and 4 are given only with the machine's driver in (/SYS/QC/DRIVERS): the slow calls
;                   leave the graphics on, and QC shows the Spectrum's screen for a question on a disk error alone;
;                   the graphics are off after such a call. With bit 0 QC keeps nothing in pages 3 and 7 either,
;                   ATM's modes' own pages, on a machine of more than 256K (PagesAtm in the header's PagesAt).
;                   With bit 2, H & #F0 is the saved ZX-mode #7EFD byte. H & HostVideoOff is set with the driver
;                   in, H & HostScreensFree with bit 0 too.
;   ValScreens      Get (fast): the #7FFD values as this QC pages (its ROM, the higher pages' bits): L page 7 at
;                   #C000 and the main screen shown, H page 5 at #C000 and the second screen shown. HL 0 where
;                   #7FFD alone doesn't page (Scorpion, Profi, ATM, ZX-Evolution). These two are the only values a
;                   plugin may write to #7FFD (exact multicolour: the screens swapped within a frame); FnPage or
;                   FnPage7 and FnScreenMain or FnScreenSecond put QC's paging back before any other call or Exit.
;   ValView         Get and Put (fast in QC): L bits 0..1 line wrapping, 2..3 colour-code mode.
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
;                   paging ports itself needs MachineDirectPaging in CapsAt): QC's page switch, the same as FnPage's,
;                   callable while QC is in memory (interrupts as for FnPage) and after it is never called again
;                   (interrupts off; its bytes #5B00-#5B7F and #5BBE-#5BFF in place, #5B80-#5BBD then the plugin's);
;                   the BASIC 48 ROM in and at least 10 stack bytes outside #C000..#FFFF:
;                   PageIn takes the logical work page in A (as in FnPage) and spoils AF, BC, HL.
;                   BankIn takes A = 0..7 for the standard 128K page and spoils AF, BC, DE, HL.
;                   It sets the extended paging ports to their base values. While QC is in
;                   memory PageIn's page stays till a slow call (it puts back the page of the last FnPage or
;                   FnPage7); BankIn's only till the next call of QC (FnPrint too puts back the page of the last
;                   FnPage or PageIn). The second screen: FnPage7.
;   ValEntry        Get (fast): the tape's data block to start from (0 the first, TZX blocks with no data not
;                   counted): Symbol Shift+R after Enter on a program of an open tape; 0 otherwise. Read once.
;   ValFileStart   Get (slow): HL file P1 on a drive or in a TRD open on FAT, or #8000 otherwise.
;   ValPointer     Get (fast): L = X, H = Y in pixels at plugin entry. ErrNoDevice without a mouse.
;   ValPanels       Get (slow): QC's panels, a record of PanelsSize bytes to the plugin's buffer at HL (in its
;                   memory), BC its length (later versions add fields past them): Panels* below. Its mode
;                   PanelModeCommand: the plugin run by a command (the dot command .qp from BASIC), no panels:
;                   ReasonNext and ReasonPrevious end as ReasonEnd.
;   ValLaunchKey    Get (fast): L the key code, 0 for Enter. Kept through ReasonAs, reset on file advance.
;                   H: LaunchAutoText (a file reached by Enter from a text V showed: L "v", view only a text), else 0.
;                   Put (slow): L the key for ReasonKey, H = 0. QHOST48 supports Get only.
;   ValTag          Get (slow): is the driver's tag there? HL the tag's first two uppercase
;                   characters (ld hl,"N"|"G"<<8), E the third. Pad short tags with spaces. L 1 yes, 0 no.
;                   GS matches NGS too. The built-in INI tags are separate.
;                   H TagRescan: the installer is available for a rescan.
;                   TagStorage: the external storage slot is occupied. TagFixedStorage: its driver is ordinary.
;                   The published tag and the slot's owner are independent. C is TagPanelExternal if the active
;                   panel's files are on this slot. ErrUnknown on QHOST48.
;
; ReasonRescanDrivers requires TagRescan. It refreshes tags and releases tagged storage. OR RescanStorage into A
; to permit a tagged resident to replace an ordinary one. Request this only after a user action explicitly selects
; the new device and a read confirms it is ready. With the slot free after the tagged scan, it also tries the |S
; rules for ordinary storage. Use ValTag alone to query the devices.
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
; marked files in reverse marking order. ReasonNotMine tries the next matching rule.
; Plugins cannot rely on QC's memory or an open handle surviving Exit: the host may reload QC on its return.
;
; A host runs a plugin only where ValMachineCaps has all the functions its header's CapsAt names, the devices of
; DevicesAt are there and ValPages is PagesAt at least. Otherwise it goes on to the next eligible rule.
; QHOST48 (QC on a 48K, from the panels or by the dot command) gives no function of ValMachineCaps and one page: there
; Get ValScreens returns 0, FnPage7 and FnScreenSecond return ErrNoDevice, PageIn and BankIn are absent.
;
; The kit's own (RunTape, RunDisk, GtkMount): FnReadRam with ReadTapeBank, FnGotekSelect, ValRamDisk, ValGate,
; ValRomRam, ValTapeTail, ValEntry, ValMount, BlockEsx's InTape, ReasonImageMounted, ReasonRamResize and
; ReasonDiskTooLarge serve QC's own plugins: a later QC may change them or drop them (ErrUnknown then); their numbers
; go to nothing else.

        module plugin

; The header, HeaderLength bytes at At, then the plugin's code (Entry: At+HeaderLength). The plugin's name and its
; description in QC's plugins' menu are its MENU.INI line's.
At              equ #8000       ;the plugin's image and its memory, Size bytes, SizeMost at most
SizeMost        equ #3F00
Signature       equ 0           ;"QCP"
VersionAt       equ 3           ;the interface version (2)
FlagsAt         equ 4           ;bit 0 packed, bits 1..3 kind, bits 4, 5 covers, turbo; bits 6, 7 zero
SizeAt          equ 5           ;code, data and stack, in bytes (a word, SizeMost at most)
CapsAt          equ 7           ;the machine's functions it needs (ValMachineCaps' Machine* bits); 0 none
DevicesAt       equ 8           ;device and operating requirements (Device*); 0 none
PagesAt         equ 9           ;the fewest pages (ValPages) it works with; 0 any
PagesAtm        equ 16          ;PagesAt for a picture in ATM's pages 3 and 7: more than 256K, they are free there
ReservedAt      equ 10          ;2 bytes of a later version, 0
HeaderLength    equ 12
Entry           equ At+HeaderLength ;the plugin's code
Version         equ 2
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
PageIn          equ #5BBE       ;A the logical work page at #C000 (as in FnPage)
BankIn          equ #5BCF       ;A = 0..7 the standard 128K page at #C000, the extended ports at their base
PageNow         equ #5BFE       ;the plugin's page as FnPage, FnPage7 or PageIn had it in last: PageIn's after BankIn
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
WriteExtend     equ 2           ;extend an aligned folder draft by BC blocks of 512 bytes
WriteOffset     equ 3           ;append from offset HL in work page D
FnClose         equ 23          ;close the output file
FnCloseRead     equ 24          ;close the input file
FnReadRam       equ 25          ;read the source payload into an allocated RAM disk or loaned bank (slow)
ReadTapeBank    equ #80
FnInput         equ 26          ;edit a prompted field in line 23 (slow)
FnLoadAsset     equ 27          ;load a file from the plugin source into page D
FnSettings      equ 28          ;read or save a named plugin settings record
FnFindLink      equ 29          ;find a file in the active panel's folder (slow)
FnSector        equ 30          ;transfer sectors between a drive and a work page (slow)
SectorWrite     equ 1
SectorOther     equ 2
FnFile          equ 31          ;file operation on a panel volume or the Gotek stick (slow)
FnGotekSelect   equ 32          ;select an image by name and check the firmware's answer (slow)
FnPrompt        equ 33          ;line 23 text and the host's Yes/No question (slow)

FileRead        equ 0
FileWrite       equ 1
FileSeek        equ 2
FileClose       equ 4
FileCopy        equ 5
FileOpen        equ 8
FileUnlink      equ 10
FileRename      equ 11
FileChDir       equ 14
FileHere        equ 0
FileOther       equ 1
FileGotek       equ 2
FileReadOnly    equ 1
FileNew         equ 6
GotekSelected   equ 0
GotekRefused    equ 1
GotekNoReply    equ 2
PromptLine      equ 0
PromptYesNo     equ 1
PromptFlash     equ 2

CreateHere      equ 1
CreateReplace   equ 2
CreateSized     equ 4

ValVersion      equ 0           ;Get: the interface version QC gives
ValError        equ 1           ;Put: the plugin's error text, its address (0 none)
ValPages        equ 2           ;Get: the plugin's pages for FnPage, 1 at least
ValScreens      equ 9           ;Get: #7FFD's values: L page 7 and the main screen, H page 5 and the second
ValControls     equ 10          ;Get: the controls QC found and its settings for them (Control*)
ValMachine      equ 11          ;Get: L machine, H clock flags and Gluk unlock value
ValTurbo        equ 12          ;Put: HL selects the speed; successful also without a driver
TurboStartup    equ 0
TurboExact      equ 2
ValMachineCaps  equ 13          ;Get: supported machine functions in L
ValGate         equ 16          ;Get: the tape's pages and the gate's code, 16 bytes at HL
ValLongName     equ 20          ;Get: the file's long name (FAT) to the plugin's 256 bytes at HL; HL its characters
ValFolder       equ 24          ;Get: the file's folder's path to the plugin's 256 bytes at HL; HL its characters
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
ValMount        equ 40          ;Get: source record; Put: mounted disk's action and boot entry

MountAction     equ 0
MountFlags      equ 1
MountCase       equ 2
MountName       equ 3           ;13 bytes, short name with dot and terminator
MountPath       equ 16          ;128 bytes, absolute directory with trailing slash
MountSize       equ 144
MountLongName   equ MountSize    ;optional zero-terminated name, 256 bytes
MountLongSize   equ MountSize+256
MountOnStick    equ 1
MountScl        equ 2
MountShowOther  equ 0
MountBoot       equ 1
MountRunBasic   equ 2
MountRunCode    equ 3
MountReturn     equ 4
MountShowDrive  equ 5
MountEntry      equ 1           ;16-byte TR-DOS entry after the result action
MountResultSize equ 17
ValRamDisk      equ 35
ValFileStart    equ 36
ValTapeTail     equ 39          ;Get: borrow the reserved sort bank up to H*256, by PageIn L
ValTag          equ 41          ;Get: L 1 if the driver's tag HL, E is there, H the drivers' state (Tag*)
TagRescan       equ 1           ;ReasonRescanDrivers looks for the drivers again now
TagStorage      equ 2           ;a driver of a storage device is installed
TagFixedStorage equ 4           ;an ordinary driver owns the external storage slot
TagPanelExternal equ 3          ;ValTag C: the active panel uses that slot
TapeArchiveBit  equ 7           ;ReadTapeBank E: use the tape runner's archive alias
TapeLoanAt      equ #EF00       ;exclusive end of writes into the borrowed archive
TapeArchiveCopyBytes equ #0D80 ;sorter archive and ProfROM calls
TapeIndexCopyAt equ #FA00
TapeIndexCopyBytes equ #0380  ;the index reader and its count cache
InfoCell        equ 26          ;the info panel's first cell, right past the scroll box
InfoCells       equ 32-InfoCell ;its cells
ValPanels       equ 23          ;Get: QC's mode and panels, a record at HL (Panels*), BC its length
PanelsMode      equ 0           ;QC's mode (PanelMode...)
PanelsMedium    equ 1           ;the active panel's medium (Panel*)
PanelsLetter    equ 2           ;A–D drives (D can be RAM), S card or external storage, G Gotek, T tape.
                                ;An open image keeps its storage letter.
PanelsCursor    equ 3           ;its cursor's file, a word: its number in the panel's list from 0
PanelsFiles     equ 5           ;a word: the files in the panel
PanelsMarked    equ 7           ;a word: the files marked
PanelsOtherMedium equ 9         ;the other panel's medium and letter
PanelsOtherLetter equ 10
PanelsCan       equ 11          ;what QC can do there now (PanelCan*)
PanelsSize      equ 12
PanelModeFiles  equ 0           ;the file menu
PanelModeDrives equ 1           ;the drive list is open in the active panel
PanelModeCommand equ 2          ;run by a command (.qp from BASIC): no panels
PanelDrive      equ 0           ;a TR-DOS drive (the RAM disk D too)
PanelFolder     equ 1           ;a FAT folder
PanelImage      equ 2           ;an image's files (TRD, SCL, TAP or TZX)
PanelTape       equ 3           ;the tape
PanelCanMount   equ 1<<0        ;the active panel can mount a disk image (Caps Shift+A..D)
PanelCanTape    equ 1<<1        ;it mounts a tape (CS+T)
PanelCanRun     equ 1<<2        ;it runs a file as is (Symbol Shift+R)
PanelCanCard    equ 1<<3        ;a volume was found for the S key (including external storage)
PanelCanTapePanel equ 1<<4      ;the esxDOS tape panel is available (T)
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
ErrNotFound     equ 28          ;no such file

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
ReasonNotText   equ 11          ;with LaunchAutoText: not a text, QC tries no other plugin
ReasonOpenLink  equ 12          ;open the file selected by a successful FnFindLink
ReasonRescanDrivers equ 13      ;close the plugin and look for tagged drivers again (with ValTag's TagRescan)
RescanStorage   equ #80         ;opt in to replacement of the external storage with ReasonRescanDrivers
ReasonRun       equ 14          ;run the plugin named in the block (BlockName, Run*)
ReasonWrite     equ 20          ;(later) reserved for writing the window on exit

KeyMouse        equ #80         ;FnKey's code for a click: #80 plus its buttons
MouseRight      equ 1
MouseLeft       equ 2
MouseThird      equ 4

MachineAtmVideo equ 1           ;ValMachineCaps: ATM's video modes (ATM2, BaseConf: their port by native TR-DOS)
MachineGmxMemory equ 2          ;ValMachineCaps: GMX paging is active
MachineGmxVideo equ 4           ;ValMachineCaps: GMX's video modes (Flash bank found, video planes separate)
MachineDirectPaging equ 8       ;ValMachineCaps: QC pages directly: PageIn, BankIn, a fast FnPage
MachineTsVideo  equ 16          ;ValMachineCaps: TS-Conf's video modes
MachineSecondScreen equ 32      ;ValMachineCaps: the second screen, page 7 (FnPage7, FnScreenSecond)
HostVideoOff    equ 4           ;ValMachineCaps' H: the machine's driver is in; the slow calls leave the graphics on,
                                ;and QC itself takes them off for a question on a disk error
HostScreensFree equ 8           ;ValMachineCaps' H, with MachineAtmVideo: as HostVideoOff, and above 256K pages 3 and 7
                                ;aren't in QC's use nor FnPage's: a plugin has them for its screen (BankIn, FnPage7)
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
BlockExtension  equ 8           ;TR-DOS type and two extension letters if present, otherwise padded with spaces
BlockLength     equ 11          ;3 bytes. A BASIC program on a disk or in its image with code past it in the same file:
                                ;the program and its variables for a viewer, a player and a runner, the file whole for
                                ;an editor, a converter and a detector
BlockEsx        equ 14          ;1: the file is on esxDOS's card and esxDOS's current folder is the file's, so a plugin
                                ;may open it by name through esxDOS (RST 8, IX at the name, port #E3 left alone).
                                ;0: use host file I/O. InPages: the file is in the plugin's pages
                                ;(ReasonAs's data: its 16K k in page k), no FnRead
InPages         equ 2
InTape          equ 3           ;RunTape: raw TAP already attached in esxDOS; use FnRead (no prefetched window)
BlockSize       equ 16          ;its byte 15 reserved, 0
; ReasonRun: what the plugin writes to its block past the name (8 characters, spaces past its end).
RunKey          equ 8           ;the key it is told as pressed (ValLaunchKey), 0 Enter
RunNoFile       equ 9           ;1: it needs no file, none is read for it
RunRow          equ 10          ;1..255: ListRefused if it refuses the file

; The list QC gives the menu's plugin in place of a file, at #C000 (page 0): ListRows bytes, then a row for each rule
; of the INI files that matches the cursor's file on this machine, in their order (with a folder or no file under the
; cursor the plugins that need no file alone, their keys those that work there); ListEnd ends them.
; A row: the codes of the rule's keys that match (RunKey's: Caps Shift's an upper case letter, Symbol Shift's the
; ROM's code, "J" the runner of disk images), then ListText and the rule's text if it has one, a 0, the name
; (8 characters) and the match: ListEnter, ListKey, ListNoInput.
ListRefused     equ 0           ;0, or RunRow of the plugin that refused the file
ListLong        equ 1           ;the panel's place: ListFolder, ListDrive, else an image's files or a tape
ListFolder      equ 0           ;a card's or a stick's folder: its file may have a long name (ValLongName)
ListDrive       equ #FF         ;a TR-DOS drive
ListRows        equ 2
ListText        equ 1
ListEnd         equ #FF
ListEnter       equ 1           ;the rule takes the file's type or length: Enter
ListKey         equ 2           ;one of its keys takes the file
ListNoInput     equ 4           ;the plugin can do without a file (U with no files on its line): an application

        endmodule

; pluginHeader puts the plugin's header at At: size is the memory the plugin needs from At on, its stack included;
; kind is a Kind* value; flags combine FlagCovers and FlagTurbo; caps the machine's functions it needs (Machine*), 0
; none; devices its device requirements (Device*), 0 none; pages the fewest pages it works with, 0 any: name them
; where another plugin can take the file. The plugin's code follows it (plugin.Entry).
        macro pluginHeader size,kind,flags,caps,devices,pages
        assert (kind & ~plugin.KindMask) == 0
        assert ((flags) & ~(plugin.FlagCovers|plugin.FlagTurbo)) == 0
        assert ((caps) & ~plugin.MachineCapsMask) == 0 && ((devices) & ~#7F) == 0 && size <= plugin.SizeMost
        db "QCP",plugin.Version,kind|flags
        dw size
        db caps,devices,pages,0,0
        assert $ == plugin.Entry
        endm
