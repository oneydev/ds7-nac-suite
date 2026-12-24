#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 05 Speed and touch - touchd-run.sh
# Started by nacu-touchd.service: reads ./config and runs the touch relay
# nacu05-touchd (it forks when its device is ready). With DISABLED or
# FAST_TOUCH=0 it does nothing - also on the boot that switches it off (the
# start of this unit may already be planned before the boot hook removed it).
# NACU_TMP is only for tests on a PC (empty on the NAC).
# ============================================================================
D=$(cd "$(dirname "$0")" && pwd)
T=${NACU_TMP:-/tmp}
FAST_TOUCH=1; HOLD_FRAMES=0
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows
[ -e "$D/DISABLED" ] && exit 0
[ "$FAST_TOUCH" = 1 ] || exit 0
case "$HOLD_FRAMES" in [0-9]) ;; *) HOLD_FRAMES=0 ;; esac
exec "$D/nacu05-touchd" --hold-ms $((HOLD_FRAMES * 10)) --log "$T/nacu05-touchd.log"
