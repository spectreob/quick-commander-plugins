; SPDX-License-Identifier: MIT (see LICENSE)
;
; Text and hex viewer for the 640x200 Scorpion GMX screen.
        define GMX_VIEW 1
        define WIDE_VIEW 1
        include "../qview/qview.asm"
        savebin "QVIEWGMX",plugin.At,txt.ImageEnd-plugin.At
