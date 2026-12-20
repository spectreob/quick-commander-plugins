; The help's pages and items (hl.asm): a page its title (titleLength characters), its items' count, their
; places; an item the abilities it needs (PanelCan*: grey without them), its key, its name and what it does, each
; ended by a 0, in the guides' words.

fileHelp
        db "Help: file menu"
        db 24
        dw item_copy,item_movedisk,item_delete,item_edit,item_rename,item_renmask
        dw item_unpack,item_pack,item_view,item_run,item_mark,item_full
        dw item_pages,item_other,item_mainmenu,item_more,item_output,item_card
        dw item_gotek,item_tape,item_menu,item_input,item_homeend,item_find
bootHelp
        db "Help: main menu"
        db 12
        dw item_diskname,item_exit,item_runprog,item_run48,item_diskletter,item_filemenu
        dw item_card1,item_gotek1,item_tape1,item_menu,item_input,item_homeend
cardHelp
        db " Help: SD card "
        db 32
        dw item_open,item_runnow,item_mount,item_mountat,item_mounttape,item_eject
        dw item_up,item_view,item_pages,item_other,item_fullpanel,item_mark
        dw item_copy,item_delete,item_edit,item_rename,item_move,item_unpack
        dw item_pack,item_newfolder,item_newimage,item_find,item_scltrd,item_trdname,item_drive
        dw item_output,item_homeend,item_cardboth,item_gotek,item_tape,item_more
        dw item_menu
tapeBootHelp
        db "  Help: tape   "
        db 9
        dw item_taperun,item_letter,item_tapefiles,item_card1,item_gotek1,item_tape1
        dw item_input,item_homeend,item_menu
tapeFileHelp
        db "  Help: tape   "
        db 19
        dw item_tapeenter,item_tapeview,item_copy,item_delete,item_edit,item_tapeeject
        dw item_mark,item_pages,item_other,item_tapeboot,item_more,item_input
        dw item_output,item_card,item_gotek,item_tape,item_homeend,item_menu,item_find
pcHelp
        db "Help: PC keys  "
        db 14
        dw item_f1,item_f2,item_f3,item_f4,item_f5,item_f6
        dw item_f7,item_f8,item_esc,item_tab,item_ins
        dw item_plus,item_star,item_reread


fileHelp48
        db "Help: file menu"
        db 12
        dw item_run,item_pages,item_mainmenu,item_input,item_card1,item_tape1,item_homeend
        dw item_rename,item_delete,item_mark,item_full,item_find
bootHelp48
        db "Help: main menu"
        db 11
        dw item_diskname,item_exit,item_runprog,item_run48,item_diskletter
        dw item_card1,item_tape1,item_input,item_homeend,item_filemenu,item_find
cardHelp48
        db " Help: SD card "
        db 12
        dw item_open48,item_runnow,item_mount,item_mountat48,item_eject,item_up
        dw item_view48,item_pages,item_drive,item_homeend,item_card1,item_tape1
tapeFileHelp48
        db "  Help: tape   "
        db 8
        dw item_tapeenter48,item_pages,item_input,item_card1,item_tape1,item_homeend
        dw item_tapeboot,item_delete
tapeBootHelp48
        db "  Help: tape   "
        db 8
        dw item_taperun,item_letter,item_card1,item_tape1,item_input,item_homeend,item_exit,item_tapefiles

item_open48
        db 0,"Enter",0,"Open or run",0
        db "Open a folder or run a program or image. Use V to view a screen.",0
item_view48
        db 0,"V",0,"View screen",0
        db "Show a screen or font with the kit's viewer. A key returns to the same folder.",0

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
        db "Show the file: a picture, a font, music or a text by its kind; a packed one unpacked "
        db "first. Enter: the next file.",0
item_run
        db 0,"Enter, 0",0,"Run",0
        db "Run the file under the cursor: a program asked first, a code file loaded and started; its "
        db "plugins try it first.",0
item_mark
        db 0,"9, Graph",0,"Mark",0
        db "Mark or unmark the file under the cursor and go on. More marks with Caps or Symbol shift "
        db "held: by a mask, all, none.",0
item_full
        db 0,"F",0,"Full catalog",0
        db "Show all the catalogue's 128 entries, the deleted files too, or the usual list again.",0
item_pages
        db 0,"CS+3, 4",0,"Pages",0
        db "The page of files before or after this one.",0
item_other
        db 0,"CS+SS",0,"Other panel",0
        db "Make the other panel the active one.",0
item_mainmenu
        db 0,"Space",0,"Main menu",0
        db "To the main menu: the disk's BASIC programs alone, run by Enter or by a letter.",0
item_more
        db 0,"CS, SS",0,"More keys",0
        db "Held, line 23 shows the keys of Caps shift or Symbol shift: marks by a mask, all and "
        db "none, and more.",0
item_output
        db 0,"SS+1..4",0,"Output drive",0
        db "Choose the drive files are copied to; line 22 shows it.",0
item_card
        db plugin.PanelCanCard,"S, SS+S",0,"SD card",0
        db "The SD card's panel here; SS+S: in the other panel.",0
