#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 10 Misc Stuff - installer (version 2, 23.12.2026)
# Run as root ON THE NAC, from the copied NAC_UNCHAINED folder:
#     sh 10_Misc_Stuff/install.sh [--reset] [--no-reboot]
# Small things that belong to no other feature, each with its own switch in
# /opt/nac-unchained/features/10-misc-stuff/config:
#  - CARPLAY_TEXT: the title, artist and album of a CarPlay track on the
#    instrument cluster - one byte of /usr/bin/ExportController;
#  - CARPLAY_COVER: ... and its cover - one byte of /usr/bin/ExportProtocol;
#  - COVER_FRESH: the cover is the one of the track that plays, not the first
#    one since the phone was connected - one byte of /usr/lib/libiap.so;
#  - AA_TRACK_TEXT: Android Auto on an old instrument cluster, one that shows
#    only the cover: title, album and artist too - one byte of
#    /usr/bin/ExportProtocol. The source is then named "USB", on a new cluster
#    too.
# Safe to run again (update / repair). Keeps your edited config unless --reset;
# one of version 1 (pull request 58: only AA_TRACK_TEXT) gets the new switches
# and keeps your value.
# Independent of every other NAC UNCHAINED feature, in any combination and
# order. The features 10-carplay-cluster-info and 12-carplay-cover, installed
# from the branch of pull request 10 for a try, change the same places: they
# are switched off and removed first, this feature takes their place.
# Needs a reboot at the end (--no-reboot: do not ask, used by install-all.sh).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
FEATS=$R/opt/nac-unchained/features
FEAT=$FEATS/10-misc-stuff
RESET=0; ASK=1
for a in "$@"; do
    case "$a" in
        --reset) RESET=1 ;;
        --no-reboot) ASK=0 ;;
    esac
done

say() { echo "[NAC UNCHAINED/10] $*"; }
die() { echo "[NAC UNCHAINED/10] ERROR: $*" >&2; exit 1; }
copy_in() {     # copy_in FILE NAME: FILE of the package -> NAME of the feature folder, without Windows line endings (they
                # break shell scripts): whole or not at all - a cut one would run at the next boot
    ci_to=${FEAT:?}/$2
    cp "$1" "$ci_to.new" && sed -i 's/\r$//' "$ci_to.new" && sed 's/\r$//' "$1" | cmp -s - "$ci_to.new" &&
        mv -f "$ci_to.new" "$ci_to" || { rm -f "$ci_to.new"; die "cannot copy $2 (no room in /opt?)"; }
}
new_config() {  # the config of this package with your values in it, for a config of another version: a switch that yours does
                # not have comes as the package has it
    sed 's/\r$//' "$HERE/payload/config" | while IFS= read -r nc_l; do
        case "$nc_l" in
            CONFIG_VERSION=*) ;;
            [A-Z]*=*) nc_v=$(sed 's/\r$//' "$FEAT/config" | grep "^${nc_l%%=*}=" | tail -n 1); nc_l=${nc_v:-$nc_l} ;;
        esac
        printf '%s\n' "$nc_l"
    done
}
replace_old() { # replace_old NAME: a feature of pull request 10 on this NAC: its own undo gives the stock bytes back, then it goes
    ro_d=$FEATS/$1
    [ -d "$ro_d" ] || return 0
    [ -f "$ro_d/feature-apply.sh" ] || die "$ro_d has no feature-apply.sh - remove that feature with its own uninstall.sh first; nothing installed"
    mount -o remount,rw / 2>/dev/null
    if touch "$ro_d/DISABLED" && sh "$ro_d/feature-apply.sh"; then
        rm -rf "${ro_d:?}"
        say "$1 (from pull request 10) removed: this feature takes its place"
    else
        rm -f "${ro_d:?}/DISABLED"
        die "$1 (from pull request 10) could not be undone - remove it with its own uninstall.sh first; nothing installed"
    fi
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/payload/feature-apply.sh" ] || die "payload/ not found next to install.sh"
[ -f "$ROOT/_framework/install-framework.sh" ] || die "_framework/ not found - copy the whole NAC_UNCHAINED folder"

# which firmware this NAC runs: shown, and the yes asked (run by install-all.sh: only checked against
# the version that got the yes there) - _framework/fw-detect.sh. Nothing is written before this.
[ -f "$ROOT/_framework/fw-detect.sh" ] || die "_framework/fw-detect.sh not found - copy the whole current NAC_UNCHAINED folder"
. "$ROOT/_framework/fw-detect.sh"
fw_confirm 10 "$ROOT" 10 || exit 1

replace_old 10-carplay-cluster-info
replace_old 12-carplay-cover

sh "$ROOT/_framework/install-framework.sh" || die "framework install failed"

mkdir -p "$FEAT" || die "cannot make $FEAT"
for f in "$HERE"/payload/*; do
    n=$(basename "$f")
    if [ "$n" = config ] && [ -f "$FEAT/config" ] && [ "$RESET" = 0 ]; then
        if grep -q '^CONFIG_VERSION=2' "$FEAT/config"; then
            say "keeping your existing $FEAT/config (use --reset to overwrite)"; continue
        fi
        # (written, then made once more and compared: a full disk must not leave half of your settings)
        new_config > "$FEAT/config.new"
        new_config | cmp -s - "$FEAT/config.new" && grep -q '^CONFIG_VERSION=2' "$FEAT/config.new" && mv -f "$FEAT/config.new" "$FEAT/config" ||
            { rm -f "${FEAT:?}/config.new"; die "cannot update $FEAT/config (no room in /opt?) - your settings stay as they were"; }
        say "your $FEAT/config is from another version: updated, your values stay (use --reset to overwrite)"; continue
    fi
    copy_in "$f" "$n"
done
chmod 755 "$FEAT" "$FEAT/feature-apply.sh"
rm -f "$FEAT/DISABLED"
say "feature files copied to $FEAT"

sh "$FEAT/feature-apply.sh"; rc=$?
sync
sh "$FEAT/feature-apply.sh" --status

# 06 before its version 13 does not know libiap.so with our byte: it would switch the turns of CarPlay off
o=$FEATS/06-aa-cluster-map/feature-apply.sh
if [ -f "$o" ] && ! grep -q COVER_FRESH "$o"; then
    say "!! 06 on this NAC is an older one: install 06 from this folder too (sh install-all.sh 06),"
    say "!! or the turns of CarPlay on the instrument cluster go away while COVER_FRESH=1."
fi

if [ "$rc" != 0 ]; then
    say "!! NOT INSTALLED COMPLETELY - see the lines with !! above (that part stays stock)."
    say "!! Send this whole output. Undo the rest: sh 10_Misc_Stuff/uninstall.sh"
    exit 1
fi
say "done. It works after a REBOOT."
say "settings: $FEAT/config"
say "check: sh /opt/nac-unchained/features/10-misc-stuff/feature-apply.sh --status"
say "undo: sh 10_Misc_Stuff/uninstall.sh"
[ "$ASK" = 1 ] || exit 0
printf "[NAC UNCHAINED/10] Reboot the NAC now? [y/N] "
read -r a
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$a" in [yY]*) say "rebooting..."; sync; reboot ;; esac
exit 0
