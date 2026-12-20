; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text editor for TS-Conf's text mode (ted/ted.asm, its screen ted/screen-ts.asm).
        define TS_EDIT 1
        define WIDE_EDIT 1
        include "../ted/ted.asm"
        savebin "TEDTS",plugin.At,ed.Image-plugin.At
