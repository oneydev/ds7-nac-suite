#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 05 Speed and touch - feature-apply.sh (version 4, 23.12: + the
# CarPlay map follows the finger; version 3.2, 22.12: every file whole or not at
# all on a full disk, a config edited on Windows; version 3.1, 18.12: the Android
# Auto library of firmware 44.06.44.22 too; version 3: + Android Auto at 60;
# version 2: the mode from ls -l - the NAC has no stat)
# Idempotent. Run by install.sh and at every boot by nac-unchained.service.
#     sh feature-apply.sh            apply / undo according to ./config
#     sh feature-apply.sh --status   only report, change nothing
# A file named DISABLED next to this script undoes everything.
# Every undo puts back the STOCK values written in this script (never "what
# was there before"), so installing over an older 05 and removing it later
# leaves the stock files.
#
#  FULL_FRAME_RATE  /usr/bin/ovip-sys-framerate-reduction.sh, ONE line: the
#             default refresh interval of the screen "2" (every 2nd refresh
#             of the 49 Hz screen = 24.5 pictures per second) -> "1" (49).
#             Only the exact stock line is changed and only our exact line is
#             changed back; anything else there is someone else's change: it
#             is left alone and reported. Takes effect at once (the stock
#             script is run to recalculate) when the compositor runs.
#  FAST_TOUCH our own files only:
#             /etc/udev/rules.d/61-nacu-fasttouch.rules
#             /etc/systemd/system/nacu-touchd.service
#             /etc/systemd/system/wayland.service.wants/nacu-touchd.service
#             (the .wants folder is made if missing, and removed again only
#             if this feature made it and it is empty). Takes effect at the
#             next boot. Switched off, a running relay is NOT stopped: the
#             compositor holds its device until the reboot.
#  AA_60FPS   /usr/lib/ovip/Android/libAndroidAutoAppLogic.so, ONE byte: the
#             Android Auto program asks the phone for 30 pictures per second
#             (CAAPVideoManager: setMaxScreenFramerate(1), "mov r1, #1" at
#             file offset 0xda7c4) -> 2 = 60 (Android Auto knows only 30 and
#             60; the 49 Hz screen shows up to 49). Only when the 32 bytes
#             around it are exactly the stock ones (size + md5 of the window);
#             undone only from exactly ours; anything else there is someone
#             else's change: left alone and reported. Patched in a copy and
#             swapped in at once (mv), same mode; the running program keeps
#             the old one: takes effect at the next boot. Not while the try
#             of try-aa60.sh is mounted over the library.
#  CARPLAY_MAP_DRAG  /usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0, ONE byte: the
#             NAC tells the iPhone what its screen can do ("features" of the
#             display, "mov r7, #4" at file offset 0x5e978 = a touch screen of
#             low precision) -> 8 = a touch screen of high precision: the map
#             follows the finger. By iharkh (feature 11 of pull request 10).
#             Done, checked and undone the same way as the byte above. Feature
#             03 changes three other places of the same library: each of the
#             two looks only at the 32 bytes around its own places.
# Independence: no stock or other feature's file is replaced; the frame-rate
# script gets one line, the Android Auto and the CarPlay library one byte each,
# changed in place (whole-file emergency copies, made once from the files as
# they were then, in /opt/nac-unchained/backup/05-speed-touch; an undo that
# gives back exactly such a copy also gives back its mode and time). Of these
# files other features touch only the CarPlay library (03, at other places).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
ID=05-speed-touch
D=$R/opt/nac-unchained/features/$ID
BKP=$R/opt/nac-unchained/backup/$ID
FR=$R/usr/bin/ovip-sys-framerate-reduction.sh
FR_STOCK='  newFramerate="2"'
FR_OURS='  newFramerate="1"  # NACU 05-speed-touch: every refresh, 49 Hz (stock: "2" = every 2nd)'
SYSD=$R/etc/systemd/system
UNIT=nacu-touchd.service
UNIT_DST=$SYSD/$UNIT
WANTS_DIR=$SYSD/wayland.service.wants
WANTS=$WANTS_DIR/$UNIT
MADE_WANTS=$D/made-wants-dir
RULE=$R/etc/udev/rules.d/61-nacu-fasttouch.rules
AAL=$R/usr/lib/ovip/Android/libAndroidAutoAppLogic.so
AAL_SIZE=1614304
AAL_OFF=894916                              # 0xda7c4: the byte of "mov r1, #1" (stock 01, ours 02)
AAL_WIN=894900                              # 32 bytes from here: the signature of that place
AAL_WIN_STOCK=4684d52cf7cab6a4121e647b600f8bb5
AAL_WIN_OURS=a21444b91c97e0aecc524f221de89249
# firmware 44.06.44.22 (18.12): another build of the library, 4552 bytes smaller - the same instruction
# 4100 bytes earlier; its row is chosen by the file's size (lib_state checks size and window again)
if [ "$(wc -c < "$AAL" 2>/dev/null | tr -d ' ')" = 1609752 ]; then
    AAL_SIZE=1609752
    AAL_OFF=890816                          # 0xd97c0
    AAL_WIN=890800
    AAL_WIN_STOCK=5b72f83ac1bec92a26a6e143a51ba3ca
    AAL_WIN_OURS=7d24a3dcd350e87ffbb0e23b9c3c8194
