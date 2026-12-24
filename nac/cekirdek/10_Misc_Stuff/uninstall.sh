#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 10 Misc Stuff - uninstaller
# Run as root ON THE NAC:   sh 10_Misc_Stuff/uninstall.sh [--no-reboot]
# Puts the stock bytes back in /usr/bin/ExportController,
# /usr/bin/ExportProtocol and /usr/lib/libiap.so (only ours are touched; they
# are written in feature-apply.sh) and removes this feature's own folder
# /opt/nac-unchained/features/10-misc-stuff. The running programs keep the old
# files until the reboot.
# Other NAC UNCHAINED features keep working. The shared framework goes too
# only when no feature is left. The features 10-carplay-cluster-info and
# 12-carplay-cover of pull request 10 (the same places) go together with it.
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/10-misc-stuff
ASK=1; [ "$1" = "--no-reboot" ] && ASK=0
say() { echo "[NAC UNCHAINED/10] $*"; }

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
mount -o remount,rw /

# a damaged installation (no feature-apply.sh there): undo with the one from this folder
# (whole or not at all; without DISABLED it would apply the feature again instead of undoing it)
if [ ! -f "$FEAT/feature-apply.sh" ]; then
    mkdir -p "$FEAT" && cp "$HERE/payload/feature-apply.sh" "$FEAT/new" && sed -i 's/\r$//' "$FEAT/new" &&
        sed 's/\r$//' "$HERE/payload/feature-apply.sh" | cmp -s - "$FEAT/new" && mv -f "$FEAT/new" "$FEAT/feature-apply.sh" ||
        { rm -f "${FEAT:?}/new"; rmdir "$FEAT" 2>/dev/null
          say "!! cannot copy feature-apply.sh to $FEAT (no room in /opt?) - nothing was undone, 10 stays as it is."; exit 1; }
fi
touch "$FEAT/DISABLED" || { say "!! cannot write $FEAT/DISABLED (no room in /opt?) - nothing was undone, 10 stays as it is."; exit 1; }
sh "$FEAT/feature-apply.sh"; rc=$?
sh "$FEAT/feature-apply.sh" --status
if [ "$rc" != 0 ]; then
    # keep the feature (marked DISABLED): the boot hook retries the undo at every
    # start, and running this uninstaller again finishes the job
    sync
    say "!! NOT everything could be undone - see the lines with !! above."
    say "!! The feature stays registered as DISABLED: the NAC retries the undo at every boot."
    exit 1
fi
for o in 10-carplay-cluster-info 12-carplay-cover; do      # each has its own undo
    [ -f "$BASE/features/$o/feature-apply.sh" ] || continue
    if touch "$BASE/features/$o/DISABLED" && sh "$BASE/features/$o/feature-apply.sh"; then
        rm -rf "${BASE:?}/features/$o"
        say "$o (from pull request 10) removed too"
    else
        sync
        say "!! $o (from pull request 10) could not be undone - see above; run this again."
        exit 1
    fi
done
rm -rf "$FEAT"
say "feature removed (emergency copies of the stock files kept in $BASE/backup/10-misc-stuff)"

if [ -f "$ROOT/_framework/uninstall-framework.sh" ]; then
    sh "$ROOT/_framework/uninstall-framework.sh"
elif [ -z "$(ls -A "$BASE/features" 2>/dev/null)" ]; then
    rm -f "$R/etc/systemd/system/basic.target.wants/nac-unchained.service" "$R/etc/systemd/system/nac-unchained.service" "$BASE/boot-apply.sh"
    say "no NAC UNCHAINED feature left - framework removed"
fi
sync
say "the stock files are back; the running programs change with the REBOOT"

[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/10] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
