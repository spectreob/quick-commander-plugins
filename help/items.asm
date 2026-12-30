; The help's pages and items (for help.asm): a page its title (titleLength characters), its items' count, their
; places; an item the abilities it needs (PanelCan*: grey without them), its key, its name and what it does, each
; ended by a 0, in the guides' words.

fileHelp
        db "  Help: drive  "
        db 28
        dw item_copy,item_movedisk,item_delete,item_edit,item_rename,item_renmask
        dw item_unpack,item_pack,item_view,item_run,item_run48,item_mark,item_full
        dw item_pages,item_other,item_more,item_output,item_card,item_gotek
        dw item_tape,item_drives,item_diskname,item_exit,item_menu,item_input,item_homeend,item_find,item_convdisk
cardHelp
        db " Help: folders "
        db 32
        dw item_open,item_runnow,item_mountat,item_mounttape,item_eject
        dw item_up,item_exit,item_view,item_pages,item_other,item_fullpanel,item_mark
        dw item_copy,item_delete,item_edit,item_rename,item_move,item_unpack
        dw item_pack,item_newfolder,item_newimage,item_find,item_convdisk,item_trdname,item_drive
        dw item_output,item_homeend,item_cardboth,item_gotek,item_tape,item_more
        dw item_menu
tapeFileHelp
        db "  Help: tape   "
        db 20
        dw item_tapeenter,item_tapeview,item_copy,item_delete,item_edit,item_tapeeject
        dw item_mark,item_pages,item_other,item_exit,item_more,item_input
        dw item_output,item_tapefolder,item_gotek,item_tape,item_drives,item_homeend,item_menu
        dw item_find
drivesHelp
        db " Help: drives  "
        db 10
        dw listStep,listEnds,listEnter,item_input,listMedia,listName
        dw listTab,listBack,listExit,listHelp
pcHelp
        db "Help: PC keys  "
        db 15
        dw item_f1,item_f2,item_f3,item_f4,item_f5,item_f6
        dw item_f7,item_f8,item_esc,item_tab,item_ins
        dw item_plus,item_star,item_reread,item_drivesaltf


fileHelp48
        db "  Help: drive  "
        db 16
        dw item_run,item_pages,item_input,item_card1,item_tape1,item_drives,item_diskname
        dw item_exit,item_homeend,item_rename,item_delete,item_mark,item_full,item_find,item_copy48,item_view48
cardHelp48
        db " Help: folders "
        db 16
        dw item_open48,item_runnow48,item_mountat48,item_mounttape48,item_eject,item_up
        dw item_exit,item_view48,item_pages,item_drive,item_homeend,item_card1,item_tape1
        dw item_mark,item_copy48,item_move48
tapeFileHelp48
        db "  Help: tape   "
        db 10
        dw item_tapeenter48,item_pages,item_input,item_tapefolder1,item_tape1,item_homeend
        dw item_exit,item_mark,item_delete48,item_view48

listStep
        db 0,"7, 6",0,"One row",0
        db "Up or down moves the cursor one row.",0
listEnds
        db 0,"5, 8",0,"First, last",0
        db "Left goes to the first drive. Right goes to the last drive.",0
listEnter
        db 0,"Enter, 0",0,"Open drive",0
        db "Click to select, again to open. Enter opens. "
        db "Right opens any row.",0
listMedia
        db 0,"G, S, T",0,"Open media",0
        db "G opens the Gotek. S opens the card or hard disk. T opens the tape.",0
listName
        db 0,"N",0,"Volume name",0
        db "Change the volume name of the card, stick or hard disk under the cursor. An empty name removes it.",0
listTab
        db 0,"Extend",0,"Switch panel",0
        db "Switch to the other panel. The list stays in its own panel. On a PC keyboard use Tab.",0
listBack
        db 0,"Edit",0,"Back to files",0
        db "Return to the files of the drive that was already open in the panel.",0
listExit
        db 0,"X",0,"Exit to TR-DOS",0
        db "Leave QC for TR-DOS. Under esxDOS, leave for its TR-DOS.",0
listHelp
        db 0,"H",0,"Help",0
        db "Open Help for the list of drives.",0

item_open48
        db 0,"Enter",0,"Open or run",0
        db "Open a folder or image, or run a program.",0
item_view48
        db 0,"V",0,"View",0
        db "V chooses a viewer. CS+V shows text, SS+V sprites.",0

item_copy48
        db helpTarget,"C, Y",0,"Copy",0
        db "Copy marked files or folders, or the item under the cursor. SS+1..4, S or G choose the target. "
        db "Extend swaps the source and the target.",0
item_move48
        db helpTarget,"M",0,"Move",0
        db "Move marked files or folders, or the item under the cursor, to Copy's target on the same card or stick.",0

item_copy
        db 0,"C, Y",0,"Copy",0
        db "Copy the marked files, or the file under the cursor, to the output drive (SS+1..4); to "
        db "the same drive QC asks to change the disk.",0
item_movedisk
        db 0,"M",0,"Move disk",0
        db "Compact the disk: its files moved over the deleted ones; with marked files, from the "
        db "first marked one on.",0
