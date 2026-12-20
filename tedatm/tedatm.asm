; SPDX-License-Identifier: MIT (see LICENSE)
;
; The text editor for the 80-column ATM and Baseconf screen (ted/ted.asm, its screen ted/screen-atm.asm).
        define ATM_EDIT 1
        define WIDE_EDIT 1
        include "../ted/ted.asm"
        savebin "TEDATM",plugin.At,ed.Image-plugin.At
