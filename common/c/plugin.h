// SPDX-License-Identifier: MIT (see LICENSE)
//
// QC's plugin interface, version 2, for plugins in C (SDCC 4.2 or newer). ../../plugin.asm describes the functions,
// the values and the memory in full. The numbers here have its names, and a test compares the two files.
//
// A plugin is a folder NAME with NAME.c in it:
//
//   #include "plugin.h"
//   pluginHeader(KindView, FlagCovers, 0, 0, 0, 128);
//   int main(void) { ... return ReasonEnd; }
//
// The functions that can fail return 0 when done, else the error (Err*). Their results come through pointers.

#ifndef PLUGIN_H
#define PLUGIN_H

// pluginHeader puts the plugin's header at #8000. kind is a Kind*, flags combine FlagCovers and FlagTurbo, caps are
// the machine's functions the plugin needs (Machine*), devices its requirements (Device*), pages the fewest pages
// (ValPages) it works with, 0 any, stack the bytes for the stack, at least 96: QC's functions and the ROM's interrupt
// use it too.
#define pluginHeader(kind, flags, caps, devices, pages, stack) \
	_Static_assert(((kind) & ~KindMask) == 0, "kind is one of Kind*"); \
	_Static_assert(((flags) & ~(FlagCovers | FlagTurbo)) == 0, "flags are FlagCovers and FlagTurbo"); \
	_Static_assert(((caps) & ~MachineCapsMask) == 0, "caps are Machine*"); \
	_Static_assert(((devices) & ~0x7F) == 0, "devices are Device*"); \
	_Static_assert((stack) >= 96, "the stack takes 96 bytes or more"); \
	const QcHeader __at(0x8000) qcHeader = \
		{{'Q', 'C', 'P'}, 2, (kind) | (flags), &memoryEnd[(stack) - 0x8000], (caps), (devices), (pages), {0, 0}}

typedef struct {
	char signature[3];
	unsigned char version;
	unsigned char flags;
	const char *size; // the linker's: the variables' end plus the stack, from #8000
	unsigned char caps;
	unsigned char devices;
	unsigned char pages;
	unsigned char reserved[2];
} QcHeader;

extern char memoryEnd[];

// The file QC gives the plugin.
typedef struct {
	char name[8];           // padded with spaces
	char extension[3];      // a TR-DOS file: its type and two extension letters if present, else spaces
	unsigned length;        // the low 16 bits
	unsigned char length16; // bits 16..23; the three bytes are #FF for 16M and more
	unsigned char esx;      // 1: esxDOS can open the file by its name; InPages: the file is in the plugin's pages
	unsigned char reserved;
} QcFile;

extern QcFile *qcFile;

// The window: the file's first 16K at the start, then the page qcPage selects.
#define qcWindow ((unsigned char *)0xC000)

// qcFrame waits for the next frame's interrupt.
#define qcFrame() __asm__("halt")

// The key pressed since the last call, 0 if none. Edit and Break are KeyEdit, a click is KeyMouse plus Mouse*.
unsigned char qcKey(void);

// Prints length characters in QC's font at the line 0..23 from x in pixels, 51 characters a line.
void qcPrint(unsigned char line, unsigned char x, const char *text, unsigned char length);

// The plugin's page at #C000: 0 the file's window, 1..ValPages-1 additional work pages.
unsigned char qcPage(unsigned char page);
unsigned char qcPage7(void);        // the second screen at #C000
unsigned char qcScreenMain(void);   // the main screen shown
unsigned char qcScreenSecond(void); // the second screen shown

// A value of QC's (Val*). The values that fill a buffer take its address in *result.
unsigned char qcGet(unsigned char value, unsigned *result);
unsigned char qcPut(unsigned char value, unsigned data);

// Reads *length bytes of the file from its 256-byte block, to the plugin's page if to is below #80, else to the
// plugin's memory at to * 256. *length becomes the bytes read. A last block is padded with zeros.
// QHOST48 rounds the request up to a block: *length can come back greater than asked.
unsigned char qcRead(unsigned block, unsigned *length, unsigned char to);

// Loads a file lying beside the plugin to its page. name is 11 characters, "NAME    EXT". *length is the most bytes
// it may have and becomes its length.
unsigned char qcLoadAsset(const char *name, unsigned *length, unsigned char page);

