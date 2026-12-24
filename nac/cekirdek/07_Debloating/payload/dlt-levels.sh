#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 07 Debloating - a quieter DLT log (version 1, 22.11; off by
# default since 23.11: DLT_LEVELS=0 in the config - this unit is installed only
# when DLT_LEVELS=1 or CEA_TOP=1)
# Run by nacu-dlt-levels.service. Tells the running DLT daemon, with the
# stock dlt-control, to keep only the warnings and errors (level 3 = warn) of
# the chatty contexts in DLT_CONTEXTS (config): a little after start-up, then
# every two minutes again - a program that starts (or restarts) registers its
# contexts anew at its own level, and a context that is not registered yet
# cannot be set.
# Nothing is written to files: never "dlt-control -o" (store the settings) or
# "-g" (factory reset). The stock levels are back with every reboot.
# Contexts that NAC UNCHAINED features or their tools read are refused even if
# the config lists them (PROTECTED_PAIRS / PROTECTED_APPS below).
#     sh dlt-levels.sh            the loop (the unit)
#     sh dlt-levels.sh --once     one pass now
#     sh dlt-levels.sh --restore  the listed contexts back to the default level (255)
#     sh dlt-levels.sh --list     what a pass sends, and what is refused
#     sh dlt-levels.sh --check    only the refused entries (exit 1 if there are any)
# Log: /tmp/nacu07-dlt.log (started again past 64 KB).
#
# SAFETY GUARD (version 2, 22.11). The stock recovery counts the crashes of a
# service across boots; for CeaService the 4th one deletes its stored data
# (/etc/recovery-service-strategies.conf), for the DLT daemon it only restarts
# it. /usr/bin/recovery writes a line "RECOVER: <unit>:<n>" into
# /var/lib/systemd/system_status.txt every time it runs. The loop looks at that
# file every few seconds (no program started while it does not change). A new
# line for CeaService -> the file tripped-cea is written and feature-apply.sh
# takes our PATH drop-in away at once: its next start uses the stock top. A
# new line for the DLT daemon -> tripped-dlt, no level is sent any more. A
# tripped part stays off, also after reboots, until install.sh is run again
# (or the file is removed). So at most one or two crashes can ever happen with
# our part in place - far from the fourth.
# NACU_ROOT / NACU_TMP / NACU07_FIRST / NACU07_EVERY / NACU07_TICK are only for tests on a PC.
# ============================================================================
set -f                                       # a "*" in the config stays a "*"
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/07-debloat
LOG=${NACU_TMP:-/tmp}/nacu07-dlt.log
MAXLOG=65536
FIRST=${NACU07_FIRST:-30}                    # seconds before the first pass
EVERY=${NACU07_EVERY:-120}                   # seconds between the passes
TICK=${NACU07_TICK:-5}                       # seconds between two looks of the guard
STATUS=$R/var/lib/systemd/system_status.txt  # the stock recovery's own record
BASEF=${NACU_TMP:-/tmp}/nacu07-status-size   # its RECOVER counts at boot (feature-apply.sh)
MARK=${NACU_TMP:-/tmp}/nacu07-guard-mark
CEA_TOP=0; DLT_LEVELS=0
WARN=3
DEFAULT=255
# read by:  AAPL:HMI  03 watcher, 04 and 06 map programs, 04 probe4.sh and run-clusternav.sh
#           AAPL:Zone 03 watcher;  CEAS:OMDM 03 watcher and try-carplay.sh
#           Dipo:412 CarP:HMI CarP:CarP UISM:Surf  03 watcher (CarPlay part), try-carplay.sh
#           CarP:Zone CarP:Surf CarP:LUCS UIAP:FWKT  03 try-carplay.sh
#           GEKI:546  04 and 06 map programs, run-clusternav.sh;  GEKI:MapV WMSV:545  run-clusternav.sh
#           NAVS:NavA NAVS:SSNE  04 try-nomap.sh, 06 nomap-try.sh, run-clusternav.sh
#           AAPL:422 AAP:409  04 run-clusternav.sh, 05 try-aa60.sh;  FRAM:RED  05 probe5.sh
#           SYS:KMSG SYS:JOUR AAPL:FWKT AAPL:043 NACU:TRCE WFAP:WFAL  the research recorder of 06
#                   (tools/nac/nacu06-blackbox.sh: kernel log, journal, Wi-Fi - for the SDIO freezes; 23.11)
# whole programs: the navigation and the cluster map (CMAP GEKI NAVK NAVS WMSV),
# Bluetooth (BT1 - 02 bt-why.sh looks for its lines)
PROTECTED_PAIRS="AAPL:HMI AAPL:Zone CEAS:OMDM Dipo:412 CarP:HMI CarP:CarP CarP:Zone CarP:Surf CarP:LUCS UISM:Surf UIAP:FWKT GEKI:546 GEKI:MapV WMSV:545 NAVS:NavA NAVS:SSNE AAPL:422 AAP:409 FRAM:RED SYS:KMSG SYS:JOUR AAPL:FWKT AAPL:043 NACU:TRCE WFAP:WFAL"
PROTECTED_APPS="CMAP GEKI NAVK NAVS WMSV BT1"
DLT_CONTEXTS="CEAS:VDMN POSA:POSL POSA:SNS POSL:SNS AAPL:SNS CarP:SNS AAPL:ALMO CarP:ALMO"
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows
# the ECU id of this NAC's daemon (dlt.conf: ECUId = ECU1)
ECU=$(sed -n 's/^[[:space:]]*ECUId[[:space:]]*=[[:space:]]*\([A-Za-z0-9]*\).*/\1/p' "$R/etc/dlt.conf" 2>/dev/null | head -n 1)
[ -n "$ECU" ] || ECU=ECU1