fi
CPAL=$R/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0
CPAL_SIZE=1374068                           # firmware 44.07.33.32; 44.07.05.22 has the same place
CPAL_OFF=387448                             # 0x5e978: the byte of "mov r7, #4" (stock 04, ours 08)
CPAL_WIN=387436
CPAL_WIN_STOCK=fd8318eb0574cf2dfae86f98fa9c369b     # the same 32 bytes in all four firmwares
CPAL_WIN_OURS=2bd6cc33245c01c0e7974662e9df26eb
# firmware 44.06.44.22 (and 44.02.16.52): another build, 8 bytes smaller - the same place 8 bytes earlier
if [ "$(wc -c < "$CPAL" 2>/dev/null | tr -d ' ')" = 1374060 ]; then
    CPAL_SIZE=1374060
    CPAL_OFF=387440                         # 0x5e970
    CPAL_WIN=387428
fi
MOUNTS=$R/proc/mounts

FULL_FRAME_RATE=1; FAST_TOUCH=1; HOLD_FRAMES=0; AA_60FPS=1; CARPLAY_MAP_DRAG=1
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows
CFG="FULL_FRAME_RATE=$FULL_FRAME_RATE FAST_TOUCH=$FAST_TOUCH HOLD_FRAMES=$HOLD_FRAMES AA_60FPS=$AA_60FPS CARPLAY_MAP_DRAG=$CARPLAY_MAP_DRAG"
DIS=no
if [ -e "$D/DISABLED" ]; then FULL_FRAME_RATE=0; FAST_TOUCH=0; AA_60FPS=0; CARPLAY_MAP_DRAG=0; DIS=yes; fi

say() { echo "$ID: $*"; }
fail() { echo "$ID: !! $*"; FAILS=$((FAILS + 1)); }
changed=0; FAILS=0; RATE_CHANGED=0
rw() { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }
put() {   # put <source> <target> <mode>: whole or not at all - a new file next to it, compared, then swapped in
    cmp -s "$1" "$2" 2>/dev/null && return 0
    rw; pu_n=$2.nacu05-new
    if cp "$1" "$pu_n" 2>/dev/null && cmp -s "$1" "$pu_n" && chmod "$3" "$pu_n" && mv -f "$pu_n" "$2"; then say "installed $2"
    else rm -f "$pu_n"; fail "cannot install $2"; fi
}
backup() {   # backup <stock file>: its emergency copy as first seen, whole or none; non-zero: it could not be saved
             # (sync here and before the changed file is swapped in: the copy is in /opt, another partition than the
             # file - without it a power loss could leave the file changed and its copy empty)
    b="$BKP/$(basename "$1")"
    [ -f "$b" ] && return 0
    mkdir -p "$BKP" && cp -p "$1" "$b.part" 2>/dev/null && cmp -s "$1" "$b.part" && sync && mv -f "$b.part" "$b" && return 0
    rm -f "$b.part"; rmdir "$BKP" 2>/dev/null
    fail "cannot save a copy of $1 in $BKP (no room in /opt?) - it stays as it is"; return 1
}
present() { if [ -e "$1" ] || [ -L "$1" ]; then echo present; else echo absent; fi; }

