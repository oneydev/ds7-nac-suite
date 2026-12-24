#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 07 Debloating - check-clean.sh (version 1.1, 22.12: grep -x only with -F - the NAC's grep
# finds nothing without it: every drop-in folder "held more"; version 1, 22.11)
# READ-ONLY: does feature 07 leave anything on this NAC? Run as root after
# uninstall.sh and a reboot (or any time - it only reports):
#     sh 07_Debloating/check-clean.sh
# - files: our drop-ins next to the six "thermometer" units and CeaService,
#   our marker .nacu07-made in drop-in folders, the five drop-in folders the
#   stock NAC does not have, our unit and its link, the feature folder; the
#   stock units and their two stock drop-ins (md5 against the 44.07.33.32
#   dump); any file with our names in /bin /sbin /lib /usr /etc /opt /var
#   /home/root;
# - running now: the six services (skipped by a condition at their last
#   start?), the PATH of CeaService, our unit in systemd, our log in /tmp;
# - the DLT levels cannot be read back with the dlt-control of this NAC:
#   uninstall.sh sets our contexts to the default level, and every reboot
#   brings the stock levels;
# - 07 changes no stock file and keeps no backups.
# Lines: OK / LEFT (a trace of 07) / INFO.
# Report: nacu-check7-<time>.txt next to this script.
# ============================================================================
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)        # the copied NAC_UNCHAINED folder (installers, tools - not on the NAC "for good")
STAMP=$(date +%Y%m%d-%H%M%S)
OUT=/tmp/nacu-check7-$STAMP.txt
SYSD=/etc/systemd/system
THERMO="top topmem conn-mqtt-healthy-monitor ovip-sys-gmem-info ovip-sys-diskfree-statistic ovip-core-audio-pulse-monitor"
NOSTOCKDIR="topmem conn-mqtt-healthy-monitor ovip-sys-gmem-info ovip-sys-diskfree-statistic ovip-core-audio-pulse-monitor"
CEA=ovip-core-cea-service.service
LEFT=0
ok()   { echo "  OK    $*"; }
left() { echo "  LEFT  $*"; LEFT=$((LEFT + 1)); }
info() { echo "  INFO  $*"; }
md5()  { md5sum "$1" 2>/dev/null | cut -c1-32; }
absent() {   # absent <path> <what it is>
    if [ -e "$1" ] || [ -L "$1" ]; then left "$1 is still there ($2)"; else ok "$1 absent ($2)"; fi
}
stockmd5() { # stockmd5 <unit file name>: the md5 in the 44.07.33.32 dump
    case "$1" in
        top.service) echo 50629c25eb7abef8633c9b0cb7881dae ;;
        topmem.service) echo 852f8c41e7362b7ff00d589fd3e67a11 ;;
        conn-mqtt-healthy-monitor.service) echo b09d22b42207283e88b81c37add9ee63 ;;
        ovip-sys-gmem-info.service) echo 8f24c9c9a3f701cff5e3436756997a5f ;;
        ovip-sys-diskfree-statistic.service) echo 5285ecce7650eb721e4fc1797064d6df ;;
        ovip-core-audio-pulse-monitor.service) echo 92177ec57eb78f9f44a1b46cdb6148d2 ;;
        ovip-core-cea-service.service) echo 13cac9dab9418046f181f66efcce7e84 ;;
        top.service.d/restrict.conf) echo f5dd53e4c8a507a66ecf787ec8b0686c ;;
        ovip-core-cea-service.service.d/restrict.conf) echo e8c4f39347f15123673d3a5b649e301a ;;
    esac
}

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
{
echo "NAC UNCHAINED / 07 - traces of feature 07 on this NAC, $(date '+%Y-%m-%d %H:%M:%S') (read-only)"
echo "== files"
for u in $THERMO; do
    absent "$SYSD/$u.service.d/nacu07-off.conf" "our drop-in: $u.service does not start"
done
absent "$SYSD/$CEA.d/nacu07-path.conf" "our drop-in: CeaService finds the top of 07 first"
marks=$(find "$SYSD" -name .nacu07-made 2>/dev/null)
if [ -z "$marks" ]; then ok "no marker .nacu07-made in a drop-in folder"
else for m in $marks; do left "our marker $m (a folder 07 made)"; done; fi
for u in $NOSTOCKDIR; do
    d=$SYSD/$u.service.d
    if [ ! -e "$d" ]; then ok "$d absent (as on the stock NAC)"; continue; fi
    rest=$(ls -A "$d" 2>/dev/null | grep -v -x -F -e nacu07-off.conf -e .nacu07-made | tr '\n' ' ')
    if [ -z "$rest" ]; then left "$d is still there (the stock NAC has no such folder; nothing but files of 07 in it)"
    else info "$d holds $rest- not from 07 (the stock NAC has no such folder)"; fi
done
for f in $THERMO; do
    f=$f.service
    if [ "$(md5 "$SYSD/$f")" = "$(stockmd5 "$f")" ]; then ok "$SYSD/$f = stock (07 never changes it)"
    else info "$SYSD/$f differs from the 44.07.33.32 dump or is missing (07 never changes it)"; fi
done
for f in "$CEA" top.service.d/restrict.conf "$CEA.d/restrict.conf"; do
    if [ "$(md5 "$SYSD/$f")" = "$(stockmd5 "$f")" ]; then ok "$SYSD/$f = stock (07 never changes it)"
    else info "$SYSD/$f differs from the 44.07.33.32 dump or is missing (07 never changes it)"; fi
done
for d in top.service.d "$CEA.d"; do
    other=$(ls -A "$SYSD/$d" 2>/dev/null | grep -v -x -F -e restrict.conf -e nacu07-off.conf -e nacu07-path.conf -e .nacu07-made | tr '\n' ' ')
    if [ -z "$other" ]; then ok "$SYSD/$d: nothing else in it but the stock restrict.conf (and the files reported above)"
    else info "$SYSD/$d holds more: $other- not from 07"; fi
done
absent "$SYSD/nacu-dlt-levels.service" "our unit: the quieter DLT log"
absent "$SYSD/multi-user.target.wants/nacu-dlt-levels.service" "the link that starts it"
absent /opt/nac-unchained/features/07-debloat "the feature folder"
# (not the copied NAC_UNCHAINED folder this script runs from - it may lie in /var)
found=$(find /bin /sbin /lib /usr /etc /opt /var /home/root 2>/dev/null | grep -v "^$PKG/" |
        grep -E 'nacu07|07-debloat|nacu-dlt-levels|nacu-check7' |
        grep -v -e '/nacu07-off\.conf$' -e '/nacu07-path\.conf$' -e '/\.nacu07-made$' -e "^$SYSD/nacu-dlt-levels.service$" \
                -e "^$SYSD/multi-user.target.wants/nacu-dlt-levels.service$" -e '^/opt/nac-unchained/features/07-debloat')
if [ -z "$found" ]; then
    ok "no other file with our names in /bin /sbin /lib /usr /etc /opt /var /home/root"
else
    for f in $found; do left "a file with our name: $f"; done
fi

echo "== running now"
for u in $THERMO; do
    a=$(systemctl is-active "$u.service" 2>/dev/null)
    c=$(systemctl show -p ConditionResult "$u.service" 2>/dev/null)
    if [ "$a" = active ]; then ok "$u.service runs (as stock)"
    elif [ "$c" = "ConditionResult=no" ]; then left "$u.service does not run: a condition skipped it at its last start (the drop-in of 07) - it runs again after a reboot"
    else info "$u.service does not run now (${a:-no answer}, ${c:-no answer}) - not a condition of 07"; fi
done
c=$(pidof CeaService 2>/dev/null | cut -d' ' -f1)
if [ -z "$c" ]; then
    info "CeaService does not run now - its PATH not checked"
else
    p=$(tr '\0' '\n' < "/proc/$c/environ" 2>/dev/null | sed -n 's/^PATH=//p')
    case "$p" in
        *07-debloat*) left "CeaService (pid $c) still runs with the PATH of 07 ($p) - gone after the reboot" ;;
        *) ok "CeaService (pid $c) runs with PATH=$p (no folder of 07 in it)" ;;
    esac
