#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 07 Debloating - feature-apply.sh (version 2.1, 22.12: our files
# in /etc whole or not at all on a full disk, a config edited on Windows;
# version 2, 23.11: the defaults are five thermometers, the audio one and parts
# 2 and 3 left stock)
# Idempotent. Run by install.sh and at every boot by nac-unchained.service.
#     sh feature-apply.sh            apply / undo
#     sh feature-apply.sh --status   only report, change nothing
#  - normal: for the parts switched on in the config, makes sure our own files
#    in /etc are there and identical to the copies in this folder:
#      1. THERMOMETERS: <unit>.service.d/nacu07-off.conf next to each listed
#         stock "thermometer" unit - systemd skips the unit (not a failure);
#      2. CEA_TOP=1 (off by default): ovip-core-cea-service.service.d/nacu07-path.conf -
#         CeaService finds bin/top of this folder first;
#      3. DLT_LEVELS=1 (off by default): /etc/systemd/system/nacu-dlt-levels.service + its link
#         in multi-user.target.wants (dlt-levels.sh);
#    and removes them for the parts switched off.
#  - DISABLED: a file named DISABLED in this folder -> all three parts off. If
#    our DLT unit runs, it is stopped and the contexts go back to the default
#    level at once.
# A drop-in folder this feature has to make (the stock NAC has only
# top.service.d and ovip-core-cea-service.service.d) holds our marker
# .nacu07-made and goes again when nothing else is in it - also when this
# feature folder was lost. systemd reads only *.conf in such a folder.
# Independence: no stock or other feature's file is changed; only files with
# our own names are added and removed. A stock unit reads our drop-in when it
# starts: a reboot.
# Exit code: 0 when everything asked for is done, 1 otherwise (the lines with
# !! say what).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
set -f
R=${NACU_ROOT:-}
ID=07-debloat
D=$R/opt/nac-unchained/features/$ID
SYSD=$R/etc/systemd/system
ALL_THERMO="top topmem conn-mqtt-healthy-monitor ovip-sys-gmem-info ovip-sys-diskfree-statistic ovip-core-audio-pulse-monitor"
# the default list: without the audio one (while it runs, the audio output is never idle)
DEFAULT_THERMO="top topmem conn-mqtt-healthy-monitor ovip-sys-gmem-info ovip-sys-diskfree-statistic"
OFFCONF=nacu07-off.conf
CEA=ovip-core-cea-service.service
PATHCONF=nacu07-path.conf
MARK=.nacu07-made
UNIT=nacu-dlt-levels.service
UNIT_DST=$SYSD/$UNIT
WANTSDIR=$SYSD/multi-user.target.wants
UNIT_WANTS=$WANTSDIR/$UNIT
MADE_WANTS=$D/made-wants-dir       # made multi-user.target.wants (the stock NAC has it)
LEVELS=$D/dlt-levels.sh
changed=0; FAILS=0

say()  { echo "$ID: $*"; }
fail() { echo "$ID: !! $*"; FAILS=$((FAILS + 1)); }
rw()   { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }
present() { if [ -e "$1" ] || [ -L "$1" ]; then echo present; else echo absent; fi; }
listed() {   # listed WORD LIST
    for _w in $2; do [ "$_w" = "$1" ] && return 0; done
    return 1
}
put() {      # put <source> <target> <mode>: whole or not at all - a new file next to it, compared, then swapped in
    cmp -s "$1" "$2" 2>/dev/null && return 0
    rw; pu_n=$2.nacu07-new
    if cp "$1" "$pu_n" 2>/dev/null && cmp -s "$1" "$pu_n" && chmod "$3" "$pu_n" && mv -f "$pu_n" "$2"; then say "installed $2"
    else rm -f "$pu_n"; fail "cannot install $2"; fi
}
dropin_on() {   # dropin_on <unit> <our file>: our drop-in next to the stock ones
    _dir=$SYSD/$1.d
    if [ ! -d "$_dir" ]; then
        rw
        # (touch, not ": >": in the NAC's shell a ":" that cannot write ends the whole script)
        mkdir -p "$_dir" && touch "$_dir/$MARK" || { rmdir "$_dir" 2>/dev/null; fail "cannot make $_dir"; return; }
    fi
    put "$D/$2" "$_dir/$2" 644
}
dropin_off() {  # dropin_off <unit> <our file>
    _dir=$SYSD/$1.d
    _f=$_dir/$2
    if [ -e "$_f" ] || [ -L "$_f" ]; then
        rw; rm -f "$_f"
        if [ -e "$_f" ] || [ -L "$_f" ]; then fail "cannot remove $_f"; return; fi
        say "removed $_f"
    fi
    [ -e "$_dir/$MARK" ] || return 0
    # a folder we made: away when nothing else is in it. With someone else's
    # file in it the folder is theirs now - only our marker goes.
    if [ -z "$(ls -A "$_dir" 2>/dev/null | grep -v -x -F "$MARK")" ]; then
        rw; rm -f "$_dir/$MARK"; rmdir "$_dir" 2>/dev/null
        if [ -d "$_dir" ]; then touch "$_dir/$MARK"; fail "cannot remove $_dir"; else say "removed $_dir (made by this feature, now empty)"; fi
    else
        rw; rm -f "$_dir/$MARK"
    fi
}
drop_wants() {  # multi-user.target.wants: only if this feature made it, and only when empty
    [ -e "$MADE_WANTS" ] || return 0
    if [ ! -d "$WANTSDIR" ]; then
        rm -f "$MADE_WANTS"
    elif [ -z "$(ls -A "$WANTSDIR" 2>/dev/null)" ]; then
        rw
        if rmdir "$WANTSDIR"; then rm -f "$MADE_WANTS"; say "removed $WANTSDIR (made by this feature, now empty)"
        else fail "cannot remove $WANTSDIR (made by this feature, now empty)"; fi
    fi
}
dlt_off() {     # our DLT unit away; the contexts back to the default level if it ran
    if [ -e "$UNIT_DST" ] || [ -L "$UNIT_WANTS" ] || [ -e "$UNIT_WANTS" ]; then
        # (called by the guard inside that unit: it must not stop itself half-way - it idles until the reboot)
        if [ -z "$NACU07_FROM_GUARD" ] && [ "$(systemctl is-active "$UNIT" 2>/dev/null)" = active ]; then
            systemctl stop "$UNIT" 2>/dev/null
            if [ -f "$LEVELS" ] && sh "$LEVELS" --restore; then
                say "the DLT contexts are back at the default level"
            else
                say "the DLT contexts get their stock levels back with the reboot"
            fi
        fi
    fi
    for _f in "$UNIT_WANTS" "$UNIT_DST"; do
        [ -e "$_f" ] || [ -L "$_f" ] || continue
        rw; rm -f "$_f"
        if [ -e "$_f" ] || [ -L "$_f" ]; then fail "cannot remove $_f"; else say "removed $_f"; fi
    done
    drop_wants
}

