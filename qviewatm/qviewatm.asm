; SPDX-License-Identifier: MIT (see LICENSE)
;
; Text and hex viewer for the 80-column ATM and BaseConf screen.
        define ATM_VIEW 1
        define WIDE_VIEW 1
        define LATE_VIEW 1
        include "../qview/qview.asm"
        savebin "QVIEWATM",plugin.At,txt.ImageEnd-plugin.At
