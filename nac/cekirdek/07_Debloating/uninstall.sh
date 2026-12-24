#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 07 Debloating - uninstaller (version 2, 22.12: an undo that cannot
# start - no room in /opt - is said; version 1, 22.11)
# Run as root ON THE NAC:   sh 07_Debloating/uninstall.sh [--no-reboot]
# Removes only this feature's own files: our drop-ins next to the six stock
# "thermometer" units and next to CeaService (and the drop-in folders this
# feature made, when nothing else is in them), our unit nacu-dlt-levels.service
# and its link, /opt/nac-unchained/features/07-debloat. If our DLT unit runs,
# the contexts go back to the default level at once. No stock file is touched
# by 07, so after the reboot the NAC is as before it. Other NAC UNCHAINED
# features keep working. The shared framework goes too only when no feature is
# left. The six services start again, and CeaService uses the stock top again,
# with the reboot (--no-reboot: do not ask, used by uninstall-all.sh).
# Check afterwards (read-only): sh 07_Debloating/check-clean.sh
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/07-debloat
ASK=1; [ "$1" = "--no-reboot" ] && ASK=0
say() { echo "[NAC UNCHAINED/07] $*"; }

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
mount -o remount,rw /

# a damaged installation (no feature-apply.sh there): undo with the scripts of this folder
# (whole or not at all: a cut one would run here and at every boot; dlt-levels.sh only gives the DLT log its
# levels back at once - without room for it a reboot does that)
for s in feature-apply.sh dlt-levels.sh; do
    [ -f "$FEAT/$s" ] && continue
    mkdir -p "$FEAT" && cp "$HERE/payload/$s" "$FEAT/new" && sed -i 's/\r$//' "$FEAT/new" &&
        sed 's/\r$//' "$HERE/payload/$s" | cmp -s - "$FEAT/new" && mv -f "$FEAT/new" "$FEAT/$s" && continue
    rm -f "${FEAT:?}/new"
    [ "$s" = feature-apply.sh ] || { say "note: no room for $s in $FEAT - the DLT log gets its stock levels back with the reboot"; continue; }
    rmdir "$FEAT" 2>/dev/null
    say "!! cannot copy $s to $FEAT (no room in /opt?) - nothing was undone, 07 stays as it is."
    exit 1
done
# without this mark feature-apply.sh would apply everything again instead of undoing it
touch "$FEAT/DISABLED" || { say "!! cannot write $FEAT/DISABLED (no room in /opt?) - nothing was undone, 07 stays as it is."; exit 1; }
sh "$FEAT/feature-apply.sh"; rc=$?        # removes our files from /etc, our unit stops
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
say "feature removed"

if [ -f "$ROOT/_framework/uninstall-framework.sh" ]; then
    sh "$ROOT/_framework/uninstall-framework.sh"
elif [ -z "$(ls -A "$BASE/features" 2>/dev/null)" ]; then
    rm -f "$R/etc/systemd/system/basic.target.wants/nac-unchained.service" "$R/etc/systemd/system/nac-unchained.service" "$BASE/boot-apply.sh"
    say "no NAC UNCHAINED feature left - framework removed"
fi
systemctl daemon-reload
sync
say "the six services start again, and CeaService uses the stock top again, with the next reboot"

[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/07] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
