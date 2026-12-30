# Quick Commander plugins

English | [Русский](README_rus.md)

This folder holds the sources of the plugins that come with Quick Commander, and the description of the plugin
interface for those who want to write their own. Each release's sources are published at
[Quick Commander plugins on GitHub](https://github.com/spectreob/quick-commander-plugins).

A plugin is a small program that QC runs on Enter or a hotkey. When it finishes, you are back in QC with
the same panels, the cursor on the same file.

## The plugins

| File    | Opens                                                                 | Source                   |
|---------|-----------------------------------------------------------------------|--------------------------|
| `ViewGiga` | gigascreen pictures (`.img`) | `viewgiga/viewgiga.asm`, `common/` |
| `ViewBSC` | `.bsc` pictures with the border | `viewbsc/viewbsc.asm`, `common/` |
| `ViewSCR` | ZX and RCS screens, ULAplus 6976, Timex, 48K RAM and fonts | `viewscr/viewscr.asm` |
| `ViewMC` | multicolour 8×1 (`.mlt`, `.mc`, Timex `.scr`) | `viewmc/viewmc.asm`, `common/` |
| `ViewAttr` | attribute screens (`.53c`, `.atr`) | `viewattr/viewattr.asm`, `common/` |
| `ViewCHR` | scrollable macroscreens (`.ch$`) and gigascreens | `viewchr/viewchr.asm`, `common/` |
| `ViewMA` | MultiArtist and Stellar. Pentagon: MG1 exact in the centre, MG2/MG4/STL full-width | `viewma/viewma.asm` |
| `ViewRGB` | approximate tricolor (`.3`, `.rgb`, `.brg`, `.888`) | `viewrgb/viewrgb.asm`, `common/` |
| `ViewBMS`, `ViewBMA`, `ViewBMG` | 4, 8 and 24-bit BMP on TS-Conf, ATM2 and BaseConf, GMX | `viewbms/`, `viewbma/`, `viewbmg/`, `common/` |
| `ViewPNS`, `ViewPNA`, `ViewPNG` | PNG on TS-Conf, ZX Evolution's BaseConf and GMX | `viewpns/`, `viewpna/`, `viewpng/`, `common/` |
| `ConvDisk` | converts SCL and transfers TRD images to or from disks | `convdisk/convdisk.asm` |
| `ViewSCI` | SpecSCII artwork (`.sci`, FAT alias `.spe`) converted to a screen | `viewsci/viewsci.asm` |
| `PlaySCA` | screen animations (`.sca`) | `playsca/playsca.asm` |
| `PlayPT3` | music: ProTracker 2 and 3, Vortex Tracker II (`.pt2`, `.pt3`, `.vt2`) | `playpt3/playpt3.asm`, `common/` |
| `PlaySTC` | music: Sound Tracker (`.stc`) | `playstc/playstc.asm`, `common/` |
| `PlayASC` | music: ASC Sound Master (`.asc`) | `playasc/playasc.asm`, `common/` |
| `PlaySTP` | music: Sound Tracker Pro (`.stp`) | `playstp/playstp.asm`, `common/` |
| `PlayGTR` | music: Global Tracker 1.0 and 1.1 (`.gtr`) | `playgtr/playgtr.asm`, `common/` |
| `PlayPSC` | music: Pro Sound Creator 1.00-1.07 (`.psc`) | `playpsc/playpsc.asm`, `common/` |
| `PlaySQT` | music: SQ-Tracker (`.sqt`) | `playsqt/playsqt.asm`, `common/` |
| `PlayPT1` | music: Pro Tracker 1 (`.pt1`) | `playpt1/playpt1.asm`, `common/` |
| `PlayFTC` | music: Fast Tracker (`.ftc`) | `playftc/playftc.asm`, `common/` |
| `PlayFLS` | music: Flash Tracker (`.fls`) | `playfls/playfls.asm`, `common/` |
| `PlayFXM` | music: Fuxoft AY Language (`.fxm`) | `playfxm/playfxm.asm`, `common/` |
| `PlayMYM` | music: MYM tunes, packed AY register dumps (`.mym`) | `playmym/playmym.asm`, `common/` |
| `PlayPSG` | music: 50 Hz logs of AY register writes (`.psg`) | `playpsg/playpsg.asm`, `common/` |
| `PlayAY` | music: AY files, Z80 code with its music (`.ay`) | `playay/playay.asm` |
| `PlayGS` | MOD and WAV on GS and NeoGS | `playgs/playgs.asm` |
| `FindTune` | music in TR-DOS `C` files and tracker modules in `m` files | `findtune/findtune.asm` |
| `Pack` | packs with ZX0 on Caps Shift+P and saves the result | `pack/pack.asm` |
| `Unpack` | unpacks ZX0 or Hrust on Caps Shift+U and saves the result | `unpack/unpack.asm` |
| `UnHrust` | packed files: Hrust 1 and 2 (`p_`), unpacked to their type's plugin | `unhrust/unhrust.asm`, `common/` |
| `UnZX0` | packed files: QC's ZX0 (`z_`), unpacked to their type's plugin | `unzx0/unzx0.asm`, `common/` |
| `QView` | Quick Viewer: texts QC's own check misses (long lines, UTF-8 in code) and hex dumps | `qview/qview.asm` |
| `FindType` | checks a code file before text viewing | `findtype/findtype.asm` |
| `QViewATM` | 80x25 text on ATM Turbo 2+ and BaseConf | `qviewatm/qviewatm.asm` |
| `QViewGMX` | 80x25 text on the Scorpion with GMX | `qviewgmx/qviewgmx.asm` |
| `QViewTS` | 80x25 text on TS-Conf | `qviewts/qviewts.asm` |
| `QReader` | Markdown, HTML and plain text in proportional fonts | `qreader/qreader.asm` |
| `QReadGMX`, `QReadATM` | QReader at 640×200, 80 columns | `qreader/qreadgmx.asm`, `qreader/qreadatm.asm` |
| `QReadTS` | QReader at 320×240 on TS-Conf | `qreader/qreadts.asm` |
| `Snake` | Snake game on the file panels, from U | `snake/snake.c` |
| `ViewSPR` | sprites on Symbol Shift+V | `viewspr/viewspr.asm` |
| `ViewAL` | coloured text from ALASM 4.x sources | `viewal/viewal.asm` |
| `ViewBAS` | BASIC 48 and 128 programs as a listing (V on a `B` file) | `viewbas/viewbas.asm` |
| `ViewZX` | ZX-Asm 3.x sources as text (`.asm`, V on an `A` file) | `viewzx/viewzx.asm` |
| `ViewXAS` | XAS sources as text (`.xas`, `X` files) | `viewxas/viewxas.asm` |
| `RunTape` | runs TAP and TZX without esxDOS | `runtape/` |
| `RunCode` | runs Hobeta `.$C` on 128K or more, including under esxDOS | `runcode/runcode.asm` |
| `RunSnap` | runs 48K and 128K SNA and Z80 v1–3 snapshots without esxDOS | `runsnap/runsnap.asm` |
| `RunDisk` | loads TRD or SCL from RAM disk D or through ProfROM | `rundisk/rundisk.asm` |
| `GtkMount` | mounts TRD and SCL in a Gotek and returns edited copies | `gtkmount/gtkmount.asm` |
| `Ted` | basic text editor, E on a file, up to 16383 bytes | `ted/ted.asm` |
| `TedATM` | 80×25 editor on ATM Turbo 2+ and BaseConf | `tedatm/tedatm.asm`, `ted/screen-atm.asm` |
| `TedGMX` | the editor on the GMX 640x200 screen, 80x25 characters | `tedgmx/tedgmx.asm`, `ted/screen-gmx.asm` |
| `TedTS` | the editor in TS-Conf's text mode, 80x25 | `tedts/tedts.asm`, `ted/screen-ts.asm` |
| `Menu` | the menu of plugins on U, for QC alone to start: no rule in the INI | `menu/menu.asm` |
| `Help` | QC's help on H and F1: the keys of each panel and what they do | `help/help.asm`, `help/items.asm` |

ConvDisk converts SCL to TRD on 128K. Copying a disk to TRD or back needs the fourth overlay bank (256K or more).
Use Caps Shift+O or U. GtkMount needs at least 128K and runs in a session without active esxDOS.

RunTape starts BASIC's `LOAD ""` after leaving QC. On Scorpion with ProfROM, including GMX, the ROM can play a
TAP or TZX of any length from FAT32. RunCode asks on Enter and starts immediately on Symbol Shift+R. Programs with
their own floppy loader still need a drive. RunSnap asks on Enter and starts immediately with Symbol Shift+R on FAT.
RunSnap supports ZX Evolution (BaseConf and TS-Conf), Scorpion 256K, GMX, ATM2, Pentagon and Spectrum 128K.
It uses up to 12 bytes below the saved stack on Pentagon, up to 19 on other machines. The stack must reach `#4020`.
On ATM2 the ROM copy is writable. RunSnap refuses 128K SNA files saved in TR-DOS ROM.

RunDisk copies images to RAM disk D or mounts them through ProfROM on Scorpion. The latter uses drive C or, with SMUC,
the drive selected by the ROM's "Automount on drive" setting. Caps Shift+A through Caps Shift+D mount without
running. Selecting a drive with a mounted image and no disk can open the image's file or eject it.

GtkMount checks up to 16 sectors from the first free sector before copying a TRD. If those sectors have data and
the disk uses at most 512 sectors, it asks **Full copy, up to 2 min?**. Yes copies through the end of the file, up
to 640 KiB. No makes a fast copy of the used part. Edit or Break cancels the mount. Above 512 used sectors, the
copy is fast and there is no question. SCL conversion and direct mounts from the stick's root need no tail check.

At the next start or mount, **Keep NAME.TRD?** appears for a copy from another drive or a fast copy that skipped
data. Yes keeps the copy in the root of the stick, and No removes it. A copy with a path back to the stick's folder
still uses **Save changes to NAME.TRD?**.

RunSnap needs system `QC.OVR` for a 48K snapshot on Pentagon 128K. A 128K snapshot needs at least 256K.
On ZX Evo and ATM2, RunSnap refuses a snapshot if its entry point lies in the bytes it uses below the saved stack.
In the 1024K paging mode the last latch write leaves paging unlocked.

`Get ValLaunchKey` (33) returns the code in L, 0 for Enter. H bit 0 (`LaunchAutoText`) is set on a file reached by
Enter from a text viewed by V: view it only if its content is a text. For any other content a viewer may answer
`ReasonNotText` (11): QC tries no other plugin and goes on to the next file. Use `HostVideoOff` in H from
`ValMachineCaps` as a compatibility check. When it is clear, return `ReasonNotMine`.
`Put ValLaunchKey` sets the key for `ReasonKey` (7),
which runs its plugin on the same file. `ReasonAs` keeps the launch key and `ReasonNext` clears it.
`Put ValControls` (10) sets the key click from `ControlClick` in L.

QC checks the header's masks and pages before loading the plugin body; a plugin that doesn't fit gives
way to the next one for the file. `ValMachine` gives the model in L and clock interface in H.
`ValView` gets and sets text modes, `ValLook` gets the viewer's attributes, and `FnMouse` reads the mouse counters.
`ReasonPrevious` steps backwards in the catalogue or in marking order when files are marked.


ViewSCR opens `.rcs` screens of 6144 or 6912 bytes with Enter and V. TR-DOS stores these pictures as type `r`. Einar
Saukas's RCS (Reverse Computer Screen) reorders the pixels for compression and keeps attributes in `.scr` order. ViewSCR
restores the screen order. UnZX0 passes it type `z` with start `_r` from a floppy, and `.rcs.zx0` from a card by Enter
alone: finding the long name would slow V on every packed text. [RCS format](https://github.com/einar-saukas/RCS).

With a machine driver, ViewBSC, ViewMC and ViewMA select 3.5 MHz to measure the frame and draw the raster.
QC restores the startup speed when the viewer closes.

The gigascreen viewer shows the two screens of a picture in turn, one each frame. The `.bsc` viewer draws the border
picture cell by cell; it knows the timing of the 48K, the 128K, the +2A/+3, the Pentagon and the Scorpion, and on other
machines paints the border in one colour. The multicolour viewer shows an `.mlt` (Multiartist's: the pixels, then an
attribute for each 8 pixels of each line) on a plain screen: a cell of one attribute as it is; in another the two
colours most of its pixels have are its ink and paper, a pixel of another colour the nearer of them. On a Pentagon the
16 columns where the attributes change most are exact: generated code writes each line's 16 attributes while the beam
draws the line above (`common/multicolour-exact.asm`, IM 2; 32 attributes a line take more than a line's 224 T-states).
Other machines' timing (the 128K's contended memory) keeps the near picture. On a Pentagon `ViewMA` shows MultiArtist's
`.mg2` and `.mg4` and Stellar's pictures exact on the whole screen, as The Viewer does: the first screen's pixels on the
main screen, the second's on page 7's, the two shown in turn every two lines (#7FFD's values QC gives, ValScreens), the
hidden one's next two lines' attributes written meanwhile, the next frame the other screen first
(`common/pentagon-frame.asm` measures the frame). A picture shown near enough (`ViewMC`, `ViewMA` but MG8, `ViewRGB`;
the `.bsc` border on an unknown machine) has the "approximately equal" sign in the bottom right cell
(`common/approx.asm`); a 4-bit BMP that fits has it in the screen's bottom right corner on GMX, and in `ViewBMA` when the
screen lacks its colours.

The BMP viewers read a file by parts and draw it from the top down (`common/bmp-file.asm`), a picture larger than the
screen made smaller to it on the way (`common/shrink.asm`). A picture of 16 colours that fits keeps its pixels, another
gets the colours and the pattern of the PNG viewers: 240 colours on TS-Conf (`common/ts240.asm`), 16 of the 64 on ATM2
and BaseConf (`common/ega64.asm`), two of the Spectrum's for each 4 pixels on GMX (`common/gmx-pairs.asm`).

The PNG viewers unpack and draw at once, from the top down (`common/png-view.asm`, `common/png.asm`,
`common/inflate.asm`): neither the file nor the picture is ever whole in memory, a picture larger than 320×200 is made
smaller to it on the way, and a key ends it at any time. `ViewPNS` has a fixed palette of 240 colours, `ViewPNA`
chooses 16 of BaseConf's 64 by what has been unpacked, `ViewPNG` gives each 4 pixels two of the Spectrum's colours.
Interlaced pictures and 16 bits a channel are refused.

The SCA viewer loops full-screen frames or attribute frames over a fixed bitmap. `p` or the right mouse button
pauses or resumes, `f` shows it three times faster, `l` turns the looping off or on (off: the next file after the
last frame), `b` starts it again, Enter or 0 goes to the next file, other keys return to the panels; `f` and `l` are
QC's settings, the music players' too. Frames are read as needed from a floppy or FAT folder. Slow media can extend
the frame delays.

The music player `PlayPT3` plays ProTracker 3 and Vortex Tracker II modules, ProTracker 2 modules and TurboSound
pairs (Vortex Tracker's and Alone Coder's PT 3.7 TS) on two AYs. For a `.vt2` text module starting with `[Module]`,
the plugin returns `ReasonText` so Enter opens QC's text viewer. The player is Sergey Bulba's PTSPlay; the view
(`common/`, shared by the plugins) clears the two bottom lines and shows there the format, the title, the author and
the modes, with the AY analyzer and the position bar above them. Keys: `p` or the mouse's right button pause, `l`
looping on or off, `f` fast, `c` the order of the channels (ABC, ACB, BAC), `b` from the beginning, Enter or `0` the
next file, any other key back to QC. Five seconds of silence after a sound end the song as its loop point does with
the looping off: the next file; with the looping on the song starts again (a module that loops on an empty pattern
or slows to a stop at its end; a quiet start doesn't count). QC keeps `l`, `f` and `c` in its settings. `5`, `8` and
Space (the `PlayAY` player's songs) do nothing here: the players share one set of keys (`common/keys.asm`), and a
key of it that a player has no use for does nothing, so no key leaves one player and changes a mode in another.
Letters work with Caps Shift as well. A TurboSound pair longer than 16K (its first module 16K at most, its second
16K less the first one's length's low byte) plays on two AYs where the plugin has a second page
(`common/pages.asm`). With one work page it plays the first module alone; a pair already in the pages (an unpacker's
data, reason 6) gives its tail and its second module from there (`common/move.asm`).

The music player `PlaySTC` plays Sound Tracker's modules with the same view and keys, line 22 the file's long name. Its
player is Ivan Tatarinov's playstc.inc (public domain) with Sound Tracker's own note table: the AY's registers are those
of the compiled modules' player ("SONG BY ST COMPILE") frame by frame.

The music player `PlayASC` plays ASC Sound Master's modules (1.x and 0.x) with the same view and keys, line 22 the
module's title (or the file's long name), line 23 its author. Its player is written for the kit from Sergey Bulba's
description of the format (Ay_Emul): the AY's registers are those of the compiled modules' own player frame by frame.

The music player `PlaySTP` plays Sound Tracker Pro's modules with the same view and keys, line 22 the module's name (or
the file's long name). Its player is written for the kit from the format's descriptions (VfNG's, with KSA Software's
player decompiled; Sergey Bulba's): the AY's registers are those of the compiled modules' player frame by frame.

The music player `PlayGTR` plays Global Tracker's modules (1.0 and 1.1) with the same view and keys, line 22 the
module's name (or the file's long name). Its player is written for the kit from the format's descriptions (Doctor Max's,
Sergey Bulba's): the AY's registers are those of the tracker's own players for compiled modules frame by frame.

The music player `PlayPSC` plays Pro Sound Creator's modules (1.00-1.07) with the same view and keys, line 22 the
module's name (or the file's long name), line 23 its author. Its player is written for the kit from Sergey Bulba's
description of the format (Ay_Emul): the AY's registers are those of KVA's players of compiled modules frame by frame.

The music player `PlaySQT` plays SQ-Tracker's modules and TurboSound pairs (two modules in a file, as Ay_Emul keeps
them) on two AYs (a pair past 16K as `PlayPT3`'s), with the same view and keys, line 22 the file's long name (the module
has no name); on one AY a pair plays its first module. Its player is written for the kit from Sergey Bulba's description
of the format (Ay_Emul): the AY's registers are those of the compiled modules' player frame by frame.

The music player `PlayPT1` plays Pro Tracker 1's modules with the same view and keys, line 22 the module's name (or the
file's long name). Its player is written for the kit from Sergey Bulba's description of the format (Ay_Emul): the AY's
registers are those of the compiled modules' player frame by frame.

The music player `PlayFTC` plays Fast Tracker's modules with the same view and keys, line 22 the module's name (or the
file's long name). Its player is written for the kit from Sergey Bulba's description of the format (Ay_Emul): the AY's
registers are those of the compiled modules' player (1.00) frame by frame.

The music player `PlayFLS` plays Flash Tracker's modules with the same view and keys, line 22 the file's long name (the
module has no name). A module's pointers are those of the place it was compiled for: the plugin finds that place by
the module's own layout and moves them; a file it can't place is QC's. Its player is written for the kit from Sergey
Bulba's description of the format (Ay_Emul): the AY's registers are those of Wild Commander's player frame by frame.

The music player `PlayFXM` plays Fuxoft AY Language's modules with the same view and keys, line 22 the file's long name
(the module has no name); a module has no positions and no loop point, so line 21 has no position bar and with the
looping off it plays on till a key. Its player is written for the kit from Sergey Bulba's description of the format
(Ay_Emul): the AY's registers are those of Fuxoft's player frame by frame.

The music player `PlayMYM` plays MYM tunes (packed AY register dumps by Marq/Lieves!Tuore) with the same view and keys,
line 22 the file's long name. A tune over 16K is read whole at the start into the plugin's pages when the machine
has enough of them, else 16K at a time as it plays (a short pause at each read). Its player is written for the kit
from the format's converters: the AY's registers are those of MYMPlay (Zack's ZX Spectrum port) frame by frame.

The music player `PlayPSG` plays 50 Hz AY register logs on the first AY, including files over 64K, with the same view
and keys. Line 22 shows the file's name, the long one when QC has it. It reads a file of up to 64K into pages
before playing if the pages suffice. Otherwise it reads 16K at a time, muting the AY for each read.

The music player `PlayAY` plays AY files (ZXAYEMUL: Z80 code with its music, mostly ripped from games) as the format's
own player plays them. A song gets all the memory from `#5B00` to `#FFFF`, so QC steps aside while it plays: the panels
give way to the player's screen, "PLAYING AY SONG" in blue above, the channels' volumes below it, the song's name (none:
the file's), its author, its number and the time in QC's font (none for a song playing in its own code, as the beeper's:
it heeds its own keys alone). Keys: `5` (cursor left) the previous song, `8` (cursor right) or Space the next, `b` from
the beginning, `l` the looping (on: the song plays on; off: at its end, its length from the file or 3 minutes, the next
song, past the last the next file), `f` fast and `p` the pause (songs with an interrupt routine), Enter or `0` the next
file, any other key (Edit and Break too) or the mouse's left button back to QC, its right button the pause. The songs
write the AY themselves, so the order of the channels (`c`) is not theirs. Blocks below `#4000` with the BASIC 48 ROM's
own bytes are skipped (the format's machine has RAM there); a song that needs other memory below `#5B00`, or more than
the file's first 25 344 bytes, is refused. A beeper song plays inside its init and stops only if its own code reads the
keys; the player's keys work when the song's code gives it back control, a hung song stops at Reset alone. A song that
writes over the screen where QC lies meanwhile (about 1.5% of ZX-Art's) can't give QC back: the player says so and
resets the computer at a key.

The `PlayAY:ay,a` rule also accepts files whose TR-DOS type is `a`. Some PC tools use that type when
copying a .ay file to a TR-DOS image. A file with a different signature passes to the next candidate.

If NeoGS's SD card is on, `PlayGS` turns it off, plays, and on the way back asks QC to look for its drivers again. A
file on that card itself is refused: copy it to another drive first.

`RunTape`, `RunCode`, `RunSnap` and `RunDisk` start a program and do not return to QC. If NeoGS's SD card is on,
they put the sound firmware back right before the program, past the last read. A plugin of yours that starts a
program can use the same two calls: `common/neogs-sound.asm`.

The music player `PlayGS` plays 4-channel MOD modules (`M.K.`, `M!K!`, `FLT4`, `4CHN`) and WAV sounds (PCM, 8 or 16
bits, mono or stereo) on a General Sound or a NeoGS: the card's own player plays them, the plugin loads the file into
the card (16K at a time; a WAV as the card's sample, its 8 high bits, a stereo sound's channels mixed, its note by the
rate) and starts it. The kit assigns .mod and .wav to it. With no card answering, the file goes on to QC. A file over
the card's memory (a WAV's 8 bits mono) and a WAV whose sound starts past the file's first 16K are refused at once. Line
22 shows the module's name (none, and a WAV: the file's), line 23 the card and at its right in a load "Loading NN%" (the
share sent to the card, after each 16K), then "Preparing" as the card readies the file. Line 21 shows a MOD's position
and progress within its current pattern. Cards with note and volume replies also show 23 note bands on lines 19 and 20.
If row queries are unavailable, the bar shows the order alone. For WAV, line 21 estimates the time from the samples sent
to the card and lines 19 and 20 show peaks from the last 2.3 seconds, newest on the right. A WAV with more than about 17
minutes of playback has the time mark alone. At the mark's end the next file follows with the looping off (QC's `l`),
else the WAV plays again from its start. A MOD's end is the order the card plays going back (to its start or its loop,
by the position queries): with the looping off the next file follows, else the card plays on. Keys: `p` or the mouse's
right button pause (a WAV plays again from its start), `b` from the beginning, Enter or `0` the next file, `f`, `l`,
`c`, `5`, `8` and Space nothing, any other key back to QC; leaving stops the music. Enter, `0` and the keys outside the
players' set stop a long load.

The music detector `FindTune` finds a module in a TR-DOS code file (a game's or a demo's code with its player and music)
or a type `m` file and hands it on to the player, as QC 4.01's music search did: a ProTracker 3 or Vortex Tracker II
module by its text in the file's first 16K, else a ProTracker 2 one (or a PT3 one without its text) by its structure in
its first 3K (the place of a module alone or after ProTracker 2's own player), else the text in the rest of the file's
first 64K, read 16K at a time. It moves the module to `#C000` (read from its start when it isn't all in the first 16K,
as far as 16K) and gives it to QC as a `.pt3` or `.pt2` file of the module's length (reason 6): `PlayPT3` plays it. A
file already in the pages (an unpacked type `m` file) is looked at in its first 16K alone; the module and all past it
move to `#C000` on through the pages, and a TurboSound pair of PT3 modules right to the file's end goes on whole. A
drive's file with another PT3 header past the module in its first 16K is read into the pages first (a 128K: 16K, four
pages: 64K) and goes the same way: its pair whole. No module: the file goes on to QC (its viewers, "Run?") as it was, in
about 0.2 s for 16K, 0.35 s and a few reads for 40K (on a 128K the file's first 16K read again at the end). Its rule's
`U*` offers it in the plugins' menu on any file: a module in a file of any name, a snapshot's included.

In files of type `m`, `s`, `a`, `p`, `Y` and `C`, the detector also recognizes ASC, STC, STP, PSC, PT1 and SQT
modules at the start of the file. It identifies Fast Tracker by `Module: ` and leaves the rest to `PlayFTC`. ASC, STC
and STP modules can also follow their own compiled player at the start of the file. For type `C` these checks
follow the ProTracker and Vortex Tracker II search. SQT TurboSound pairs go on whole if they fit in the plugin pages.

The transparent unpackers `UnHrust` and `UnZX0` give a packed file's data on to the plugins of its own type. QC's
Caps Shift+P packs a file of type `Y` into one of type `z`, start `_Y` (on FAT the extension `Z_Y`); QC 3.11's `h`
(Hrust) gave type `p`. The kit uses `UnHrust:p,p_` and `UnZX0:z_`. Files of TR-DOS type `p` alone (some disks'
packed texts and pictures) hand their unpacked data over as type `C`. The plugin unpacks the file into its pages as
a file (its first 16K at `#C000`, its 16 KiB block k in page k) and gives the data to QC as a file of type `Y` of
their length (reason 6): a packed module `SONG.P_M` goes on to `FindTune`, then to `PlayPT3`. `UnHrust` reads Hrust
2 (`hr2`, packed or stored) and Hrust 1 (`HR`) blocks up to 65 535 bytes, in 13 312-byte portions through `FnRead`.
`UnZX0` reads ZX0 streams in 14 080-byte portions through the same call. For an input that cannot use `FnRead`,
the initial window supplies up to 13 850 bytes for `UnHrust` or 14 476 for `UnZX0`.
The data fit as many pages as QC gives the plugin: 16K on a 128K
with resident overlays, 48K on a 128K with overlays on a card, up to 65 535 bytes with four pages or more. Data past
the pages, a broken stream or no type (`P_`) go on to QC, whose viewers unpack big files themselves. The bundled
`mix16k` samples unpack from memory on a 3.5 MHz model in about 0.29 s with ZX0, 0.36 s with Hrust 2 and 0.45 s with
Hrust 1 (`TestZx0Time`, `TestHruTime`). Other packers
(`.tar`, `.gz`, `.xz`) come the same way: a plugin keyed by the
packer's extension giving the data on as a file of their own type.

The text viewer `QView` (Quick Viewer) opens text by extension, including lines longer than 256 bytes. Add
`QView:log;Quick Viewer: text and hex dump` to `USER.INI` to add .log. It checks the first 4K for binary control codes.
`FindType` tests ambiguous code files for text before opening the viewer. A code file counts as text
if its first 4K have at least 16 UTF-8 sequences and few control codes. Text goes to the same viewer
as V. An unpacker can hand it over in the plugin pages as a TXT. Binary files continue through QC's
usual checks. An ACEdit text may carry pictures after the zero byte at the end of the text.
`QView` draws them on their lines (`#FF`, N).

The minimal text editor `Ted` (E on a file, F4 on a PC keyboard) does basic editing of a text of up to 16383 bytes in
the file's window: the arrows move the cursor, a key types its character, Enter starts a new line with the file's own
line end (CR, LF or CR LF), Delete takes the character before the cursor and Caps Shift+2 switches capitals. True video
and Inv video (Caps Shift+3 and 4) move a page up and down, Symbol Shift+Q and E to the text's start and end, as in the
viewer. Symbol Shift+Y, U, F, G, S, D and A type `[ ] { } | \ ~`, the signs drawn on these keys. Press Caps Shift and
Symbol Shift together (Extend), let one go, then press S to save under another name, D to delete the cursor's line, F to
find a text (asked for in the bottom line; Latin letters in either case; Extend, F and Enter again find the next one), G
to go to a line by its number, C to switch the coding (DOS or UTF-8, told when the text opens and shown on the status
line; the file's bytes kept), R to type Cyrillic (the JCUKEN layout over the Latin keys; х, ъ and ё also at Symbol
Shift+Y, U and X; `;` and `:` at Symbol Shift+4 and 6) or H for help (any key closes it); Extend again leaves the menu.
Graph (Caps Shift+9) saves into the same file, asking a new text's name. S offers the edited file's name in the active
panel and asks before replacing another file; saved under another name, the text is that file's from then on, the old
file left as it was. A UTF-8 text is shown in cp866 by the text viewer's table (`common/utf8-signs.asm`) and the cursor,
Delete and the column go by its characters; a typed Cyrillic letter is written in the text's coding. On the Spectrum's
screen a character QC's font lacks (pseudographics) is `?`, Ё and ё are Е and е. Edit or Break returns to QC and asks to
save a changed text first. The rule is `Ted|E*`. Enter still views the text.

`TedATM` uses the same source as `Ted` with its screen `ted/screen-atm.asm`: on ATM Turbo 2+ and ZX-Evolution
BaseConf with native TR-DOS the 80x25 text screen (rows 0..22 the text, 23 the status line, 24 the keys; the cursor its
cell's colours swapped), as `QViewATM` shows texts (`common/atm-text.asm`). Its tagged E rule precedes `Ted`; QC
skips its body on other machines. The screen stays while a file is written. QC's bytes of the text lanes go back at the
end.

`TedGMX` is the same editor on Scorpion GMX's 640x200 screen (`ted/screen-gmx.asm`, as `QViewGMX`): 80x25 characters in
the ATM Turbo 2 font (`qviewgmx/font.asm`), the video planes paged in at #C000 for a row (`common/gmx-planes.asm`). Its
tagged E rule precedes `TedATM`. With the machine driver the screen stays during file writes,
including to a floppy. QC returns to the Spectrum's screen
when you leave the editor.

`TedTS` is the same editor in TS-Conf's text mode (`ted/screen-ts.asm`, as `QViewTS`): 80x25, the font put in the font's
page, the text page mapped at #C000 for a row. Its tagged E rule comes first among the editors in the kit. With the
machine's driver the screen stays while a file is written to any disk; QC goes on after the editor on the Spectrum's.

`QViewATM` uses the same source as `QView`. On ATM Turbo 2+ and ZX-Evolution BaseConf with native TR-DOS, it uses the
hardware 80×25 text screen with keyboard controls. Its tagged rules precede `QView`.
QC skips its body on other machine families. ATM1, ATM with esxDOS, and data handed over in consecutive
pages use `QView`. Scorpion with GMX and TS-Conf have their own viewers, `QViewGMX` and `QViewTS`.

The GMX and TS-Conf text viewers share the standard MicroART ATM Turbo 2 character generator (SGEN.ROM),
reordered to CP866 in `qviewgmx/font.asm`. [ROM image](https://speccy4ever.speccy.org/rom/SGEN.ROM). The font is not
covered by the kit's MIT licence: MicroART released ATM Turbo's firmware and work for free use
([MicroART](https://microart.ru/dopolnitelno/novosti/novosti/atmturbo-30-let/)).

`QViewATM` and `QViewTS` read a file's parts as they are wanted without leaving their text screen: the machine's driver
keeps it on. QC shows its questions on the Spectrum's screen. `QViewATM` needs more than 256K.

`QReader` (Quick Reader) shows a markdown text (`.md`) as it reads, in proportional fonts: CommonMark's headings (`#` to
`######`), bold and italic, code spans and fenced blocks, lists (`-`, `*`, `+`, `1.`) nested by their indent, quotes,
links (the text underlined, the address hidden), rules, tables (bold headings and column separators) and `\` escapes.
Text wraps within each cell in tables with up to six columns. Tables with more columns flow as text. Paragraphs wrap at
the screen's edge. Enter opens `.md` files, including those with zero bytes, and web pages. The plugins' menu (U) opens
other files as plain text, treating each line as a paragraph wrapped by words. QReader declines a plain-text file with a
zero byte in its first 16K. The text is UTF-8 (its « » – — drawn as such) or cp866, white on black. Line 23 shows the
name, the coding (UTF or DOS) and reading progress as `NN% of MMMMMMM`, where the second number is the file size in
bytes. During a slow window read or a long layout, `Loading...` appears in the position field. The body fits 20 full
lines. 7, Caps Shift+7 or Q scrolls up and 6 scrolls down, one pixel row per press and up to eight while held. 5, Caps
Shift+5 and True Video (Caps Shift+3) move up by 184 pixel rows. 8, Caps Shift+8, Space and Inv Video (Caps Shift+4)
move down by the same amount. Symbol Shift+Q and Symbol Shift+E go to the start and the end. Enter and 0 open the
selected link or go to the next file. Edit or X returns to the panels. C switches the coding and
returns to the start. Caps Shift+V opens the file in the text viewer and H opens it as a dump. Any other key scrolls one
pixel row down. A click at the left or right edge moves a page. In the upper or lower half it scrolls up or down and
repeats while held. The name opens the next file, the coding changes the coding and the right button goes back to the
panels. QReader needs three pages.
With fewer pages Enter tries the next viewer and an explicit launch reports the memory shortage. It requires QC 4.30 or
later for `FnLoadAsset`, which loads the fonts from the plugin's source. The `QReader|U*` rule offers QReader in U on
every file. On the supported wide-screen machines, Enter tries `QReadGMX`, `QReadATM` and `QReadTS` in that order. When
the matching wide reader needs more memory, Enter tries `QReader` at 256×192 and then the text viewers. The wide
readers' Enter rules cover Markdown and web pages. Enter on other text uses the text viewers.

Tab (Extend mode) cycles through the visible links to files in the same folder and highlights the selected one.
Clicking a link opens the file immediately. QC moves the panel cursor to that file and opens it as with Enter.
A missing file displays `File not found` and keeps the reading position. Site addresses, other folders and links within
the current document are skipped. A fragment after a file name opens the file from its start. `%20` stands for a space.
Following links needs 256K and the fourth QC overlay bank.

Markdown hides HTML comments outside code and underlines bare web addresses and addresses in angle brackets.
The brackets are hidden.
Inline code is monospaced with a dotted underline. Links have a solid underline, including any code in them.
Fenced code blocks and HTML `<pre>` have a thin frame and monospaced text. A long code line wraps at the right edge,
marked with a triangle on each continued row.
A dotted rule runs under the last line of each first- or second-level heading.

Of a web page (`.htm`, `.html`) QReader shows the text and hides the head's title, scripts, styles and comments.
Headings, paragraphs, line breaks, rules, quotes, bulleted and numbered lists, `<pre>`, bold, italic and code look as in
a markdown text. A link's text is underlined, and an image shows its `alt` text. In tables with up to six columns, text
wraps within each cell. The table has an outer frame, vertical separators and a line under the bold header.
Named and numeric entities become characters. An unknown entity stays as text. The coding is UTF-8. A page with bytes
that aren't UTF-8 is read as Windows-1251. C switches UTF, WIN and DOS (cp866). The other keys and the mouse work as on
a markdown text. V opens the page's source in the text viewer. On the machines of QReadGMX, QReadATM and QReadTS it
opens the page in the reader.

`QReadGMX` (Scorpion with GMX) and `QReadATM` (ATM Turbo 2+ and BaseConf with native TR-DOS) use a 640×200 screen in 80
columns. `QReadTS` (ZX Evolution with TS-Conf) uses the 256×192 reader's QC Sans fonts. The 320×240 screen fits 25 body
lines and a status line. QReadTS needs four work pages and eight contiguous video pages aligned to eight. Hardware
scrolling moves one pixel per press, with steps up to five pixels on both QReadGMX and QReadTS while held. All three
require QC 4.30 or later, as QReader does. During a window
read, QReadGMX with the machine driver keeps its screen and
shows `Loading...` in the status line, from a floppy too.
QReadTS and QReadATM can also keep their screens. QReadGMX and QReadATM use `QREAD640.FNT`, and QReadTS uses
QReader's `QREAD256.FNT`. V chooses the reader on `.txt`, `.md`, `.htm`, `.html`, `.nfo`, `.diz`, `.me`, `.cfg` and
`.ini`. Web pages look as in QReader. V on other files goes to the 80×25 viewers.

Its source is a core, a format and a screen. The core (`qreader/qreader.asm`, `reader-text.asm`, `reader-layout.asm`)
reads the file by 16K windows, decodes UTF-8, keeps the checkpoints, lays the items out in their fonts, takes the keys
and the mouse's clicks and writes the status line's text. The format (`format-md.asm`) tells a line's block by the line
before's context and marks its spans: what it gives is listed at the head of `reader-layout.asm`. Web pages have their
own format, `format-html.asm` with the names of the tags and entities in `tags-html.asm`. Each build carries both: the
start copies the web pages' format over the other one for `.htm`. The screen (`screen-zx.asm`) keeps the rows'
addresses, draws a glyph, clears and moves rows, prints the status line and holds the font set. A build for another
screen takes its own file in that one's place.

The `bdf2fzx` tool in `qreader/bdf2fzx/` makes `QREAD256.FNT` during `just build` from the BDF fonts in
`qreader/fonts/`: QC Sans (regular and italic 10, bold 9, 12 and 14) and QC Sans Mono 10, bitmap fonts drawn from PT
Sans, PT Sans Caption and PT Mono by ParaType, in cp866. The file holds a memory page: four tables of 256 bytes for each
face (the bitmap's address, the advance, the shift and height), then the characters' bitmaps, which share equal bytes.
The labels and heights the reader is assembled with are in `qreader/fonts-256.asm`. QC Sans Narrow of QReadGMX and
QReadATM is made with `-narrow` into `QREAD640.FNT` and `fonts-gmx.asm`. The fonts are not covered by the kit's MIT
licence: they are under the SIL Open Font License 1.1 (`qreader/fonts/PT-Sans-OFL.txt`,
`qreader/fonts/PT-Mono-OFL.txt`):

    Copyright (c) 2010, ParaType Ltd. (http://www.paratype.com/public),
    with Reserved Font Names "PT Sans" and "ParaType".
    Copyright (c) 2011, ParaType Ltd. (http://www.paratype.com/public),
    with Reserved Font Names "PT Sans", "PT Serif", "PT Mono" and "ParaType".

## Snake

Press U anywhere on the panels and pick Snake: it needs no file. Steer with QAOP, 5–8, the cursor keys (Caps Shift+5–8)
or a Kempston joystick.
Each pixel in an eaten character is worth one point. The gap halfway down the divider leads into the right panel
and is open from the start of each round.
Every four characters you eat, the time to move one cell drops by one frame, from 10 frames down to 4.
The beeper sounds when you eat a character or hit a wall or your tail. After a collision, press any key except
Edit or Break to start a new round on the same field. Edit or Break returns to QC even on the Game over screen.
Snake saves a new best score at Game over or when you exit.
Saving requires at least 256K and the fourth overlay bank.
QC can load it from `QC.OVR` or from the kit floppy's full
`.qco` when you use a card. It also needs CMOS writes enabled
or a RAM disk D. Otherwise, the score lasts until you exit.

On 48K with esxDOS and QHOST48, add `Snake|V-snk` to `USER.INI` and press V on a nonempty `.SNK` file.

## Installing

The binaries in this tree are for Quick Commander 4.30 ([Quick Commander](https://ob.zxby.org/quick.html)).
When you use esxDOS, use version 0.8.9 or newer.

Quick Setup's T, Z and G install the kit in `/SYS/QC/PLUGINS` with QC. You can also copy the
`sdcard/SYS/QC/PLUGINS` folder of QC's kit there on an esxDOS or Z-Controller card or a Gotek stick.
Keep your rules in `USER.INI`. Quick Setup creates a starter file if needed, keeps an existing
one and replaces the kit's `MENU.INI`.

QC takes the first source with rules. It looks on the esxDOS card, the Z-Controller card and the Gotek stick, in
that order. It then checks `QPLUGINS.SCL` on RAM disk D or a floppy shown in a panel, the active panel first.
On disk the archive contains `MENU.INI` and the plugin files, whose TR-DOS type is a space. QC's disk has the
complete archive. Without an INI file QC has no plugins to select.

For a plugin of your own on a floppy, rebuild `QPLUGINS.SCL` with an SCL editor and put it on a disk shown in a
panel. Add your rule to the archive's `MENU.INI`: a separate `USER.INI` on the floppy is not read. Store `MENU.INI`
as `MENU`, type `I`, with `NI` in the two START bytes. Store the plugin under its name, with a space as its type.
Each member's LENGTH is its exact byte length, before sector padding. Keep the kit's members if you need them,
including `MENU` (type space), the plugin that draws the U menu, and any font assets.

## Rules and keys

Each rule is on a line of its own.

```text
Name[#TAG][:keys][|hotkeys][;text]
QView:log|V;Read a log
ViewRGB:rgb,.888,18432|V;Tricolor viewer
Help|H;Quick Commander help
```

- `Name` is the plugin's file name, 1 to 8 characters, without an extension or a path. A machine's tag is the name of its
  driver in `/SYS/QC/DRIVERS/MENU.INI`: `#ETS` for TS-Conf's video modes, `#ATM` for ATM's (one driver for ATM Turbo 2+
  and BaseConf with native TR-DOS, `atm` and `ebc` in its list of machines), `#GMX` for GMX's (the machine's functions,
  as the header's function mask has them). `#ESX` is for esxDOS. `#GS` enables a rule for either sound board
  in playback mode, `#NGS` for NeoGS in playback mode, and `#NSD` for a NeoGS running its SD adapter. A line with an
  unknown or unsuitable tag is skipped, those with QC 4.20's tags `#VTS`, `#VATM` and `#VGMX` too. On QHOST48 the only
  supported tag is `#ESX`; the plugin must also meet the host's header requirements.
- Enter uses the comma-separated keys after `:`. An extension may start with a dot (`txt` or `.txt`).
  Use the dot for a numeric extension such as `.888`. A bare decimal number in 1–65535 is an exact byte
  length. FAT uses the short name's extension. TR-DOS uses its three-character extension or one-letter
  type. For a packed `X_Y` file the key is `X_`.
- Hotkeys after `|` are also comma-separated. `V` uses that line's Enter keys (a length with no `|V`
  is for Enter alone), `V*` works on any file, `V-ext` uses only that extension (including a numeric one,
  such as `V-888`), and `V-` applies to tape blocks. Prefix a key with `^` for Caps Shift or `#` for Symbol Shift.
  QC commands have priority.
  U opens the menu itself: `U*` puts the plugin in the menu on any file, `U-ext` on that extension. H and U aren't shown
  as keys there.
  `U` on a line with no Enter keys (`Name|U`) is for a plugin that needs no file: the menu always shows it, in a folder
  and on an empty panel too, below the file's plugins, and QC starts it without reading a file.
  A bare hotkey on a line with no Enter keys can run without a file. H and F1 use such an H rule
  (`Help|H` in the kit). `H*` needs a file.
- A semicolon starts the description or a whole-line comment. Blank lines are ignored, as are spaces
  and tabs outside the description. Lines may end with CR, LF or CRLF. Matching is case-insensitive.
  The menu shows the name and description as written, the description's first 34 characters. A plugin has one row there:
  the text of its first matching line and the first of its keys that an earlier line hasn't taken.

QC reads `USER.INI` before `MENU.INI` on the selected volume. A floppy archive uses its own `MENU.INI`.
QC tries matching rules in order, skipping missing or incompatible plugins. After `ReasonNotMine` it tries the
next matching rule. When the list runs out, Enter falls back to QC's own handler. A kit command with no plugin
kit available can show **Plugins missing or outdated.**. Help and the U menu have their own missing-plugin
messages. On 48K a named `.qp` launch requiring unavailable paging or too many pages says
**.qp can't run this plugin.**
A plugin may appear on several lines. Put more specific rules above broad ones.
A UTF-8 BOM at the start of either file is ignored.

To install a third-party plugin, copy its binary into `/SYS/QC/PLUGINS` and add a rule to `USER.INI`.
For a plugin saved as `ViewLog`, `ViewLog:log|V;Log viewer` opens .log files on Enter or V.
U or F2 runs the kit's `MENU` plugin. Keep it alongside `USER.INI`. Each row shows the rule's description,
the plugin's name and its hotkey, if any. Enter's first candidate is selected at the top, then come the rows
with hotkeys, other plugins for the file and finally plugins that need no file.

## Writing a plugin

`plugin.asm` has the interface's names and the `pluginHeader` macro. In short:

- The plugin is loaded at `#8000` and starts at `#800C`, right past its header. The header is 12 bytes: `"QCP"`, the
  interface version (2 for QC 4.30), flags, a word `Size` with its memory from `#8000`, including code, data and stack
  (little-endian, up to 16128 bytes), the function mask, the device mask, the pages the plugin needs and two reserved
  bytes, 0. QC gets the menu name and description from INI. In the source `pluginHeader` writes the header; the code
  follows it (`plugin.Entry`). QC swaps `Size` bytes plus its 256-byte fast resident. A plugin of 8960 bytes or less
  leaves room for a copy of QC's screen, which may share a work page. Within `#8000`–`#BEFF`, write only to
  the declared memory.
- QC 4.30 loads version 2. A plugin with a different version or with requirements the host cannot meet is skipped
  before loading its body. Plugins for QC 4.20 use version 1 and need a new build for QC 4.30.
- The pages byte (`plugin.PagesAt`) is the least `ValPages` the plugin can work with, 0 for any. QC checks it before it
  loads the plugin. A plugin that adapts to the pages it finds keeps 0 there and asks `ValPages`. Page 0 counts.
  A stock 128K has two plugin pages with the floppy overlay set, one with the full overlay set in RAM, and three
  when it loads overlays from a compatible system `QC.OVR` on a card. QHOST48 always has one.
- The flags: bit 0 `plugin.FlagPacked` (the builder's), bits 1–3 the kind (`plugin.KindView`, `KindPlay`, `KindRun`,
  `KindEdit`, `KindConvert`, `KindDetect`; 0 not told), bit 4 `plugin.FlagCovers` (a screen over QC's panels, see
  the way back below), bit 5 `plugin.FlagTurbo` (request turbo on entry until exit). Bits 6 and 7 are zero.
- The video modes of GMX, TS-Conf, ATM2 and BaseConf work through the machine's driver (`/SYS/QC/DRIVERS`). QC gives
  their functions only with the driver in, so a plugin names the function in its header's mask or its rule's tag and
  has no way of its own without the driver. File calls keep the graphics, floppy reads and writes too. The ROM's floppy
  routines run at the startup speed. Questions about disk errors and `FnSector` use the Spectrum's screen, and the
  graphics are off after them: the plugin puts them on again. On GMX read bit 3 of `#7EFD` after the call to check the
  mode. TS-Conf's and ATM's mode ports can't be read: keep the Spectrum's screen's attributes 0, a question's text on
  line 23 tells that QC took the mode off (`qview/text-ts.asm`, `qview/text-atm.asm`). ATM's screens lie in pages 3
  and 7. QC keeps nothing there with more than 256K: such a plugin has `plugin.PagesAtm` at least in `plugin.PagesAt`.
- The function mask (`plugin.CapsAt`) names the machine's functions the plugin needs, `ValMachineCaps`' bits: 0
  `MachineAtmVideo` (ATM's video modes), 1 `MachineGmxMemory`, 2 `MachineGmxVideo` (GMX's video modes), 3
  `MachineDirectPaging` (the plugin pages memory itself: `PageIn`, `BankIn` or the paging ports), 4 `MachineTsVideo`
  (TS-Conf's video modes), 5 `MachineSecondScreen` (page 7: `FnPage7`, `FnScreenSecond`); 0 for none. A host runs the
  plugin only where it has all of them. On 48K with esxDOS, `QHOST48.BIN` gives none: it runs the plugins with a zero
  function mask. It has one file window and one screen. Its device mask can match esxDOS and an available mouse.
  A fileless H rule can start Help. On exit QHOST48 reloads QC.
- The device mask lists the requirements, all of which must hold. Bits 0–5 are `plugin.DeviceMouse`, `DeviceEsxdos`,
  `DeviceTape`, `DeviceDivmmc`, `DeviceZc` and `DeviceGotek`. Bit 6 (`DeviceNoEsxdos`) requires QC to run without
  active esxDOS, including on machines with a DivMMC where QC uses its own FAT. Bit 7 is zero. Zero means no
  requirements. A failed requirement skips the plugin before the body is loaded.
- A packed plugin on disk keeps its header as it is, with bit 0 of the flags set, and then the forward ZX0 stream of
  the rest of the image. QC reads the kind, the masks and `Size` without unpacking, unpacks at `#800C` and clears bit 0
  in memory. The kit packs every plugin whose ZX0 image saves at least one 256-byte sector. For images spanning
  two chunks, the stream starts with a long literal covering the first chunk. QC reads those bytes directly and resumes
  unpacking in the second chunk. Reserve uninitialised work buffers after the last byte saved to disk, within `Size`.
  Initialise their contents when the plugin needs a known value.
- On entry the first 16K of the file (or all of it if it's shorter) is at `#C000`. IX points to the file's block: the
  name (8 bytes), extension (3 bytes) and unsigned length (3 bytes, least significant byte first at IX+11,
  capped at `#FFFFFF`). `BlockEsx` at IX+14 is 0 for ordinary host I/O, 1 for a file in esxDOS's current folder, or
  `InPages` (2) for `ReasonAs` data in the work pages (16 KiB block k in page k, no `FnRead`). The kit's tape
  runner can also receive `InTape` (3) for a raw attached TAP with no prefetched window. IX+15 is reserved and zero.
  A TR-DOS extension contains its type plus two letters when present, or two spaces after the type.
  SP is `#8000 + Size - 2` and the word there is `#5B80`. Interrupts are on in
  IM 1, the BASIC 48 ROM is paged in, and IY is `#5C3A`. With a fileless rule such as `Name|U`, do not use
  the file window as input or expect `FnRead` to open a settings file.
- When that byte is 1, the plugin may read the file itself through esxDOS: `RST 8` with the name in IX, as any program
  does, the DivMMC port left alone.
- The plugin may use its own memory, the screen and the second screen (page 7, `#C000`-`#DAFF`).
- Memory from `#5B00` to `#7FFF` is QC's, and so is `#BF00`-`#BFFF` past the plugin's memory. You may borrow it,
  with interrupts off from `#5B00` to `#5CFF` (the ROM's interrupt writes the system variables), if you put it back
  before you call QC or leave. With `#5B00`-`#5BFF` and `#7F00`-`#7FFF` back first, `FnPage` and `FnPage7` work
  before the rest is back: take back what you put away in other pages. One write there needs no putting back: `#FF` to
  `#5C00` and `#5C04` frees the ROM's two key slots (`KSTATE`), as QC does, so the next press is a new key, not a
  repeat.
- QC's resident has five fixed entry points:

  | Address | Name   | What it does                                               |
  |---------|--------|------------------------------------------------------------|
  | `#5B80` | `End`  | the end: a plain `RET` of the plugin comes here            |
  | `#5B81` | `Exit` | the end with the reason in A                               |
  | `#5B84` | `Call` | function A, its parameters in HL, DE, BC                   |
  | `#5B87` | `Get`  | value A to HL                                              |
  | `#5B8A` | `Put`  | value A from HL                                            |

  `PageIn` (`#5BBE`) and `BankIn` (`#5BCF`) are also fixed where `ValMachineCaps` has `MachineDirectPaging`.
  Other addresses may change in later versions.

  `Call`, `Get` and `Put` return CF = 1 on an error, its code in A: 1 unavailable function, value
  or access direction, 2 a wrong parameter, 3 QC's memory is not in place (the plugin took it), 10 not
  enough memory, 11 the device or the machine needed is unavailable, 20 the
  medium failed (or QC can't read its files for plugins), 21 past the file's end or the file is already in the pages.
  `FnPrint` may change BC′ and DE′. Other fast calls preserve the shadow set. Slow calls may change all four pairs.
  Use only the documented selectors for each entry point. Unsupported services can return `ErrUnknown`.
- Functions (`Call`):

  | A | Name             | What it does                                                                       |
  |----|------------------|------------------------------------------------------------------------------------|
  |  0 | `FnPage`         | the plugin's page L at `#C000`: 0 the file's 16K, 1 and on free pages            |
  |  1 | `FnPage7`        | page 7 (the second screen) at `#C000`                                            |
  |  2 | `FnScreenMain`   | the main screen shown                                                            |
  |  3 | `FnScreenSecond` | the second screen shown                                                          |
  |  4 | `FnKey`          | the key pressed, no wait: its code in A and NZ, or 0 and Z; Break is Edit (7); a |
  |    |                  | mouse click `#80` plus the buttons (1 right, 2 left, 4 the third); IY = `#5C3A`  |
  |  5 | `FnPrint`        | B characters from HL at line D, x E (in pixels) in QC's font; HL past them       |
  | 20 | `FnRead`         | BC bytes (1..65535) from block HL of 256 bytes. D < `#80` reads into pages       |
  |    |                  | D onward at `#C000`. D ≥ `#80` reads at D×256. BC returns bytes, HL the next block. |
  | 24 | `FnCloseRead`    | Close the input file of `FnRead` (slow).                                           |
  | 29 | `FnFindLink`     | Find a file by link in the active panel's folder (slow).                         |
  | 30 | `FnSector`       | Transfer sectors between a drive and a work page (slow).                     |

  `FnKey` spoils BC, DE and HL. Break waits for all keys to be released, then returns Edit. `FnPrint` spoils BC. The
  other fast calls keep these registers. `FnMouse` may change BC too. `FnPrint` with B = 0 does nothing. With B
  nonzero, a row outside 0…23 gives `ErrParameter`. Keep the characters within the selected row. The arrow codes are
  Left 8, Right 9, Down 10 and Up 11. Enter is 13. Call, Get and Put preserve SP, IX and IY. On the full host slow
  calls return with IM 1 and interrupts enabled. Rely only on documented results, especially after an error.
  `FnRead` swaps the plugin out to read and back, sets IM 1 and spoils DE. The last page read stays selected. A read
  into plugin memory keeps the current page. The whole request, rounded to blocks, must fit in the pages below
  `ValPages` or within the declared memory, away from the stack and active code. The last block is padded with zeros
  past EOF and counts in the returned HL. Both destinations work on floppy and in SD and Gotek folders.
  `ErrParameter` means a zero count or a rounded span outside the destination. `ErrEnd` means that the starting
  block is at or beyond EOF or the file is already in the plugin's pages. QHOST48 clears the entire rounded
  destination before reading, including on an EOF read. Its BC can exceed the request, up to EOF. To scroll through
  a large file on any host, request 16384 bytes at a time into page 0, keep the current block number in the plugin,
  and draw only bytes within the count returned in BC. Both destinations also work in TRD, SCL, TAP and TZX folders
  and in esxDOS tape-in. An attached TAP supports arbitrary offsets and keeps the position used by LOAD. To read a
  byte at offset X past the first 16K, read block X/256 into a 256-byte aligned buffer and use byte X%256. When the
  file is already in the plugin's pages, use `FnPage` with X/16384 and byte X%16384 at `#C000`.

  Call `FnCloseRead` before the plugin starts another program. The next `FnRead` opens the file again, and an ordinary
  exit closes it by itself. QHOST48 can return `ErrRead` if closing fails.

  `FnTrdosOut` (11) writes the video mode and palette ports of ATM Turbo 2 and BaseConf through the TR-DOS ROM. The
  allowed values and the order of palette work are in `plugin.asm`. Other machines give `ErrNoDevice`.

  Don't wait for a key with your own page at `#C000` on machines where `#7FFD` chooses pages above 7 (Pentagon 512 and
  1024K). esxDOS's NMI (the Magic button) writes a mark there and looks for it in pages 0..7 alone: a higher page keeps
  the mark over its first 7 bytes, and page 0 stays in its place. `common/wait-page.asm` has page 7 in for the wait
  (`WaitPageIn` before the `halt`, `WaitPageOut` after the key).
  Long work in such pages can meet the same NMI: the page is replaced by QC's page 0, and a result written after that is
  wrong. `common/page-guard.asm` notices it around each file call, and the plugin stops with a message instead.

- Values (`Get`, `Put`):

  |  A | Name             | What it is                                                                       |
  |----|------------------|------------------------------------------------------------------------------------|
  |  0 | `ValVersion`     | the interface version QC gives (2 in QC 4.30), `Get` only                        |
  |  1 | `ValError`       | the address of the plugin's error text, `Put` only                               |
  |  2 | `ValPages`       | the plugin's pages for `FnPage`, at least 1, `Get` only                          |
  | 10 | `ValControls`    | `Get`, fast: QC's controls and their settings, bits of L: 1 a         |
  |    |                  | Kempston mouse (ports `#FADF` the buttons, 0 pressed, `#FBDF` X, `#FFDF` Y), 2 its |
  |    |                  | buttons swapped (the left one in bit 0, as on the ZX-Evolution; else the right   |
  |    |                  | one), 4 the keys' click on, 8 a PC keyboard read; H 0                            |
  | 12 | `ValTurbo`       | `Put` alone, slow: the machine's speed, HL = 0 as when QC started, 1 the fastest, |
  |    |                  | 2 3.5 MHz. Without a turbo or its driver the call succeeds at once and changes     |
  |    |                  | nothing. QC puts the speed back when the plugin ends                             |
  | 20 | `ValLongName`    | `Get` alone, slow: the file's long name copied to the plugin's 256 bytes at HL (in |
  |    |                  | QC's font's codes, a 0 after it); HL its characters, 0 none (a drive's file)     |
  | 24 | `ValFolder`      | `Get` alone, slow: the path of the file's folder on a card or a stick              |
  |    |                  | copied to the plugin's 256 bytes at HL, a 0 after it; HL its characters            |
  | 23 | `ValPanels`      | `Get` alone, slow: QC's mode and panels, 12 bytes to the plugin's buffer at HL, BC |
  |    |                  | their length: the mode (0 the file menu; 1 the list of drives; 2 run by            |
  |    |                  | a command, no panels), the active panel's medium                                 |
  |    |                  | (0 a drive, 1 a FAT folder, 2 an open image, 3 the tape panel) and its   |
  |    |                  | letter (A-D, S, G, T), its cursor's file, its files and the marked ones (words), the |
  |    |                  | other panel's medium and letter, what QC can do there (`PanelCan*`: mount an image, |
  |    |                  | a tape, run a file, a volume on S, the esxDOS tape panel; `Panels*` in `plugin.asm`)   |
  | 30 | `ValMusic`       | QC's music settings, `Get` and `Put`: `#40` no loop, `#30` channel order         |
  |    |                  | (0 ABC, `#10` ACB, `#20` BAC), `#02` fast. Start with them and store what the user |
  |    |                  | changes. In picture viewers, `#40` advances after 500 frames.                  |

  On the full host, buffers used by slow calls such as `ValPanels`, `FnLoadAsset`, `FnSettings` and `FnFindLink`
  must fit in both the declared `Size` and the first chunk, `#8000`–`#A2FF`. An out-of-range buffer gives
  `ErrParameter`. `ValPanels` uses `PanelModeDrives` (1) when the drive list is open. The medium and letter fields
  still describe the file panels. Use `PanelsMode`, `PanelsCan` and the other offsets from `plugin.asm`.

  `FnInput` (26) edits a field in line 23. HL points at C prompt bytes followed by a space-padded B-byte field.
  E is the zero-based column to skip or `#FF` for none. The skipped column must precede the last field column.
  QHOST48 also rejects column 0. Edit and Break return `ErrCancelled`. The plugin waits for the answer key to be
  released and takes a pending repeat (`common/save-file.asm`). The converters and editor use this to offer
  a name before calling `FnCreate` (21). HL points to 14 bytes in the first chunk: flags, the 8+3 name, and a
  little-endian start address (TR-DOS P1). Use a nonempty name, pad both fields with spaces and use a short
  name without a path on FAT. `CreateHere` selects the active panel. Without it QC uses the other place,
  or the active place if `ValPanels.PanelsCan` has `PanelSinglePlace`. `CreateReplace` permits an existing
  name. Without it a taken name gives `ErrExists`. `CreateSized` supplies the final byte count in BC.
  Together with `CreateReplace` it can reuse an existing TR-DOS entry's sectors if the result fits. In
  that case `FnWrite` changes the original sectors immediately and discarding the draft leaves those writes
  on disk. On FAT `CreateSized` saves the source file under its own name. The full host returns `ErrNoMemory`
  if `Size >= #3E00`. QHOST48 uses the active esxDOS folder when `PanelCanWrite` is set.
  `FnClose` (23) publishes the file with E = 0 and discards it with E = 1. With E = 2 a BASIC program of
  65280 bytes at most gets the TR-DOS entry's START from HL (the program and its variables) and LENGTH from IX (the
  program). A folder and `QHOST48` return `ErrParameter` for it and keep the draft open for E = 0.
  `FnCreate` returns `ErrNotAllowed` (26) if the destination does not support creating files. `ValPanels`
  reports writable places in `PanelCanWrite` and `PanelOtherCanWrite`. Successful publication refreshes the
  destination panel on return. On 48K, `ErrDraft` from publication returns a recovery message in HL.

  `FnLoadAsset` (27, slow) loads an asset from the source that supplied the plugin, a FAT file beside it
  or a member of its SCL archive. For an SCL asset with an extension, put its first letter in the member's type
  and the next two in its START bytes, in name order. Store the exact byte length in LENGTH. HL points to the
  11-byte space-padded 8+3 name in the first chunk of the plugin. QC uppercases it.
  The name starts with a non-space character. Control codes, `./:*?` and backslash are invalid anywhere in it.
  D is the destination page below `ValPages`, and BC is the nonzero byte limit. On success HL and BC give the
  exact length, including zero for an empty file, and QC restores the page that was selected on entry.
  `ErrParameter` means an invalid argument or a file larger than BC or one page. `ErrRead` means a missing file,
  an invalid SCL member length or an I/O failure. QHOST48 returns `ErrUnknown`. Use a built-in asset
  if available, or end with an error as QReader does. Each extra asset needs a separate
  open and read, which adds to startup time, especially on a floppy or a Gotek stick.

  `FnSettings` (28, slow) reads or saves a named record in RAM disk D or CMOS. HL points to 14 bytes
  in the first chunk of the plugin, an uppercase, space-padded 8-byte name and 6 data bytes. BC = 0 reads, and
  B = 1 with C = 1..6 saves C bytes. HL returns the length on success. A failed read leaves the data unchanged.
  QC reads D before CMOS and can save to both. A store is shared by all plugins and keys use a 16-bit hash of
  the name. Use a distinct name for each record and keep a default for absent settings. `ErrParameter` means an
  invalid argument, `ErrEnd` a missing
  record, `ErrFull` a full store, `ErrWrite` a CMOS write that could not be verified, `ErrNotAllowed` no usable
  store or fourth overlay bank, and `ErrRead` a failed service code check. QHOST48 returns
  `ErrUnknown`. Use defaults and keep changes for the current run, as Snake does with its best score.

  `FnSector` takes the sector number (0…4095) in HL, 256…65280 bytes in BC in multiples of 256, and the first
  work page in D. The bytes fill consecutive work pages. E contains only `SectorWrite` and/or `SectorOther`
  (zero reads the active drive). Write all 16 sectors of track 0 in one call after the other tracks. This needs
  a drive panel and the fourth overlay bank. QHOST48 returns `ErrNotAllowed`.

  `FnWrite` with E = 0 appends 1…65535 bytes to a folder draft from consecutive work pages starting at D.
  `WriteOffset` starts at offset HL (0…16383) in page D. With E = 1, give BC = 256 and the number of a complete
  sector already written in HL. Sector corrections and TR-DOS appends use one window. Invalid arguments leave
  the draft open. TR-DOS rejects `WriteOffset` with `ErrParameter` and `WriteExtend` with `ErrNotAllowed`.
  With E = 0 or 1, D >= `#80` can select an aligned address at D×256 in the first chunk. QHOST48 accepts only
  E = 0, from page 0 or an aligned address within the declared Size. Do not pass a zero byte count.

  `WriteExtend` appends BC blocks of 512 bytes to a folder draft whose length is a multiple of 512. A Gotek stick
  skips the data writes and keeps the old bytes there. Other media get zeros and QC may clear work page 0.
  After extending, extend again or close the draft. Discard the draft on `ErrCancelled`.
  The C wrappers for sector transfers and the extension are `qcSector` and `qcExtend`.

  `FnFindLink` (29, slow) finds a local file in the active panel's folder. HL and BC give the
  link's address and byte count in the plugin's first chunk. E is 0 for cp866 or nonzero for UTF-8. QC strips the
  literal query or fragment delimiter and the text after it, decodes percent escapes and looks up a single file
  name of up to 255 decoded bytes. Latin and Cyrillic comparisons ignore case. UTF-8 input can contain ASCII
  and Cyrillic characters representable in cp866. Separators, URLs and directory names are unsupported.
  Native FAT checks the long name and the 8.3 alias. An invalid or missing name returns `ErrNotFound`
  and keeps the cursor and input in place. `ErrRead` reports a read or service check failure. Without the
  fourth overlay bank QC returns `ErrNotAllowed`. QHOST48 returns `ErrUnknown`.
  Each search replaces the previous result. Use `ReasonOpenLink` (12) only after a successful search.

  `FnFile` (31) works on a native FAT volume such as a Z-Controller card or Gotek stick. `FileHere` and
  `FileOther` return `ErrParameter` for the primary esxDOS card, a drive or tape. QHOST48 returns `ErrUnknown`.
  For a fileless `Name|U` plugin, use `FileOpen` with B = `FileReadOnly` (1) and IX at an absolute, NUL-terminated
  path. Save L as the handle, pass it in L to `FileRead` with IX at the buffer and BC its nonzero capacity,
  then check BC for the count read and call `FileClose`. `FileNew` (6) creates a new file for writing and
  returns `ErrExists` if its name is taken. Handle numbers are 0 and 1. The input file used by `FnRead` has
  its own handle. Close any `FnCreate` draft before using `FnFile`.
  `qcFileIO` takes IX together with HL, DE and BC and updates HL and BC on success only. See `plugin.asm`
  for the remaining operations and their errors.

  `FnPrompt` (33) prints a status or asks for confirmation on line 23. With `PromptYesNo` use at most 44
  characters so the question mark and `Yes No` fit. QHOST48 returns `ErrUnknown`.

  `ValFolder` (24) gives a path such as `/GAMES/TRD/`: `/` first and last (the root is `/` alone), 127
  characters at most. The names are 8.3, in capitals. On a card that QC reads by esxDOS's calls alone (an esxDOS
  version unknown to QC) they are as esxDOS gives them, long names included, so pass them on as they are. The file's
  own name is in the block at IX. For the tape's own file (`#R` rules) the folder is the tape's. `ErrParameter` means
  that the file has no folder (it is on a drive, in an image or in a tape) or the buffer is out of the plugin's memory;
  the buffer keeps its bytes. In `ValPanels` G identifies a Gotek stick. S also covers hard disks and SD cards.
  QHOST48 returns `ErrUnknown`.

  `Get ValTag` (41, slow) checks the tag published by a driver. HL has its first two uppercase characters
  (`ld hl,"N"|"G"<<8`), E the third. Pad short tags with spaces. L returns 1 if the tag is present, 0 otherwise.
  `GS` also matches `NGS`. For the built-in INI tags `#ATM`, `#ETS`, `#GMX` and `#ESX`, inspect
  `ValMachineCaps` or the current environment separately. H has `TagRescan` when the installer is available,
  `TagStorage` when the external slot is occupied, and `TagFixedStorage` when an ordinary storage driver owns it.
  A device can publish a tag while a different driver owns the slot. C = `TagPanelExternal` when the active
  panel uses that slot. QHOST48 returns `ErrUnknown`.

  When `TagRescan` is set, `ReasonRescanDrivers` (13) reruns detection and releases tagged storage. Ordinary storage
  stays installed. Exit with `ReasonRescanDrivers | RescanStorage` to allow a ready tagged driver to take an ordinary
  driver's slot. Use the flag only after the user explicitly selects the new device and a read confirms it works.
  If the slot is free after the tagged scan, the flag also lets QC try the `|S` rules for ordinary storage. QC
  rereads panels on a replaced volume. Use `ValTag` for queries.

  `FnReadRam`, `FnGotekSelect`, `ValRomRam`, `ValRamDisk`, `ValTapeTail`, `ValMount` and the reasons that go with them
  serve the kit's own runners and may change with any QC. Other plugins should not use them.

  See `plugin.asm` for all codes, including reserved ones.
- `RET` finishes the plugin. To say anything else, jump to `#5B81` with A = 1 ("not mine": QC tries the next plugin,
  then opens the file itself; leave the window at `#C000` as you got it, the next plugin gets it), A = 2 (the next
  file, as Enter in QC's viewers), A = 4 (an error: put the address of your message in your memory, from `#8000` on,
  up to 50 characters ended by 0 or by a character with bit 7 set, to `ValError` first), A = 5 (the file is a text:
  QC's text viewer shows it as its key `V` does, the file itself, any length, a packed one unpacked) or A = 6 (the
  data in your pages are a file of another kind, a detector's or an unpacker's answer, laid as a file: its first 16K
  at `#C000` of page 0, its 16 KiB block k in page k; first write their extension, 3 characters, to the block at
  IX+8 and their length, 1 to `ValPages` times 16384 and 65535 at most, to IX+11 (3 bytes); QC then runs its plugins
  for them as for a file of that extension and length, the pages as you left them, the block's byte at IX+14 2,
  `FnRead` answering `ErrEnd` (21). If no plugin takes those data, QC resumes the original file's handler). A = 12
  (`ReasonOpenLink`) sets the panel cursor to the file found by `FnFindLink` and opens it as Enter would. A = 14
  (`ReasonRun`) runs the plugin named in the block: write its name to IX+0 (8 characters, spaces past its end), the
  key it is told as pressed to IX+8 (0 for Enter), 1 to IX+9 if it needs no file, else 0, and to IX+10 a number from
  1 to 255. If that plugin answers "not mine", QC starts `Menu` with this number at `plugin.ListRefused`: the way is
  made for the menu. What QC gives `Menu` in the window in place of a file is described in `plugin.asm`, `List*`. A
  = 11 (`ReasonNotText`) ends an automatic text launch and skips to the next file, as described under `ValLaunchKey`
  above. An unknown value ends the plugin.
- On the way back QC sets IM 1 again, so a plugin may use IM 2. The border turns black.
- QC's panels come back from its copy of the screen when the plugin left the copy alone. Without the copy QC goes by
  bit 4 of the header's flags, `plugin.FlagCovers`: set, for a screen over the
  panels (a picture, an animation), QC draws the panels again whole; clear, it draws again only what a player's
  screen takes, its pixels and colours: the info panel's bottom (lines 19–21, cells `plugin.InfoCell` to 31), line 22
  and line 23. `InfoCell` is 26.

Create the `mine` folder at the repository root and save the example as `mine/mine.asm`. It displays a
6912-byte screen until a key is pressed. Includes are relative to the source file. Run `just build`
from the repository root. Copy `out/MINE` to `/SYS/QC/PLUGINS/MINE` and add
`Mine:6912|V;Screen viewer` to `/SYS/QC/PLUGINS/USER.INI`. Press V on a 6912-byte `.SCR` file.
For a PC-only check, use `TestMine` from the test example below.

```
        device ZXSPECTRUM128
        include "../plugin.asm"

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0,0 ;memory from #8000; a viewer over the panels
        ld hl,#C000
        ld de,#4000
        ld bc,6912
        ldir
wait
        halt
        ld a,plugin.FnKey
        call plugin.Call
        jr z,wait
        ret
codeEnd
Size    equ codeEnd-plugin.At+96 ;96 bytes of stack: QC's functions, the ROM's interrupt
        savebin "MINE",plugin.At,codeEnd-plugin.At
```

The picture covers the panels, so the header uses `plugin.FlagCovers` (flag bit 4). This plugin is
small and leaves page 7 alone, so QC's copy of its screen stays whole and the panels come back from it; were the copy
gone, the flag would make QC draw the panels again whole. A player that leaves the rest of the panels, as the
kit's do, gives 0 there.

`hello/hello.asm` is an example to begin your own plugin with: it shows the file's name and waits for a key. Copy it to
`mine/mine.asm`, change the name in `savebin`, and `just build` makes `out/MINE`. The example itself isn't in QC's kit.

## Writing a plugin in C

A plugin can also be written in C with SDCC, version 4.2 or newer. The recipes `build-c` and `build-c-kit` and
the tests that rebuild a C plugin use SDCC. The examples have been checked with SDCC 4.6.0.
Ordinary builds take the C binaries included in the repository. Snake is a complete game in C (`snake/snake.c`),
with a 2949-byte binary.

`hello` is written both ways, to compare:

|                       | `hello/hello.asm` | `hello/hello.c` |
|-----------------------|-------------------|-----------------|
| lines of the source   | 59                | 34              |
| the file              | 95 bytes          | 199 bytes       |
| memory with the stack | 242 bytes         | 361 bytes       |

Install SDCC with `brew install sdcc` on macOS or `sudo apt install sdcc` on Debian and Ubuntu. For Windows take the
installer from https://sdcc.sourceforge.net. If `sdcc` is not in `PATH`, give its full name in `SDCC`. Use the
Z80-enabled distribution with `sdasz80`, `sdar`, and `sdcc` in the same directory.
Some library calls need SDCC's library sources so the build can compile them without IY. The build also needs Go 1.26
or newer. From this repository's root, rebuild all C examples, Hello alone, or Snake alone:

```sh
just build-c
just build-c out/c hello
just build-c out/c snake
```

The results are `out/c/HELLO` and `out/c/SNAKE`. `just build` uses the shipped `snake/SNAKE`; to replace it with
your C build, use `just build-c-kit snake` and then `just build`.

Your own plugin in five steps:

1. Make the folder `minec` with `minec.c` in it. The names are the same, 8 characters at most. Start from
   `hello/hello.c`. The build supplies the include path for `plugin.h`. If the folder has Go tests,
   keep the Go build constraint at the start of the C file.

   ```c
   //go:build ignore

   #include <string.h>

   #include "plugin.h"

   pluginHeader(KindUnset, 0, 0, 0, 0, 160);

   int main(void)
   {
   	char line[51]; // characters in a line of QC's font

   	// the whole bottom line, so nothing of QC's is left in it
   	memset(line, ' ', sizeof line);
   	// the file's name and extension
   	memcpy(line + 1, "File:", 5);
   	memcpy(line + 7, qcFile->name, sizeof qcFile->name);
   	memcpy(line + 16, qcFile->extension, sizeof qcFile->extension);
   	// line 23 from its left edge
   	qcPrint(23, 0, line, sizeof line);
   	// its colours: bright white on black
   	memset((char *)0x5AE0, 0x47, 32);
   	// wait for a key, looking once a frame
   	while (qcKey() == 0)
   		qcFrame();
   	return ReasonEnd;
   }
   ```

2. Fill in `pluginHeader` with the kind, flags, required machine functions, devices and pages, and stack size.
3. Build it with `just build-c out/c minec`, or `go run ./common/c/build minec` without `just`. The result is
   `out/c/MINEC`, with its symbols and the linker's map beside it.
4. Copy `MINEC` to `/SYS/QC/PLUGINS` and add a rule to `USER.INI`, for example `MineC|U*;My first plugin`.
5. Press U on a file in QC and pick the plugin.

`common/c/plugin.h` declares the calls and has the names of `plugin.asm`. The section above describes what they do.
Functions that can fail return 0 or an error (`Err*`). `qcLoadAsset` copies the name and updates the caller's length
only on success. `qcLoadSettings` also returns `ErrEnd` for a stored record of a different length. `qcCall` invokes
a function by selector. For services that require a first-chunk buffer, put the entire buffer below `#A300` and
within Size. Variables follow the code, so check their addresses in a plugin larger than 8960 bytes.

Things to know:

- Uninitialised variables are zero at the start. `main` returns the reason, `qcExit` ends the plugin from any depth.
- The plugin's memory with the stack is 16128 bytes at most, and the build checks it. There is no heap and no files of
  C's own library. `printf` works through a `putchar` of yours but takes a lot of memory and compiles slowly. `qcPrint`
  is enough for most plugins.
- IY belongs to the ROM: its interrupt writes the system variables through IY 50 times a second, and with another value
  there it would spoil the plugin's or QC's memory. The compiler leaves IY alone. The parts of SDCC's library that use
  it are compiled again without it, and a plugin whose own `__asm` takes IY isn't built.
- Division, multiplication of large numbers, shifts by a variable and 32-bit numbers are slow. In a loop that must fit
  a frame keep few variables, prefer `unsigned char` and count down to zero.
- Put a sound or an exact delay in `__asm`: its time must not depend on the compiler. `beep` in `snake/snake.c` is
  such a function.

A plugin in C goes into the kit when it lies in its folder built, so `just build` needs no SDCC. In `snake` these are
the plugin `SNAKE`, its symbols `snake.sym`, and `snake.sums` with SDCC's version and the sums of the sources. `just
build-c-kit minec` puts them there for your plugin. After a change in such a plugin or in `common/c` (`plugin.h`,
`start.s`, `lib/`) build them again with `just build-c-kit`. Until then `just build` warns and the tests fail. If SDCC's
version is the one in `snake.sums`, the tests also build the plugin again and compare the bytes. Without SDCC the tests
that need it are skipped.

Put Go tests beside the source, with the folder name as their package. Use `testkit.Plugin(t, "MINE")` for the
assembled binary or `testkit.InC(t, "minec")` to build the C version for the test. The C file begins with
`//go:build ignore` and a blank line so Go leaves it to SDCC. For the assembly screen example, this is a complete
`mine/mine_test.go`. Use `just test -run '^TestMine$' -v`.

```go
package mine

import (
	"testing"

	"github.com/stretchr/testify/require"
	"qc/plugins/testkit"
)

func TestMine(t *testing.T) {
	screen := make([]byte, 6912)
	screen[0] = 0xA5
	host := &testkit.Host{Plugin: testkit.Plugin(t, "MINE"), File: screen, Name: "TEST.SCR"}
	require.NoError(t, host.Start())
	require.NoError(t, host.Run(3))
	require.Equal(t, screen, host.M.Bytes(0x4000, 6912))
	host.Key(' ')
	require.NoError(t, host.Run(3))
	require.Equal(t, testkit.ReasonEnd, host.Reason)
	require.Empty(t, host.Broken)
}
```

## Building

You need [Go 1.26 or newer](https://go.dev/dl/) and
[sjasmplus 1.24 or newer](https://github.com/z00m128/sjasmplus) with Lua support. Put `sjasmplus` in `PATH` or name
it with `SJASMPLUS`. The recipes use [just](https://just.systems) and a POSIX shell. They have been checked with
just 1.40 and 1.58. On Windows use Git for Windows' `sh`. Run the recipes from this repository's root.

```sh
just build
```

The build recreates `out/` with the plugins, `MENU.INI`, `USER.INI`, symbols, listings and SLD files. It builds
the three machine-specific readers and both font assets from the BDF files in `qreader/fonts/`. For a single
machine-specific reader with its font use `just build-qreadgmx`, `just build-qreadatm` or `just build-qreadts`.
Each puts its output in a separate subdirectory of `out/readers/`.

The main source of an assembler plugin is `<folder>/<folder>.asm`. The filename comes from `savebin`.
To build ViewGIGA directly, run:

```sh
mkdir -p out
sjasmplus --outprefix=out/ viewgiga/viewgiga.asm
```

The result is `out/VIEWGIGA`. Use an output directory to avoid a name collision on case-insensitive filesystems.
`just clean` removes `out/`.

`just test` rebuilds and runs unit tests. Go downloads the `go.mod` dependencies on the first run unless they
are cached. The test host in `testkit/` models the Spectrum, checks the plugin's output and return reason, and
checks that the plugin restores borrowed memory and uses the paging ports correctly. For example, run
`just test -run '^Test(Hello|KitGiga)$' -v` to select tests. Tests in C that rebuild a plugin require SDCC.

The tests can run with the test host's ROM stub. For tests that use the BASIC routines, set `PLUGINS_ROM` to your
16 KiB BASIC 48 ROM image to use it instead. Optional sample tests use these settings:

- `PLUGINS_MUSIC` is the root of a local sample collection for `TestPsgCorpus`, `TestMuzBase` and
  `TestMuzRejectsSt3`. The latter two name their relative fixture paths in `findtune/findtune_test.go`.
- `PLUGINS_SCA` is a directory of ZX-Art `.sca` samples for `TestKitScaCorpus`.
- `PLUGINS_FIXTURES` holds `PrObA_10.m` for `TestMuzTypeM` and `TestZx0Proba`. `TestMuzTypeM` also reads
  `files.scl` from it, with a `MINIRAVE.M` member. The public tree's other tests use their own fixtures.

Reference AY registers and output are in each plugin's `testdata/`. Use
`PLUGINS_GOLDEN=write just test -run '^TestKitFls$'` to update the selected references after an intentional
change. The music tests use One Man's modules (Optical Brothers, `playpt3/testdata`) and GIGA uses his
gigascreen picture (`viewgiga/testdata`).

`just coverage` measures which instructions the tests execute in each folder and plugin.
`just coverage playfls` lists the procedures and lines missed by the tests in that source folder.
Add Go test arguments after the folder to restrict coverage. Use `""` as the folder for a summary of the
selected tests.

## License

Quick Commander's code in this tree is under the [MIT license](LICENSE). The
[ZX0 decoder](unzx0/LICENSE), [PT Sans fonts](qreader/fonts/PT-Sans-OFL.txt) and
[PT Mono font](qreader/fonts/PT-Mono-OFL.txt) have their own licenses. See the source comments
for other credits and the MicroART character generator.
