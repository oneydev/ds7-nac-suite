#!/bin/sh
# 21 Volume Popup (DS 7 v2) - uninstall.sh
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/21-volume-popup
say() { echo "[21-SES-CUBUGU] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { say "HATA: root olarak calistirin"; exit 1; }
[ -d "$D" ] || { say "Zaten kurulu degil."; exit 0; }
touch "$D/DISABLED" 2>/dev/null || true
[ -f "$D/feature-apply.sh" ] && sh "$D/feature-apply.sh" || true
rm -rf "${D:?}"
sync
say "OK — Ses cubugu tamamen kaldirildi (stok ses cubuguna donuldu)."
