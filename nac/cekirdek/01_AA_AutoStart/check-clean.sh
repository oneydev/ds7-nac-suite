#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 01 AA AutoStart - check-clean.sh (version 1, 22.12)
# READ-ONLY: does feature 01 leave anything on this NAC? Run as root after
# uninstall.sh (or any time - it only reports; 01 needs no reboot):
#     sh 01_AA_AutoStart/check-clean.sh
# - files: our udev rule, our unit, the feature folder; any other file with our
#   names in /bin /sbin /lib /usr /etc /opt /var /home/root (also a half-written
#   one next to its place);
# - running now: aa-connect.sh (it works for up to some minutes after a phone was
#   plugged in), our unit in systemd, our log in /tmp (RAM);
# - kept by design: the copy of the PREVIOUS Android Auto fix (not from NAC
#   UNCHAINED: 90-aa-autoconnect.rules and /opt/aa-autoconnect), if the installer
#   found one on this NAC and retired it. 01 changes no stock file.
# Lines: OK / LEFT (a trace of 01) / KEPT (by design) / INFO.
# Report: nacu-check1-<time>.txt next to this script. Exit code: 0 = no trace.
# NACU_ROOT / NACU_TMP are only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
TMPD=${NACU_TMP:-/tmp}
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)        # the copied NAC_UNCHAINED folder (installers, tools - not on the NAC "for good")
OUT=$TMPD/nacu-check1-$(date +%Y%m%d-%H%M%S).txt
ID=01-aa-autostart
SYSD=$R/etc/systemd/system
RULE=$R/etc/udev/rules.d/90-nacu-aa-autoconnect.rules
UNIT=$SYSD/nacu-aa-connect@.service
FEAT=$R/opt/nac-unchained/features/$ID
BKP=$R/opt/nac-unchained/backup
OLD_RULE=$R/etc/udev/rules.d/90-aa-autoconnect.rules       # the previous fix
OLD_DIR=$R/opt/aa-autoconnect
LEFT=0
ok()   { echo "  OK    $*"; }
left() { echo "  LEFT  $*"; LEFT=$((LEFT + 1)); }
kept() { echo "  KEPT  $*"; }
info() { echo "  INFO  $*"; }
absent() {   # absent <path> <what it is>
    if [ -e "$1" ] || [ -L "$1" ]; then left "$1 is still there ($2)"; else ok "$1 absent ($2)"; fi
}
running() {  # running <text>: the processes with it in their command line (read by the shell itself, no program is started)
    for rn_d in "$R"/proc/[0-9]*; do
        rn_l=""; { read -r rn_l < "$rn_d/cmdline"; } 2>/dev/null
        case "$rn_l" in *"$1"*) echo "${rn_d##*/}" ;; esac
    done
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
{
echo "NAC UNCHAINED / 01 - traces of feature 01 on this NAC, $(date '+%Y-%m-%d %H:%M:%S') (read-only)"
echo "== files"
absent "$RULE" "our udev rule: a plugged phone starts Android Auto"
absent "$UNIT" "our unit, started by that rule"
absent "$FEAT" "the feature folder"
b=""
for d in "$BKP/$ID/vendor-aa-autoconnect" "$BKP/vendor-aa-autoconnect"; do       # the second: 01 of 17.11
    [ -e "$d/90-aa-autoconnect.rules" ] && { b=$d; break; }
done
if [ -n "$b" ]; then
    kept "$b - the copy of the previous Android Auto fix (not from NAC UNCHAINED), retired when 01 was installed"
    [ -e "$OLD_RULE" ] || info "to bring that fix back: cp $b/90-aa-autoconnect.rules /etc/udev/rules.d/ and then udevadm control --reload"
else
    ok "no copy of a previous Android Auto fix (the installer found none)"
fi
if [ -e "$OLD_RULE" ]; then info "$OLD_RULE is there - the previous Android Auto fix works on this NAC (not from NAC UNCHAINED)"
elif [ -e "$OLD_DIR" ]; then info "$OLD_DIR is there - the folder of the previous Android Auto fix, without its rule it does nothing (not from NAC UNCHAINED)"; fi
# (not the copied NAC_UNCHAINED folder this script runs from - it may lie in /var)
found=$(find "$R/bin" "$R/sbin" "$R/lib" "$R/usr" "$R/etc" "$R/opt" "$R/var" "$R/home/root" 2>/dev/null | grep -v "^$PKG/" |
        grep -E '01-aa-autostart|nacu-aa-|nacu01|nacu-check1-' | grep -v -e "^$BKP/$ID" -e "^$FEAT" -e "^$RULE\$" -e "^$UNIT\$")   # those: above
if [ -z "$found" ]; then ok "no other file with our names in /bin /sbin /lib /usr /etc /opt /var /home/root"
else for f in $found; do left "a file with our name: $f"; done; fi
[ -d "$BKP/$ID" ] && [ -z "$b" ] && left "$BKP/$ID is there without the copy it is for: $(ls -A "$BKP/$ID" | tr '\n' ' ')"

echo "== running now"
p=$(running "$ID/aa-connect.sh" | tr '\n' ' ')
if [ -z "$p" ]; then ok "aa-connect.sh does not run"
else left "aa-connect.sh still runs (pid $p) - it ends by itself, at most some minutes after the phone was plugged in"; fi
s=$(systemctl show -p LoadState nacu-aa-connect@1-1.service 2>/dev/null)
case "$s" in
    *=loaded*) left "systemd still has nacu-aa-connect@.service loaded ($s) - gone after a reboot" ;;
    *) ok "systemd: nacu-aa-connect@.service not loaded (${s:-no answer})" ;;
esac
t=$(ls "$TMPD" 2>/dev/null | grep -E 'nacu-aa-connect|nacu-check1-' | grep -v "^${OUT##*/}$" | tr '\n' ' ')
[ -z "$t" ] || info "in /tmp (RAM, gone after a reboot): $t"

echo "== other NAC UNCHAINED features"
f=$(ls "$R/opt/nac-unchained/features" 2>/dev/null | tr '\n' ' ')
if [ -n "$f" ]; then
    info "installed: $f- the shared framework (/opt/nac-unchained, nac-unchained.service) stays for them"
elif [ -e "$SYSD/nac-unchained.service" ] || [ -e "$R/opt/nac-unchained/boot-apply.sh" ]; then
    left "no feature installed, but the shared framework is still there"
else
    ok "no feature installed and no framework"
fi

echo
if [ "$LEFT" = 0 ]; then echo "RESULT: no trace of feature 01 (it changes no stock file)"
else echo "RESULT: $LEFT trace(s) of feature 01 - see the LEFT lines"; fi
} > "$OUT" 2>&1
cat "$OUT"
if cp "$OUT" "$HERE/" 2>/dev/null; then
    sync; echo "[NAC UNCHAINED/01] report saved next to this script: $HERE/${OUT##*/}"
else
    echo "[NAC UNCHAINED/01] report stays in $OUT"
fi
[ "$LEFT" = 0 ]
