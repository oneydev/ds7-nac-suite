#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 05 Speed and touch - uninstaller
# Run as root ON THE NAC:   sh 05_Speed_And_Touch/uninstall.sh [--no-reboot]
# Puts the stock frame-rate line back (at once: 24.5 pictures per second
# again), the stock byte of the Android Auto library (30 pictures per second
# from the phone) and that of the CarPlay library (the map does not follow the
# finger) - both after the reboot -, and removes only this feature's own files
# (udev rule, unit, its link, /opt/nac-unchained/features/05-speed-touch).
# The stock values are written in feature-apply.sh - also after an install
# over an older 05 the stock files come back. The touch relay
# keeps running until the reboot (the compositor holds its device); after the
# reboot the touches come through the driver's queue again.
# Other NAC UNCHAINED features keep working. The shared framework goes too
# only when no feature is left.
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/05-speed-touch
ASK=1; [ "$1" = "--no-reboot" ] && ASK=0
say() { echo "[NAC UNCHAINED/05] $*"; }

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
mount -o remount,rw /

# a damaged installation (no feature-apply.sh there): undo with the one from this folder
# (whole or not at all; without DISABLED it would apply the feature again instead of undoing it)
if [ ! -f "$FEAT/feature-apply.sh" ]; then
    mkdir -p "$FEAT" && cp "$HERE/payload/feature-apply.sh" "$FEAT/new" && sed -i 's/\r$//' "$FEAT/new" &&
        sed 's/\r$//' "$HERE/payload/feature-apply.sh" | cmp -s - "$FEAT/new" && mv -f "$FEAT/new" "$FEAT/feature-apply.sh" ||
        { rm -f "${FEAT:?}/new"; rmdir "$FEAT" 2>/dev/null
          say "!! cannot copy feature-apply.sh to $FEAT (no room in /opt?) - nothing was undone, 05 stays as it is."; exit 1; }
fi
touch "$FEAT/DISABLED" || { say "!! cannot write $FEAT/DISABLED (no room in /opt?) - nothing was undone, 05 stays as it is."; exit 1; }
sh "$FEAT/feature-apply.sh"; rc=$?
sh "$FEAT/feature-apply.sh" --status
if [ "$rc" != 0 ]; then
    # keep the feature (marked DISABLED): the boot hook retries the undo at every
    # start, and running this uninstaller again finishes the job
    systemctl daemon-reload
    sync
    say "!! NOT everything could be undone - see the lines with !! above."
    say "!! The feature stays registered as DISABLED: the NAC retries the undo at every boot."
    exit 1
fi
rm -rf "$FEAT"
say "feature removed (emergency copies of the stock files kept in $BASE/backup/05-speed-touch)"

if [ -f "$ROOT/_framework/uninstall-framework.sh" ]; then
    sh "$ROOT/_framework/uninstall-framework.sh"
elif [ -z "$(ls -A "$BASE/features" 2>/dev/null)" ]; then
    rm -f "$R/etc/systemd/system/basic.target.wants/nac-unchained.service" "$R/etc/systemd/system/nac-unchained.service" "$BASE/boot-apply.sh"
    say "no NAC UNCHAINED feature left - framework removed"
fi
systemctl daemon-reload
udevadm control --reload 2>/dev/null
sync
say "the frame rate is stock again; the fast touch, Android Auto at 60 and the CarPlay map stay until the reboot"

[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/05] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