THERMOMETERS=$DEFAULT_THERMO; CEA_TOP=0; DLT_LEVELS=0
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows
OFF=0; [ -e "$D/DISABLED" ] && OFF=1
# the safety guard (dlt-levels.sh) switched a part off after the stock recovery ran for
# CeaService / the DLT daemon: it stays off until install.sh is run again
STATUSF=$R/var/lib/systemd/system_status.txt
BASEF=${NACU_TMP:-/tmp}/nacu07-status-size
CEA_ACT=0; [ "$OFF" = 0 ] && [ "$CEA_TOP" = 1 ] && [ ! -e "$D/tripped-cea" ] && CEA_ACT=1
DLT_ACT=0; [ "$OFF" = 0 ] && [ "$DLT_LEVELS" = 1 ] && [ ! -e "$D/tripped-dlt" ] && DLT_ACT=1

if [ "$1" = "--status" ]; then
    say "state: $([ "$OFF" = 1 ] && echo "DISABLED (switched off)" || echo on)"
    say "  config: CEA_TOP=$CEA_TOP DLT_LEVELS=$DLT_LEVELS THERMOMETERS=\"$THERMOMETERS\" ($D/config)"
    for t07 in $ALL_THERMO; do
        u07=$t07.service
        if [ ! -f "$SYSD/$u07" ]; then s07="not on this NAC"
        elif [ -e "$SYSD/$u07.d/$OFFCONF" ]; then s07="switched off by us (our drop-in)"
        else s07="stock (no drop-in of ours)"; fi
        [ -z "$R" ] && s07="$s07; now: $(systemctl is-active "$u07" 2>/dev/null)"
        say "  thermometer $u07: $s07"
    done
    say "  CeaService top: our drop-in $SYSD/$CEA.d/$PATHCONF: $(present "$SYSD/$CEA.d/$PATHCONF"); $D/bin/top: $(present "$D/bin/top")"
    [ "$CEA_TOP" = 1 ] || say "  CeaService top: switched off in the config (CEA_TOP=$CEA_TOP, the default) - CeaService is left as stock"
    if [ -z "$R" ] && [ "$CEA_ACT" = 1 ]; then
        c07=$(pidof CeaService 2>/dev/null | cut -d' ' -f1)
        if [ -z "$c07" ]; then
            say "  running now: CeaService does not run"
        else
            p07=$(tr '\0' '\n' < "/proc/$c07/environ" 2>/dev/null | sed -n 's/^PATH=//p')
            case "$p07" in
                /opt/nac-unchained/features/$ID/bin:*) say "  running now: CeaService (pid $c07) finds our top (PATH=$p07)" ;;
                *) say "  running now: CeaService (pid $c07) uses the stock top (PATH=$p07) - ours from its next start (reboot)" ;;
            esac
        fi
    fi
    say "  quieter DLT log: unit $UNIT_DST: $(present "$UNIT_DST"), enabled: $(present "$UNIT_WANTS")"
    if [ -z "$R" ]; then
        say "  running now: $UNIT $(systemctl is-active "$UNIT" 2>/dev/null); last pass: $(tail -n 1 /tmp/nacu07-dlt.log 2>/dev/null || echo none)"
    fi
    if [ "$DLT_ACT" = 1 ]; then
        [ -f "$LEVELS" ] && sh "$LEVELS" --list | sed "s/^/$ID:   /"
    else
        say "  quieter DLT log: switched off - no context is set"
    fi
    for t07 in cea dlt; do
        [ -e "$D/tripped-$t07" ] && say "  !! SAFETY GUARD switched this part off: $(cat "$D/tripped-$t07" 2>/dev/null) [remove $D/tripped-$t07 or run install.sh to try again]"
    done
    rc07=$(grep -c 'RECOVER: ovip-core-cea-service' "$STATUSF" 2>/dev/null); rd07=$(grep -c 'RECOVER: dlt:' "$STATUSF" 2>/dev/null)
    say "  stock recovery runs on record ($STATUSF): CeaService ${rc07:-0}, DLT daemon ${rd07:-0} (the 4th crash of CeaService makes the stock recovery delete its stored data)"
    exit 0
