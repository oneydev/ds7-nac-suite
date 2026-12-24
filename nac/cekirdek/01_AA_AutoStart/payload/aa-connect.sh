#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 01 AA AutoStart - aa-connect.sh
#
# Starts Android Auto for a freshly plugged USB phone by calling the stock
# AAP service on the system D-Bus:
#   com.contiautomotive.AAPService.CEDevice.connect(s deviceURL, i connType)
#        -> (i returnValue, s deviceID)
#
# Runs as nacu-aa-connect@<kernel-name>.service; udev starts that service on
# every USB plug-in (90-nacu-aa-autoconnect.rules).
#
#   aa-connect.sh 1-1      handle USB device /sys/bus/usb/devices/1-1
#   aa-connect.sh          no argument: take the newest phone on any bus
#   aa-connect.sh --scan   only show what it sees, connect nothing
# ============================================================================
FEAT_DIR=/opt/nac-unchained/features/01-aa-autostart
LOG=/tmp/nacu-aa-connect.log
MAXLOG=65536

# ---- defaults; override them in $FEAT_DIR/config --------------------------
RETRIES=6            # look for the phone's USB interfaces this many times ...
RETRY_DELAY=2        # ... this many seconds apart
IFACE_REGEX='MTP|PTP|ADB'   # interface names that mark an Android phone
# makers of Android phones (USB vendor id): a phone keeps its maker's id in
# every USB mode, also "charging only" (Google's 18d1 is used by many brands)
ANDROID_VIDS='18d1 04e8 2717 22d9 2d95 2a70 12d1 22b8 1004 0fce 0bb4 19d2 17ef 0b05 1bbb 2ae5 29a9 2b4c 1ebf 0502 2916 2970'
AAP_WAIT=90          # max seconds to wait for the AAP service (cold boot)
STARTUP_MARK=/run/luc_startup_finished   # written by the stock "last user context"
                     # manager when the NAC start-up (last screen and source
                     # restored) is over; the stock USB udev rule uses it too
STARTUP_WAIT=120     # max seconds to wait for that mark after a NAC start
SETTLE=1             # extra seconds after waiting for any of the two. The NAC
                     # may hide its welcome screen a few seconds after the mark
                     # (6 s once on the bench): Android Auto shown under it gets
                     # no focus and asks to reconnect. That is rare, so the user
                     # chose a short pause (10 s made the start slow)
CONN_TYPE=1          # connType for connect(): 1 = USB (value the old fix used)
CONNECT_TRIES=12     # connect() again while it is refused ...
CONNECT_DELAY=5      # ... this many seconds apart (right after the NAC starts,
                     # the service is on the bus before it is ready: answer 6)
[ -r "$FEAT_DIR/config" ] && eval "$(tr -d '\r' < "$FEAT_DIR/config")"     # it may have been edited on Windows

DEST=com.contiautomotive.AAPService
OBJ=/com/contiautomotive/AAPService
IF=$DEST.CEDevice

[ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt "$MAXLOG" ] && : > "$LOG"
log() { echo "$(date '+%F %T') [$$] $*" >> "$LOG"; }

# ---- helpers ----------------------------------------------------------------
num() { v=$(echo "$1" | sed 's/^0*//'); echo "${v:-0}"; }   # "005" -> 5