// The plugin's record in QC's settings, size bytes (1..6) under a name of 8 capital letters padded with spaces.
// Loading leaves the data as they were on an error, ErrEnd if there is no record of this size.
unsigned char qcLoadSettings(const char *name, void *data, unsigned size);
unsigned char qcSaveSettings(const char *name, const void *data, unsigned size);

// Any other function (Fn*) with its registers before and after.
typedef struct {
	unsigned hl, de, bc;
} QcRegisters;

unsigned char qcCall(unsigned char function, QcRegisters *registers);

// File operation. hl combines the File* operation in H and the place or
// handle in L. Pass a name or data buffer in ix and the operation's other
// arguments in de and bc. On success, Open returns the handle in L and
// Read returns the byte count in bc.
typedef struct {
	unsigned hl, de, bc;
	void *ix;
} QcFileCall;

unsigned char qcFileIO(QcFileCall *registers);

// Ends the plugin from any depth. main's result is the reason too.
_Noreturn void qcExit(unsigned char reason);

// The kind of the plugin (pluginHeader).
#define KindMask             0x0E
#define KindUnset            0     // not told: QC names the plugin
#define KindView             2     // a viewer
#define KindPlay             4     // a player
#define KindRun              6     // runs the file (a snapshot)
#define KindEdit             8     // an editor
#define KindConvert          10    // a converter, packer or unpacker
#define KindDetect           12    // a detector: by the file's contents, else the next plugin

// The header's flags.
#define FlagCovers           0x10  // the screen covers QC's panels (a picture): QC draws them again after it
#define FlagTurbo            0x20  // QC requests turbo at entry and restores its startup speed on exit

// The header's devices, all required.
#define DeviceMouse          1     // a Kempston mouse
#define DeviceEsxdos         2     // esxDOS's card
#define DeviceTape           4     // the tape-in
#define DeviceDivmmc         8     // a DivMMC's card QC's own FAT reads
#define DeviceZc             16    // a Z-Controller's card
#define DeviceGotek          32    // a Gotek's stick
#define DeviceNoEsxdos       64    // QC is running without active esxDOS

// The header's pages for a picture in ATM's pages 3 and 7: more than 256K, they are free there.
#define PagesAtm             16

// Functions (qcCall). ../../plugin.asm tells their registers.
#define FnPage               0     // L the plugin's page at #C000 (0 the file's 16K; ValPages of them)
#define FnPage7              1     // page 7 (the second screen) at #C000
#define FnScreenMain         2     // the main screen shown
#define FnScreenSecond       3     // the second screen shown
#define FnKey                4     // the key pressed
#define FnPrint              5     // B characters from HL at D (line), E (x in pixels) in QC's font
#define FnMouse              6     // HL: H inverted Y, L X; ErrNoDevice if the mouse is off
#define FnTrdosOut           11    // write an allowed value to a port through native TR-DOS (fast)
#define FnRead               20    // BC bytes from block HL into page D or the plugin's buffer at D*256 (slow)
#define FnCreate             21    // open the output file
#define FnWrite              22    // append or replace bytes in the open draft
#define FnClose              23    // close the output file (E = 2: START in HL and LENGTH in IX of a program)
#define FnCloseRead          24    // close the input file
#define FnInput              26    // edit a prompted field in line 23 (slow)
#define FnLoadAsset          27    // load a file from the plugin source into page D
#define FnSettings           28    // read or save a named plugin settings record
#define FnFindLink           29    // find a local link in the active panel's folder
#define FnSector             30    // transfer whole sectors between a drive and a work page

#define SectorWrite          1     // write from the page
#define SectorOther          2     // use the other panel's drive
#define WriteExtend          2     // FnWrite: extend an aligned folder draft by BC blocks of 512 bytes
#define WriteOffset          3     // FnWrite: append from offset HL in work page D

// FnWrite E=0 or WriteOffset can append up to 65535 bytes from consecutive work pages to a folder draft.

// Transfer whole 256-byte sectors, up to 65280 bytes: page's and, past 16384, the pages' after it.
unsigned char qcSector(unsigned sector, unsigned length, unsigned char page, unsigned char flags);

// Extend a folder draft by blocks of 512 bytes at its aligned end. QC may clear work page 0. Discard the draft on
// ErrCancelled.
unsigned char qcExtend(unsigned blocks);