fr_state() {   # stock | ours | other | missing
    [ -f "$FR" ] || { echo missing; return; }
    if grep -qxF "$FR_OURS" "$FR"; then echo ours
    elif [ "$(grep -cxF "$FR_STOCK" "$FR")" = 1 ]; then echo stock
    else echo other; fi
}
mode_of() {   # the permission bits as 3 octal digits, from ls -l (the NAC has no stat)
    ls -ld "$1" 2>/dev/null | awk '{ s = ""
        for (k = 0; k < 3; k++) { d = 0
            for (i = 0; i < 3; i++) { d = d * 2; if (substr($1, 2 + k * 3 + i, 1) != "-") d = d + 1 }
            s = s d }
        print s }'
}
fr_new() {   # fr_new <line now> <new line>: the script with only that one line exchanged
    awk -v a="$1" -v b="$2" '!done && $0 == a { print b; done = 1; next } { print }' "$FR"
}
fr_set() {   # fr_set <line now> <new line>: only that one line, file replaced atomically, same mode
             # (the NAC's awk does not report a write that failed: the new file is compared with that text once more)
    tmp=$FR.nacu05-tmp
    mode=$(mode_of "$FR")
    case "$mode" in [0-7][0-7][0-7]) ;; *) mode=555 ;; esac
    fr_new "$1" "$2" > "$tmp" && [ -s "$tmp" ] && fr_new "$1" "$2" | cmp -s - "$tmp" &&
        chmod "$mode" "$tmp" && sync && mv -f "$tmp" "$FR" && return 0
    rm -f "$tmp"
    return 1
}

