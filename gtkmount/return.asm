returnOnly
        call loadPointer
        jr nc,returnPending
        cp plugin.ErrNotFound
        jp nz,end
        jr returnFinished
returnPending
        call returnCopy
        jp c,end
returnFinished
        ld hl,mountResult
        ld a,plugin.ValMount
        call plugin.Put
        jp end

loadPointer
        ld ix,pointPath
        ld b,plugin.FileReadOnly
        call openGotek
        ret c
        ld a,l
        ld (pointHandle),a
        call clearPointer
        ld l,a
        ld ix,pointBuffer
        ld bc,pointSize
        ld h,plugin.FileRead
        call file
        push af
        push bc
        ld a,(pointHandle)
        call close
        pop bc
        jr c,pointCloseError
        pop af
        ret c
        ld hl,pointText+1
        sbc hl,bc
        jr c,pointValid
        jr z,pointValid
        ld a,plugin.ErrRead
        scf
        ret
pointCloseError
        pop bc
        ret
pointValid
        ld hl,pointBuffer
        ld bc,pointKind
        xor a
        cpir
        jr nz,invalidPoint
        ld a,(pointBuffer+pointKind)
        cp pointCopy
        jr nz,pointOld
        ld hl,pointBuffer+pointText
        ld bc,pointLong-pointText
        xor a
        cpir
        jr nz,invalidPoint
        ld hl,pointBuffer+pointLong
        ld bc,pointSize-pointLong
        xor a
        cpir
        jr nz,invalidPoint
        ld a,(pointBuffer+pointText)
        or a
        jr z,pointName
        cp "/"
        jr nz,invalidPoint
pointName
        ld hl,pointBuffer
        ld b,pointKind-1
pointChar
        ld a,(hl)
        or a
        jr z,pointOld
        cp "/"
        jr z,invalidPoint
        cp "\\"
        jr z,invalidPoint
        inc hl
        djnz pointChar
pointOld
        xor a
        ret
invalidPoint
        ld a,plugin.ErrRead
        scf
        ret

sameRoot
        ld a,(pointBuffer+pointKind)
        cp pointCopy
        ret nz
        ld a,(mountInput+plugin.MountFlags)
        cp plugin.MountOnStick
        ret nz
        ld a,(mountInput+plugin.MountPath+1)
        or a
        jr nz,otherCopy
        ld hl,pointBuffer
        ld de,mountInput+plugin.MountName
sameByte
        ld a,(de)
        cp (hl)
        ret nz
        inc de
        inc hl
        or a
        jr nz,sameByte
        inc a
        ld (sameCopy),a
        xor a
        ret
otherCopy
        or 1
        ret

; The old image is renamed out of the way before the copy takes its place.
; An empty backup reserves the same name when there is no previous image.
; If a move is interrupted between writing its two directory entries, the
; reserved name keeps a retry from freeing a cluster chain still in use.
returnCopy
        ld a,(pointBuffer+pointKind)
        cp pointCopy
        jp nz,returnFailed
        ld a,(pointBuffer+pointText)
        or a
        jr z,checkSavedCopy
        call backupPath
        ld ix,homeBackup
        ld b,plugin.FileReadOnly
        call openGotek
        jr c,checkBackup
        ld a,l
        call close
        jp returnFailed
checkBackup
        cp plugin.ErrNotFound
        jp nz,returnFailed
checkSavedCopy
        ld hl,pointBuffer
        ld de,copyPath+1
        call copyString
        ld ix,copyPath
        ld b,plugin.FileReadOnly
        call openGotek
        jr nc,oldCopyOpen
        cp plugin.ErrNotFound
        jp z,removePointer
        scf
        ret
oldCopyOpen
        ld a,l
        call close
        ret c
        ld hl,saveText
        ld de,saveName
        ld a,(pointBuffer+pointText)
        or a
        jr nz,returnQuestion
        ld hl,keepText
        ld de,keepName
returnQuestion
        push hl
        ld hl,pointBuffer
        call copyString
        pop hl
        call askYesNo
        ret c
        jr z,saveCopy
        ld ix,copyPath
        call remove
        jp c,returnFailed
        jp removePointer