#define FnFile               31    // operate on a file on a panel volume or the Gotek stick
#define FnPrompt             33    // line 23 text and the host's Yes/No question

#define FileRead             0
#define FileWrite            1
#define FileSeek             2
#define FileClose            4
#define FileCopy             5
#define FileOpen             8
#define FileUnlink           10
#define FileRename           11
#define FileChDir            14
#define FileHere             0
#define FileOther            1
#define FileGotek            2
#define FileReadOnly         1
#define FileNew              6
#define PromptLine           0
#define PromptYesNo          1
#define PromptFlash          2

// FnCreate's bits.
#define CreateHere           1
#define CreateReplace        2
#define CreateSized          4

// Values (qcGet, qcPut).
#define ValVersion           0     // Get: the interface version QC gives
#define ValError             1     // Put: the plugin's error text, its address (0 none)
#define ValPages             2     // Get: the plugin's pages for FnPage, 1 at least
#define ValScreens           9     // Get: #7FFD's values: L page 7 and the main screen, H page 5 and the second
#define ValControls          10    // Get: the controls QC found and its settings for them (Control*)
#define ValMachine           11    // Get: L machine, H clock flags and Gluk unlock value
#define ValTurbo             12    // Put: HL=1 turbo or Turbo*; successful also without a driver
#define TurboStartup         0     // the speed QC started with
#define TurboExact           2     // 3.5 MHz
#define ValMachineCaps       13    // Get: supported machine functions in L
#define ValLongName          20    // Get: the long name (FAT) to the 256 bytes at HL; HL its characters
#define ValFolder            24    // Get: the file's folder's path to the 256 bytes at HL; HL its characters
#define ValMusic             30    // Get/Put: QC's settings for playing music (Music*)
#define ValLook              32    // Get: L viewer body and H info line attributes
#define ValLaunchKey         33    // Get: the chain's key, Put: key for ReasonKey
#define ValFileStart         36    // Get: the file's start address on a drive or in a TRD, #8000 elsewhere
#define ValTag               41    // Get: L 1 if the driver's tag HL, E is there, H the drivers' state (Tag*)
#define TagRescan            1     // ReasonRescanDrivers looks for the drivers again now
#define TagStorage           2     // the external storage slot is occupied
#define TagFixedStorage      4     // an ordinary driver owns the external storage slot
#define TagPanelExternal     3     // ValTag C: the active panel uses that slot
#define ValPanels            23    // Get: QC's mode and panels, a record at HL (Panels*), BC its length
#define ValPointer           34    // Get: panel's pointer position at entry
#define ValView              31    // text viewing modes in L (bits 0..3)

// The info panel's first cell and its cells: a player's analyzer and position bar lie in its lines 19..21.
#define InfoCell             26
#define InfoCells            6

// ValPanels' record: the bytes' offsets, then their values.
#define PanelsMode           0     // QC's mode (PanelMode...)
#define PanelsMedium         1     // the active panel's medium (Panel*)
#define PanelsLetter         2     // its letter: A-D the drives, S the SD card, G the Gotek's stick, T the tape
#define PanelsCursor         3     // its cursor's file, a word: its number in the panel's list from 0
#define PanelsFiles          5     // a word: the files in the panel
#define PanelsMarked         7     // a word: the files marked
#define PanelsOtherMedium    9     // the other panel's medium and letter
#define PanelsOtherLetter    10
#define PanelsCan            11    // what QC can do there now (PanelCan*)
#define PanelsSize           12
#define PanelModeFiles       0     // the file menu
#define PanelModeDrives      1     // the list of drives is in the active panel (the help on H)
#define PanelModeCommand     2     // run by a command (.qp from BASIC): no panels
#define PanelDrive           0     // a TR-DOS drive (the RAM disk D too)
#define PanelFolder          1     // a folder of the SD card or the Gotek's stick
#define PanelImage           2     // an image's files (TRD, SCL, TAP)
#define PanelTape            3     // the tape
#define PanelCanMount        1     // the active panel's medium mounts a disk image (CS+A..D)
#define PanelCanTape         2     // it mounts a tape (CS+T)
#define PanelCanRun          4     // it runs a file as is (Symbol Shift+R)
#define PanelCanCard         8     // an SD card found (S: its panel)
#define PanelCanTapePanel    16    // the tape's panel there (T)
#define PanelCanWrite        32    // FnCreate can write in the active panel's place
#define PanelOtherCanWrite   64    // FnCreate can write in the other panel's place
#define PanelSinglePlace     128   // FnCreate defaults to the active place

