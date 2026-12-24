#!/bin/sh
# 22 Standby Clock (DS 7 B.R.M. Gece Bekleme Ekrani) - uninstall.sh
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/22-standby-clock
say() { echo "[22-BEKLEME-SAAT] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { say "HATA: root olarak calistirin"; exit 1; }
[ -d "$D" ] || { say "Zaten kurulu degil."; exit 0; }
touch "$D/DISABLED" 2>/dev/null || true
[ -f "$D/feature-apply.sh" ] && sh "$D/feature-apply.sh" || true
rm -rf "${D:?}"
sync
say "OK — DS 7 Bekleme Ekrani tamamen kaldirildi (stok bekleme ekranina donuldu)."
