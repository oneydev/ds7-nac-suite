#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 03 True fullscreen - projection watcher (version 3.11)
# (nacu-projection-watch.service)
#
# Keeps /tmp/nacu-projection for the patched NAC side panels (they read it 4
# times a second):
#   1  a projection picture (Android Auto, or CarPlay with CARPLAY_FULLSCREEN)
#      is on screen across the whole width -> the panels hide and let touches
#      through; also while the rear camera is on screen and feature 08 shows
#      it across the whole width (see "The rear camera" below);
#   2  the NAC shows something of its own over the full-width picture - its
#      menu, or the rear camera without feature 08 -> the panels are shown and
#      draw a copy of the NAC background, because the projection layer is
#      still under them (side panel block 3.5);
#   0  otherwise - the rear camera over a NAC screen too.
# The flag is the watcher's: feature 08 asks for hidden panels through a file
# of its own and does not write the flag.
# Every change is written to /tmp/nacu-projection.log, each line with the
# seconds since the NAC started ("+86.31s"): right after a start the NAC's
# clock shows a wrong date and jumps.
#
# Source (since version 3.9, 03.12): the NAC's own table of the screens it
# shows - not its DLT log, which runs 20-47 s late while the NAC starts (with an
# iPhone plugged in at the start the icons stayed over CarPlay for 26 s,
# bench 29.11) and says nothing while a screen just stays (versions 3.6-3.8).
#   The table: the UI framework keeps it in shared memory (Qt QSharedMemory
#   "shm.items.zones.uifwk.ovip"; key file /tmp/qipc_sharedmemory_
#   shmitemszonesuifwkovip<sha1>; the System V key is 'Q', the low byte of the
#   device and the low 16 bits of the key file's inode, so the segment shows in
#   /proc/PID/maps of every program that uses it as /SYSV51xx<inode16>). A
#   count at +0, then records of 424 bytes from +8: the owner's process at
#   +0x00, the zone at +0x14, the screen name at +0x9c; the first record of a
#   zone is its top-most screen (libZoneManagement, ZoneMonitorPriv::topMost /
#   nameOf). The watcher reads it through /proc/PID/mem of the first program
#   that has it mapped - reading only, nothing is attached to that program.
#   The rule (bench 03.12, reports/03_True_Fullscreen/zones-20261203):
#     a projection picture is on screen when the top-most screen of zone 0 is
#     INTERNET_0033 (Android Auto) or INTERNET_0008 (CarPlay), or when zone 7
#     holds INTERNET_6003 (CarPlay brought up over a NAC screen - Siri, a call:
#     its picture then takes the whole screen). The CarPlay screens count only
#     while the CarPlay part is applied (feature-apply.sh leaves the file
#     carplay-on next to this script) and only for a CarPlay application that
#     loaded the patched libraries: one that started before they were patched
#     (installed without a reboot yet) still runs the stock code - its
#     /proc/PID/maps shows the replaced files as "(deleted)" - and the panels
#     stay as stock until a reboot.
#     picture on screen -> 1, or 2 while zone 1 (the menu of the three-finger
#     touch) holds a screen;  no picture -> 0.
#     Leaving 1 or 2 for 0 waits up to HOLD readings (1.2 s) while the
#     projection screen is still in zone 0 under another one: at a start the NAC
#     put its phone screen over CarPlay for 0.8 s and took it away again
#     (bench 03.12) - the icons would flash. A real change of screen removes
#     the projection screen from the zone within 0.3-0.5 s, and then 0 comes at
#     once.
#     A picture that comes up while the menu is already there (the CarPlay
#     tile of the menu was pressed: the CarPlay screen is on top at once, the
#     menu leaves zone 1 0.3-0.4 s later, bench 03.12) -> 1 at once, and 2 only
#     if the menu is still there after MENUOUT readings (1 s). A menu opened
#     over a picture that was already on screen -> 2 at once, as before.
#   The rear camera (versions 3.10-3.11, bench 08.12): the NAC shows it as the
#     screen DRIVE_0158SkinLogic.qml in zone 3, opaque only from x = 320 to
#     1600, and the stock side panels stand beside it with their icons. The
#     projection screen keeps the top of zone 0 meanwhile. Under the camera the
#     Android Auto picture is gone and the stock background shows at the
#     sides; CarPlay across the whole width leaves a black layer there, which
#     covers the background (3.10: the icons on black, bench 08.12). Up to 3.9
#     the watcher kept 1 there: the panels stayed empty.
#     A parking screen with the camera's video anywhere in the table means, at
#     once (no HOLD, not the way of the menu):
#       2  while a projection screen is in zone 0 (on top, or under another
#          screen) or CarPlay in zone 7 - the panels with the copy of the
#          background, the same over Android Auto and CarPlay (version 3.11;
#          3.10 gave 0);
#       0  over a NAC screen - the stock background is there.
#     Those screens: DRIVE_0158 (seen on the bench), and from the QML of
#     DriveHMILib (feature 08, 08.12; not seen on the bench) DRIVE_0166, 0167,
#     3644, 3783 (the same view with the states of automatic parking), 0108,
#     0162, 0164 (the older sensor drawing with the video) and 0109 (with a
#     choice of camera). The parking screens with the sensors only (DRIVE_0161,
#     0163, 0251) count as before: without a video the projection picture may
#     well stay under them, as under the volume pop-up, and the panels and
#     their touches would come over it.
#     Feature 08 (the camera across the whole screen) replaces DRIVE_0158 only.
#     While it asks for hidden panels - its file /tmp/nacu08-cam-panels is
#     there, and only while it does show the camera across the whole screen -
#     DRIVE_0158 means 1; every other parking screen counts as above, and
#     without one of them the request changes nothing. The watcher tests for
#     the file at every STEP (inside the shell); when it comes or goes, the
#     state is worked out again from the last reading (feature 08 falling back
#     to the stock view takes its file away: 1 -> 2 at once) and the flag is
#     written anew even if the state stays: the probe of feature 08 of 08.12
#     wrote the flag itself and gave back, 600 ms after the camera, the value it
#     had seen before - which may be stale by then.
#
# How: the NAC touches /tmp/ovip.uifwk.zones.monitor each time the table
# changes (bench 03.12). Every STEP (0.2 s) the watcher only compares that
# file's time with its own mark (two tests inside the shell, no program is
# started but usleep). After a change it reads the table every STEP for FAST
# readings (3 s: the file may be touched before the table is complete, and its
# time counts whole seconds), and without a change every SLOW steps (1 s) as a
# safety net - a state found only by that net is logged as such (bench 03.12:
# the NAC did not touch the file when Siri over the radio closed). A reading is
# dd into a file and cmp with the previous one; the numbers are worked out
# (hexdump + awk) only when the bytes differ.
# One page (9 records) is read as a rule; a table with more screens is read
# whole from then on.
# The service starts with basic.target, seconds after power-on (3.8 started
# with multi-user.target, reached at ~36 s on the bench): the table appears at
# ~11 s and CarPlay at ~20 s.
# If the watcher dies and systemd starts it again, the state is kept (read back
# from the flag file) until the first reading. Stopping the service (feature
# off, uninstall, restart) sets 0. A fresh boot starts at 0 (/tmp is empty).
# ============================================================================
T=${NACU_TMP:-/tmp}          # NACU_TMP / NACU_ROOT / NACU_PROC / NACU_KEYDIR / NACU_OD / NACU_STEP: only for tests on a PC
FLAG=$T/nacu-projection
LOG=$T/nacu-projection.log
ZT=$T/nacu-projection.zt     # the bytes of the last reading
REF=$T/nacu-projection.zref  # carries the time of the NAC's change file as last seen
FD=${NACU_ROOT:-}/opt/nac-unchained/features/03-fullscreen
CPMARK=$FD/carplay-on
REQ08=$T/nacu08-cam-panels   # feature 08: there while it is set to show DRIVE_0158 across the whole screen
PROC=${NACU_PROC:-/proc}
UPF=$PROC/uptime
KEYDIR=${NACU_KEYDIR:-/tmp}
MON=$KEYDIR/ovip.uifwk.zones.monitor
MAXLOG=65536
STEP=${NACU_STEP:-200000}    # microseconds between two looks
FAST=15                      # readings every STEP after a change
SLOW=5                       # otherwise one reading every so many steps
HOLD=6                       # steps to wait before 0 while the projection screen is still under another one
MENUOUT=5                    # steps the menu may stay over a picture that has just come up before it counts