log() {
    [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt "$MAXLOG" ] && : > "$LOG"
    echo "$(date '+%F %T') $*" >> "$LOG"
}

# pairs: the accepted APP:CONTEXT pairs on stdout, one per line; a line
# "refused: ..." on stderr for every other entry
pairs() {
    for p07 in $DLT_CONTEXTS; do
        a07=${p07%%:*}; c07=${p07#*:}
        case "$p07" in
            *:*:*|:*|*:) echo "refused: $p07 - not APP:CONTEXT" >&2; continue ;;
            *:*) ;;
            *) echo "refused: $p07 - not APP:CONTEXT" >&2; continue ;;
        esac
        case "$a07$c07" in
            *[!A-Za-z0-9]*) echo "refused: $p07 - only letters and digits" >&2; continue ;;
        esac
        if [ ${#a07} -gt 4 ] || [ ${#c07} -gt 4 ]; then
            echo "refused: $p07 - at most 4 letters on each side" >&2; continue
        fi
        bad07=
        for q07 in $PROTECTED_PAIRS; do [ "$q07" = "$a07:$c07" ] && bad07="NAC UNCHAINED features or their tools read it"; done
        for q07 in $PROTECTED_APPS; do [ "$q07" = "$a07" ] && bad07="the whole program $a07 is left alone (navigation, cluster map, Bluetooth)"; done
        if [ -n "$bad07" ]; then echo "refused: $p07 - $bad07" >&2; continue; fi
        echo "$a07:$c07"
    done
}

# pass LEVEL: one dlt-control per accepted pair
pass() {
    n07=0; f07=0
    for x07 in $(pairs 2>/dev/null); do
        if dlt-control -e "$ECU" -a "${x07%%:*}" -c "${x07#*:}" -l "$1" -t 200 127.0.0.1 > /dev/null 2>&1; then
            n07=$((n07 + 1))
        else
            f07=$((f07 + 1))
        fi
    done
    if [ "$f07" = 0 ]; then log "level $1 sent for $n07 context(s)"
    else log "level $1 sent for $n07 context(s), dlt-control failed for $f07"; fi
    [ "$f07" = 0 ]
}

case "$1" in
    --list)
        echo "contexts set to warn ($WARN) by each pass, ECU $ECU:"
        pairs 2> /dev/null | sed 's/^/  /'
        pairs 2>&1 > /dev/null | sed 's/^/  /'
        exit 0 ;;
    --check)
        r07=$(pairs 2>&1 > /dev/null)
        [ -z "$r07" ] && exit 0
        echo "$r07" | sed 's/^/07-debloat: !! DLT_CONTEXTS: /'
        exit 1 ;;
    --once)
        pass "$WARN"; exit $? ;;
    --restore)
        pass "$DEFAULT"; exit $? ;;
