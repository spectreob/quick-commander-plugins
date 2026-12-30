; SPDX-License-Identifier: MIT (see LICENSE)
;
; E: ATM video mode. The host supplies the turbo bit.
AtmVideoMode
        ld bc,#FF77
        ld d,0
        ld a,plugin.FnTrdosOut
        jp plugin.Call
