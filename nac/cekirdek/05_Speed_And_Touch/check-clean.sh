#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 05 Speed and touch - check-clean.sh (version 2.4, 23.12:
# the library of 44.07.05.22 and 44.02.16.52 too;
# version 2.3, 23.12: + the CarPlay library; version 2.2,
# 22.12: grep -x only with -F - the NAC's grep finds nothing without it; our own link is not called another's;
# version 2.1, 18.12: + the library of 44.06.44.22; version 2, 19.11: + Android Auto library)
# READ-ONLY: does feature 05 leave anything on this NAC? Run as root after
# uninstall.sh and a reboot (or any time - it only reports):
#     sh 05_Speed_And_Touch/check-clean.sh
# - files: the frame-rate script and the Android Auto library
#   /usr/lib/ovip/Android/libAndroidAutoAppLogic.so (md5 against the
#   dump of its firmware - 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52; mode, owner and time against the emergency copies; the
#   try of try-aa60.sh not mounted over the library), the CarPlay library
#   /usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 (only the 32 bytes around our
#   place: feature 03 changes other places of it), our udev
#   rule, our unit, its link, the wants folder our install makes (the stock
#   NAC has none), the feature folder; the stock files next to them (touch
#   udev rules, compositor.conf) against the dump; any file with our names
#   in /bin /sbin /lib /usr /etc /opt /var /home/root;
# - running now: the relay process, our input devices, where
#   /dev/input/localgestures0 points, whether systemd still has our unit,
#   the kernel module uinput, our files in /tmp (RAM);
# - kept by design (like the backups of every NAC UNCHAINED feature): the
#   emergency copies of the stock frame-rate script, the Android Auto and the
#   CarPlay library in /opt/nac-unchained/backup/05-speed-touch.
# Lines: OK / LEFT (a trace of 05) / KEPT (by design) / INFO.
# Report: nacu-check5-<time>.txt next to this script.
# ============================================================================
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)        # the copied NAC_UNCHAINED folder (installers, tools - not on the NAC "for good")
STAMP=$(date +%Y%m%d-%H%M%S)
OUT=/tmp/nacu-check5-$STAMP.txt
FR=/usr/bin/ovip-sys-framerate-reduction.sh
FR_MD5=ede64c7e94572284bc5a5adf704d7ee0             # stock, 44.07.33.32 dump (mode 555)
TS_RULES=/usr/lib/udev/rules.d/60-persistent-touchscreen.rules
TS_MD5=1bd7e624184c0fffa8706ad1a80531ba
COMP=/etc/wayland/compositor.conf
COMP_MD5=69c9b10f5c8957d59054a68089662029
AAL=/usr/lib/ovip/Android/libAndroidAutoAppLogic.so
AAL_MD5=7d58bf4557046071c997f7b7049a365a            # stock, 44.07.33.32 dump (Android Auto asks for 30)
AAL_MD5_60=a3a66286000d863abdcde6b86b2c68bf         # with our byte (60)
AAL_FW=44.07.33.32
# firmware 44.06.44.22 (18.12): another build of the library (4552 bytes smaller) - its pair, by the size
if [ "$(wc -c < "$AAL" 2>/dev/null | tr -d ' ')" = 1609752 ]; then
    AAL_MD5=514a33d4f99e2226fa27c6d770d22ebd; AAL_MD5_60=6815ea90d6e014ba4fc7b248b5176d25; AAL_FW=44.06.44.22
fi
# 44.07.05.22 and 44.02.16.52 (23.12): the sizes of the two above, other sums - their pairs, by the sum
case "$(md5sum "$AAL" 2>/dev/null | cut -c1-32)" in
    2921ec7a532df64800afc1bc6894eb15|a822e5720320962bd9382dc6c007f4a0) AAL_MD5=2921ec7a532df64800afc1bc6894eb15; AAL_MD5_60=a822e5720320962bd9382dc6c007f4a0; AAL_FW=44.07.05.22 ;;
    e5f5a86927e63b530c09d56ace29933c|faa29d8154040605c8d609465939f725) AAL_MD5=e5f5a86927e63b530c09d56ace29933c; AAL_MD5_60=faa29d8154040605c8d609465939f725; AAL_FW=44.02.16.52 ;;
