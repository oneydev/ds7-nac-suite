#!/bin/sh
# 21 Volume Popup - volume-boot.sh (local, 2026-12-22; after camera-boot.sh of 20)
#   boot   early in the start: checks everything, then lays our QML over the stock one for this start (bind mount)
#   guard  after it: AudioApp alive 45 s after the start = the start counts as good. When the NAC's own recovery has to
#          restart AudioApp, our QML comes off at once and the feature stays off (state/tripped) until install.sh runs
#          again: the NAC restarts itself after 3 such failures, this acts on the first.
#          3 starts in a row that were not confirmed switch it off too.
#   off    takes our QML off now
# NACU_ROOT, NACU21_SLEEP, NACU21_ROUNDS: only for tests on a PC.
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/21-volume-popup; ST=$D/state
Q=/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml
STOCK=b866b50460a58190944f82a122725156
OURS=$D/AUDIO_0008SkinLogic.qml
APP=ovip-sys-audio-app.service; REC=recovery@ovip-sys-audio-app:3.service
up() { u_s=0; { read -r u_s u_r < "$R/proc/uptime"; } 2>/dev/null; echo "${u_s%%.*}"; }
sum() { md5sum "$1" 2>/dev/null | cut -c1-32; }
laid() { grep -q "$Q" "$R/proc/mounts" 2>/dev/null; }
off() { k_o=0; while laid && [ "$k_o" -lt 4 ]; do umount -l "$R$Q" 2>/dev/null; k_o=$((k_o + 1)); done; ! laid; }
record() {   # one line a time into state/boots.log, the last 30 kept
    echo "21-volume-popup: $*"; mkdir -p "$ST"
    { tail -n 29 "$ST/boots.log" 2>/dev/null; echo "$(date '+%F %T') up $(up) s: $*"; } > "$ST/boots.log.new" && mv -f "$ST/boots.log.new" "$ST/boots.log"
}
trip() { off; mkdir -p "$ST"; echo "$(date '+%F %T'): $1" > "$ST/tripped"; sync; record "switched OFF: $1"; }
svc_pid() { p=$(systemctl show --no-pager -p MainPID "$APP" 2>/dev/null | sed -n 's/^MainPID=//p')
    case "$p" in ''|0|*[!0-9]*) return ;; esac; [ -d "$R/proc/$p" ] && echo "$p"; }
stamp() { systemctl show --no-pager -p InactiveExitTimestampMonotonic "$REC" 2>/dev/null | sed -n 's/^InactiveExitTimestampMonotonic=//p'; }

case "$1" in
boot)
    off || { record "an older mount could not be taken off - left alone"; exit 0; }
    [ -e "$D/DISABLED" ] && { record "DISABLED - stock"; exit 0; }
    [ -e "$ST/tripped" ] && { record "switched off by the guard - stock"; exit 0; }
    n=$(cat "$ST/pending" 2>/dev/null); case "$n" in ''|*[!0-9]*) n=0 ;; esac
    [ "$n" -ge 3 ] && { trip "$n starts in a row were not confirmed"; exit 0; }
    [ "$(sum "$R$Q")" = "$STOCK" ] || { record "the stock file is not the one of 44.07.33.32 - stock"; exit 0; }
    w=$(cat "$ST/ours.md5" 2>/dev/null)
    [ -n "$w" ] && [ "$(sum "$OURS")" = "$w" ] || { record "our file is not as installed - stock"; exit 0; }
    echo $((n + 1)) > "$ST/pending"; sync
    if mount --bind "$OURS" "$R$Q" && [ "$(sum "$R$Q")" = "$w" ]; then record "on"; else off; record "could not be laid over - stock"; fi
    ;;
guard)
    laid || exit 0
    pid=""; first=""; ok=0; k=0; q=0
    while :; do
        k=$((k + 1))
        if [ -z "$pid" ] || [ ! -d "$R/proc/$pid" ]; then
            q=$((q + 1))     # systemd is asked every round at first, later every 10th
            if [ "$q" -le 15 ] || [ $((q % 10)) = 0 ]; then
                now=$(stamp); [ -n "$first" ] || first=${now:-0}
                if [ "${now:-$first}" != "$first" ]; then trip "the NAC's recovery had to restart AudioApp at $(up) s"; exit 0; fi
                np=$(svc_pid); [ -n "$np" ] && { pid=$np; q=0; }
            fi
        elif [ "$ok" = 0 ] && [ "$(up)" -ge 45 ]; then
            ok=1; echo 0 > "$ST/pending"; sync; record "confirmed: AudioApp runs"
        fi
        [ -n "$NACU21_ROUNDS" ] && [ "$k" -ge "$NACU21_ROUNDS" ] && exit 0
        sleep "${NACU21_SLEEP:-1}"
    done
    ;;
off) off ;;
*) echo "usage: sh volume-boot.sh boot | guard | off"; exit 2 ;;
esac

