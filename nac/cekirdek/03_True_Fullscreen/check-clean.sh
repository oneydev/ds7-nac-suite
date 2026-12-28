#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 03 True fullscreen - check-clean.sh (version 1.1, 23.12:
# firmware 44.07.05.22 and 44.02.16.52 too;
# version 1, 22.12)
# READ-ONLY: does feature 03 leave anything on this NAC? Run as root after
# uninstall.sh and a reboot (or any time - it only reports):
#     sh 03_True_Fullscreen/check-clean.sh
# - files 03 changes and gives back: the Android Auto program, its HMI library
#   and the two CarPlay libraries (md5 against the dumps of the four
#   firmwares it is made for, and our bytes at each of our 6 places), the 4 side panels (md5, our
#   marked block): mode and owner against the emergency copies; ScreenAreas.ini
#   and the 3 QML files versions 1-2 changed;
# - files of its own: /home/root/cfg, the unit of the panel watcher and its
#   links, the feature folder, half-written copies, any other file with our
#   names in /bin /sbin /lib /usr /etc /opt /var /home/root;
# - running now: the watcher, programs that still run with a file 03 has changed
#   or given back since they started, copies of try-carplay.sh mounted over the
#   libraries, our files in /tmp (RAM);
# - kept by design (like the backups of every NAC UNCHAINED feature): the
#   emergency copies in /opt/nac-unchained/backup/03-fullscreen.
# Lines: OK / LEFT (a trace of 03) / KEPT (by design) / INFO.
# Report: nacu-check3-<time>.txt next to this script. Exit code: 0 = no trace.
# NACU_ROOT / NACU_TMP are only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
TMPD=${NACU_TMP:-/tmp}
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)        # the copied NAC_UNCHAINED folder (installers, tools - not on the NAC "for good")
OUT=$TMPD/nacu-check3-$(date +%Y%m%d-%H%M%S).txt
ID=03-fullscreen
SYSD=$R/etc/systemd/system
UNIT=nacu-projection-watch.service
FEAT=$R/opt/nac-unchained/features/$ID
BKP=$R/opt/nac-unchained/backup/$ID
CFG=$R/home/root/cfg
UI=$R/mnt/mmc_ovip/media/datastore/ui/HMIApplications
SB=$UI/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StatusBar
AREAS=$R/usr/share/ovip/ScreenManager/ScreenAreas.ini
BLOCK='>>> NACU 03-fullscreen'          # the first line of our block in a panel has it
OLDMARK='NACU-FULLSCREEN'               # versions 1-2 and the first version 3
# the programs and libraries: file, its stock md5 (44.07.33.32, 44.06.44.22, 44.07.05.22, 44.02.16.52), and our places in it as
# size:start:md5 of the 32 bytes there with our change (the size tells the builds apart)
AAP=$R/usr/bin/conn_AndroidAutoProjection.out
AAP_MD5S="15ae9284c0b6c4e8938dfe4791cec540 daa372f2ced064c998ce0fbc2259ee6b c5e66ff3749bc974e99f2bdf96c68c4f a38ae942d37ffe83d5b3fb89642b0c43"
AAP_OURS="758708:454744:1a3094829c4efc9922b07f26d2e32f12 758012:454720:1a3094829c4efc9922b07f26d2e32f12 758684:454720:1a3094829c4efc9922b07f26d2e32f12
          758708:454804:83f9fae62558e477d9e53be9c8a8d73a 758012:454780:83f9fae62558e477d9e53be9c8a8d73a 758684:454780:83f9fae62558e477d9e53be9c8a8d73a"