# ---- one byte of a stock library: the same steps for the Android Auto and the CarPlay one ----
win_md5() { dd if="$1" bs=1 skip="$2" count=32 2>/dev/null | md5sum | cut -d' ' -f1; }
fsize() { wc -c < "$1" 2>/dev/null | tr -d ' '; }
lib_mounted() { grep -q " $L " "$MOUNTS" 2>/dev/null; }   # a try (try-aa60.sh; try-carplay.sh of 03) lies over it
lib_aa() { L=$AAL; L_SIZE=$AAL_SIZE; L_OFF=$AAL_OFF; L_WIN=$AAL_WIN; L_STOCK=$AAL_WIN_STOCK; L_OURS=$AAL_WIN_OURS; }
lib_cp() { L=$CPAL; L_SIZE=$CPAL_SIZE; L_OFF=$CPAL_OFF; L_WIN=$CPAL_WIN; L_STOCK=$CPAL_WIN_STOCK; L_OURS=$CPAL_WIN_OURS; }
lib_state() {   # stock | ours | other | missing
    [ -f "$L" ] || { echo missing; return; }
    [ "$(fsize "$L")" = "$L_SIZE" ] || { echo other; return; }
    case "$(win_md5 "$L" "$L_WIN")" in
        "$L_STOCK") echo stock ;;
        "$L_OURS") echo ours ;;
        *) echo other ;;
    esac
}
lib_set() {   # lib_set <octal byte> <window md5 expected after>: in a copy, checked, swapped in, same mode
    tmp=$L.nacu05-tmp
    mode=$(mode_of "$L")
    case "$mode" in [0-7][0-7][0-7]) ;; *) mode=444 ;; esac
    cp -p "$L" "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
    chmod u+w "$tmp"
    # the NAC's BusyBox dd has no conv=notrunc: dd writes to its stdout, the copy
    # opened read-write (1<>, never truncated), after seeking to the byte
    printf "$1" | dd bs=1 seek="$L_OFF" 1<>"$tmp" 2>/dev/null
    if [ "$(win_md5 "$tmp" "$L_WIN")" = "$2" ] && [ "$(fsize "$tmp")" = "$L_SIZE" ]; then
        chmod "$mode" "$tmp" && sync && mv -f "$tmp" "$L" && return 0
    fi
    rm -f "$tmp"
    return 1
}
lib_part() {   # lib_part <switch> <stock byte> <our byte> <part> <what ours does> <stock: what it does> <what stays without ours>
    st=$(lib_state)
    if [ "$1" = 1 ]; then
        case "$st" in
            ours) ;;
            stock)
                if ! [ "$(free_kb "$L")" -gt 4096 ] 2>/dev/null; then
                    fail "less than 4 MB free next to $L - $7"
                else
                    rw
                    if backup "$L"; then
                        if lib_set "$3" "$L_OURS"; then say "$4: $5 (after a reboot) - $L"
                        else fail "cannot change $L - $7"; fi
                    fi
                fi ;;
            missing) fail "$L not found - the $4 part is not applied" ;;
            other) fail "$L: not the known stock bytes at that place (another firmware, or someone else's change?) - left as it is" ;;
        esac
    elif [ "$st" = ours ]; then
        rw
        if lib_set "$2" "$L_STOCK"; then
            say "$4: the stock byte is back ($6; after a reboot) - $L"
            # byte for byte the emergency copy (made with cp -p): also its mode and time, as stock
            lc="$BKP/$(basename "$L")"
            if cmp -s "$lc" "$L"; then
                chmod "$(mode_of "$lc")" "$L" 2>/dev/null
                touch -r "$lc" "$L" 2>/dev/null
            fi
        else fail "cannot change $L back"; fi
    fi
}
free_kb() { df -k "$(dirname "$1")" 2>/dev/null | tail -n 1 | awk '{ print $(NF-2) }'; }

if [ "$1" = "--status" ]; then
    say "state: $([ "$DIS" = yes ] && echo "DISABLED (switched off)" || echo on); config: $CFG"
    say "  frame rate line in $FR: $(fr_state)"
    say "  touch: rule $(present "$RULE"), unit $(present "$UNIT_DST"), enabled $(present "$WANTS")"
    lib_aa; a=$(lib_state)
    case "$a" in ours) a="60 (ours)" ;; stock) a="30 (stock)" ;; esac
    say "  Android Auto asks the phone for: $a - $L$(lib_mounted && echo " (the try of try-aa60.sh is mounted over it)")"
    lib_cp; a=$(lib_state)
    case "$a" in ours) a="follows the finger (ours)" ;; stock) a="does not follow the finger (stock)" ;; esac
    say "  CarPlay map: $a - $L$(lib_mounted && echo " (a try is mounted over it)")"
    if [ -z "$R" ]; then
        l=$(readlink /dev/input/localgestures0 2>/dev/null)
        n=$(cat "/sys/class/input/${l##*/}/device/name" 2>/dev/null)
        say "  relay: $(pidof nacu05-touchd >/dev/null 2>&1 && echo running || echo "not running"); /dev/input/localgestures0 -> ${l:-?} (\"$n\")"
    fi
    exit 0
fi

# ---- the frame rate: one line ----
st=$(fr_state)
if [ "$FULL_FRAME_RATE" = 1 ]; then
    case "$st" in
        ours) ;;
        stock)
            rw
            if backup "$FR"; then
                if fr_set "$FR_STOCK" "$FR_OURS"; then say "frame rate: every refresh of the screen (49 Hz) - $FR"; RATE_CHANGED=1
                else fail "cannot change $FR - the frame rate stays stock"; fi
            fi ;;
        missing) fail "$FR not found - the frame rate part is not applied" ;;
        other) fail "$FR: the default frame-rate line is not the known stock one (someone else's change?) - left as it is" ;;
    esac