; Z for Yes, NZ for No, CF for any other key or an error.
askYesNo
        ld e,plugin.PromptYesNo
        call prompt
        ret c
        ld a,l
        cp 13
        ret z
        and #DF
        cp "Y"
        ret z
        cp "N"
        jr nz,cancelReturn
        or 1
        ret
cancelReturn
        scf
        ret

saveCopy
        ld a,(pointBuffer+pointText)
        or a
        jp z,removePointer
        ld ix,pointBuffer+pointText
        ld de,homeBackup
        call rename
        jr nc,backupKept
        cp plugin.ErrNotFound
        jp nz,returnFailed
        ld ix,homeBackup
        ld b,plugin.FileNew
        call openGotek
        jp c,returnFailed
        ld a,l
        call close
        jp c,returnFailed
        jr moveCopyHome
backupKept
        inc a
        ld (backedUp),a
moveCopyHome
        call moveHome
        jr nc,homeMoved
        ld a,(backedUp)
        or a
        jp z,returnFailed
        ld ix,homeBackup
        ld de,pointBuffer+pointText
        call rename             ;restores the original name if it is free
        jp returnFailed
homeMoved
        ld ix,homeBackup
        call remove             ;the edited copy is at home
        jr c,returnFailed
homeName
        ld a,(pointBuffer+pointLong)
        or a
        jr z,returnDone
        call restoreLong
returnDone
        jp removePointer

moveHome
        ld ix,copyPath
        ld de,pointBuffer+pointText
rename
        ld hl,plugin.FileRename*256+plugin.FileGotek
        jp file

backupPath
        ld hl,pointBuffer+pointText
        ld de,homeBackup
        call copyString
        ld hl,homeBackup
        call lastSlash
        ld hl,backupName
        jp copyString

restoreLong
        ld hl,pointBuffer+pointText
        call lastSlash
        ex de,hl
        dec hl
        ld (hl),0
        inc hl
        push hl
        ld ix,pointBuffer+pointText
        ld hl,plugin.FileChDir*256+plugin.FileGotek
        call file
        pop ix
        ret c
        ld de,pointBuffer+pointLong
        jp rename

lastSlash
        ld d,h
        ld e,l
scanSlash
        ld a,(hl)
        inc hl
        cp "/"
        jr nz,nextSlash
        ld d,h
        ld e,l
nextSlash
        or a
        jr nz,scanSlash
        ret

returnFailed
        ld hl,pointBuffer
        ld de,returnName
        call copyString
        dec de
        ld hl,returnSuffix
        call copyString
        ld hl,returnText
        ld e,plugin.PromptFlash
        call prompt
        scf
        ret

clearPointer
        ld hl,pointBuffer
        ld de,pointBuffer+1
        ld bc,pointSize-1
        ld (hl),0
        ldir
        ret

makePointer
        call clearPointer
        ld hl,draftPath+1
        ld de,pointBuffer
        call copyString
        ld a,pointCopy
        ld (pointBuffer+pointKind),a
        ld a,(copyMode)
        cp copyWithoutHome
        ret z
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountOnStick
        ret z
        ld a,(mountInput+plugin.MountPath+1)
        or a
        ret z
        ld hl,mountInput+plugin.MountPath
        ld de,pointBuffer+pointText
        call copyString
        dec de
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountScl
        ld hl,draftPath+1
        jr nz,pointerPath
        ld hl,mountInput+plugin.MountName
pointerPath
        call copyString
        ld a,(mountInput+plugin.MountFlags)
        and plugin.MountScl
        ret nz
        ld hl,mountLong
        ld de,pointBuffer+pointLong
        jp copyString

putPointer
        ld ix,pointPath
        ld b,plugin.FileNew
        call openGotek
        jr c,notPublished
        ld a,l
        ld (pointHandle),a
        ld ix,pointBuffer
        ld bc,pointSize
        ld h,plugin.FileWrite
        call file
        push af
        ld a,(pointHandle)
        call close
        jp c,pointCloseError
        pop af
        ret nc
        push af
        call removePointer
        jp c,pointCloseError
        pop af
notPublished
        push af
        call removeDraft
        pop af
        ret