// Errors.
#define ErrUnknown           1     // this QC doesn't know the function or the value
#define ErrParameter         2     // a wrong parameter (a page past ValPages, for instance)
#define ErrNoQc              3     // QC's memory (#5B00-#7FFF) not in place
#define ErrNoMemory          10    // not enough memory
#define ErrNoDevice          11    // the device or machine needed is unavailable
#define ErrRead              20    // the medium failed, or no reading of its files for plugins
#define ErrEnd               21    // past the file's end or the file already in the plugin's pages
#define ErrFull              22    // the medium has no room for writing
#define ErrCancelled         23    // the user cancelled the creation or writing
#define ErrWrite             24    // output failed
#define ErrExists            25    // the output name is already in use
#define ErrNotAllowed        26    // the destination does not support this operation
#define ErrDraft             27    // publication failed, full draft retained (HL: message)
#define ErrNotFound          28    // no such file

// The reasons to end.
#define ReasonEnd            0     // back to the panels
#define ReasonNotMine        1     // not this plugin's file (the window as given): QC tries the next plugin
#define ReasonNext           2     // the next file, as Enter in QC's viewers
#define ReasonPrevious       3     // the previous file
#define ReasonError          4     // show ValError's text
#define ReasonText           5     // the file is a text: QC's text viewer shows it, as its key V
#define ReasonAs             6     // the pages hold a file of another kind: its extension and length in qcFile
#define ReasonKey            7     // run the plugin selected by ValLaunchKey on this file
#define ReasonNotText        11    // with LaunchAutoText: not a text, QC tries no other plugin (see plugin.asm)
#define ReasonOpenLink       12    // open the file found by FnFindLink
#define ReasonRescanDrivers  13    // refresh tags and tagged storage with TagRescan
#define RescanStorage        0x80  // opt in to external storage replacement with ReasonRescanDrivers
#define ReasonRun            14    // run the plugin named in qcFile's block (BlockName and Run* in plugin.asm)

// Keys and clicks (qcKey). A character's key is its code.
#define KeyEdit              7     // Edit and Break
#define KeyLeft              8
#define KeyRight             9
#define KeyDown              10
#define KeyUp                11
#define KeyEnter             13
#define KeyMouse             0x80  // a click: #80 plus its buttons
#define MouseRight           0x01
#define MouseLeft            0x02
#define MouseThird           0x04

// ValMachineCaps and the header's caps.
#define MachineAtmVideo      0x01  // ATM's video modes (ATM2, BaseConf)
#define MachineGmxMemory     0x02  // GMX paging is active
#define MachineGmxVideo      0x04  // GMX's video modes (Flash bank found, video planes separate)
#define MachineDirectPaging  0x08  // QC pages directly: PageIn, BankIn, a fast FnPage
#define MachineTsVideo       0x10  // TS-Conf's video modes
#define MachineSecondScreen  0x20  // the second screen, page 7 (FnPage7, FnScreenSecond)
#define MachineCapsMask      0x3F  // what a header may name
#define HostScreensFree      0x08  // in H, with ATM's video: above 256K pages 3 and 7 are the plugin's too
#define HostVideoOff         0x04  // in H: the machine's driver is in, the slow calls leave the graphics on

// ValControls.
#define ControlMouse         0x01  // a Kempston mouse
#define ControlSwapped       0x02  // its left button in bit 0 (ZX-Evolution's), else its right one
#define ControlClick         0x04  // the keys' click on
#define ControlPcKeyboard    0x08  // a PC keyboard read (ZX Evolution's)

// ValMusic.
#define MusicFast            0x02  // f: three frames' music in one
#define MusicOrder           0x30  // c: the order of the channels, 0 ABC, #10 ACB, #20 BAC
#define MusicNoLoop          0x40  // l: no looping, the next file at the song's end

// Others.
#define CharNameCut          252   // the sign after a name cut short in QC's font
#define LaunchAutoText       1     // ValLaunchKey H: view only if content matches
#define InPages              2     // QcFile.esx: the file is in the plugin's pages

#endif
