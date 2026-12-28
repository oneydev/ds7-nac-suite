#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 03 True fullscreen - installer (version 3.15)
# Run as root ON THE NAC, from the copied NAC_UNCHAINED folder:
#     sh 03_True_Fullscreen/install.sh [--reset] [--no-reboot]
# Safe to run again; upgrades versions 1 and 2 (their changes are undone) and
# replaces an older version of our side panel block with the current one.
# Independent of every other NAC UNCHAINED feature.
# Keeps your edited cfg/config in /opt/nac-unchained/features/03-fullscreen
# unless they come from an older version (or you pass --reset).
# Needs a reboot at the end (--no-reboot: do not ask, used by install-all.sh).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
FEAT=$R/opt/nac-unchained/features/03-fullscreen
RESET=0; ASK=1
for a in "$@"; do
    case "$a" in
        --reset) RESET=1 ;;
        --no-reboot) ASK=0 ;;
    esac
done

say() { echo "[NAC UNCHAINED/03] $*"; }
die() { echo "[NAC UNCHAINED/03] ERROR: $*" >&2; exit 1; }

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/payload/feature-apply.sh" ] || die "payload/ not found next to install.sh"
[ -f "$ROOT/_framework/install-framework.sh" ] || die "_framework/ not found - copy the whole NAC_UNCHAINED folder"
[ -f "$R/usr/bin/conn_AndroidAutoProjection.out" ] || die "Android Auto service not found on this NAC"

# which firmware this NAC runs: shown, and the yes asked (run by install-all.sh: only checked against
# the version that got the yes there) - _framework/fw-detect.sh. Nothing is written before this.
[ -f "$ROOT/_framework/fw-detect.sh" ] || die "_framework/fw-detect.sh not found - copy the whole current NAC_UNCHAINED folder"
. "$ROOT/_framework/fw-detect.sh"
fw_confirm 03 "$ROOT" 03 || exit 1

sh "$ROOT/_framework/install-framework.sh" || die "framework install failed"

mkdir -p "$FEAT" || die "cannot make $FEAT"
for f in "$HERE"/payload/*; do
    n=$(basename "$f")
    if [ -f "$FEAT/$n" ] && [ "$RESET" = 0 ]; then
        case "$n" in
            config)
                if grep -q '^CONFIG_VERSION=3' "$FEAT/config"; then
                    say "keeping your existing $FEAT/config (use --reset to overwrite)"; continue
                fi
                say "your $FEAT/config is from an older version - replacing it" ;;
            cfg)
                if sed 's/\r$//; s/^widthMargin=.*/widthMargin=0/' "$f" | cmp -s - "$FEAT/cfg"; then
                    say "your $FEAT/cfg is the unchanged older one (1920 px) - replacing it"
                elif grep -q '^readFromFile=true' "$FEAT/cfg"; then
                    say "keeping your existing $FEAT/cfg (use --reset to overwrite)"; continue
                else say "your $FEAT/cfg has no readFromFile=true - replacing it"; fi ;;
        esac
    fi
    # into a file next to it, then swapped in: half a script must never run at the next boot
    # (compared: the NAC's sed does not report a write that failed on a full disk)
    to=${FEAT:?}/$n
    cp "$f" "$to.new" && sed -i 's/\r$//' "$to.new" && sed 's/\r$//' "$f" | cmp -s - "$to.new" && mv -f "$to.new" "$to" ||
        { rm -f "$to.new"; die "cannot copy $n (no room in /opt?)"; }
done
chmod 755 "$FEAT/feature-apply.sh" "$FEAT/projection-watch.sh"
rm -f "$FEAT/dlt-filter.txt" "$FEAT/dlt-filter-carplay.txt"     # the watcher of versions up to 3.8 read the DLT log
if ! grep -q '^CARPLAY_FULLSCREEN=' "$FEAT/config"; then
    # a config kept from version 3.4: CarPlay is on by default anyway - the line makes the switch visible
    { echo "# CarPlay across the whole screen too (added by version 3.5); needs SIDEBARS=1"; echo "CARPLAY_FULLSCREEN=1"; } >> "$FEAT/config"
    say "added CARPLAY_FULLSCREEN=1 to your $FEAT/config"
fi
rm -f "$FEAT/DISABLED"
say "feature files copied to $FEAT"

sh "$FEAT/feature-apply.sh"; rc=$?
systemctl daemon-reload
systemctl try-restart nacu-projection-watch.service 2>/dev/null   # a running watcher picks up the new script
sync
sh "$FEAT/feature-apply.sh" --status

if [ "$rc" != 0 ]; then
    say "!! NOT INSTALLED COMPLETELY - see the lines with !! above."
    say "!! What failed was left as it was; a reboot does not help it."
    say "!! Where it says \"reboot to apply\" above, that change takes effect only after a reboot."
    say "!! Send this whole output. Undo the rest: sh 03_True_Fullscreen/uninstall.sh"
    exit 1
fi
say "done. A REBOOT is needed: the patched programs and panels load at start-up."
say "after the reboot: connect Android Auto or the iPhone (CarPlay); screenshot: sh 03_True_Fullscreen/shot.sh"
say "undo: sh 03_True_Fullscreen/uninstall.sh"
[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/03] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
