# Quick Commander plugins

English | [Русский](README_rus.md)

This folder holds the sources of the plugins that come with Quick Commander 4.20, and the description of the plugin
interface for those who want to write their own. Each release's sources are published at
https://github.com/spectreob/quick-commander-plugins.

A plugin is a small program that QC runs on Enter or a hotkey. When it finishes, you are back in QC with
the same panels, the cursor on the same file.

## The plugins

| File    | Opens                                                                 | Source                   |
|---------|-----------------------------------------------------------------------|--------------------------|
| `ViewGiga` | gigascreen pictures (`.img`)                                          | `viewgiga/viewgiga.asm`, `common/` |
| `ViewBSC` | `.bsc` pictures with the border                                       | `viewbsc/viewbsc.asm`, `common/` |
| `ViewSCR` | ZX screens, ULAplus 6976, reduced Timex hi-res, 48K RAM dumps and fonts | `viewscr/viewscr.asm` |
| `ViewMC`   | multicolour 8x1 pictures (`.mlt`, `.mc`, Timex's `.scr`): on a Pentagon 16 columns exact, the rest near enough | `viewmc/viewmc.asm`, `common/` |
| `ViewAttr`   | attribute pictures (`.53c`, `.atr`): 768 attributes on a checkerboard | `viewattr/viewattr.asm`, `common/` |
| `ViewCHR`   | macroscreens (`.ch$`), gigascreens too, scrolled by the cursor keys   | `viewchr/viewchr.asm`, `common/` |
| `ViewMA` | MultiArtist and Stellar. Pentagon: MG1 exact in the centre, MG2/MG4/STL full-width | `viewma/viewma.asm` |
| `ViewRGB`   | tricolor pictures (`.3`, `.rgb`, `.brg`, 18432 bytes; packed `.888`), near enough | `viewrgb/viewrgb.asm`, `common/` |
| `ViewBMS`, `ViewBMA`, `ViewBMG` | 4-bit BMP (`.bmp`, no compression): TS-Conf 16 colours; ATM2/Baseconf EGA 320x200; GMX 640x200 in the Spectrum's colours; a larger one's middle | `viewbms/viewbms.asm`, `viewbma/viewbma.asm`, `viewbmg/viewbmg.asm`, `common/` |
| `ViewSCI` | SpecSCII artwork (`.sci`, FAT alias `.spe`) converted to a screen | `viewsci/viewsci.asm` |
| `PlaySCA` | screen animations (`.sca`)                                           | `playsca/playsca.asm`            |
| `PlayPT3`   | music: ProTracker 2 and 3, Vortex Tracker II (`.pt2`, `.pt3`, `.vt2`) | `playpt3/playpt3.asm`, `common/` |
| `PlaySTC`   | music: Sound Tracker (`.stc`)                                         | `playstc/playstc.asm`, `common/` |
| `PlayASC`   | music: ASC Sound Master (`.asc`)                                      | `playasc/playasc.asm`, `common/` |
| `PlaySTP`   | music: Sound Tracker Pro (`.stp`)                                     | `playstp/playstp.asm`, `common/` |
| `PlayGTR`   | music: Global Tracker 1.0 and 1.1 (`.gtr`)                            | `playgtr/playgtr.asm`, `common/` |
| `PlayPSC`   | music: Pro Sound Creator 1.00-1.07 (`.psc`)                           | `playpsc/playpsc.asm`, `common/` |
| `PlaySQT`   | music: SQ-Tracker (`.sqt`)                                            | `playsqt/playsqt.asm`, `common/` |
| `PlayPT1`   | music: Pro Tracker 1 (`.pt1`)                                         | `playpt1/playpt1.asm`, `common/` |
| `PlayFTC`   | music: Fast Tracker (`.ftc`)                                          | `playftc/playftc.asm`, `common/` |
| `PlayFLS`   | music: Flash Tracker (`.fls`)                                         | `playfls/playfls.asm`, `common/` |
| `PlayFXM`   | music: Fuxoft AY Language (`.fxm`)                                    | `playfxm/playfxm.asm`, `common/` |
| `PlayMYM`   | music: MYM tunes, packed AY register dumps (`.mym`)                   | `playmym/playmym.asm`, `common/` |
| `PlayPSG`   | music: 50 Hz logs of AY register writes (`.psg`)                      | `playpsg/playpsg.asm`, `common/` |
| `PlayAY`    | music: AY files, Z80 code with its music (`.ay`)                      | `playay/playay.asm`              |
| `PlayGS`   | music: MOD and WAV on a General Sound or a NeoGS (`.mod`, `.wav`)     | `playgs/playgs.asm`              |
| `FindTune`   | music in TR-DOS `C` files and tracker modules in `m` files            | `findtune/findtune.asm`            |
| `Pack`   | packs with ZX0 on Caps Shift+P and saves the result            | `pack/pack.asm` |
| `Unpack`   | unpacks ZX0 or Hrust on Caps Shift+U and saves the result       | `unpack/unpack.asm` |
| `UnHrust`   | packed files: Hrust 1 and 2 (`p_`), unpacked to their type's plugin   | `unhrust/unhrust.asm`, `common/` |
| `UnZX0`   | packed files: QC's ZX0 (`z_`), unpacked to their type's plugin        | `unzx0/unzx0.asm`, `common/` |
| `QView`   | Quick Viewer: texts QC's own check misses (long lines, UTF-8 in code) and hex dumps | `qview/qview.asm`            |
| `FindType` | checks a code file before text viewing | `findtype/findtype.asm` |
| `QViewATM` | 80x25 text on ATM Turbo 2+ and Baseconf | `qviewatm/qviewatm.asm` |
| `QViewGMX` | 80x25 text on the Scorpion with GMX | `qviewgmx/qviewgmx.asm` |
| `QViewTS` | 80x25 text on TS-Conf | `qviewts/qviewts.asm` |
| `ViewSPR`   | sprites on Symbol Shift+V                                           | `viewspr/viewspr.asm`      |
| `ViewAL`   | coloured text from ALASM 4.x sources                                 | `viewal/viewal.asm`        |
| `ViewBAS`   | BASIC 48 and 128 programs as a listing (V on a `B` file)              | `viewbas/viewbas.asm`            |
| `ViewZX`   | ZX-Asm 3.x sources as text (`.asm`, V on an `A` file)                 | `viewzx/viewzx.asm`          |
| `ViewXAS`   | XAS sources as text (`.xas`, `X` files)                               | `viewxas/viewxas.asm`            |
| `RunTape`   | tapes (`.tap`, `.tzx`) run with no esxDOS on Symbol Shift+R: laid in the pages, QC left, BASIC's `LOAD ""` | `runtape/runtape.asm`, `runtape/stub.asm` |
| `RunDisk`   | copies TRD and SCL to RAM disk D and runs programs from them | `rundisk/rundisk.asm` |
| `Ted`   | the minimal text editor on E: basic editing, texts of up to 16383 bytes, saves in the active panel | `ted/ted.asm`           |
| `TedATM`   | the editor on the ATM Turbo 2+ and Baseconf text screen, 80x25 | `tedatm/tedatm.asm`, `ted/screen-atm.asm` |
| `TedGMX`   | the editor on the GMX 640x200 screen, 80x25 characters | `tedgmx/tedgmx.asm`, `ted/screen-gmx.asm` |
| `TedTS`   | the editor in TS-Conf's text mode, 80x25 | `tedts/tedts.asm`, `ted/screen-ts.asm` |
| `Help`   | QC's help on H and F1: the keys of each panel and what they do | `help/help.asm`, `help/items.asm` |

`Get ValLaunchKey` (33) returns the code in L, 0 for Enter. H bit 0 (`LaunchAutoText`) is set on a file reached by
Enter from a text viewed by V: view it only if its content is a text.
`Put ValLaunchKey` sets the key for `ReasonKey` (7),
which runs its plugin on the same file. `ReasonAs` keeps the launch key and `ReasonNext` clears it.
`Put ValControls` (10) sets the key click from `ControlClick` in L.

QC 4.20 checks the header's machine and device masks before loading the plugin body; a plugin that doesn't fit gives
way to the next one for the file. `ValMachine` gives the model in L and clock interface in H.
`ValView` gets and sets text modes, `ValLook` gets the viewer's attributes, and `FnMouse` reads the mouse counters.
`ReasonPrevious` steps backwards in the catalogue or in marking order when files are marked.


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
(`common/approx.asm`); a BMP's middle (`ViewBMS`, `ViewBMA`, `ViewBMG`) has it in the screen's bottom right corner.

The SCA viewer loops full-screen frames or attribute frames over a fixed bitmap. `p` or the right mouse button
pauses or resumes, `f` shows it three times faster, `l` turns the looping off or on (off: the next file after the
last frame), `b` starts it again, Enter or 0 goes to the next file, other keys return to the panels; `f` and `l` are
QC's settings, the music players' too. Frames are read as needed from a floppy or FAT folder. Slow media can extend
the frame delays.

The music player `PlayPT3` plays ProTracker 3 and Vortex Tracker II modules, ProTracker 2 modules and TurboSound pairs
(Vortex Tracker's and Alone Coder's PT 3.7 TS) on two AYs. For a `.vt2` text module starting with `[Module]`, the plugin
returns `ReasonText` so Enter opens QC's text viewer. The player is Sergey Bulba's PTSPlay; the view (`common/`, shared
by the plugins) clears the two bottom lines and shows there the format, the name, the author and the modes, with the AY
analyzer and the position bar above them. Keys: `p` or the mouse's right button pause, `l` looping on or off, `f` fast,
`c` the order of the channels (ABC, ACB, BAC), `b` from the beginning, Enter or `0` the next file, any other key back to
QC. Five seconds of silence after a sound end the song as its loop point does with the looping off: the next file; with
the looping on the song starts again (a module that loops on an empty pattern or slows to a stop at its end; a quiet
start doesn't count). QC keeps `l`, `f` and `c` in its settings. `5`, `8` and Space (the `PlayAY` player's songs) do
nothing here: the players share one set of keys (`common/keys.asm`), and a key of it that a player has no use for does
nothing, so no key leaves one player and changes a mode in another. Letters work with Caps Shift as well. A TurboSound
pair longer than 16K (its first module 16K at most, its second 16K less the first one's length's low byte) plays on two
AYs where the plugin has a second page (`common/pages.asm`: its second module read there; not on a 128K, which plays the
first module alone); a pair already in the pages (an unpacker's data, reason 6) gives its tail and its second module
from there (`common/move.asm`).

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
the file's first 25K, is refused. A beeper song plays inside its init and stops only if its own code reads the keys; the
player's keys work when the song's code gives it back control, a hung song stops at Reset alone. A song that writes over
the screen where QC lies meanwhile (about 1.5% of ZX-Art's) can't give QC back: the player says so and resets the
computer at a key.

The `PlayAY:ay,a` rule also accepts files whose TR-DOS type is `a`. Some PC tools use that type when
copying a .ay file to a TR-DOS image. A file with a different signature passes to the next candidate.

The music player `PlayGS` plays 4-channel MOD modules (`M.K.`, `M!K!`, `FLT4`, `4CHN`) and WAV sounds (PCM, 8 or 16
bits, mono or stereo) on a General Sound or a NeoGS: the card's own player plays them, the plugin loads the file into
the card (16K at a time; a WAV as the card's sample, its 8 high bits, a stereo sound's channels mixed, its note by the
rate) and starts it. The kit assigns .mod and .wav to it. With no card answering, the file goes on to QC. A file over
the card's memory (a WAV's 8 bits mono) and a WAV whose sound starts past the file's first 16K are refused at once. Line
22 shows the module's name (none, and a WAV: the file's), line 23 the card and at its right in a load "Loading NN%" (the
share sent to the card, after each 16K), then "Preparing" as the card readies the file. Line 21 shows a MOD's position
and progress within its current pattern. Cards with note and volume replies also show 31 note bands on lines 19 and 20.
If row queries are unavailable, the bar shows the order alone. For WAV, line 21 estimates the time from the samples sent
to the card and lines 19 and 20 show peaks from the last 3.1 seconds, newest on the right. A WAV with more than about 17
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
about 0.2 s for 16K, 0.35 s and a few reads for 40K (on a 128K the file's first 16K read again at the end).

In files of type `m`, `s`, `a`, `p`, `Y` and `C`, the detector also recognizes ASC, STC, STP, PSC, PT1 and SQT
modules at the start of the file. It identifies Fast Tracker by `Module: ` and leaves the rest to `PlayFTC`. ASC, STC
and STP modules can also follow their own compiled player at the start of the file. For type `C` these checks
follow the ProTracker and Vortex Tracker II search. SQT TurboSound pairs go on whole if they fit in the plugin pages.

The transparent unpackers `UnHrust` and `UnZX0` give a packed file's data on to the plugins of its own type. QC's Caps
Shift+P packs a file of type `Y` into one of type `z`, start `_Y` (on FAT the extension `Z_Y`); QC 3.11's `h` (Hrust)
gave type `p`. The kit uses `UnHrust:p,p_` and `UnZX0:z_`. Files of TR-DOS type `p` alone (some disks' packed texts and
pictures) hand their unpacked data over as type `C`. The plugin unpacks the file into its pages as a file (its first 16K
at `#C000`, its 16K k in page k) and gives the data to QC as a file of type `Y` of their length (reason 6): a packed
module `SONG.P_M` goes on to `FindTune`, then to `PlayPT3`. `UnHrust` reads Hrust 2 (`hr2`, packed or stored) and Hrust
1 (`HR`) blocks up to 65 535 bytes, in 13K portions from a drive or FAT folder. `UnZX0` reads ZX0 streams in 14K
portions from the same sources. Elsewhere the first window can supply up to 13 914 bytes for `UnHrust` or 14 585 for
`UnZX0`. The data fit as many pages as QC gives the plugin: 16K on a 128K with resident overlays, 48K on a 128K with
overlays on a card, up to 65 535 bytes with four pages or more. Data past the pages, a broken stream or no type (`P_`)
go on to QC, whose viewers unpack big files themselves. A module of 16K unpacks from memory in about 0.3-0.4 s with ZX0,
0.4-0.5 s with Hrust 2, 0.6-0.7 s with Hrust 1. Other packers (`.tar`, `.gz`, `.xz`) come the same way: a plugin keyed
by the packer's extension giving the data on as a file of their own type.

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
viewer. Press Caps Shift and Symbol Shift together (Extend), let one go, then press S to save under another name, D to
delete the cursor's line, F to find a text (QC's field asks for it, the last one in it; Latin letters in either case;
Extend, F and Enter again find the next one), G to go to a line by its number, C to switch the coding (DOS or UTF-8,
told when the text opens and shown on the status line; the file's bytes kept), R to type Cyrillic (the JCUKEN
layout over the Latin keys; х, ъ and ё also at Symbol Shift+Y, U and X; `;` and `:` at Symbol Shift+4 and 6) or H for
help (any key closes it); Extend again leaves the menu. Graph (Caps Shift+9) saves into the same file, asking a new
text's name. S offers the edited file's name in the active panel and asks before replacing another file. Saving needs
two working pages. A UTF-8 text is shown in cp866 by the text viewer's table (`common/utf8-signs.asm`) and the cursor,
Delete and the column go by its characters; a typed Cyrillic letter is written in the text's coding. On the Spectrum's
screen a character QC's font lacks (pseudographics) is `?`, Ё and ё are Е and е. Edit or Break returns to QC and asks to
save a changed text first. The rule is `Ted|E*`. Enter still views the text.

`TedATM` uses the same source as `Ted` with its screen `ted/screen-atm.asm`: on ATM Turbo 2+ and ZX-Evolution
Baseconf with native TR-DOS the 80x25 text screen (rows 0..22 the text, 23 the status line, 24 the keys; the cursor its
cell's colours swapped), as `QViewATM` shows texts (`common/atm-text.asm`). Its tagged E rule precedes `Ted`. QC's
bytes of the text lanes go back before QC's question of the name and at the end.

`TedGMX` is the same editor on Scorpion GMX's 640x200 screen (`ted/screen-gmx.asm`, as `QViewGMX`): 80x25 characters in
the ATM Turbo 2 font (`qviewgmx/font.asm`), the video planes paged in at #C000 for a row (`common/gmx-planes.asm`). Its
tagged E rule precedes `TedATM`; QC's question of the name and QC after it on the Spectrum's screen.

`TedTS` is the same editor in TS-Conf's text mode (`ted/screen-ts.asm`, as `QViewTS`): 80x25, the font put in the font's
page, the text page mapped at #C000 for a row. Its tagged E rule comes first among the editors in the kit; QC's question
of the name and QC after it on the Spectrum's screen.

`QViewATM` uses the same source as `QView`. On ATM Turbo 2+ and ZX-Evolution Baseconf with native TR-DOS, it uses the
hardware 80×25 text screen with keyboard controls. Its tagged rules precede `QView`.
QC skips its body on other machine families. ATM1, ATM with esxDOS, and data handed over in consecutive
pages use `QView`. Scorpion with GMX and TS-Conf have their own viewers, `QViewGMX` and `QViewTS`.

The GMX and TS-Conf text viewers share the standard MicroART ATM Turbo 2 character generator (SGEN.ROM),
reordered to CP866 in `qviewgmx/font.asm`. [ROM image](https://speccy4ever.speccy.org/rom/SGEN.ROM). The font is not
covered by the kit's MIT licence: MicroART released ATM Turbo's firmware and work for free use
([MicroART](https://microart.ru/dopolnitelno/novosti/novosti/atmturbo-30-let/)).

## Installing

Quick Setup's T, Z and G install the kit in `/SYS/QC/PLUGINS` with QC. You can also copy the kit's
`sdcard/SYS/QC/PLUGINS` folder there on an esxDOS or Z-Controller card or a Gotek stick. Keep your rules in
`USER.INI`. Quick Setup creates a starter file if needed, keeps an existing one and replaces the kit's `MENU.INI`.

QC takes the first source with rules. It looks on the esxDOS card, the Z-Controller card and the Gotek stick, in
that order. It then checks `QPLUGINS.SCL` on RAM disk D or a floppy shown in a panel, the active panel first.
On disk the archive contains `MENU.INI` and the plugin files, whose TR-DOS type is a space. QC's disk has the
complete archive. Without an INI file QC has no plugins to select.

## Rules and keys

Each rule is on a line of its own.

```text
Name[#TAG][:keys][|hotkeys][;text]
QView:log|V;Read a log
ViewRGB:rgb,.888,18432|V;Tricolor viewer
Help|H;Quick Commander help
```

- `Name` is the plugin's file name, 1 to 8 characters. A tag may follow: `#VTS` for TS-Conf's video modes, `#VATM`
  for ATM's (ATM Turbo 2+ and Baseconf with native TR-DOS), `#VGMX` for GMX's (the machine's functions, as the
  header's function mask has them) and `#ESX` for esxDOS. A line with an unknown or unsuitable tag is skipped. On QHOST48 the only supported tag is `#ESX`; the plugin must also
  meet the host's header requirements.
- Enter uses the comma-separated keys after `:`. An extension may start with a dot (`txt` or `.txt`).
  Use the dot for a numeric extension such as `.888`. A bare decimal number in 1–65535 is an exact byte
  length. FAT uses the short name's extension. TR-DOS uses its three-character extension or one-letter
  type. For a packed `X_Y` file the key is `X_`.
- Hotkeys after `|` are also comma-separated. `V` uses that line's Enter keys, `V*` works on any file,
  `V-ext` uses only that extension (including a numeric one, such as `V-888`), and `V-` applies to tape
  blocks. Prefix a key with `^` for Caps Shift or `#` for Symbol Shift. QC commands have priority.
  A bare hotkey on a line with no Enter keys can run without a file. H and F1 use such an H rule
  (`Help|H` in the kit). `H*` needs a file.
- A semicolon starts the description or a whole-line comment. Blank lines are ignored, as are spaces
  and tabs outside the description. Lines may end with CR, LF or CRLF. Matching is case-insensitive.
  The menu shows the name and description as written.

QC reads `USER.INI` before `MENU.INI`. The first matching rule is tried first. If the plugin declines,
QC moves to the next matching rule, then falls back to its own handler when the list runs out.
A plugin may appear on several lines. Put more specific rules above broad ones.

To install a third-party plugin, copy its binary into `/SYS/QC/PLUGINS` and add a rule to `USER.INI`.
For a plugin saved as `ViewLog`, `ViewLog:log|V;Log viewer` opens .log files on Enter or V.
U or F2 shows the matching plugins in name order, with the description from the rule under the list.
The cursor starts on Enter's first candidate when there is one.

## Writing a plugin

`plugin.asm` has the interface's names and the `pluginHeader` macro. In short:

- The plugin is loaded at `#8000` and starts at `#8009`, right past its header. The header is 9 bytes: `"QCP"`, the
  interface version (the oldest one with all the plugin uses; QC 4.20 gives 1), flags, a word `Size` with its memory
  from `#8000`, including code, data and stack (up to 16128 bytes), the function mask and the device mask. QC gets the
  menu name and description from INI. In the source `pluginHeader` writes the header; the code follows it
  (`plugin.Entry`). QC swaps `Size` bytes plus its 256-byte fast resident. A plugin of 8960 bytes or less also leaves room for a copy of QC's screen. Within `#8000`–`#BEFF`,
  write only to the declared memory.
- The flags: bit 0 `plugin.FlagPacked` (the builder's), bits 1–3 the kind (`plugin.KindView`, `KindPlay`, `KindRun`,
  `KindEdit`, `KindConvert`, `KindDetect`; 0 not told), bit 4 `plugin.FlagCovers` (a screen over QC's panels, see the
  way back below), bit 5 `plugin.FlagTurbo` (request turbo on entry until exit). Bits 6 and 7 are zero.
- The function mask (`plugin.CapsAt`) names the machine's functions the plugin needs, `ValMachineCaps`' bits: 0
  `MachineAtmVideo` (ATM's video modes), 1 `MachineGmxMemory`, 2 `MachineGmxVideo` (GMX's video modes), 3
  `MachineDirectPaging` (the plugin pages memory itself: `PageIn`, `BankIn` or the paging ports), 4 `MachineTsVideo`
  (TS-Conf's video modes), 5 `MachineSecondScreen` (page 7: `FnPage7`, `FnScreenSecond`); 0 for none. A host runs the
  plugin only where it has all of them. On 48K with esxDOS, `QHOST48.BIN` gives none: it runs the plugins with a zero
  function mask on a card folder's file (Enter and V from INI, H from a fileless H rule) with one file window and one
  screen. Exiting reloads QC.
- The device mask lists the requirements, all of which must hold. Bits 0–5 are `plugin.DeviceMouse`, `DeviceEsxdos`,
  `DeviceTape`, `DeviceDivmmc`, `DeviceZc` and `DeviceGotek`. Bit 6 (`DeviceNoEsxdos`) requires QC to run without
  active esxDOS, including on machines with a DivMMC where QC uses its own FAT. Bit 7 is zero. Zero means no
  requirements. A failed requirement skips the plugin before the body is loaded.
- A packed plugin on disk keeps its header as it is, with bit 0 of the flags set, and then the forward ZX0 stream of
  the rest of the image. QC reads the kind, the masks and `Size` without unpacking, unpacks at `#8009` and clears bit 0
  in memory. The kit packs every plugin whose ZX0 image saves at least one 256-byte sector. For images spanning
  two chunks, the stream starts with a long literal covering the first chunk. QC reads those bytes directly and resumes
  unpacking in the second chunk. Reserve uninitialised work buffers after the last byte saved to disk, within `Size`.
  Initialise their contents when the plugin needs a known value.
- On entry the first 16K of the file (or all of it if it's shorter) is at `#C000`. IX points to the file's block: the
  name (8 bytes), the extension (3) and the length (3 bytes); then a byte that is 1 when the file is on the esxDOS card
  and esxDOS's current folder is the file's, 2 when the file is in the plugin's pages already (reason 6's data: its 16K
  k in page k, no `FnRead`), and a reserved byte, 0. SP is at the end of the plugin's memory, interrupts are on in IM 1,
  the BASIC 48 ROM is paged in, IY is `#5C3A`.
- When that byte is 1, the plugin may read the file itself through esxDOS: `RST 8` with the name in IX, as any program
  does, the DivMMC port left alone.
- The plugin may use its own memory, the screen and the second screen (page 7, `#C000`-`#DAFF`).
- Memory from `#5B00` to `#7FFF` is QC's, and so is `#BF00`-`#BFFF` past the plugin's memory. You may borrow it,
  with interrupts off from `#5B00` to `#5CFF` (the ROM's interrupt writes the system variables), if you put it back
  before you call QC or leave. With `#5B00`-`#5BFF` and `#7F00`-`#7FFF` back first, `FnPage` and `FnPage7` work
  before the rest is back: take back what you put away in other pages. One write there needs no putting back: `#FF` to
  `#5C00` and `#5C04` frees the ROM's two key slots (`KSTATE`), as QC does, so the next press is a new key, not a
  repeat.
- QC's resident has five fixed points, the only addresses QC promises:

  | Address | Name   | What it does                                               |
  |---------|--------|------------------------------------------------------------|
  | `#5B80` | `End`  | the end: a plain `RET` of the plugin comes here            |
  | `#5B81` | `Exit` | the end with the reason in A                               |
  | `#5B84` | `Call` | function A, its parameters in HL, DE, BC                   |
  | `#5B87` | `Get`  | value A to HL                                              |
  | `#5B8A` | `Put`  | value A from HL                                            |

  `Call`, `Get` and `Put` return CF = 1 on an error, its code in A: 1 unavailable function, value
  or access direction, 2 a wrong parameter, 3 QC's memory is not in place (the plugin took it), 20 the
  medium failed (or QC can't read its files for plugins), 21 past the file's end or the file is already in the pages.
  `FnPrint` may change BC′ and DE′. Other fast calls preserve the shadow set. Slow calls may change all four pairs.
  Reserved `Call` and `Get` selectors can take the slow path and return `ErrUnknown`.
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

  `FnKey` spoils BC, DE and HL, `FnPrint` spoils BC; the others keep them.
  `FnRead` swaps the plugin out to read and back, sets IM 1 and spoils DE. The last page read stays selected.
  A read into plugin memory keeps the current page. The whole request, rounded to blocks, must fit in the pages
  below `ValPages` or within the declared memory, away from the stack and active code. The last block is padded with
  zeros past EOF and counts in the returned HL. Both destinations work on floppy and in SD and Gotek folders.
  Since QC 4.20, both destinations also work in TRD, SCL, TAP and TZX folders and in esxDOS tape-in.
  An attached TAP supports arbitrary offsets and keeps the position used by LOAD.
- Values (`Get`, `Put`):

  |  A | Name             | What it is                                                                       |
  |----|------------------|------------------------------------------------------------------------------------|
  |  0 | `ValVersion`     | the interface version QC gives (1 in QC 4.20), `Get` only                        |
  |  1 | `ValError`       | the address of the plugin's error text, `Put` only                               |
  |  2 | `ValPages`       | the plugin's pages for `FnPage`, at least 1, `Get` only                          |
  | 10 | `ValControls`    | `Get`, fast in 4.20: QC's controls and their settings, bits of L: 1 a |
  |    |                  | Kempston mouse (ports `#FADF` the buttons, 0 pressed, `#FBDF` X, `#FFDF` Y), 2 its |
  |    |                  | buttons swapped (the left one in bit 0, as on the ZX-Evolution; else the right   |
  |    |                  | one), 4 the keys' click on, 8 a PC keyboard read; H 0                            |
  | 20 | `ValLongName`    | `Get` alone, slow: the file's long name copied to the plugin's 256 bytes at HL (in |
  |    |                  | QC's font's codes, a 0 after it); HL its characters, 0 none (a drive's file)     |
  | 23 | `ValPanels`      | `Get` alone, slow: QC's mode and panels, 12 bytes to the plugin's buffer at HL, BC |
  |    |                  | their length: the mode (0 the file menu, 1 the main menu, 2 run by a command, no     |
  |    |                  | panels), the active panel's medium                                               |
  |    |                  | (0 a drive, 1 a folder of the card or the stick, 2 an image, 3 the tape) and its   |
  |    |                  | letter (A-D, S, G, T), its cursor's file, its files and the marked ones (words), the |
  |    |                  | other panel's medium and letter, what QC can do there (`PanelCan*`: mount an image, |
  |    |                  | a tape, run a file, an SD card found, the tape's panel; `Panels*` in `plugin.asm`)   |
  | 30 | `ValMusic`       | QC's music settings, `Get` and `Put`: `#40` no loop, `#30` channel order         |
  |    |                  | (0 ABC, `#10` ACB, `#20` BAC), `#02` fast. Start with them and store what the user |
  |    |                  | changes. In picture viewers, `#40` advances after 500 frames.                  |

  `FnInput` (26) edits a padded field in line 23. HL points at C prompt bytes followed by a B-byte field. E is
  the skipped column or #FF. Break returns `ErrCancelled`. The answer's key may still be held on return: the
  plugin waits for its release and takes a pending repeat (`common/save-file.asm`). The converters and editor
  use this to offer a name before calling `FnCreate` (21). Its 14 bytes are flags, the 8+3 name, and a
  little-endian start address. `CreateHere` selects the active panel. `CreateReplace` permits replacing an
  existing name after the new file is complete. Without it `FnCreate` returns `ErrExists` for a taken name.
  `FnCreate` returns `ErrNotAllowed` (26) if the destination does not support creating files. `ValPanels`
  reports writable places in `PanelCanWrite` and `PanelOtherCanWrite`.

  See `plugin.asm` for all codes, including reserved ones.
- `RET` finishes the plugin. To say anything else, jump to `#5B81` with A = 1 ("not mine": QC tries the next plugin,
  then opens the file itself; leave the window at `#C000` as you got it, the next plugin gets it), A = 2 (the next file,
  as Enter in QC's viewers), A = 4 (an error: put the address of your message in your memory, from `#8000` on, up to 50
  characters ended by 0 or by a character with bit 7 set, to `ValError` first), A = 5 (the file is a text: QC's text
  viewer shows it as its key `V` does, the file itself, any length, a packed one unpacked) or A = 6 (the data in your
  pages are a file of another kind, a detector's or an unpacker's answer, laid as a file: its first 16K at `#C000` of
  page 0, its 16K k in page k; first write their extension, 3 characters, to the block at IX+8 and their length, 1 to
  `ValPages` times 16384 and 65535 at most, to IX+11 (3 bytes); QC then runs its plugins for them as for a file of that
  extension and length, the pages as you left them, the block's byte at IX+14 2, `FnRead` answering `ErrEnd` (21).
  If no plugin takes those data, QC resumes the original file's handler). Other values are reserved. An unknown
  value ends the plugin.
- On the way back QC sets IM 1 again, so a plugin may use IM 2. The border turns black.
- QC's panels come back from its copy of the screen when the plugin left the copy alone. Without the copy QC goes by
  bit 4 of the header's flags, `plugin.FlagCovers`: set, for a screen over the
  panels (a picture, an animation), QC draws the panels again whole; clear, it draws again only what a player's
  screen takes, its pixels and colours: lines 19–21's columns 24–31, line 22 and line 23.

The smallest useful plugin shows a file as a screen until a key is pressed:

```
        device ZXSPECTRUM128
        include "plugin.asm"

        org plugin.At
        pluginHeader Size,plugin.KindView,plugin.FlagCovers,0,0 ;memory from #8000; a viewer over the panels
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
        savebin "SCR",plugin.At,codeEnd-plugin.At
```

Its picture covers the panels, so its header has `plugin.FlagCovers` (flag bit 4). This plugin is
small and leaves page 7 alone, so QC's copy of its screen stays whole and the panels come back from it; were the copy
gone, the flag would make QC draw the panels again whole. A player that leaves the rest of the panels, as the
kit's do, gives 0 there.

## Building

The sources are for sjasmplus (version 1.24 or newer: in `PATH`, or named by `SJASMPLUS`). With `just` installed, in
this folder:

```
just build
```

writes the plugin files into `out/`, along with symbols, listings and SLD files. A plugin uses a folder with
its main `<folder>.asm` file (for example `playfls/playfls.asm`), related sources and tests. The binary name comes from
its `savebin` (`PlayPT3` in `playpt3/playpt3.asm`), and its launch rules come from INI. `common/` holds shared code
and `testkit/` holds the test support. With sjasmplus alone, `sjasmplus viewgiga/viewgiga.asm` writes the compiled
plugin into the current directory.

`just test` builds the plugins and runs their tests (Go 1.26 or newer). The Spectrum model and plugin interface
host are in `testkit/`. Tests check the output, return reason and, for music plugins, the AY registers frame by
frame. The host checks that plugins restore borrowed memory and use the paging ports as the interface allows.
The test modules and reference registers are in each plugin's `testdata/`. Use `PLUGINS_GOLDEN=write just test`
to renew the reference files after an intentional change. The music viewer uses One Man's modules (Optical
Brothers, `playpt3/testdata`) and GIGA uses his gigascreen picture (`viewgiga/testdata`).

`just coverage` measures which instructions the tests execute in each folder and plugin. With a folder name,
as in `just coverage fls`, it reports the routines and lines missed by the tests.

## License

MIT, see `LICENSE`: use these sources freely, in your own plugins too.