fi

# how often the stock recovery had run for CeaService / the DLT daemon at boot, for the guard
# ("CEA DLT"; once per boot: /tmp is RAM)
if [ ! -e "$BASEF" ]; then
    bc07=$(grep -c 'RECOVER: ovip-core-cea-service' "$STATUSF" 2>/dev/null); bd07=$(grep -c 'RECOVER: dlt:' "$STATUSF" 2>/dev/null)
    echo "${bc07:-0} ${bd07:-0}" > "$BASEF" 2>/dev/null
fi
for t07 in cea dlt; do
    [ "$OFF" = 0 ] && [ -e "$D/tripped-$t07" ] &&
        fail "SAFETY GUARD switched this part off: $(cat "$D/tripped-$t07" 2>/dev/null) [remove $D/tripped-$t07 or run install.sh to try again]"
done

# ---- 1. the thermometers ----
for t07 in $THERMOMETERS; do
    listed "$t07" "$ALL_THERMO" ||
        fail "THERMOMETERS: \"$t07\" is not one of the six stock thermometer services - left alone (only: $ALL_THERMO)"
done
for t07 in $ALL_THERMO; do
    u07=$t07.service
    if [ "$OFF" = 0 ] && listed "$t07" "$THERMOMETERS"; then
        if [ -f "$SYSD/$u07" ]; then
            dropin_on "$u07" "$OFFCONF"
        else
            dropin_off "$u07" "$OFFCONF"
            say "$u07 is not on this NAC - nothing to switch off"
        fi
    else
        dropin_off "$u07" "$OFFCONF"
    fi
done

# ---- 2. CeaService's top ----
if [ "$CEA_ACT" = 1 ]; then
    if [ ! -f "$SYSD/$CEA" ]; then
        dropin_off "$CEA" "$PATHCONF"
        say "$CEA is not on this NAC - nothing to do for CEA_TOP"
    elif [ ! -f "$D/bin/top" ] || { [ ! -e "$R/usr/bin/top" ] && [ ! -L "$R/usr/bin/top" ]; }; then
        dropin_off "$CEA" "$PATHCONF"
        fail "CEA_TOP: $D/bin/top or the stock /usr/bin/top is missing - CeaService stays stock (run install.sh again)"
    else
        chmod 755 "$D/bin" "$D/bin/top" 2>/dev/null      # CeaService runs as secOVIPuser
        dropin_on "$CEA" "$PATHCONF"
    fi
else
    dropin_off "$CEA" "$PATHCONF"
fi

# ---- 3. our unit: the quieter DLT log, and the safety guard for parts 2 and 3 ----
if [ "$DLT_ACT" = 1 ] && [ ! -f "$R/usr/bin/dlt-control" ]; then
    DLT_ACT=0
    fail "DLT_LEVELS: the stock /usr/bin/dlt-control is not on this NAC - the DLT log stays stock"
fi
if [ "$DLT_ACT" = 1 ] || { [ "$CEA_ACT" = 1 ] && [ -e "$SYSD/$CEA.d/$PATHCONF" ]; }; then
    if [ ! -f "$LEVELS" ]; then
        dlt_off
        fail "$LEVELS is missing - run install.sh again"
    else
        put "$D/$UNIT" "$UNIT_DST" 644
        if [ ! -L "$UNIT_WANTS" ] && [ ! -e "$UNIT_WANTS" ]; then
            rw
            [ -d "$WANTSDIR" ] || { touch "$MADE_WANTS" && mkdir -p "$WANTSDIR"; } || rm -f "$MADE_WANTS"   # (the mark first: the undo must know it is ours)
            if ln -s "../$UNIT" "$UNIT_WANTS" 2>/dev/null; then say "enabled $UNIT"
            else fail "cannot enable $UNIT ($UNIT_WANTS)"; fi
        fi
        # entries of DLT_CONTEXTS that are refused (dlt-levels.sh leaves them out)
        if [ "$DLT_ACT" = 1 ]; then sh "$LEVELS" --check || FAILS=$((FAILS + 1)); fi
    fi
else
    dlt_off
fi

if [ "$changed" = 1 ]; then
    sync
    systemctl daemon-reload 2>/dev/null
fi
[ "$FAILS" = 0 ]