esac

# ---- the loop of the unit: the safety guard and the passes ----
cea_active() { [ "$CEA_TOP" = 1 ] && [ ! -e "$D/tripped-cea" ] && [ ! -e "$D/DISABLED" ]; }
dlt_active() { [ "$DLT_LEVELS" = 1 ] && [ ! -e "$D/tripped-dlt" ] && [ ! -e "$D/DISABLED" ]; }
cnt07() { c07=$(grep -c "$1" "$STATUS" 2>/dev/null); echo $((${c07:-0} + 0)); }   # lines of the record with TEXT
trip() {     # trip cea|dlt TEXT: the part off, for good
    [ -e "$D/tripped-$1" ] && return 0
    echo "$(date '+%F %T') $2" > "$D/tripped-$1"
    log "!! SAFETY: $2"
    # our files of that part away now (NACU07_FROM_GUARD: without stopping this unit)
    [ -f "$D/feature-apply.sh" ] && NACU07_FROM_GUARD=1 sh "$D/feature-apply.sh" >> "$LOG" 2>&1
}
guard() {    # anything new in the stock recovery's record?
    g07=$(cnt07 'RECOVER: ovip-core-cea-service')
    if [ "$g07" -gt "$bc07" ] && cea_active; then
        trip cea "the stock recovery ran for CeaService - its PATH drop-in is taken away, CeaService uses the stock top again (CEA_TOP stays off until install.sh is run again)"
    fi
    bc07=$g07                                # (also when the record was started anew: fewer lines)
    g07=$(cnt07 'RECOVER: dlt:')
    if [ "$g07" -gt "$bd07" ] && dlt_active; then
        trip dlt "the stock recovery ran for the DLT daemon - no level is sent any more (DLT_LEVELS stays off until install.sh is run again)"
    fi
    bd07=$g07
    return 0
}

r07=$(pairs 2>&1 > /dev/null)
[ -n "$r07" ] && log "$(echo "$r07" | tr '\n' ';')"
log "start: first pass in $FIRST s, then every $EVERY s (ECU $ECU); guard every $TICK s"
# the counts at boot (feature-apply.sh wrote them before the services started): "CEA DLT"
bc07=; bd07=
[ -r "$BASEF" ] && read -r bc07 bd07 < "$BASEF"
case "$bc07" in ''|*[!0-9]*) bc07=$(cnt07 'RECOVER: ovip-core-cea-service') ;; esac
case "$bd07" in ''|*[!0-9]*) bd07=$(cnt07 'RECOVER: dlt:') ;; esac
echo . > "$MARK"                             # written, not just truncated: the time must move
guard
el07=0; next07=$FIRST; slow07=0
while :; do
    if ! cea_active && ! dlt_active; then
        sleep 3600                           # nothing left to do or to guard
        continue
    fi
    # the record changed (newer than our mark)? and once a minute anyway
    if [ "$STATUS" -nt "$MARK" ] || [ "$slow07" -ge 60 ]; then
        echo . > "$MARK"; slow07=0
        guard
    fi
    if dlt_active && [ "$el07" -ge "$next07" ]; then
        if pidof dlt-daemon > /dev/null 2>&1; then
            pass "$WARN"
        else
            log "dlt-daemon is not running - nothing sent"
        fi
        next07=$((el07 + EVERY))
    fi
    sleep "$TICK"
    el07=$((el07 + TICK)); slow07=$((slow07 + TICK))
done
