#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 01 AA AutoStart - feature-apply.sh
# Idempotent. Run by install.sh and at every boot by nac-unchained.service.
#  - normal:   makes sure the udev rule and the systemd template in /etc are
#              present and identical to the copies in this folder
#  - DISABLED: a file named DISABLED in this folder -> removes them from /etc
# Exit code: 0 when that is done, 1 otherwise (lines with !!).
# ============================================================================
R=${NACU_ROOT:-}       # only for tests on a PC (empty on the NAC)
D=$R/opt/nac-unchained/features/01-aa-autostart
RULE=$R/etc/udev/rules.d/90-nacu-aa-autoconnect.rules
UNIT=$R/etc/systemd/system/nacu-aa-connect@.service
changed=0; FAILS=0

fail() { echo "01-aa-autostart: !! $*"; FAILS=$((FAILS + 1)); }
rw() { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }

put() {   # put <source> <target> <mode>: whole or not at all - a new file next to it, compared, then swapped in
    cmp -s "$1" "$2" 2>/dev/null && return 0
    rw; pu_n=$2.nacu01-new
    if cp "$1" "$pu_n" 2>/dev/null && cmp -s "$1" "$pu_n" && chmod "$3" "$pu_n" && mv -f "$pu_n" "$2"; then echo "01-aa-autostart: installed $2"
    else rm -f "$pu_n"; fail "cannot install $2"; fi
}

if [ -e "$D/DISABLED" ]; then
    for f in "$RULE" "$UNIT"; do
        [ -e "$f" ] || [ -L "$f" ] || continue
        rw; rm -f "$f"
        if [ -e "$f" ] || [ -L "$f" ]; then fail "cannot remove $f"; else echo "01-aa-autostart: DISABLED - removed $f"; fi
    done
else
    put "$D/90-nacu-aa-autoconnect.rules" "$RULE" 644
    put "$D/nacu-aa-connect@.service"     "$UNIT" 644
fi

if [ "$changed" = 1 ]; then
    sync
    systemctl daemon-reload 2>/dev/null
    udevadm control --reload 2>/dev/null
fi
[ "$FAILS" = 0 ]