HMIL=$R/usr/lib/ovip/AAuto/libAAutoHMILib.so.1.0.0
HMIL_MD5S="c93afbb128a5e3d30ee44675bfd0cdf7 7ce6538bf848454556925caf558595e4 4e2504765549bbc4af6ddd3ae1f89a8a cc0cfb3a450b3276d29bbf87de902e0a"
HMIL_OURS="518940:235768:bfc3fa2de7b45a55cdd91fda98a12666 518808:235720:bfc3fa2de7b45a55cdd91fda98a12666"
CPAL=$R/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0
CPAL_MD5S="9b8537aac3f4f0e2a573d0fdd3a500a4 4fa4968e833f88010818a883d1798441 43017aa9e08ae4f14b58990fcdf10841 bd18032d0bae85a31cae57dc5861becc"
CPAL_OURS="1374068:332948:9a23984b294b9b3432ef0198d9dbe9f7 1374068:612516:c7b615c91fdc7febba6ab21aa6d17702 1374068:615740:3d344b67a38685c7991cd407aba5f8bd
           1374060:332948:9a23984b294b9b3432ef0198d9dbe9f7 1374060:612508:acf08c8268e3e82f8f6f561b4a9c9692 1374060:615732:7f8244e66534286f420453c400786acb"
CPHL=$R/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0
CPHL_MD5S="210ef61bc9f287705788cf24c322c4ad 6667523e53abc94595badb8da5f8f40b 0eb526c6793e9379e1533cdf608f3075 7c40cbb39378d4915f0a74d4ff769794"
CPHL_OURS="546588:146200:e7ea046fce43f2811d5979957d62e77b"
LEFT=0
ok()   { echo "  OK    $*"; }
left() { echo "  LEFT  $*"; LEFT=$((LEFT + 1)); }
kept() { echo "  KEPT  $*"; }
info() { echo "  INFO  $*"; }
md5()  { md5sum "$1" 2>/dev/null | cut -c1-32; }
absent() {   # absent <path> <what it is>
    if [ -e "$1" ] || [ -L "$1" ]; then left "$1 is still there ($2)"; else ok "$1 absent ($2)"; fi
}
lsl() { ls -ld "$1" 2>/dev/null | awk '{ print $1, $3, $4 }'; }      # mode, owner, group (the NAC has no stat)
attrs() {    # attrs <file>: its mode and owner against the emergency copy (made with cp -p before the first change;
             # not for the files of versions 1-2: their copies were made without -p, so the mode in them means nothing)
    [ -f "$BKP/${1##*/}" ] || return 0
    at_n=$(lsl "$1"); at_b=$(lsl "$BKP/${1##*/}")
    [ "$at_n" = "$at_b" ] || left "$1 mode and owner: $at_n - before the first change: $at_b (the emergency copy)"
}
prog() {     # prog <file> "<stock md5s>" "<our places>"
    [ -f "$1" ] || { info "$1 not found"; return; }
    grep -q " $1 " "$R/proc/mounts" 2>/dev/null && left "$1: a test copy (try-carplay.sh) is mounted over it - try-carplay.sh --stop or a reboot"
    pr_m=$(md5 "$1"); pr_s=$(wc -c < "$1" | tr -d ' '); pr_n=0; pr_k=0
    for pr_p in $3; do
        [ "${pr_p%%:*}" = "$pr_s" ] || continue
        pr_k=$((pr_k + 1)); pr_o=${pr_p#*:}
        [ "$(dd if="$1" bs=1 skip="${pr_o%%:*}" count=32 2>/dev/null | md5sum | cut -c1-32)" = "${pr_o#*:}" ] && pr_n=$((pr_n + 1))
    done
    if [ "$pr_n" != 0 ]; then left "$1 still has our bytes (at $pr_n of our $pr_k places in it)"; return; fi
    case " $2 " in
        *" $pr_m "*) ok "$1 = stock (md5 as in the firmware dump)"; attrs "$1" ;;
        *) if cmp -s "$1" "$BKP/${1##*/}"; then ok "$1 = as 03 first saw it (the emergency copy); not a file of 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52"
           else info "$1: md5 $pr_m is not the one of 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52, but none of our bytes is in it (another firmware, or someone else's change)"; fi ;;
    esac
}
text() {     # text <file> <stock md5> [attrs]: a QML or ini file 03 (or an older version of it) changes by lines of its own
    [ -f "$1" ] || { info "$1 not found"; return; }
    if grep -qF -e "$BLOCK" -e "$OLDMARK" "$1"; then left "$1 still has our lines (line $(grep -nF -e "$BLOCK" -e "$OLDMARK" "$1" | head -n 1 | cut -d: -f1))"
    elif [ "$(md5 "$1")" = "$2" ]; then ok "$1 = stock"; ${3:-:} "$1"
    elif cmp -s "$1" "$BKP/${1##*/}"; then ok "$1 = as 03 first saw it (the emergency copy); not the stock file of 44.07.33.32"
    else info "$1 differs from the 44.07.33.32 dump, but has no line of ours (another feature, another firmware, or someone else's change)"; fi
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
{
echo "NAC UNCHAINED / 03 - traces of feature 03 on this NAC, $(date '+%Y-%m-%d %H:%M:%S') (read-only)"
echo "== files 03 changes (and gives back)"
prog "$AAP" "$AAP_MD5S" "$AAP_OURS"
prog "$HMIL" "$HMIL_MD5S" "$HMIL_OURS"
prog "$CPAL" "$CPAL_MD5S" "$CPAL_OURS"
prog "$CPHL" "$CPHL_MD5S" "$CPHL_OURS"
text "$SB/LWHDScreenUILogicZ5.qml" e3196b6d4c681306e46bdce9e22088b3 attrs
text "$SB/RWHDScreenUILogicZ5.qml" e85655d40f5a65f837228e72bcf005c9 attrs
text "$SB/LWHDScreenUILogicZ5_DS.qml" 51e6591511ab4ad22359ef095b218cb4 attrs
text "$SB/RWHDScreenUILogicZ5_DS.qml" 2f0b00ec3ed1e1a3809cbe71b819ef2a attrs
text "$UI/AAuto/qml/AAutoHMILib/INTERNET_0033SkinLogic.qml" 008fd0ceab581b64a5d9551d9e8fcd80
text "$UI/CarPlay/qml/CarPlayHMILib/INTERNET_0008SkinLogic.qml" 281ff8b76509a7d19e2dfdb9e545706f
text "$UI/CarPlay/qml/CarPlayHMILib/INTERNET_6003SkinLogic.qml" e864646869e8a6cc492d4e9c6b19afd2
if [ "$(awk '/^\[/ { s = $1 } s ~ /^\[WHD\]/ && /^FULLSCREEN=/ { print; exit }' "$AREAS" 2>/dev/null | tr -d '\r')" = "FULLSCREEN=@Rect(0 0 1920 720)" ]; then
    left "$AREAS still has the line of version 2: [WHD] FULLSCREEN=@Rect(0 0 1920 720), stock 320 0 1280 720"
else
    text "$AREAS" fe176ecd71128a32954e807c8c9736f6
fi

echo "== files of its own"
if [ ! -e "$CFG" ]; then ok "$CFG absent (the stock NAC has none)"
elif grep -q '^nacu=' "$CFG"; then left "$CFG is ours: Android Auto still asks the phone for the whole screen"
else info "$CFG is there, but not from NAC UNCHAINED (no line nacu=)"; fi
absent "$SYSD/$UNIT" "our unit: the watcher that hides the side panels"
absent "$SYSD/basic.target.wants/$UNIT" "the link that starts it"
absent "$SYSD/multi-user.target.wants/$UNIT" "the link of versions up to 3.8"
absent "$FEAT" "the feature folder"
# every file with our names (not the copied NAC_UNCHAINED folder this script runs from - it may lie in /var)
names=$(find "$R/bin" "$R/sbin" "$R/lib" "$R/usr" "$R/etc" "$R/opt" "$R/var" "$R/home/root" 2>/dev/null | grep -v "^$PKG/" |
        grep -E '03-fullscreen|nacu03|nacu-projection|nacu-check3-|nacu-probe3-|nacu-try-carplay|nacu-shot-')
half=$({ echo "$names" | grep '\.nacu03-tmp$'
         ls -d "$SB"/*.nacu03-tmp "$UI"/AAuto/qml/AAutoHMILib/*.nacu03-tmp "$UI"/CarPlay/qml/CarPlayHMILib/*.nacu03-tmp "$BKP"/*.part 2>/dev/null; })
if [ -z "$half" ]; then ok "no half-written copy next to any of these files"
else for f in $half; do left "a half-written copy (the power went off in the middle?): $f"; done; fi
if [ -d "$BKP" ]; then
    for f in $(ls -A "$BKP" | grep -v '\.part$'); do
        case "$f" in
            cfg.found-before)
                kept "$BKP/$f - the $CFG that was there before 03, not from NAC UNCHAINED"
                [ -e "$CFG" ] || info "to bring it back: cp $BKP/$f /home/root/cfg" ;;
            *)  same=""
                for g in "$AAP" "$HMIL" "$CPAL" "$CPHL" "$AREAS" "$SB/$f" "$UI/AAuto/qml/AAutoHMILib/$f" "$UI/CarPlay/qml/CarPlayHMILib/$f"; do
                    [ "${g##*/}" = "$f" ] && [ -f "$g" ] && cmp -s "$g" "$BKP/$f" && same=" = the file that works now"
                done
                kept "$BKP/$f - emergency copy$same (stays by design; harmless)" ;;
        esac
    done
else
    ok "$BKP absent (no emergency copies)"
fi
found=$(echo "$names" | grep -v -e '^$' -e "^$BKP" -e "^$FEAT" -e "^$SYSD/$UNIT\$" -e "^$SYSD/basic.target.wants/$UNIT\$" \
        -e "^$SYSD/multi-user.target.wants/$UNIT\$" -e '\.nacu03-tmp$')   # those: above
if [ -z "$found" ]; then ok "no other file with our names in /bin /sbin /lib /usr /etc /opt /var /home/root"
else for f in $found; do left "a file with our name: $f"; done; fi

echo "== running now"
s=$(systemctl show -p LoadState -p ActiveState "$UNIT" 2>/dev/null | tr '\n' ' ')
case "$s" in
    *LoadState=loaded*|*ActiveState=active*) left "systemd still has $UNIT (${s% }) - gone after a reboot" ;;
    *) ok "systemd: $UNIT not loaded (${s:-no answer })" ;;
esac
n=0
for f in "$AAP" "$HMIL" "$CPAL" "$CPHL"; do
    p=$(grep -lF "${f#"$R"} (deleted)" "$R"/proc/[0-9]*/maps 2>/dev/null | sed 's#/maps$##; s#.*/##' | tr '\n' ' ')
    [ -n "$p" ] || continue
    n=1; left "${f##*/} was changed or given back after a program had loaded it (pid ${p% }): that program works with the old one until the reboot"
done
[ "$n" = 1 ] || ok "no program runs with an older ${AAP##*/}, ${HMIL##*/}, ${CPAL##*/} or ${CPHL##*/}"
t=$(ls "$TMPD" 2>/dev/null | grep -E 'nacu03|nacu-projection|nacu-check3-|nacu-probe3-|nacu-try-carplay|nacu-shot-' | grep -v "^${OUT##*/}$" | tr '\n' ' ')
[ -z "$t" ] || info "in /tmp (RAM, gone after a reboot): $t"

echo "== other NAC UNCHAINED features"
f=$(ls "$R/opt/nac-unchained/features" 2>/dev/null | tr '\n' ' ')
if [ -n "$f" ]; then
    info "installed: $f- the shared framework (/opt/nac-unchained, nac-unchained.service) stays for them"
elif [ -e "$SYSD/nac-unchained.service" ] || [ -e "$R/opt/nac-unchained/boot-apply.sh" ]; then
    left "no feature installed, but the shared framework is still there"
else
    ok "no feature installed and no framework"
fi

echo
if [ "$LEFT" = 0 ]; then echo "RESULT: no trace of feature 03 (only its emergency copies, kept by design)"
else echo "RESULT: $LEFT trace(s) of feature 03 - see the LEFT lines"; fi
} > "$OUT" 2>&1
cat "$OUT"
if cp "$OUT" "$HERE/" 2>/dev/null; then
    sync; echo "[NAC UNCHAINED/03] report saved next to this script: $HERE/${OUT##*/}"
else
    echo "[NAC UNCHAINED/03] report stays in $OUT"
fi
[ "$LEFT" = 0 ]
