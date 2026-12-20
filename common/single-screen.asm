; SPDX-License-Identifier: MIT (see LICENSE)
;
; Z and NC on a Spectrum with the single-screen plugin host: no second
; screen among the machine's functions (A = 0). C where the host lacks
; the query.
SingleSpectrum
        ld a,plugin.ValMachineCaps
        call plugin.Get
        ret c
        ld a,l
        and plugin.MachineSecondScreen
        ret