elif [ "$st" = ours ]; then
    rw
    if fr_set "$FR_OURS" "$FR_STOCK"; then
        say "frame rate: the stock line is back - $FR"; RATE_CHANGED=1
        # byte for byte the emergency copy (made with cp -p): also its mode and time, as stock
        if cmp -s "$BKP/ovip-sys-framerate-reduction.sh" "$FR"; then
            chmod "$(mode_of "$BKP/ovip-sys-framerate-reduction.sh")" "$FR" 2>/dev/null
            touch -r "$BKP/ovip-sys-framerate-reduction.sh" "$FR" 2>/dev/null
        fi
    else fail "cannot change $FR back"; fi
fi

# ---- the touch relay: our own files ----
if [ "$FAST_TOUCH" = 1 ]; then
    put "$D/61-nacu-fasttouch.rules" "$RULE" 644
    put "$D/$UNIT" "$UNIT_DST" 644
    if [ ! -d "$WANTS_DIR" ]; then      # (the mark first: the undo must know that the folder is ours)
        rw; touch "$MADE_WANTS" && mkdir -p "$WANTS_DIR" || { rm -f "$MADE_WANTS"; fail "cannot make $WANTS_DIR"; }
    fi
    if [ ! -L "$WANTS" ] && [ ! -e "$WANTS" ]; then
        rw
        if ln -s "../$UNIT" "$WANTS"; then say "enabled $UNIT (starts before the compositor; active after a reboot)"
        else fail "cannot make the link $WANTS - the touch relay will not start"; fi
    fi
else
    for f in "$WANTS" "$UNIT_DST" "$RULE"; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        rw; rm -f "$f"
        if [ -e "$f" ] || [ -L "$f" ]; then fail "cannot remove $f"
        else say "$([ "$DIS" = yes ] && echo DISABLED || echo FAST_TOUCH=0) - removed $f"; fi
    done
    if [ -e "$MADE_WANTS" ]; then          # only a folder this feature made, and only when empty
        if [ ! -d "$WANTS_DIR" ]; then
            rm -f "$MADE_WANTS"
        elif [ -z "$(ls -A "$WANTS_DIR" 2>/dev/null)" ]; then
            rw
            if rmdir "$WANTS_DIR"; then rm -f "$MADE_WANTS"; say "removed $WANTS_DIR (made by this feature, now empty)"
            else fail "cannot remove $WANTS_DIR (made by this feature, now empty)"; fi
        fi
    fi
fi

# ---- Android Auto at 60: one byte of its library ----
lib_aa
if lib_mounted; then
    if [ "$AA_60FPS" = 1 ] || [ "$(lib_state)" = ours ]; then
        fail "the try of try-aa60.sh is mounted over $L - run 05_Speed_And_Touch/try-aa60.sh --stop (or reboot), then this again"
    fi
else
    lib_part "$AA_60FPS" '\001' '\002' "Android Auto" "asks the phone for 60 pictures per second" "30" "Android Auto stays at 30"
fi

# ---- the CarPlay map follows the finger: one byte of the CarPlay library ----
lib_cp
if lib_mounted; then
    if [ "$CARPLAY_MAP_DRAG" = 1 ] || [ "$(lib_state)" = ours ]; then
        fail "a try is mounted over $L - run 03_True_Fullscreen/try-carplay.sh stop (or reboot), then this again"
    fi
else
    lib_part "$CARPLAY_MAP_DRAG" '\004' '\010' "CarPlay" "the map follows the finger" "it does not follow the finger" "the CarPlay map does not follow the finger"
fi

if [ "$changed" = 1 ]; then
    sync
    systemctl daemon-reload 2>/dev/null
    udevadm control --reload 2>/dev/null
fi
# the new frame rate at once (the stock script recalculates with the reasons now active)
if [ "$RATE_CHANGED" = 1 ] && [ -z "$R" ] && pidof wayland-viv-compositor >/dev/null 2>&1; then
    /usr/bin/ovip-sys-framerate-reduction.sh nacu05 end >/dev/null 2>&1
fi
[ "$FAILS" = 0 ]
