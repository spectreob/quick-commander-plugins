; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text editor for the 640x200 Scorpion GMX screen (ted/ted.asm, its screen ted/screen-gmx.asm).
        define GMX_EDIT 1
        define WIDE_EDIT 1
        include "../ted/ted.asm"
        savebin "TEDGMX",plugin.At,ed.Image-plugin.At
