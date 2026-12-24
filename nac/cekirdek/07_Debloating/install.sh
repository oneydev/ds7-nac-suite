#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 07 Debloating - installer (version 3, 22.12: every file is copied
# whole or not at all, compared; version 2, 23.11: new defaults)
# Run as root ON THE NAC, from the copied NAC_UNCHAINED folder:
#     sh 07_Debloating/install.sh [--reset] [--no-reboot]
# What it does: less work for the NAC processor without losing a function
# (bench 23.11, the thermometers: 15-21 % of one core less in idle and in an
# Android Auto session). Three parts, each with its own switch in
# /opt/nac-unchained/features/07-debloat/config:
#  1. stock "thermometer" services that only write measurements into the
#     DLT log do not start (THERMOMETERS) - by default five of the six; the
#     audio one keeps the audio output busy and is left stock;
#  2. CeaService gets a cheaper "top": two passes instead of ten (CEA_TOP) -
#     OFF by default; switch it on in the config when you want it;
#  3. the chatty DLT contexts keep only warnings and errors while the NAC is
#     on (DLT_LEVELS) - OFF by default since 23.11 (with it on, 03 once missed
#     the hiding of Android Auto on the bench); our features' contexts are
#     never touched.
# Safe to run again (update / repair). Keeps your edited config unless --reset.
# Independent of every other NAC UNCHAINED feature, in any combination and
# order: only files with our own names are added (drop-ins next to the stock
# ones, our unit); no stock file is changed.
# Needs a reboot at the end (--no-reboot: do not ask, used by install-all.sh):
# the stock services read our drop-ins when they start; nothing changes before.
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
FEAT=$R/opt/nac-unchained/features/07-debloat
RESET=0; ASK=1
for a in "$@"; do
    case "$a" in
        --reset) RESET=1 ;;
        --no-reboot) ASK=0 ;;
    esac
done

say() { echo "[NAC UNCHAINED/07] $*"; }
die() { echo "[NAC UNCHAINED/07] ERROR: $*" >&2; exit 1; }
copy_in() {     # copy_in FILE NAME: FILE of the package -> NAME of the feature folder, without Windows line endings (they
                # break shell scripts and units): whole or not at all - a cut one would run at the next boot
    ci_to=${FEAT:?}/$2
    cp "$1" "$ci_to.new" && sed -i 's/\r$//' "$ci_to.new" && sed 's/\r$//' "$1" | cmp -s - "$ci_to.new" &&
        mv -f "$ci_to.new" "$ci_to" || { rm -f "$ci_to.new"; die "cannot copy $2 (no room in /opt?)"; }
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/payload/feature-apply.sh" ] && [ -f "$HERE/payload/dlt-levels.sh" ] && [ -f "$HERE/payload/bin/top" ] ||
    die "payload/ (with dlt-levels.sh and bin/top) not found next to install.sh"
[ -f "$ROOT/_framework/install-framework.sh" ] || die "_framework/ not found - copy the whole NAC_UNCHAINED folder"

# which firmware this NAC runs: shown, and the yes asked (run by install-all.sh: only checked against
# the version that got the yes there) - _framework/fw-detect.sh. Nothing is written before this.
[ -f "$ROOT/_framework/fw-detect.sh" ] || die "_framework/fw-detect.sh not found - copy the whole current NAC_UNCHAINED folder"
. "$ROOT/_framework/fw-detect.sh"
fw_confirm 07 "$ROOT" 07 || exit 1

sh "$ROOT/_framework/install-framework.sh" || die "framework install failed"

mkdir -p "$FEAT/bin" || die "cannot make $FEAT"
for f in "$HERE"/payload/*; do
    [ -f "$f" ] || continue                  # bin/ is copied below
    n=$(basename "$f")
    if [ "$n" = config ] && [ -f "$FEAT/config" ] && [ "$RESET" = 0 ]; then
        if grep -q '^CONFIG_VERSION=1' "$FEAT/config"; then
            say "keeping your existing $FEAT/config (use --reset to overwrite)"; continue
        fi
        say "your $FEAT/config is from another version - replacing it"
    fi
    copy_in "$f" "$n"
done
copy_in "$HERE/payload/bin/top" bin/top
# CeaService (user secOVIPuser) must be able to run bin/top
chmod 755 "$FEAT" "$FEAT/bin" "$FEAT/bin/top" "$FEAT/feature-apply.sh" "$FEAT/dlt-levels.sh"
rm -f "$FEAT/DISABLED"
# a part the safety guard switched off gets a new try with a new install (your decision)
for t in cea dlt; do
    [ -e "$FEAT/tripped-$t" ] && say "note: the safety guard had switched a part off ($(cat "$FEAT/tripped-$t")) - trying it again"
    rm -f "$FEAT/tripped-$t"
done
say "feature files copied to $FEAT"

sh "$FEAT/feature-apply.sh"; rc=$?
systemctl daemon-reload
sync
sh "$FEAT/feature-apply.sh" --status

if [ "$rc" != 0 ]; then
    say "!! NOT INSTALLED COMPLETELY - see the lines with !! above."
    say "!! Send this whole output. Undo the rest: sh 07_Debloating/uninstall.sh"
    exit 1
fi
say "done. A REBOOT is needed: the stock services read our drop-ins when they start,"
say "and the quieter DLT log starts with the NAC. Nothing has changed before the reboot."
say "after the reboot: sh /opt/nac-unchained/features/07-debloat/feature-apply.sh --status"
say "settings: $FEAT/config; undo: sh 07_Debloating/uninstall.sh"
[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/07] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