# Classify the sysfs USB device dir $1:
#   0 = Android phone, 1 = not (yet) - nothing that marks a phone, 2 = never a phone
# A phone is recognised by any of: an interface named like IFACE_REGEX; an
# interface with the class codes of ADB (ff/42/01), MTP/PTP (06/01/01) or
# RNDIS tethering (e0/01/03) - names do not matter then; a vendor id from
# ANDROID_VIDS. Why it matched is left in $ip_why (shown by --scan and the log).
# (shell variables are global: helpers use their own names, ip_*/sa_*)
is_phone() {
    ip_d=$1; ip_why=""
    [ -r "$ip_d/devnum" ] || return 1
    [ "$(cat "$ip_d/bDeviceClass" 2>/dev/null)" = "09" ] && return 2   # hub
    ip_v=$(cat "$ip_d/idVendor" 2>/dev/null)
    [ "$ip_v" = "05ac" ] && return 2                                    # Apple -> CarPlay
    for ip_if in "$ip_d":*; do                                          # mass storage
        [ "$(cat "$ip_if/bInterfaceClass" 2>/dev/null)" = "08" ] && return 2
    done
    if cat "$ip_d":*/interface 2>/dev/null | grep -qE "$IFACE_REGEX"; then ip_why="interface name"; return 0; fi
    for ip_if in "$ip_d":*; do
        [ -r "$ip_if/bInterfaceClass" ] || continue
        case "$(cat "$ip_if/bInterfaceClass")/$(cat "$ip_if/bInterfaceSubClass" 2>/dev/null)/$(cat "$ip_if/bInterfaceProtocol" 2>/dev/null)" in
            ff/42/01) ip_why="ADB interface"; return 0 ;;
            06/01/01) ip_why="MTP/PTP interface"; return 0 ;;
            e0/01/03) ip_why="RNDIS interface"; return 0 ;;
        esac
    done
    for ip_k in $ANDROID_VIDS; do
        [ "$ip_v" = "$ip_k" ] && { ip_why="Android maker $ip_v"; return 0; }
    done
    return 1
}

# /dev/bus/usb/BBB/NNN for sysfs USB device dir $1
devpath() {
    printf '/dev/bus/usb/%03d/%03d' "$(num "$(cat "$1/busnum")")" "$(num "$(cat "$1/devnum")")"
}

# newest phone-like device on any bus -> its sysfs dir
scan_any() {
    sa_best=""; sa_bestkey=-1
    for sa_d in /sys/bus/usb/devices/[0-9]*; do
        case "$sa_d" in *:*) continue ;; esac
        is_phone "$sa_d" || continue
        sa_key=$(( $(num "$(cat "$sa_d/busnum")") * 1000 + $(num "$(cat "$sa_d/devnum")") ))
        [ "$sa_key" -gt "$sa_bestkey" ] && { sa_bestkey=$sa_key; sa_best=$sa_d; }
    done
    echo "$sa_best"
}

# is the AAP service on the bus? (asks the bus daemon, never activates AAP)
aap_up() {
    dbus-send --system --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus.NameHasOwner string:"$DEST" 2>/dev/null | grep -q "boolean true"
}

# getConnectionState(deviceID) -> (returnValue, connType, connectionState);
# print the 3rd int32 = connectionState
conn_state() {
    dbus-send --system --print-reply --dest="$DEST" "$OBJ" "$IF.getConnectionState" \
        string:"AAP_DEVICE_$1" 2>/dev/null | awk '/int32/{n++; if (n == 3) print $2}'
}

# ---- --scan: diagnostics only -------------------------------------------------
if [ "$1" = "--scan" ]; then
    for d in /sys/bus/usb/devices/[0-9]*; do
        case "$d" in *:*) continue ;; esac
        [ -r "$d/devnum" ] || continue
        ifs=$(cat "$d":*/interface 2>/dev/null | tr '\n' ',')
        if is_phone "$d"; then tag="PHONE"; else tag="-    "; ip_why=""; fi
        echo "$tag ${d##*/}  vid=$(cat "$d/idVendor" 2>/dev/null) pid=$(cat "$d/idProduct" 2>/dev/null)  $(devpath "$d")  interfaces=[$ifs]${ip_why:+  (by $ip_why)}"
    done
    if aap_up; then echo "AAP service: on the bus"; else echo "AAP service: NOT on the bus"; fi
    exit 0
fi

KNAME="$1"
log "plug-in: ${KNAME:-<no argument, scanning all buses>}"

