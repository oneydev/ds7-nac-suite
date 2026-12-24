#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 01 AA AutoStart - installer
# Run as root ON THE NAC, from the copied NAC_UNCHAINED folder:
#     sh 01_AA_AutoStart/install.sh
# Safe to run again (update / repair). Keeps your edited config.
# Independent of every other NAC UNCHAINED feature. No reboot needed
# (the option --no-reboot is accepted for install-all.sh and ignored).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
BASE=$R/opt/nac-unchained
FEAT=$BASE/features/01-aa-autostart
BKP=$BASE/backup/01-aa-autostart

say() { echo "[NAC UNCHAINED/01] $*"; }
die() { echo "[NAC UNCHAINED/01] ERROR: $*" >&2; exit 1; }
copy_in() {     # copy_in FILE NAME: FILE of the package -> NAME of the feature folder, without Windows line endings (they
                # break shell scripts, units and rules): whole or not at all - a cut one would run at the next boot
    ci_to=${FEAT:?}/$2
    cp "$1" "$ci_to.new" && sed -i 's/\r$//' "$ci_to.new" && sed 's/\r$//' "$1" | cmp -s - "$ci_to.new" &&
        mv -f "$ci_to.new" "$ci_to" || { rm -f "$ci_to.new"; die "cannot copy $2 (no room in /opt?)"; }
}
same_dir() {    # same_dir DIR COPY: every file of DIR is in COPY, byte for byte
    [ -z "$(cd "$1" || { echo "$1"; exit; }
            find . -type f | while read -r sd_f; do cmp -s "$sd_f" "$2/$sd_f" || echo "$sd_f"; done)" ]
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "run as root"
[ -f "$HERE/payload/aa-connect.sh" ] || die "payload/ not found next to install.sh"
[ -f "$ROOT/_framework/install-framework.sh" ] || die "_framework/ not found - copy the whole NAC_UNCHAINED folder"

# which firmware this NAC runs: shown, and the yes asked (run by install-all.sh: only checked against
# the version that got the yes there) - _framework/fw-detect.sh. Nothing is written before this.
[ -f "$ROOT/_framework/fw-detect.sh" ] || die "_framework/fw-detect.sh not found - copy the whole current NAC_UNCHAINED folder"
. "$ROOT/_framework/fw-detect.sh"
fw_confirm 01 "$ROOT" 01 || exit 1

# ---- 1. framework (shared by every NAC UNCHAINED feature; also remounts / rw) --
sh "$ROOT/_framework/install-framework.sh" || die "framework install failed"

# ---- 2. feature files -----------------------------------------------------------
mkdir -p "$FEAT" || die "cannot make $FEAT"
for f in "$HERE"/payload/*; do
    n=$(basename "$f")
    if [ "$n" = "config" ] && [ -f "$FEAT/config" ]; then
        say "keeping your existing $FEAT/config"
        continue
    fi
    copy_in "$f" "$n"
done
chmod 755 "$FEAT/aa-connect.sh" "$FEAT/feature-apply.sh"
rm -f "$FEAT/DISABLED"
say "feature files copied to $FEAT"

# ---- 3. the previous fix does the same job - retire it so both don't fire --------
# its rule goes only when the copies of it and of its folder are whole and on the disk (sync: a power loss
# right after must not leave an empty copy and no rule): it is not ours to lose
OLD_RULE=$R/etc/udev/rules.d/90-aa-autoconnect.rules
OLD_DIR=$R/opt/aa-autoconnect
V=$BKP/vendor-aa-autoconnect
rc=0
if [ -f "$OLD_RULE" ]; then
    say "previous fix found (90-aa-autoconnect.rules): backing it up and removing it"
    if mkdir -p "$V" && cp "$OLD_RULE" "$V/new" && cmp -s "$OLD_RULE" "$V/new" &&
       { [ ! -d "$OLD_DIR" ] || same_dir "$OLD_DIR" "$V/aa-autoconnect" || { cp -r "$OLD_DIR" "$V/" && same_dir "$OLD_DIR" "$V/aa-autoconnect"; }; } &&
       sync && mv -f "$V/new" "$V/90-aa-autoconnect.rules" && sync; then
        rm -f "$OLD_RULE"
        [ ! -e "$OLD_RULE" ] || { rc=1; say "!! cannot remove $OLD_RULE - the previous fix and this one both start Android Auto now"; }
    else
        rm -f "$V/new"; rc=1
        say "!! cannot save a copy of it in $V (no room in /opt?) - it stays: the previous fix and this one both start Android Auto now"
    fi
fi

# ---- 4. put the hooks into /etc and reload --------------------------------------
sh "$FEAT/feature-apply.sh" || rc=1
systemctl daemon-reload
udevadm control --reload
sync

if [ "$rc" != 0 ]; then
    say "!! NOT INSTALLED COMPLETELY - see the lines with !! above."
    say "!! Send this whole output. Install again when there is room, or undo: sh 01_AA_AutoStart/uninstall.sh"
    exit 1
fi
say "done."
say "test : unplug and re-plug the phone, Android Auto should start by itself"
say "check: sh $FEAT/aa-connect.sh --scan"
say "log  : cat /tmp/nacu-aa-connect.log"
