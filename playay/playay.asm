; SPDX-License-Identifier: MIT (see LICENSE)
;
; AY, a QC plugin playing AY files (.ay, ZXAYEMUL: Z80 code with its music, mostly ripped from games; the format by
; Patrik Rak and James McKay, as Sergey Bulba's Ay_Emul plays it). A song gets the memory the format gives it, #5B00
; to #FFFF, as the format fills it (zeros, its blocks); QC is put away meanwhile and back after: its #5E00-#78FF in
; page 7 (#C000-#DAFF), the rest of its #5B00-#7FFF and its #BF00-#BFFF in the main screen's pixels (Kept), under
; attributes with the ink as the paper. On a Spectrum 48 with esxDOS the resident reloads the song from the card
; and hands the saved location back to the host on exit. The player runs from the screen (the resident, its top third on), past
; QC's functions while the song plays: its own keys, frames and view. The screen: the top two thirds an attributes'
; picture ("PLAYING AY SONG" in blue), the bottom third the view: the channels' volumes (lines 19..21, attributes),
; line 22 the format and the song's name, line 23 its author, the song's number of all, the time, the modes.
;
; As the format's player: init called (below #4000 not: the format's RET there), then each frame the interrupt routine
; (#4000 on, the interrupts on: tuneInterrupt) past the ROM's interrupt (IM 1; the system variables it writes kept round
; it); an interrupt of 0 the song's own IM 2 (none if its vector is in the ROM or its place 0 as init ends); one below
; #4000 none (init the music, the beeper's). Blocks below #4000 of the BASIC 48 ROM's bytes (the format's machine has
; RAM there) are skipped, others refused, as blocks in the screen and a stack below #5B00. Keys: p the pause and f fast
; (3 interrupts a frame; songs with an interrupt routine), l the looping (on: the song plays on; off: at the song's end,
; its length or 3 minutes, or init back, the next song, past the last the next file), 5 (cursor left) the previous song,
; 8 (cursor right) or Space the next, b from the beginning, Enter or 0 the next file, c nothing (the songs write the AY
; themselves), any other key (Edit and Break too) back to QC. l and f are QC's settings (plugin.ValMusic).
;
; Build: just build in the plugins' folder, or sjasmplus playay/playay.asm (writes the file AY).
        device ZXSPECTRUM128
        include "../plugin.asm"
        include "../common/ay-host.asm"

        module ports
AyRegister      equ #FFFD       ;the AY's register to write or read
AyData          equ #BFFD
MouseButtons    equ #FADF       ;a Kempston mouse's buttons, 0 pressed
        endmodule

StackRoom       equ 32          ;the image's start (QC's Get; its stack at plugin.At+Size)

        org plugin.At
        pluginHeader Size,plugin.KindPlay,plugin.FlagCovers,0,0,0

Start
        assert Start == plugin.Entry
        ld a,plugin.ValMachineCaps
        call plugin.Get
        jr c,checkHost
        bit 3,l
        jp nz,ay.Start
checkHost
        assert plugin.MachineDirectPaging == 1<<3
        ld hl,0
        ld a,ayHost.SaveState
        call plugin.Get
        jp nc,external.Start
        ld hl,unavailable
        ld a,plugin.ValError
        call plugin.Put
        ld a,plugin.ReasonError
        jp plugin.Exit
unavailable
        db "Plugin needs QC.",0

        macro ayError prefix?, last?
        db prefix?
        if AY_EXTERNAL
        db last?,0
        else
        db last?+#80
        endif
        endm

        module ay
AY_EXTERNAL = 0
        include "player.asm"
        endmodule
        module external
AY_EXTERNAL = 1
        include "player.asm"
        endmodule

CodeEnd
; Size: all the plugin may have, the song's #8000-#BEFF its memory (QC keeps its overlay's area, #A300 on, past a
; smaller plugin's: the second chunk's swap puts it away and back; QC's screen drawn again after)
Size            equ plugin.SizeMost
        assert CodeEnd+StackRoom <= plugin.At+Size

        savebin "PLAYAY",plugin.At,CodeEnd-plugin.At
