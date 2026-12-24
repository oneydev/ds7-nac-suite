#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 01 AA AutoStart - uninstaller
# Run as root ON THE NAC:   sh 01_AA_AutoStart/uninstall.sh
# Removes only this feature; other NAC UNCHAINED features keep working.
# The shared framework goes too only when no feature is left.
# Backups in /opt/nac-unchained/backup are kept. No reboot needed
# (the option --no-reboot is accepted for uninstall-all.sh and ignored).
# Check afterwards (read-only): sh 01_AA_AutoStart/check-clean.sh
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/01-aa-autostart
say() { echo "[NAC UNCHAINED/01] $*"; }

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
mount -o remount,rw /

RULE=$R/etc/udev/rules.d/90-nacu-aa-autoconnect.rules
UNIT=$R/etc/systemd/system/nacu-aa-connect@.service
if [ -f "$FEAT/feature-apply.sh" ]; then
    touch "$FEAT/DISABLED" && sh "$FEAT/feature-apply.sh"          # removes our udev rule and unit from /etc
fi
rm -f "$RULE" "$UNIT"               # also without that script (a damaged installation)
for f in "$RULE" "$UNIT"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    # keep the feature (marked DISABLED): the boot hook retries the undo at every
    # start, and running this uninstaller again finishes the job
    systemctl daemon-reload
    sync
    say "!! cannot remove $f - NOT everything could be undone. Run this uninstaller again."
    [ ! -e "$FEAT/DISABLED" ] || say "!! The feature stays registered as DISABLED: the NAC also retries the undo at every boot."
    exit 1
done
rm -rf "$FEAT"
say "feature removed"

if [ -f "$ROOT/_framework/uninstall-framework.sh" ]; then
    sh "$ROOT/_framework/uninstall-framework.sh"
elif [ -z "$(ls -A "$BASE/features" 2>/dev/null)" ]; then
    rm -f "$R/etc/systemd/system/basic.target.wants/nac-unchained.service" "$R/etc/systemd/system/nac-unchained.service" "$BASE/boot-apply.sh"
    say "no NAC UNCHAINED feature left - framework removed (backups kept in $BASE/backup)"
fi

systemctl daemon-reload
udevadm control --reload
sync

for b in "$BASE/backup/01-aa-autostart/vendor-aa-autoconnect" "$BASE/backup/vendor-aa-autoconnect"; do
    if [ -f "$b/90-aa-autoconnect.rules" ]; then
        say "to bring the previous fix back:"
        say "  cp $b/90-aa-autoconnect.rules /etc/udev/rules.d/ && udevadm control --reload"
        break
    fi
done
