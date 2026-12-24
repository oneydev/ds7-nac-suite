#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 10 Misc Stuff - check-clean.sh (version 2, 23.12.2026)
# READ-ONLY: does feature 10 leave anything on this NAC? Run as root after
# uninstall.sh and a reboot (or any time - it only reports):
#     sh 10_Misc_Stuff/check-clean.sh
# - the four places in /usr/bin/ExportController, /usr/bin/ExportProtocol and
#   /usr/lib/libiap.so: the stock bytes there (asked from this folder's own
#   payload/feature-apply.sh --status); the three files against the emergency
#   copies: the same bytes, mode, owner and time;
# - the feature folder; any file with our names in /bin /sbin /lib /usr /etc
#   /opt /var /home/root;
# - kept by design (like the backups of every NAC UNCHAINED feature): the
#   emergency copies in /opt/nac-unchained/backup/10-misc-stuff.
# Lines: OK / LEFT (a trace of 10) / KEPT (by design) / INFO. Exit code 0: no trace.
# Report: nacu-check10-<time>.txt next to this script.
# NACU_ROOT / NACU_TMP are only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)        # the copied NAC_UNCHAINED folder (installers, tools - not on the NAC "for good")
OUT=${NACU_TMP:-/tmp}/nacu-check10-$(date +%Y%m%d-%H%M%S).txt
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/10-misc-stuff
BKP=$BASE/backup/10-misc-stuff
FILES="/usr/bin/ExportController /usr/bin/ExportProtocol /usr/lib/libiap.so"
LEFT=0
ok()   { echo "  OK    $*"; }
left() { echo "  LEFT  $*"; LEFT=$((LEFT + 1)); }
kept() { echo "  KEPT  $*"; }
info() { echo "  INFO  $*"; }
lsl() { ls -ld "$1" 2>/dev/null | awk '{ print $1, $3, $4 }'; }       # permissions, owner, group (the NAC has no stat)
lst() { ls -ld "$1" 2>/dev/null | awk '{ print $6, $7, $8 }'; }       # date

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -f "$HERE/payload/feature-apply.sh" ] || { echo "payload/feature-apply.sh not found next to check-clean.sh - copy the whole NAC_UNCHAINED folder"; exit 1; }
{
echo "NAC UNCHAINED / 10 - traces of feature 10 on this NAC, $(date '+%Y-%m-%d %H:%M:%S') (read-only)"
echo "== files"
sed 's/\r$//' "$HERE/payload/feature-apply.sh" > "$OUT.fa"; n=0
while read -r w s t; do
    case "$s" in
        *:) n=$((n + 1))
            case "$t" in
                "off (the stock byte)"*) ok "$s the stock byte -${t##* -}" ;;
                "on (our byte)"*) left "$s still our byte -${t##* -}" ;;
                *) info "$s $t (another firmware, or someone else's change)" ;;
            esac ;;
    esac
done <<EOF
$(sh "$OUT.fa" --status | grep '^10-misc-stuff:   ')
EOF
rm -f "$OUT.fa"
[ "$n" = 4 ] || left "payload/feature-apply.sh told the state of $n of the 4 places - copy the whole NAC_UNCHAINED folder and run this again"
for f in $FILES; do
    b=$BKP/${f##*/}
    [ -f "$b" ] || { info "$f: no emergency copy to compare with ($(lsl "$R$f"))"; continue; }
    if cmp -s "$b" "$R$f"; then
        ok "$f: byte for byte as before the first change"
        a=$(lsl "$R$f"); c=$(lsl "$b")
        if [ "$a" = "$c" ]; then ok "$f mode and owner as before the first change: $a"
        else left "$f mode and owner: $a - before the first change: $c (the emergency copy)"; fi
        a=$(lst "$R$f"); c=$(lst "$b")
        if [ "$a" = "$c" ]; then ok "$f time as before the first change: $a"
        else info "$f time: $a, before the first change: $c - only the file date"; fi
    else
        info "$f differs from the emergency copy $b (the lines above say whether a byte of ours is there)"
    fi
done
if [ -e "$FEAT" ] || [ -L "$FEAT" ]; then left "$FEAT is still there (the feature folder)"; else ok "$FEAT absent (the feature folder)"; fi
if [ -d "$BKP" ]; then
    for n in $(ls -A "$BKP"); do
        case " $FILES " in
            *"/$n "*) kept "$BKP/$n - emergency copy (backups of every NAC UNCHAINED feature stay by design; harmless)" ;;
            *) left "$BKP has more than the emergency copies: $n" ;;
        esac
    done
else
    ok "$BKP absent"
fi
# (not the copied NAC_UNCHAINED folder this script runs from - it may lie in /var)
found=$(for d in bin sbin lib usr etc opt var home/root; do [ -d "$R/$d" ] && find "$R/$d" 2>/dev/null; done | grep -v "^$PKG/" |
        grep -E 'nacu10|10-misc-stuff|nacu-check10' | grep -v -e "^$BKP" -e "^$FEAT")       # those two: above
if [ -z "$found" ]; then
    ok "no other file with our names in /bin /sbin /lib /usr /etc /opt /var /home/root"
else
    for f in $found; do left "a file with our name: $f"; done
fi

echo "== other NAC UNCHAINED features"
f=$(ls "$BASE/features" 2>/dev/null | tr '\n' ' ')
if [ -n "$f" ]; then
    info "installed: $f- the shared framework (/opt/nac-unchained, nac-unchained.service) stays for them"
elif [ -e "$R/etc/systemd/system/nac-unchained.service" ] || [ -e "$BASE/boot-apply.sh" ]; then
    left "no feature installed, but the shared framework is still there"
else
    ok "no feature installed and no framework"
fi

echo
if [ "$LEFT" = 0 ]; then echo "RESULT: no trace of feature 10 (only its emergency copies, kept by design)"
else echo "RESULT: $LEFT trace(s) of feature 10 - see the LEFT lines"; fi
} > "$OUT" 2>&1
cat "$OUT"
if cp "$OUT" "$HERE/" 2>/dev/null; then
    sync; echo "[NAC UNCHAINED/10] report saved next to this script: $HERE/${OUT##*/}"
else
    echo "[NAC UNCHAINED/10] report stays in $OUT"
fi
[ "$LEFT" = 0 ]
