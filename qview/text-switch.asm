; SPDX-License-Identifier: MIT (see LICENSE)
;
; Switch the renderer while the text window stays available.
asText
        call inDump
        jp z,showStart
        ld a,(inputType)
        cp plugin.InPages
        jr z,keepTextInput
        ld a,(viewWasText)
        ld hl,zxActive
        or (hl)
        inc hl
        or (hl)
        assert hrActive == zxActive+1
        jr z,reopenText        ;an initial dump can be a file another text viewer recognises
keepTextInput
        ld a,plugin.ValView
        call plugin.Get
        jr c,reopenText
        ifdef LATE_VIEW
        ld de,(LateView)
        dec d
        jr nz,viewSettingRead
        ex de,hl                ;changed in this view, not put yet
viewSettingRead
        endif
        ld a,l
        ld (textModes),a
        xor a
        jr setLocalView
reopenText
        ld a,"V"
        jr switchView
asDump
        call inDump
        jp nz,showStart
        ld a,1
setLocalView
        ld b,a
        ld a,(zxActive)
        or a
        jr z,redrawMode
        ld a,(slotCount)
        dec a
        jr nz,redrawMode
        ld a,(zxHistoryLimit+1)
        or a
        jr nz,reopenMode       ;the history may still overlap the other renderer after a rewind
redrawMode
        ld a,b
        ld (dumpMode),a
        xor a
        ld (viewerDrawn),a
        ld (codingKnown),a
        ld (codingScanned),a
        call forgetBlocks
        xor a
        call windowPage
        jp viewModeSetup
reopenMode
        ld a,b
        or a
        jr z,reopenText
        ld a,"h"
        jr switchView
viewWasText     db 0

viewAsSprites
        ld a,"/"
switchView
        ld l,a
        ld h,0
        ld a,plugin.ValLaunchKey
        call TxtPut
        jp c,TxtEnd
        ld a,plugin.ReasonKey
        jp TxtExit

; Page one can also be requested while scanning backward from a later page.
prefetchNext
        ld a,(nextPage)
        dec a
        ret nz
        jp prefetchPlain
