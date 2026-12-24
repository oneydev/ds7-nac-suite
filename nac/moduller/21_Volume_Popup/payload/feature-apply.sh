#!/bin/sh
# 21 Volume Popup - feature-apply.sh (local, 2026-12-22). Run by install.sh, uninstall.sh and at every start.
#   (nothing)  our 2 units and their links as they should be; with DISABLED, or switched off by the guard: all away
#   --status   report only
# No stock file is changed. NACU_ROOT is only for tests on a PC.
R=${NACU_ROOT:-}
ID=21-volume-popup; D=$R/opt/nac-unchained/features/$ID; ST=$D/state
SYSD=$R/etc/systemd/system; WANTS=$SYSD/oip-cpi-mandatory.target.wants
OLDW=$SYSD/unfocussed.target.wants     # where the first version had its links
UNITS="nacu21-volume.service nacu21-guard.service"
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
    if grep -q AUDIO_0008SkinLogic "$R/proc/mounts" 2>/dev/null; then say "  this start: our pop-up"; else say "  this start: the stock pop-up"; fi
    tail -n 5 "$ST/boots.log" 2>/dev/null | sed "s/^/$ID:     /"; exit 0
fi
for u in $UNITS; do [ -L "$OLDW/$u" ] && { rw; rm -f "${OLDW:?}/${u:?}"; say "removed the old link of $u"; }; done
if [ "$OFF" = 0 ]; then
    [ -d "$WANTS" ] || { fail "$WANTS is not there - nothing done"; exit 1; }
    for u in $UNITS; do
        if ! cmp -s "$D/$u" "$SYSD/$u"; then
            rw
            if cp "$D/$u" "$SYSD/$u.nacu21-new" && chmod 644 "$SYSD/$u.nacu21-new" && sync && mv -f "$SYSD/$u.nacu21-new" "$SYSD/$u"; then say "installed $u"
            else rm -f "${SYSD:?}/${u:?}.nacu21-new"; fail "cannot install $u"; continue; fi
        fi
        [ -L "$WANTS/$u" ] || { rw; ln -s "../$u" "$WANTS/$u" || fail "cannot enable $u"; }
    done
else
    systemctl stop nacu21-guard.service 2>/dev/null
    sh "$D/volume-boot.sh" off || fail "our pop-up is still laid over the stock one (gone after a restart)"
    for u in $UNITS; do for d in "$WANTS" "$SYSD"; do
        [ -e "$d/$u" ] || [ -L "$d/$u" ] || continue
        rw; rm -f "${d:?}/${u:?}"; if [ -e "$d/$u" ] || [ -L "$d/$u" ]; then fail "cannot remove $d/$u"; else say "removed $d/$u"; fi
    done; done
fi
[ "$changed" = 1 ] && { sync; systemctl daemon-reload 2>/dev/null; mount -o remount,ro / 2>/dev/null || true; }
[ "$FAILS" = 0 ]

