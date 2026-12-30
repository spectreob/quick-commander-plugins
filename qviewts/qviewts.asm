; SPDX-License-Identifier: MIT (see LICENSE)
;
; Text and hex viewer for the TS-Conf 80x25 screen.
        define TS_VIEW 1
        define WIDE_VIEW 1
        define LATE_VIEW 1
        include "../qview/qview.asm"
        savebin "QVIEWTS",plugin.At,txt.ImageEnd-plugin.At