esac
CPAL=/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0
SYSD=/etc/systemd/system
WANTS_DIR=$SYSD/wayland.service.wants
BKP=/opt/nac-unchained/backup/05-speed-touch
LEFT=0
ok()   { echo "  OK    $*"; }
left() { echo "  LEFT  $*"; LEFT=$((LEFT + 1)); }
kept() { echo "  KEPT  $*"; }
info() { echo "  INFO  $*"; }
md5()  { md5sum "$1" 2>/dev/null | cut -c1-32; }
cp_place() {   # cp_place <file>: stock | ours | other - our 32 bytes of the CarPlay library (where they are: by its size)
    case "$(wc -c < "$1" 2>/dev/null | tr -d ' ')" in 1374068) w=387436 ;; 1374060) w=387428 ;; *) echo other; return ;; esac
    case "$(dd if="$1" bs=1 skip="$w" count=32 2>/dev/null | md5sum | cut -c1-32)" in
        fd8318eb0574cf2dfae86f98fa9c369b) echo stock ;; 2bd6cc33245c01c0e7974662e9df26eb) echo ours ;; *) echo other ;;
    esac
}
absent() {   # absent <path> <what it is>
    if [ -e "$1" ] || [ -L "$1" ]; then left "$1 is still there ($2)"; else ok "$1 absent ($2)"; fi
}

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
{
echo "NAC UNCHAINED / 05 - traces of feature 05 on this NAC, $(date '+%Y-%m-%d %H:%M:%S') (read-only)"
echo "== files"
m=$(md5 "$FR")
if [ "$m" = "$FR_MD5" ]; then
    ok "$FR = stock (md5 as in the 44.07.33.32 dump)"
elif grep -q 'NACU' "$FR" 2>/dev/null; then
    left "$FR still has our line: $(grep -n 'NACU' "$FR")"
elif [ "$(grep -cxF '  newFramerate="2"' "$FR" 2>/dev/null)" = 1 ]; then
    info "$FR: the default line is stock and there is no NACU line, but the md5 $m is not the one of the 44.07.33.32 dump (another firmware?)"
else
    left "$FR: neither the stock nor our default line (md5 ${m:-none})"
fi
# mode, owner and time against the emergency copy: made with cp -p before the first change = the
# stock ones (the NAC has no stat; ls -l: permissions, owner, group, date)
lsl() { ls -ld "$1" 2>/dev/null | awk '{ print $1, $3, $4 }'; }
lst() { ls -ld "$1" 2>/dev/null | awk '{ print $6, $7, $8 }'; }
attrs() {   # attrs <file> <emergency copy> [another reason for another date]
    if [ -f "$2" ]; then
        a=$(lsl "$1"); b=$(lsl "$2")
        if [ "$a" = "$b" ]; then ok "$1 mode and owner as before the first change: $a"
        else left "$1 mode and owner: $a - before the first change: $b (the emergency copy)"; fi
        a=$(lst "$1"); b=$(lst "$2")
        if [ "$a" = "$b" ]; then ok "$1 time as before the first change: $a"
        else info "$1 time: $a, before the first change: $b - only the file date (an older feature-apply did not restore it${3:+, or $3})"; fi
    else
        info "$1 mode and owner: $(lsl "$1") (no emergency copy to compare with)"
    fi
}
attrs "$FR" "$BKP/ovip-sys-framerate-reduction.sh"
if grep -q " $AAL " /proc/mounts 2>/dev/null; then
    left "$AAL: the try of try-aa60.sh is mounted over it - try-aa60.sh --stop or reboot"
fi
m=$(md5 "$AAL")
if [ "$m" = "$AAL_MD5" ]; then
    ok "$AAL = stock (md5 as in the $AAL_FW dump: Android Auto asks the phone for 30)"
    attrs "$AAL" "$BKP/libAndroidAutoAppLogic.so"
elif [ "$m" = "$AAL_MD5_60" ]; then
    left "$AAL still has our byte (Android Auto asks the phone for 60)"
else
    info "$AAL: md5 ${m:-none} is neither the stock one of the $AAL_FW dump nor ours (another firmware, or someone else's change)"
fi
if grep -q " $CPAL " /proc/mounts 2>/dev/null; then
    info "$CPAL: a try is mounted over it (try-carplay.sh of feature 03) - what lies under it is seen only after a reboot"
fi
case "$(cp_place "$CPAL")" in
    stock) ok "$CPAL: the stock code at our place (the CarPlay map does not follow the finger)"
           attrs "$CPAL" "$BKP/libCarPlayAL.so.1.0.0" "feature 03 wrote its own places in it" ;;
    ours) left "$CPAL still has our byte (the CarPlay map follows the finger)" ;;
    *) info "$CPAL: neither the stock nor our code at our place (another firmware, or someone else's change)" ;;
esac
absent /etc/udev/rules.d/61-nacu-fasttouch.rules "our udev rule"
absent $SYSD/nacu-touchd.service "our unit"
absent $WANTS_DIR/nacu-touchd.service "the link that starts it"
if [ ! -e "$WANTS_DIR" ]; then
    ok "$WANTS_DIR absent (our install makes it; the stock NAC has none)"
elif [ -z "$(ls -A "$WANTS_DIR" 2>/dev/null)" ]; then
    left "$WANTS_DIR is there and empty (our install made it)"
else
    more=$(ls -A "$WANTS_DIR" | grep -v -x -F nacu-touchd.service | tr '\n' ' ')
    [ -z "$more" ] || info "$WANTS_DIR is there with: $more- not from 05"