item_gotek
        db 0,"G, SS+G",0,"Gotek",0
        db "The Gotek's USB stick here, its folders and images; SS+G: in the other panel.",0
item_tape
        db plugin.PanelCanTapePanel,"T, SS+T",0,"Tape",0
        db "The tape's panel: esxDOS's tape player and its files; SS+T: in the other panel.",0
item_menu
        db 0,"U",0,"Menu",0
        db "Matching plugins by name, with the selected description below. Enter opens the file.",0
item_input
        db 0,"1..4",0,"Input drive",0
        db "Read drive A, B, C or D into this panel.",0
item_homeend
        db 0,"SS+Q, E",0,"Home, End",0
        db "The first or the last file of the catalogue.",0
item_diskname
        db 0,"N",0,"Disk name",0
        db "Rename the disk: 11 characters. Enter saves the name, Edit leaves it as it was.",0
item_exit
        db 0,"X",0,"Exit",0
        db "Leave QC for TR-DOS (under esxDOS for its TR-DOS).",0
item_runprog
        db 0,"Enter, 0",0,"Run",0
        db "Run the program under the cursor at once.",0
item_run48
        db 0,"R",0,"Run in 48K",0
        db "Run the program in the 48K mode: the memory locks till a reset, the program can't come "
        db "back to QC.",0
item_diskletter
        db 0,"CS+A..U",0,"Run by letter",0
        db "Run the first column's program by its letter. CS+F opens Find. Use the cursor and "
        db "Enter for the sixth program.",0
item_letter
        db 0,"CS+A..U",0,"Run by letter",0
        db "Run the first column's program by its letter.",0
item_filemenu
        db 0,"Space",0,"File menu",0
        db "To the file menu: all the files of the disk.",0
item_card1
        db plugin.PanelCanCard,"S",0,"SD card",0
        db "The SD card's panel.",0
item_gotek1
        db 0,"G",0,"Gotek",0
        db "The Gotek's USB stick's panel.",0
item_tape1
        db plugin.PanelCanTapePanel,"T",0,"Tape",0
        db "The tape's panel: esxDOS's tape player and its files.",0
item_open
        db 0,"Enter, 0",0,"Open, run",0
        db "A folder or an image (TRD, SCL, TAP) opens, a program runs, asked first; a file of a "
        db "plugin's opens in it.",0
item_runnow
        db plugin.PanelCanRun,"SS+R",0,"Run",0
        db "Run the file at once: a snapshot, a tape or a disk image as esxDOS does.",0
item_mount
        db plugin.PanelCanMount,"Space",0,"Mount",0
        db "Mount the TRD or SCL in A after confirmation and open its main menu. "
        db "Press Space again to see all its files.",0
item_mountat
        db plugin.PanelCanMount,"CS+A..D",0,"Mount",0
        db "Put the TRD or SCL in that drive and show it in the panel.",0
item_mountat48
        db plugin.PanelCanMount,"CS+A..D",0,"Mount",0
        db "Put the TRD or SCL in that drive. Press 1..4 to see the drive after mounting.",0
item_mounttape
        db plugin.PanelCanTape,"CS+T",0,"Mount tape",0
        db "Put the TAP or TZX in esxDOS's tape player.",0
item_eject
        db plugin.PanelCanMount,"CS+E",0,"Eject",0
        db "Take the images and the tape out of esxDOS's drives.",0
item_up
        db 0,"Edit",0,"Up",0
        db "The folder above.",0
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

item_scltrd
        db 0,"CS+O",0,"SCL to TRD",0
        db "Make a TRD disk image with the files of the SCL under the cursor.",0
item_trdname
        db 0,"N",0,"Disk name",0
        db "In a TRD: rename the disk, 11 characters.",0
item_drive
        db 0,"1..4",0,"Drive",0
        db "The drive A, B, C or D in this panel.",0
item_cardboth
        db 0,"S, SS+S",0,"SD card",0
        db "Read the SD card's folder again; SS+S: the card in the other panel.",0
item_tapeenter
        db 0,"Enter",0,"Run, view",0
        db "A program asked to run first; other blocks shown as pictures, fonts or texts.",0
item_tapeenter48
        db 0,"Enter",0,"Run",0
        db "Run the program under the cursor after confirmation.",0
item_tapeview
        db 0,"V",0,"View",0
        db "Show the block: a picture, a font or a text by its kind.",0
item_tapeeject
        db 0,"CS+E",0,"Eject",0
        db "Take the tape out of esxDOS's player.",0
item_tapefiles
        db 0,"Space",0,"File menu",0
        db "To the file menu: all the tape's blocks.",0
item_tapeboot
        db 0,"Space",0,"Main menu",0
        db "To the main menu: the tape's programs alone.",0
item_taperun
        db 0,"Enter, 0",0,"Run",0
        db "Run the program from the tape: esxDOS loads it from the player.",0
item_f1
        db 0,"F1",0,"Help",0
        db "This help.",0
item_f2
        db 0,"F2",0,"Menu",0
        db "The plugins that can open the file, as U.",0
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
        db "Cancel a question or close a viewer. In a panel Esc does nothing; Edit goes up.",0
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