fi
s=$(systemctl show -p LoadState nacu-dlt-levels.service 2>/dev/null)
case "$s" in
    *=loaded*) left "systemd still has nacu-dlt-levels.service loaded ($s) - gone after a reboot" ;;
    *) ok "systemd: nacu-dlt-levels.service not loaded (${s:-no answer})" ;;
esac
if ps 2>/dev/null | grep -v grep | grep -q 'dlt-levels\.sh'; then left "dlt-levels.sh is running"
else ok "dlt-levels.sh is not running"; fi
t=$(ls /tmp 2>/dev/null | grep -E 'nacu07|nacu-check7' | grep -v "^${OUT##*/}$" | tr '\n' ' ')
[ -z "$t" ] || info "in /tmp (RAM, gone after a reboot): $t"
info "the DLT levels cannot be read back here: uninstall.sh set our contexts to the default level, and a reboot brings all stock levels"

echo "== other NAC UNCHAINED features"
f=$(ls /opt/nac-unchained/features 2>/dev/null | tr '\n' ' ')
if [ -n "$f" ]; then
    info "installed: $f- the shared framework (/opt/nac-unchained, nac-unchained.service) stays for them"
elif [ -e $SYSD/nac-unchained.service ] || [ -e /opt/nac-unchained/boot-apply.sh ]; then
    left "no feature installed, but the shared framework is still there"
else
    ok "no feature installed and no framework"
fi

echo
if [ "$LEFT" = 0 ]; then echo "RESULT: no trace of feature 07 (it changes no stock file and keeps no backups)"
else echo "RESULT: $LEFT trace(s) of feature 07 - see the LEFT lines"; fi
} > "$OUT" 2>&1
cat "$OUT"
if cp "$OUT" "$HERE/" 2>/dev/null; then
    sync; echo "[NAC UNCHAINED/07] report saved next to this script: $HERE/${OUT##*/}"
else
    echo "[NAC UNCHAINED/07] report stays in $OUT"
fi