# ---- 1. wait until the phone shows its interfaces -------------------------------
DEV=""
try=0
while [ "$try" -lt "$RETRIES" ]; do
    try=$((try + 1))
    sleep "$RETRY_DELAY"
    if [ -n "$KNAME" ]; then
        KDIR="/sys/bus/usb/devices/$KNAME"
        [ -d "$KDIR" ] || { log "  $KNAME is gone"; exit 0; }
        is_phone "$KDIR"; rc=$?
        [ "$rc" = 0 ] && { DEV="$KDIR"; break; }
        [ "$rc" = 2 ] && { log "  $KNAME is a hub / Apple / storage device - not for Android Auto"; exit 0; }
    else
        DEV=$(scan_any)
        [ -n "$DEV" ] && break
    fi
    log "  try $try/$RETRIES: no Android phone interface yet"
done
[ -z "$DEV" ] && { log "not an Android phone - nothing to do"; exit 0; }

# ---- 2. wait for the AAP service (phone already plugged in at cold boot) -------
t=0
while ! aap_up; do
    [ "$t" -ge "$AAP_WAIT" ] && { log "AAP service still not on the bus after ${AAP_WAIT}s - giving up"; exit 0; }
    [ "$t" -eq 0 ] && log "  waiting for $DEST ..."
    sleep 2; t=$((t + 2))
done

# ---- 2b. right after a NAC start: wait until the start-up is over --------------------
# Started earlier, Android Auto came up while the NAC was still restoring its last
# screen: the NAC switched away once and the picture was hidden for ~5 s (bench 18.11).
# On a running NAC the mark is already there and nothing waits.
w=0
if [ ! -e "$STARTUP_MARK" ]; then
    log "  waiting for the NAC to finish starting ($STARTUP_MARK) ..."
    while [ ! -e "$STARTUP_MARK" ] && [ "$w" -lt "$STARTUP_WAIT" ]; do sleep 2; w=$((w + 2)); done
    if [ -e "$STARTUP_MARK" ]; then log "  NAC start-up finished (${w}s)"
    else log "  NAC start-up still not finished after ${STARTUP_WAIT}s - going on"; fi
fi
[ "$t" -gt 0 ] || [ "$w" -gt 0 ] && sleep "$SETTLE"
[ -r "$DEV/devnum" ] || { log "device ${DEV##*/} vanished"; exit 0; }

URL="usb://$(devpath "$DEV")"

# ---- 3. leave it alone if Android Auto is already starting / running ------------
S=$(conn_state "$URL")
is_phone "$DEV"
log "phone ${DEV##*/} url=$URL state=${S:-?} (recognised by ${ip_why:-?})"
case "$S" in
    1|2) log "Android Auto already connecting/connected - done"; exit 0 ;;
esac

# ---- 4. start Android Auto ---------------------------------------------------------
# connect() -> (i returnValue, s deviceID); returnValue 0 = started. Right after
# the NAC starts, the service is already on the bus but not ready yet and answers
# 6 ("invalid preconditions", bench 18.11) - then try again a bit later.
n=0
while :; do
    n=$((n + 1))
    R=$(dbus-send --system --print-reply --dest="$DEST" "$OBJ" "$IF.connect" \
        string:"$URL" int32:"$CONN_TYPE" 2>&1)
    RV=$(echo "$R" | awk '/int32/ { print $2; exit }')
    log "-> CEDevice.connect($URL, $CONN_TYPE), try $n/$CONNECT_TRIES: returnValue ${RV:-?}"
    [ "$RV" = 0 ] && { log "Android Auto started"; exit 0; }
    [ -n "$RV" ] || log "   reply: $(echo "$R" | tr '\n' ' ')"
    [ "$n" -ge "$CONNECT_TRIES" ] && { log "connect() still refused after $n tries - giving up"; exit 0; }
    sleep "$CONNECT_DELAY"
    [ -r "$DEV/devnum" ] || { log "device ${DEV##*/} vanished"; exit 0; }
    URL="usb://$(devpath "$DEV")"
    S=$(conn_state "$URL")
    case "$S" in
        1|2) log "Android Auto is connecting/connected now (state $S) - done"; exit 0 ;;
    esac
done
