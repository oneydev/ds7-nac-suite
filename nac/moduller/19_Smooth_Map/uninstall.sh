#!/bin/sh
# 19 Akici kadran haritasi - uninstall.sh: harita yeniden 06'nin kendi cozucusuyle calisir.
R=${NACU_ROOT:-}
D=$R/opt/nac-unchained/features/19-smooth-map
C=$R/etc/systemd/system/nacu06-cpdecoder.service.d
say() { echo "[19-AKICI-HARITA] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { say "HATA: root olarak calistirin"; exit 1; }
[ -d "$D" ] || [ -e "$C/nacu19.conf" ] || { say "Zaten kurulu degil."; exit 0; }
[ -n "$R" ] || mount -o remount,rw / || { say "HATA: / yazilabilir yapilamadi"; exit 1; }
rm -f "$C/nacu19.conf"; rmdir "$C" 2>/dev/null
rm -rf "${D:?}"
sync
if [ -z "$R" ]; then
    systemctl daemon-reload 2>/dev/null
    mount -o remount,ro / 2>/dev/null
fi
[ ! -d "$D" ] && [ ! -e "$C/nacu19.conf" ] || { say "HATA: tam kaldirilamadi"; exit 1; }
say "OK - kaldirildi (yeniden baslatma sonrasi eski yontem calisir)."
