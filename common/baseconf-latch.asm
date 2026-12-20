; SPDX-License-Identifier: MIT (see LICENSE)
;
; BaseConfLatch reads BaseConf's live #EFF7, its configuration's register #0B: at #xxBD on the newer firmware (#FF
; there on the older ones) and at #xxBE (#FF there on the newest), the two together. Out: A. Spoils BC.
BaseConfLatch
        ld bc,#0BBD
        in a,(c)
        inc c
        in c,(c)
        and c
        ret
