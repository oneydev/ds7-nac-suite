#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 05 Speed and touch - installer (version 4, 23.12: + the CarPlay
# map follows the finger; version 3, 22.12: every file is copied whole or not at
# all, compared; version 2: + Android Auto at 60)
# Run as root ON THE NAC, from the copied NAC_UNCHAINED folder:
#     sh 05_Speed_And_Touch/install.sh [--reset] [--no-reboot]
# What it does (switches in /opt/nac-unchained/features/05-speed-touch/config):
#  - FULL_FRAME_RATE: the NAC screen shows every refresh of its 49 Hz
#    instead of every 2nd (24.5 -> 49 pictures per second; Android Auto no
#    longer loses frames) - one line of the stock frame-rate script; at once;
#  - FAST_TOUCH: touches reach the NAC user interface without the touch
#    driver's 9-frame queue (90 ms -> at once with HOLD_FRAMES=0) - our relay
#    nacu05-touchd, our udev rule and unit; after a reboot;
#  - AA_60FPS: Android Auto asks the phone for 60 pictures per second
#    instead of 30 - one byte of /usr/lib/ovip/Android/libAndroidAutoAppLogic.so;
#    after a reboot;
#  - CARPLAY_MAP_DRAG: the map in CarPlay follows the finger (the iPhone is told
#    that the touch screen is a precise one) - one byte of
#    /usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0; after a reboot.
# Safe to run again (update / repair), also over an older 05: the uninstaller
# always puts back the stock values (they are written in feature-apply.sh),
# not what was there before. Keeps your edited config unless --reset; an older
# config keeps your values and gets the switches it does not have yet, on.
# Independent of every other NAC UNCHAINED feature, in any combination and
# order.
# Needs a reboot at the end for the touch part, Android Auto and CarPlay
# (--no-reboot: do not ask, used by install-all.sh).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
FEAT=$R/opt/nac-unchained/features/05-speed-touch
RESET=0; ASK=1
for a in "$@"; do
    case "$a" in
        --reset) RESET=1 ;;
        --no-reboot) ASK=0 ;;
    esac
done

say() { echo "[NAC UNCHAINED/05] $*"; }
die() { echo "[NAC UNCHAINED/05] ERROR: $*" >&2; exit 1; }
copy_in() {     # copy_in FILE NAME: FILE of the package -> NAME of the feature folder, without Windows line endings (they
                # break shell scripts, units and rules): whole or not at all - a cut one would run at the next boot
    ci_to=${FEAT:?}/$2
    cp "$1" "$ci_to.new" && sed -i 's/\r$//' "$ci_to.new" && sed 's/\r$//' "$1" | cmp -s - "$ci_to.new" &&
        mv -f "$ci_to.new" "$ci_to" || { rm -f "$ci_to.new"; die "cannot copy $2 (no room in /opt?)"; }
}
copy_bin() {    # copy_bin NAME: a program of bin/ -> the feature folder: whole or not at all
    cb_to=${FEAT:?}/$1
    cp "$HERE/bin/$1" "$cb_to.new" && cmp -s "$HERE/bin/$1" "$cb_to.new" && mv -f "$cb_to.new" "$cb_to" ||
        { rm -f "$cb_to.new"; die "cannot copy $1 (no room in /opt?)"; }
}
add_switch() {  # add_switch NAME FIRST-LINE: unless your config has that switch - an empty line and its part of the new config
    grep -q "^$1=" "$FEAT/config" || { echo; sed 's/\r$//' "$HERE/payload/config" | sed -n "/^$2/,/^$1=/p"; }
}
config3() {     # an older config (1: before Android Auto at 60, 2: before the CarPlay map) as version 3: your values stay
    sed 's/\r$//; s/^CONFIG_VERSION=[12]$/CONFIG_VERSION=3/' "$FEAT/config"
    add_switch AA_60FPS '# Android Auto at 60'
    add_switch CARPLAY_MAP_DRAG '# The map in CarPlay'
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/payload/feature-apply.sh" ] || die "payload/ not found next to install.sh"
[ -f "$HERE/bin/nacu05-touchd" ] || die "bin/nacu05-touchd missing"
[ -f "$ROOT/_framework/install-framework.sh" ] || die "_framework/ not found - copy the whole NAC_UNCHAINED folder"

# which firmware this NAC runs: shown, and the yes asked (run by install-all.sh: only checked against
# the version that got the yes there) - _framework/fw-detect.sh. Nothing is written before this.
[ -f "$ROOT/_framework/fw-detect.sh" ] || die "_framework/fw-detect.sh not found - copy the whole current NAC_UNCHAINED folder"
. "$ROOT/_framework/fw-detect.sh"
fw_confirm 05 "$ROOT" 05 || exit 1

sh "$ROOT/_framework/install-framework.sh" || die "framework install failed"

mkdir -p "$FEAT" || die "cannot make $FEAT"
for f in "$HERE"/payload/*; do
    n=$(basename "$f")
    if [ "$n" = config ] && [ -f "$FEAT/config" ] && [ "$RESET" = 0 ]; then
        if grep -q '^CONFIG_VERSION=3' "$FEAT/config"; then
            say "keeping your existing $FEAT/config (use --reset to overwrite)"; continue
        fi
        if grep -q '^CONFIG_VERSION=[12]' "$FEAT/config"; then
            config3 > "$FEAT/config.new"
            config3 | cmp -s - "$FEAT/config.new" && mv -f "$FEAT/config.new" "$FEAT/config" ||
                { rm -f "${FEAT:?}/config.new"; die "cannot update $FEAT/config (no room in /opt?) - your settings stay as they were"; }
            say "your $FEAT/config kept and updated to version 3, the new switches are on (use --reset to overwrite)"; continue
        fi
        say "your $FEAT/config is from another version - replacing it"
    fi
    copy_in "$f" "$n"
done
copy_bin nacu05-touchd
chmod 755 "$FEAT" "$FEAT/feature-apply.sh" "$FEAT/touchd-run.sh" "$FEAT/nacu05-touchd"
rm -f "$FEAT/DISABLED"
say "feature files copied to $FEAT"

sh "$FEAT/feature-apply.sh"; rc=$?
systemctl daemon-reload
udevadm control --reload 2>/dev/null
sync
sh "$FEAT/feature-apply.sh" --status

if [ "$rc" != 0 ]; then
    say "!! NOT INSTALLED COMPLETELY - see the lines with !! above (that part stays stock)."
    say "!! Send this whole output. Undo the rest: sh 05_Speed_And_Touch/uninstall.sh"
    exit 1
fi
say "done. The frame rate is full now; the fast touch, Android Auto at 60 and the CarPlay map start with the next REBOOT."
say "check after the reboot: sh /opt/nac-unchained/features/05-speed-touch/feature-apply.sh --status"
say "log of the touch relay: /tmp/nacu05-touchd.log; settings: $FEAT/config"
say "undo: sh 05_Speed_And_Touch/uninstall.sh"
[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/05] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