fi
absent /opt/nac-unchained/features/05-speed-touch "the feature folder"
if [ -d "$BKP" ]; then
    for c in ovip-sys-framerate-reduction.sh:$FR_MD5 libAndroidAutoAppLogic.so:$AAL_MD5; do
        n=${c%%:*}
        [ -f "$BKP/$n" ] || continue
        b=$(md5 "$BKP/$n")
        kept "$BKP/$n - emergency copy$([ "$b" = "${c#*:}" ] && echo " = the stock file") (backups of every NAC UNCHAINED feature stay by design; harmless)"
    done
    n=libCarPlayAL.so.1.0.0
    [ ! -f "$BKP/$n" ] ||
        kept "$BKP/$n - emergency copy$([ "$(cp_place "$BKP/$n")" = stock ] && echo " (the stock code at our place)") (backups of every NAC UNCHAINED feature stay by design; harmless)"
    extra=$(ls -A "$BKP" | grep -v -e '^ovip-sys-framerate-reduction.sh$' -e '^libAndroidAutoAppLogic.so$' -e '^libCarPlayAL.so.1.0.0$')
    [ -z "$extra" ] || left "$BKP has more than the emergency copies: $extra"
else
    ok "$BKP absent"
fi
if [ "$(md5 "$TS_RULES")" = "$TS_MD5" ]; then ok "$TS_RULES = stock (05 never changes it)"
else info "$TS_RULES differs from the 44.07.33.32 dump (05 never changes it)"; fi
if [ "$(md5 "$COMP")" = "$COMP_MD5" ]; then ok "$COMP = stock (05 never changes it)"
else info "$COMP differs from the 44.07.33.32 dump (05 never changes it)"; fi
# (not the copied NAC_UNCHAINED folder this script runs from - it may lie in /var)
found=$(find /bin /sbin /lib /usr /etc /opt /var /home/root 2>/dev/null | grep -v "^$PKG/" |
        grep -E 'nacu05|fasttouch|nacu-touchd|05-speed-touch|nacu-try5|nacu-check5|nacu-probe5|nacu-aa60' |
        grep -v -e "^$BKP" -e '^/etc/udev/rules.d/61-nacu-fasttouch.rules$' -e "^$SYSD/nacu-touchd.service$" \
                -e "^$WANTS_DIR/nacu-touchd.service$" -e '^/opt/nac-unchained/features/05-speed-touch')   # those: above
if [ -z "$found" ]; then
    ok "no other file with our names in /bin /sbin /lib /usr /etc /opt /var /home/root"
else
    for f in $found; do left "a file with our name: $f"; done
fi

echo "== running now"
p=$(pidof nacu05-touchd 2>/dev/null)
if [ -z "$p" ]; then ok "no nacu05-touchd process"
else left "nacu05-touchd is running (pid $p) - a reboot ends it"; fi
ours=
for d in /sys/class/input/event*; do
    n=$(cat "$d/device/name" 2>/dev/null)
    case "$n" in "NACU Fast Touch"*) ours="$ours ${d##*/}=\"$n\"" ;; esac
done
if [ -z "$ours" ]; then ok "no NACU Fast Touch input device"
else left "our input device is still there:$ours - a reboot removes it"; fi
l=$(readlink /dev/input/localgestures0 2>/dev/null)
n=$(cat "/sys/class/input/${l##*/}/device/name" 2>/dev/null)
if [ "$n" = "Continental Local Gestures" ]; then ok "/dev/input/localgestures0 -> $l (\"$n\") - the stock device"
else left "/dev/input/localgestures0 -> ${l:-?} (\"$n\")"; fi
s=$(systemctl show -p LoadState nacu-touchd.service 2>/dev/null)
case "$s" in
    *=loaded*) left "systemd still has nacu-touchd.service loaded ($s) - gone after a reboot" ;;
    *) ok "systemd: nacu-touchd.service not loaded (${s:-no answer})" ;;
esac
if grep -q '^uinput ' /proc/modules; then
    info "kernel module uinput is loaded ($(grep '^uinput ' /proc/modules | cut -d' ' -f3) users) - by the try or by the relay; not loaded at a normal start, gone after a reboot"
else
    ok "kernel module uinput not loaded (as on a normal start)"
fi
t=$(ls /tmp 2>/dev/null | grep -E 'nacu05|nacu-try5|nacu-probe5|nacu-check5|nacu-aa60' | grep -v "^${OUT##*/}$" | tr '\n' ' ')
[ -z "$t" ] || info "in /tmp (RAM, gone after a reboot): $t"

echo "== other NAC UNCHAINED features"
f=$(ls /opt/nac-unchained/features 2>/dev/null | tr '\n' ' ')
if [ -n "$f" ]; then
    info "installed: $f- the shared framework (/opt/nac-unchained, nac-unchained.service) stays for them"
elif [ -e $SYSD/nac-unchained.service ] || [ -e /opt/nac-unchained/boot-apply.sh ]; then
    left "no feature installed, but the shared framework is still there"
else
    ok "no feature installed and no framework"
fi

echo
if [ "$LEFT" = 0 ]; then echo "RESULT: no trace of feature 05 (only its emergency copies, kept by design)"
else echo "RESULT: $LEFT trace(s) of feature 05 - see the LEFT lines"; fi
} > "$OUT" 2>&1
cat "$OUT"
if cp "$OUT" "$HERE/" 2>/dev/null; then
    sync; echo "[NAC UNCHAINED/05] report saved next to this script: $HERE/${OUT##*/}"
else
    echo "[NAC UNCHAINED/05] report stays in $OUT"
fi
