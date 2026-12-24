#!/bin/sh
# 22 Standby Clock - feature-apply.sh (mount --bind + guard; stok dosyaya dokunmaz)
R=${NACU_ROOT:-}
ID=22-standby-clock; D=$R/opt/nac-unchained/features/$ID; ST=$D/state
SYSD=$R/etc/systemd/system; WANTS=$SYSD/oip-cpi-mandatory.target.wants
UNITS="nacu22-standby.service nacu22-guard.service"
changed=0; FAILS=0
say() { echo "$ID: $*"; }
fail() { say "!! $*"; FAILS=$((FAILS + 1)); }
rw() { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }
OFF=0; [ -e "$D/DISABLED" ] && OFF=1; [ -e "$ST/tripped" ] && OFF=1
if [ "$1" = --status ]; then
    s=on; [ -e "$ST/tripped" ] && s="switched OFF by its guard ($(cat "$ST/tripped"))"; [ -e "$D/DISABLED" ] && s=DISABLED
    say "state: $s; starts not confirmed yet: $(cat "$ST/pending" 2>/dev/null || echo 0)"
    for u in $UNITS; do
        t=present; cmp -s "$D/$u" "$SYSD/$u" || t="absent or different"; [ -L "$WANTS/$u" ] || t="$t, NOT enabled"; say "  $u: $t"
    done
    if grep -q HMI_StandByPanel_DS "$R/proc/mounts" 2>/dev/null; then say "  this start: our standby clock"; else say "  this start: stock standby"; fi
    tail -n 5 "$ST/boots.log" 2>/dev/null | sed "s/^/$ID:     /"; exit 0
fi
if [ "$OFF" = 0 ]; then
    [ -d "$WANTS" ] || { fail "$WANTS yok"; exit 1; }
    for u in $UNITS; do
        if ! cmp -s "$D/$u" "$SYSD/$u"; then
            rw
            if cp "$D/$u" "$SYSD/$u.nacu22-new" && chmod 644 "$SYSD/$u.nacu22-new" && sync && mv -f "$SYSD/$u.nacu22-new" "$SYSD/$u"; then say "installed $u"
            else rm -f "${SYSD:?}/${u:?}.nacu22-new"; fail "cannot install $u"; continue; fi
        fi
        [ -L "$WANTS/$u" ] || { rw; ln -s "../$u" "$WANTS/$u" || fail "cannot enable $u"; }
    done
else
    systemctl stop nacu22-guard.service 2>/dev/null
    sh "$D/standby-boot.sh" off || fail "standby bind-mount kaldirilamadi (reboot sonrasi kalkar)"
    for u in $UNITS; do for d in "$WANTS" "$SYSD"; do
        [ -e "$d/$u" ] || [ -L "$d/$u" ] || continue
        rw; rm -f "${d:?}/${u:?}"; if [ -e "$d/$u" ] || [ -L "$d/$u" ]; then fail "cannot remove $d/$u"; else say "removed $d/$u"; fi
    done; done
fi
[ "$changed" = 1 ] && { sync; systemctl daemon-reload 2>/dev/null; mount -o remount,ro / 2>/dev/null || true; }
[ "$FAILS" = 0 ]
