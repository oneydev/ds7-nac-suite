#!/bin/sh
# 22 Standby Clock - standby-boot.sh (boot | guard | off)
# HMIInternalApplication sagligini izler; recovery tetiklenirse veya 3 acilista onaylanmazsa aninda stoga doner.
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/22-standby-clock; ST=$D/state
Q=/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml
STOCK=99b1882dced64a373447a47b4fbda4bd
OURS=$D/HMI_StandByPanel_DS.qml
APP=ovip-sys-hmi-uifwkappprocess.service; REC=recovery@ovip-sys-hmi-uifwkappprocess:3.service
up() { u_s=0; { read -r u_s u_r < "$R/proc/uptime"; } 2>/dev/null; echo "${u_s%%.*}"; }
sum() { md5sum "$1" 2>/dev/null | cut -c1-32; }
laid() { grep -q "$Q" "$R/proc/mounts" 2>/dev/null; }
off() { k_o=0; while laid && [ "$k_o" -lt 4 ]; do umount -l "$R$Q" 2>/dev/null; k_o=$((k_o + 1)); done; ! laid; }
record() {
    echo "22-standby-clock: $*"; mkdir -p "$ST"
    { tail -n 29 "$ST/boots.log" 2>/dev/null; echo "$(date '+%F %T') up $(up) s: $*"; } > "$ST/boots.log.new" && mv -f "$ST/boots.log.new" "$ST/boots.log"
}
trip() { off; mkdir -p "$ST"; echo "$(date '+%F %T'): $1" > "$ST/tripped"; sync; record "switched OFF: $1"; }
svc_pid() { p=$(systemctl show --no-pager -p MainPID "$APP" 2>/dev/null | sed -n 's/^MainPID=//p')
    case "$p" in ''|0|*[!0-9]*) return ;; esac; [ -d "$R/proc/$p" ] && echo "$p"; }
stamp() { systemctl show --no-pager -p InactiveExitTimestampMonotonic "$REC" 2>/dev/null | sed -n 's/^InactiveExitTimestampMonotonic=//p'; }

case "$1" in
boot)
    off || { record "older mount could not be taken off - stock"; exit 0; }
    [ -e "$D/DISABLED" ] && { record "DISABLED - stock"; exit 0; }
    [ -e "$ST/tripped" ] && { record "switched off by guard - stock"; exit 0; }
    n=$(cat "$ST/pending" 2>/dev/null); case "$n" in ''|*[!0-9]*) n=0 ;; esac
    [ "$n" -ge 3 ] && { trip "$n starts in a row were not confirmed"; exit 0; }
    [ "$(sum "$R$Q")" = "$STOCK" ] || { record "stock file mismatch - stock"; exit 0; }
    w=$(cat "$ST/ours.md5" 2>/dev/null)
    [ -n "$w" ] && [ "$(sum "$OURS")" = "$w" ] || { record "ours file mismatch - stock"; exit 0; }
    echo $((n + 1)) > "$ST/pending"; sync
    if mount --bind "$OURS" "$R$Q" && [ "$(sum "$R$Q")" = "$w" ]; then record "on"; else off; record "bind-mount failed - stock"; fi
    ;;
guard)
    laid || exit 0
    pid=""; first=""; ok=0; k=0; q=0
    while :; do
        k=$((k + 1))
        if [ -z "$pid" ] || [ ! -d "$R/proc/$pid" ]; then
            q=$((q + 1))
            if [ "$q" -le 15 ] || [ $((q % 10)) = 0 ]; then
                now=$(stamp); [ -n "$first" ] || first=${now:-0}
                if [ "${now:-$first}" != "$first" ]; then trip "HMIInternalApplication recovery at $(up) s"; exit 0; fi
                np=$(svc_pid); [ -n "$np" ] && { pid=$np; q=0; }
            fi
        elif [ "$ok" = 0 ] && [ "$(up)" -ge 45 ]; then
            ok=1; echo 0 > "$ST/pending"; sync; record "confirmed: HMIInternalApplication runs"
        fi
        [ -n "$NACU22_ROUNDS" ] && [ "$k" -ge "$NACU22_ROUNDS" ] && exit 0
        sleep "${NACU22_SLEEP:-1}"
    done
    ;;
off) off ;;
*) echo "usage: sh standby-boot.sh boot | guard | off"; exit 2 ;;
esac