item_delete
        db 0,"D",0,"Delete",0
        db "Delete the marked files, or the file under the cursor if none is marked. QC asks first.",0
item_delete48                   ;in a TAP: esxDOS alone
        db plugin.PanelCanTape,"D",0,"Delete",0
        db "Delete the marked files, or the one under the cursor. QC asks first.",0
item_edit
        db 0,"E",0,"Edit file",0
        db "Edit text up to 16383 bytes with the kit's editor. Save in place or as a new file.",0
item_rename
        db 0,"R",0,"Rename",0
        db "Rename the file under the cursor; Graph: its type. Up and down save it and go to the file "
        db "before or after it.",0
item_renmask
        db 0,"CS+R",0,"Rename by mask",0
        db "Rename the marked files by a mask: the characters typed replace theirs, the chequered "
        db "places keep them.",0
item_unpack
        db 0,"CS+U",0,"Unpack",0
        db "Unpack a file packed with Hrust or ZX0 into a new file; its name is asked.",0
item_pack
        db 0,"CS+P",0,"Pack",0
        db "Pack the file under the cursor with ZX0 into a new file; its name is asked.",0
item_view
        db 0,"V",0,"View",0
        db "Enter or V opens RCS. CS+V shows text, SS+V sprites. "
        db "In QReader, Tab selects a link. Enter and 0 follow it or open the next file. Click follows a link.",0
item_run
        db 0,"Enter, 0",0,"Run",0
        db "Run the file under the cursor: a program asked first, a code file loaded and started; its "
        db "plugins try it first.",0
item_mark
        db 0,"9, Space",0,"Mark",0
        db "Mark or unmark the file or folder under the cursor and go on; Graph too. + inverts all the marks, - clears "
        db "them; CS+L and CS+X mark and unmark by a mask.",0
item_full
        db 0,"F",0,"Full catalog",0
        db "Show all the catalogue's 128 entries, the deleted files too, or the usual list again.",0
item_pages
        db 0,"CS+3, 4",0,"Pages",0
        db "The page of files before or after this one.",0
item_other
        db 0,"CS+SS",0,"Other panel",0
        db "Make the other panel the active one.",0
item_more
        db 0,"CS, SS",0,"More keys",0
        db "Held, line 23 shows the keys of Caps shift or Symbol shift: marks by a mask, all and "
        db "none, and more.",0
item_output
        db 0,"SS+1..4",0,"Output drive",0
        db "Choose the drive files are copied to: the other panel's.",0
item_card
        db plugin.PanelCanCard,"S, SS+S",0,"Card, disk",0
        db "The SD card or hard disk here, the next one if pressed again; SS+S: in the other panel.",0
item_tapefolder
        db plugin.PanelCanCard,"S, SS+S",0,"Tape's folder",0
        db "The folder of the card with the tape's file; SS+S: the card in the other panel.",0
item_gotek
        db 0,"G, SS+G",0,"Gotek",0
        db "The Gotek's USB stick here; SS+G in the other panel. GtkMount inserts TRD and SCL on 128K.",0
item_tape
        db plugin.PanelCanTapePanel,"T, SS+T",0,"Tape",0
        db "The tape's panel: the files of the tape put in; SS+T: in the other panel.",0
item_menu
        db 0,"U",0,"Menu",0
        db "The plugins that open the file and those that need no file (on a folder these alone). Enter or a plugin's "
        db "key starts it; left and right: the first and the last one.",0
item_input
        db 0,"1..4",0,"Input drive",0
        db "Read drive A, B, C or D into this panel.",0
item_homeend
        db 0,"SS+Q, E",0,"Home, End",0
        db "The first or the last file of the catalogue.",0
item_diskname
        db 0,"N",0,"Disk name",0
        db "Change the name on the plate of a floppy or RAM disk, 11 characters.",0
item_exit
        db 0,"Edit, X",0,"Exit",0
        db "Edit shows the list of all the drives; X there leaves QC for TR-DOS (under esxDOS for its TR-DOS).",0
item_run48
        db 0,"Enter, 4",0,"Run in 48K",0
        db "4 at a program's question runs it in the 48K mode: the memory locks till a reset, the program can't "
        db "come back to QC.",0
item_card1
        db plugin.PanelCanCard,"S",0,"Card, disk",0
        db "The SD card or hard disk, the next one if pressed again.",0
item_tapefolder1
        db plugin.PanelCanCard,"S",0,"Tape's folder",0
        db "The folder of the card with the tape's file.",0
item_tape1
        db plugin.PanelCanTapePanel,"T",0,"Tape",0
        db "The tape's panel: the files of the tape put in.",0
item_open
        db 0,"Enter, 0",0,"Open, run",0
        db "A folder or an image (TRD, SCL, TAP, TZX) opens, a program runs, asked first; a file of a "
        db "plugin's opens in it. RunCode asks before starting a Hobeta .$C file.",0
