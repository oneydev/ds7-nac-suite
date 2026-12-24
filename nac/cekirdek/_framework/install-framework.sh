#!/bin/sh
# ============================================================================
# NAC UNCHAINED - install / refresh the shared framework (version 2.1, 22.12:
# every file whole or not at all, also on a full disk; version 2, 21.11:
# + preload-sync.sh, the shared LD_PRELOAD list)
# Called by every feature's install.sh (run as root on the NAC):
#   /opt/nac-unchained/boot-apply.sh + nac-unchained.service (basic.target)
#   /opt/nac-unchained/preload-sync.sh
# The framework knows nothing about individual features: it only runs every
# /opt/nac-unchained/features/*/feature-apply.sh at boot, and writes the
# shared LD_PRELOAD drop-ins from the parts the features keep in their own
# folders. Installing it again (from any feature) is harmless. It is removed
# by uninstall-framework.sh only when the last feature is gone.
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BASE=$R/opt/nac-unchained
SYSD=$R/etc/systemd/system
LINK=$SYSD/basic.target.wants/nac-unchained.service

die() { echo "[NAC UNCHAINED] ERROR: $*" >&2; exit 1; }
put() {   # put <file of _framework> <target> <mode>: without Windows line endings, whole or not at all (every feature
          # and every start of the NAC depends on these): a new file next to it, compared, then swapped in
    cp "$ROOT/_framework/$1" "$2.new" && sed -i 's/\r$//' "$2.new" && sed 's/\r$//' "$ROOT/_framework/$1" | cmp -s - "$2.new" &&
        chmod "$3" "$2.new" && mv -f "$2.new" "$2" || { rm -f "$2.new"; die "cannot write $2 (no room?)"; }
}

mount -o remount,rw / || die "cannot remount / read-write"
mkdir -p "$BASE/features" "$BASE/backup" "$SYSD/basic.target.wants" || die "cannot make the folders of the framework (no room?)"
put boot-apply.sh "$BASE/boot-apply.sh" 755
put preload-sync.sh "$BASE/preload-sync.sh" 755
put nac-unchained.service "$SYSD/nac-unchained.service" 644
[ "$(readlink "$LINK" 2>/dev/null)" = ../nac-unchained.service ] || ln -sf ../nac-unchained.service "$LINK" ||
    die "cannot make the link $LINK - nothing of NAC UNCHAINED would run at a start of the NAC"
echo "[NAC UNCHAINED] framework installed ($BASE, nac-unchained.service, preload-sync.sh)"
exit 0