log() {
    if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt "$MAXLOG" ]; then mv -f "$LOG" "$LOG.1"; fi
    lg_u=""; { read -r lg_u lg_r < "$UPF"; } 2>/dev/null     # seconds since the NAC started, read by the shell itself
    echo "$(date '+%Y-%m-%d %H:%M:%S') +${lg_u:-?}s $*" >> "$LOG"
}
setflag() { echo "$1" > "$FLAG.new" && mv -f "$FLAG.new" "$FLAG"; }
put() {   # STATE WHY - a new state: the flag file and a line in the log
    st=$1; setflag "$1"; log "state $1 ($2)"
}

ZW_PID=""
find_table() {   # sets ZW_PID ZW_SKIP ZW_PAGES; 1 while the table is not there
    ft_f=$(ls "$KEYDIR"/qipc_sharedmemory_shmitemszonesuifwkovip* 2>/dev/null | head -n 1)
    [ -n "$ft_f" ] || return 1
    set -- $(ls -i "$ft_f")
    ft_low=$(printf %04x $(( $1 & 65535 )))
    ft_l=$(grep -H "/SYSV51[0-9a-f][0-9a-f]$ft_low " "$PROC"/[0-9]*/maps 2>/dev/null | head -n 1)
    [ -n "$ft_l" ] || return 1
    ft_m=${ft_l%%/maps:*}; ZW_PID=${ft_m##*/}
    ft_r=${ft_l#*/maps:}; ft_r=${ft_r%% *}
    ft_s=${ft_r%-*}; ft_e=${ft_r#*-}
    ZW_SKIP=$(( 0x$ft_s / 4096 )); ZW_PAGES=$(( (0x$ft_e - 0x$ft_s) / 4096 ))
    [ "$ZW_PAGES" -gt 0 ] || { ZW_PID=""; return 1; }
    return 0
}

words() {   # the reading as one 32-bit number per line
    if [ -n "${NACU_OD:-}" ]; then od -An -v -tu4 -w4 "$1"; else hexdump -v -e '1/4 "%u\n"' "$1"; fi
}

# The awk part. BusyBox 1.21.1 awk: a call is name( - never name ( - and only POSIX features.
# Prints "S <state> <under> <pid> <camera> <why>" (under: 1 = a projection screen is in zone 0
# below the top-most one; pid: the CarPlay application when the state rests on a CarPlay screen,
# else 0; camera: 0 = no parking screen with the camera video in the table, 1 = one that feature 08
# does not replace, 2 = DRIVE_0158 - the shell decides then), or "more" when the records do not
# fit in what was read.
AWKPROG='
{ w[NR - 1] = $1 + 0 }
END {
    if (NR < 2) { print "unreadable"; exit }
    n = w[0]
    if (n > 36) n = 36
    if (NR < 2 + n * R) { print "more"; exit }
    top = ""; menu = ""; pop = ""; cam = ""; toppid = 0; poppid = 0; under = 0; camz = 0
    for (i = 0; i < n; i++) {
        b = 2 + i * R
        z = w[b + 5]
        if (z > 2147483647) z -= 4294967296
        s = txt(b + 39, 32)
        if (z == 0) {
            if (top == "") { top = s; toppid = w[b] }
            else if (proj(s)) under = 1
        }
        if (z == 1 && menu == "") menu = s
        if (z == 7 && pop == "") { pop = s; poppid = w[b] }
        if (cam == "" && iscam(s)) { cam = s; camz = z }
    }
    state = 0; pid = 0; why = "zone 0: " (top == "" ? "nothing" : top)
    pic = 0
    if (proj(top)) { pic = 1; if (top ~ /^INTERNET_0008/) pid = toppid }
    else if (cp == 1 && pop ~ /^INTERNET_6003/) { pic = 1; pid = poppid; why = why ", CarPlay in " pop }
    if (pic == 1) {
        state = 1; under = 0
        if (menu != "") { state = 2; why = why ", over it " menu }
    }
    camon = 0
    if (cam != "") {
        camon = 1
        if (cam ~ /^DRIVE_0158/) camon = 2
        why = why ", zone " camz ": " cam " (the rear camera)"
    }
    printf "S %d %d %d %d %s\n", state, under, pid, camon, why
}
function proj(s) { return (s ~ /^INTERNET_0033/ || (cp == 1 && s ~ /^INTERNET_0008/)) ? 1 : 0 }
function iscam(s) { return (s ~ /^DRIVE_(0158|0166|0167|3644|3783|0108|0109|0162|0164)/) ? 1 : 0 }
function txt(o, l,   r, k, v, j, c) {
    r = ""
    for (k = 0; k < l; k++) {
        v = w[o + k]
        for (j = 0; j < 4; j++) {
            c = v % 256
            v = int(v / 256)
            if (c == 0) return r
            r = r sprintf("%c", c)
        }
    }
    return r
}'

LPID=""; LOK=0
cp_live() {   # PID - 0: this CarPlay application runs the patched libraries
    [ "$1" = "$LPID" ] && return $LOK
    LPID=$1; LOK=0
    if grep -q -e 'libCarPlayAL\.so\.1\.0\.0 (deleted)' -e 'libCarPlayHMILib\.so\.1\.0\.0 (deleted)' "$PROC/$1/maps" 2>/dev/null; then
        LOK=1
        log "CarPlay (process $1) started before its libraries were changed - it runs the stock code, the panels stay until a reboot"
    fi
    return $LOK
}

# The state from the last reading (tn tunder tpid tcam twhy, tslow: it was a safety reading) and
# the request of feature 08 (rq) - after every reading that changed, and when the request comes
# or goes.
decide() {
    n=$tn; under=$tunder; pid=$tpid; why=$twhy
    if [ "$tcam" != 0 ]; then
        # the rear camera: no panels when feature 08 shows DRIVE_0158 across the whole screen; else the
        # stock panels beside it - over a projection screen with the copy of the NAC background, since
        # CarPlay across the whole width leaves a black layer under the camera (bench 08.12)
        if [ "$tcam" = 2 ] && [ "$rq" = 1 ]; then n=1; why="$why - feature 08 shows it across the whole screen"
        elif [ "$n" != 0 ] || [ "$under" = 1 ]; then n=2; why="$why - the panels as stock, with a copy of the NAC background"
        else n=0; why="$why - the panels as stock"; fi
        [ "$tslow" = 1 ] && [ "$n" != "$st" ] && why="$why; found by the safety reading"
        want=$n; pend=0; mwait=0
        [ "$n" != "$st" ] && put "$n" "$why"; return 0   # at once: no HOLD, not the way of the menu
    elif [ "$n" != 0 ] && [ "$pid" != 0 ] && ! cp_live "$pid"; then
        n=0; under=0; why="$why - a CarPlay application with the stock code"
    fi
    [ "$tslow" = 1 ] && [ "$n" != "$st" ] && why="$why; found by the safety reading"
    want=$n; [ "$n" = 2 ] && mwhy=$why
    [ "$n" = 2 ] || mwait=0
    if [ "$n" = 0 ] && [ "$st" != 0 ] && [ "$under" = 1 ]; then
        if [ "$pend" = 0 ]; then pend=$HOLD; pwhy="$why, the projection screen stayed under it"; fi
    elif [ "$n" = 2 ] && [ "$st" = 0 ]; then
        # the picture came up with the menu already there: the menu is on its way out
        pend=0; mwait=$MENUOUT; put 1 "$why - on its way out"
    elif [ "$n" = 2 ] && [ "$mwait" -gt 0 ]; then
        pend=0
    else
        pend=0
        [ "$n" != "$st" ] && put "$n" "$why"
    fi
    return 0
}

# started seconds after power-on: wait for /tmp (a RAM disk mounted by the early start)
if [ -z "${NACU_TMP:-}" ]; then
    until grep -q " /tmp tmpfs " /proc/mounts 2>/dev/null; do usleep 100000; done
fi
rm -f "$T/nacu03-aa" "$T/nacu-projection.dlt" "$T/nacu-projection.ev" "$T/nacu-projection.flt" "$T/nacu-projection.rx"   # leftovers of versions 3.3-3.8
rm -f "$ZT" "$ZT.new" "$REF"
CP=0; [ -f "$CPMARK" ] && CP=1
st=$(cat "$FLAG" 2>/dev/null)
case "$st" in
    1|2) setflag "$st"; log "state $st (watcher started, state kept)" ;;
    *) st=0; setflag 0; log "state 0 (watcher started)" ;;
esac
trap 'trap "" INT TERM; setflag 0; log "state 0 (watcher stopped)"; exit 0' INT TERM
log "watching the zone table (CarPlay part: $([ "$CP" = 1 ] && echo on || echo off))"

fast=$FAST; slow=0; pend=0; mwait=0; want=$st; RD=1; hadtable=0
rq=0; tok=0; tslow=0         # the request of feature 08; tok: tn ... twhy hold a reading
while :; do
    # --- did the NAC mark a change? (no program is started for this) ---
    if [ ! -e "$MON" ]; then fast=$FAST
    elif [ ! -e "$REF" ] || [ "$MON" -nt "$REF" ] || [ "$REF" -nt "$MON" ]; then
        touch -r "$MON" "$REF" 2>/dev/null; fast=$FAST
    fi
    # --- the request of feature 08 (a test inside the shell) ---
    if [ -e "$REQ08" ]; then r8=1; else r8=0; fi
    if [ "$r8" != "$rq" ]; then
        rq=$r8
        if [ "$rq" = 1 ]; then log "feature 08 asks for hidden panels while the camera is on screen"
        else log "feature 08 no longer asks for hidden panels"; fi
        if [ "$tok" = 1 ]; then tslow=0; decide; fi
        setflag "$st"            # the probe of 08 (08.12) wrote the flag itself: what the watcher holds counts
    fi
    how=""
    if [ "$fast" -gt 0 ]; then fast=$((fast - 1)); how=fast
    else
        slow=$((slow + 1))
        if [ "$slow" -ge "$SLOW" ]; then slow=0; how=slow; fi
    fi
    # --- a reading ---
    if [ -n "$how" ]; then
        if [ -z "$ZW_PID" ] || [ ! -r "$PROC/$ZW_PID/mem" ]; then
            if find_table; then
                RD=1; rm -f "$ZT"; hadtable=1
                log "zone table found in process $ZW_PID, $ZW_PAGES pages"
            else
                ZW_PID=""
                want=0; mwait=0; tok=0
                if [ "$st" != 0 ]; then pend=0; put 0 "no zone table"; fi
                if [ "$hadtable" = 1 ]; then hadtable=0; log "the zone table is gone - looking for it"; fi
                usleep 500000; continue
            fi
        fi
        dd if="$PROC/$ZW_PID/mem" bs=4096 skip="$ZW_SKIP" count="$RD" of="$ZT.new" 2>/dev/null
        if [ ! -s "$ZT.new" ]; then
            ZW_PID=""
        elif ! cmp -s "$ZT.new" "$ZT" 2>/dev/null; then
            mv -f "$ZT.new" "$ZT"
            line=$(words "$ZT" | awk -v R=106 -v cp="$CP" "$AWKPROG")
            case "$line" in
                more) RD=$ZW_PAGES; rm -f "$ZT"; continue ;;
                "S "*)
                    r=${line#S }; tn=${r%% *}
                    r=${r#* }; tunder=${r%% *}
                    r=${r#* }; tpid=${r%% *}
                    r=${r#* }; tcam=${r%% *}
                    twhy=${r#* }; tok=1
                    tslow=0; [ "$how" = slow ] && tslow=1
                    decide
                    ;;
                *) ZW_PID="" ;;
            esac
        fi
    fi
    if [ "$pend" -gt 0 ]; then
        pend=$((pend - 1))
        [ "$pend" = 0 ] && put 0 "$pwhy"
    fi
    if [ "$mwait" -gt 0 ]; then
        mwait=$((mwait - 1))
        [ "$mwait" = 0 ] && [ "$want" = 2 ] && [ "$st" = 1 ] && put 2 "$mwhy - it stayed"
    fi
    usleep "$STEP"
done