item_runnow
        db 0,"SS+R",0,"Run",0
        db "Run a program, snapshot, tape or disk image at once. RunCode starts Hobeta .$C, "
        db "RunSnap SNA and Z80 on 128K, Pentagon, Scorpion, GMX, ATM2 and ZX Evo. Use Enter for snapshots on a floppy.",0
item_runnow48
        db plugin.PanelCanRun,"SS+R",0,"Run",0
        db "Run the file at once: a program, a snapshot, a tape or a disk image.",0
item_mountat
        db plugin.PanelCanMount,"CS+A..D",0,"Mount",0
        db "Put the TRD or SCL in that drive and show it in the panel.",0
item_mountat48
        db plugin.PanelCanMount,"CS+A..D",0,"Mount",0
        db "Put the TRD or SCL in that drive. Press 1..4 to see the drive after mounting.",0
item_mounttape
        db plugin.PanelCanTape,"CS+T",0,"Mount tape",0
        db "Put the TAP or TZX in the tape player and show its panel.",0
item_mounttape48
        db plugin.PanelCanTape,"CS+T",0,"Mount tape",0
        db "Put the TAP or TZX in the tape player and open its panel.",0
item_eject
        db plugin.PanelCanMount,"CS+E",0,"Eject",0
        db "Take the tape and the mounted images out.",0
item_up
        db 0,"Edit",0,"Up",0
        db "The folder above; from the root to the list of all the drives. So does a click on the disk's name.",0
item_drives
        db 0,"Edit",0,"All drives",0
        db "All drives. A click on the disk's name also opens the list. "
        db "Left click selects a row or opens the selected drive.",0
item_fullpanel
        db 0,"F",0,"Full panel",0
        db "One panel across the screen, the long names whole, or two panels again.",0
item_move
        db 0,"M",0,"Move",0
        db "Move the marked files, or the file under the cursor, to the other panel's folder.",0
item_newfolder
        db 0,"N",0,"New folder",0
        db "Make a folder here; its name is asked.",0
item_newimage
        db 0,"CS+N",0,"New TRD, TAP",0
        db "Make an empty TRD or TAP here; its name is asked.",0
item_find
        db 0,"CS+F",0,"Find",0
        db "Type the start of a name. In an unsorted folder, press Enter to search. "
        db "Elsewhere, typing selects a match and CS+F finds the next.",0

item_convdisk
        db 0,"CS+O",0,"Disk images",0
        db "Make a TRD from an SCL (128K). Copy a disk to a TRD, or write a TRD to a formatted disk (256K).",0
item_trdname
        db 0,"N",0,"Disk name",0
        db "In a TRD: rename the disk, 11 characters.",0
item_drive
        db 0,"1..4",0,"Drive",0
        db "The drive A, B, C or D in this panel.",0
item_cardboth
        db 0,"S, SS+S",0,"Card, disk",0
        db "The next SD card or hard disk; with one card its folder read again. SS+S: in the other panel.",0
item_tapeenter
        db 0,"Enter",0,"Run",0
        db "Run the program under the cursor after confirmation; SS+R: at once. V shows the other blocks.",0
item_tapeenter48
        db 0,"Enter",0,"Run",0
        db "Run the program under the cursor after confirmation; SS+R: at once.",0
item_tapeview
        db 0,"V",0,"View",0
        db "Show the block: a picture, a font or a text by its kind.",0
item_tapeeject
        db 0,"CS+E",0,"Eject",0
        db "Take the tape out of the tape player.",0
item_f1
        db 0,"F1",0,"Help",0
        db "This help.",0
item_f2
        db 0,"F2",0,"Menu",0
        db "The plugins' menu, as U.",0
item_f3
        db 0,"F3",0,"View",0
        db "Show the file, as V.",0
item_f4
        db 0,"F4",0,"Edit file",0
        db "Edit the file with an editor plugin, as E.",0
item_f5
        db 0,"F5",0,"Copy",0
        db "Copy the files, as C.",0
item_f6
        db 0,"F6",0,"Move, rename",0
        db "Move the files in a folder; rename the file on a disk or in a TRD.",0
item_f7
        db 0,"F7",0,"New folder",0
        db "Make a folder in a FAT folder.",0
item_f8
        db 0,"F8, Del",0,"Delete",0
        db "Delete the files, as D. In a line being edited Del erases a character.",0
item_esc
        db 0,"Esc",0,"Back",0
        db "Cancel a question, close a viewer or the list of drives. In a panel Esc does nothing; Edit goes up.",0
item_tab
        db 0,"Tab",0,"Other panel",0
        db "Make the other panel the active one.",0
item_ins
        db 0,"Ins",0,"Mark",0
        db "Mark or unmark the file under the cursor and go on.",0
item_plus
        db 0,"Num +, -",0,"Masks",0
        db "Mark or unmark the files by a mask.",0
item_star
        db 0,"Num *",0,"Invert marks",0
        db "The marked files unmarked, the others marked.",0
item_reread
        db 0,"Ctrl+R",0,"Reread",0
        db "Read the panel's catalogue again.",0
item_drivesaltf
        db 0,"Alt+F1,F2",0,"All drives",0
        db "The list of all the drives in the left panel or in the right one.",0
