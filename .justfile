# Quick Commander's plugins: build them, run their tests.

set positional-arguments

export GOFLAGS := env("GOFLAGS", "") + " -trimpath"

# sjasmplus (1.24 or newer): the one given in SJASMPLUS, else from PATH
sjasmplus := env("SJASMPLUS", `command -v sjasmplus || true`)

# build all the plugins into out/, made anew, their symbols, listings and SLDs beside (the tests', the coverage's): each folder
# with its <folder>.asm a plugin (common/ and testkit/ none), and those in C that lie built with their <folder>.sums.
build:
    #!/usr/bin/env sh
    set -e
    if [ -z "{{sjasmplus}}" ]; then
        echo "sjasmplus 1.24 or newer: put it in PATH or set SJASMPLUS" >&2
        exit 1
    fi
    rm -rf out
    mkdir out
    go run ./common/c/build -check
    for d in */; do
        p=${d%/}
        if [ -f "$p/$p.sums" ]; then
            cp "$p/$(echo "$p" | tr a-z A-Z)" "$p/$p.sym" out/
        fi
        [ -f "$p/$p.asm" ] || continue
        "{{sjasmplus}}" --nologo --msg=war --outprefix=out/ --sym="out/$p.sym" --lst="out/$p.lst" \
            --sld="out/$p.sld" --fullpath=rel "$p/$p.asm"
    done
    # QReader's fonts, and that the metrics it is assembled with are theirs
    "{{sjasmplus}}" --nologo --msg=war --outprefix=out/ qreader/link-bank.asm
    "{{sjasmplus}}" --nologo --msg=war --outprefix=out/ -DREADER_LINKS_128 qreader/link-bank.asm
    go run ./qreader/bdf2fzx -256 qreader/fonts out/QREAD256.FNT out/fonts-256.asm out/reader-links.bin out/reader-links-128.bin
    cmp qreader/fonts-256.asm out/fonts-256.asm
    go run ./qreader/bdf2fzx -narrow qreader/fonts/narrow out/QREAD640.FNT out/fonts-gmx.asm out/reader-links.bin
    cmp qreader/fonts-gmx.asm out/fonts-gmx.asm
    for p in qreadgmx qreadatm qreadts; do
        "{{sjasmplus}}" --nologo --msg=war --outprefix=out/ --sym="out/$p.sym" --lst="out/$p.lst" \
            --sld="out/$p.sld" --fullpath=rel "qreader/$p.asm"
    done
    cp MENU.INI USER.INI out/
    ls -l out

# run the plugins' tests: the plugins built (just build), then go test (Go 1.26 or newer) on the kit's host (testkit),
# with no QC and nothing outside this folder; ARGS go to go test (just test -run KitFls -v)
test *ARGS:
    #!/usr/bin/env sh
    set -e
    just build > /dev/null
    PLUGINS_OUT="$(pwd)/out" go test -count=1 "$@" ./...

# the plugins' coverage by their tests: the share of each folder's instructions they run, of each plugin's (its own
# and the ones it includes); with LINES a folder (just coverage playfls), its procedures and their lines not run
coverage LINES="" *ARGS:
    #!/usr/bin/env sh
    set -e
    just build > /dev/null
    shift
    counts=$(mktemp -d)
    trap 'rm -rf "$counts"' EXIT
    rc=0
    PLUGINS_OUT="$(pwd)/out" PLUGINS_COVER="$counts" go test -count=1 "$@" ./... > "$counts/test.txt" 2>&1 || rc=1
    if [ -n "{{LINES}}" ]; then
        go run ./testkit/coverage -lines "{{LINES}}" out "$counts" || rc=1
    else
        go run ./testkit/coverage out "$counts" "$counts/test.txt" || rc=1
    fi
    exit $rc

# The other recipes don't need SDCC (4.2 or newer): it is taken from SDCC or PATH. FOLDERS are hello snake.
# build the plugins in C (all, or FOLDERS) into OUT with SDCC
build-c OUT="out/c" *FOLDERS:
    go run ./common/c/build -o "{{OUT}}" {{FOLDERS}}

# build the kit's plugins in C (or FOLDERS) again beside their sources, where just build takes them, with SDCC
build-c-kit *FOLDERS:
    go run ./common/c/build -keep {{FOLDERS}}

# remove out/
clean:
    rm -rf out

# Assemble the model-only GMX reader and its separate font page.
build-qreadgmx OUT="out/readers/qreadgmx":
    #!/usr/bin/env sh
    set -eu
    mkdir -p "{{OUT}}"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" qreader/link-bank.asm
    go run ./qreader/bdf2fzx -narrow qreader/fonts/narrow "{{OUT}}/QREAD640.FNT" "{{OUT}}/fonts-gmx.asm" "{{OUT}}/reader-links.bin"
    cmp qreader/fonts-gmx.asm "{{OUT}}/fonts-gmx.asm"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" --sym="{{OUT}}/qreadgmx.sym" qreader/qreadgmx.asm


# Assemble the ATM2/BaseConf reader with the same external font page.
build-qreadatm OUT="out/readers/qreadatm":
    #!/usr/bin/env sh
    set -eu
    mkdir -p "{{OUT}}"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" qreader/link-bank.asm
    go run ./qreader/bdf2fzx -narrow qreader/fonts/narrow "{{OUT}}/QREAD640.FNT" "{{OUT}}/fonts-gmx.asm" "{{OUT}}/reader-links.bin"
    cmp qreader/fonts-gmx.asm "{{OUT}}/fonts-gmx.asm"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" --sym="{{OUT}}/qreadatm.sym" qreader/qreadatm.asm


# Assemble the TS-Conf reader with QReader's fonts.
build-qreadts OUT="out/readers/qreadts":
    #!/usr/bin/env sh
    set -eu
    mkdir -p "{{OUT}}"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" qreader/link-bank.asm
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" -DREADER_LINKS_128 qreader/link-bank.asm
    go run ./qreader/bdf2fzx -256 qreader/fonts "{{OUT}}/QREAD256.FNT" "{{OUT}}/fonts-256.asm" "{{OUT}}/reader-links.bin" "{{OUT}}/reader-links-128.bin"
    cmp qreader/fonts-256.asm "{{OUT}}/fonts-256.asm"
    "{{sjasmplus}}" --nologo --msg=war --outprefix="{{OUT}}/" --sym="{{OUT}}/qreadts.sym" qreader/qreadts.asm
