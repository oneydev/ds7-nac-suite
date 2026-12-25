#!/bin/sh
# 19 Akici kadran haritasi - install.sh: CarPlay kadran haritasini islemci yerine video cipiyle cozer.
# 06 kurulu olmali. Aractaki parcalar denenen surumle ayni degilse hicbir sey degistirmez (cikis 3).
# Calisirken sorun olursa run.sh 06'nin kendi cozucusune doner; nedeni /tmp/nacu19.off icindedir.
R=${NACU_ROOT:-}
P=$(cd "$(dirname "$0")" && pwd)/payload
D=$R/opt/nac-unchained/features/19-smooth-map
C=$R/etc/systemd/system/nacu06-cpdecoder.service.d
say() { echo "[19-AKICI-HARITA] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { say "HATA: root olarak calistirin"; exit 1; }
odd=$(sh "$P/run.sh" --check) || { say "Atlandi: bu aracta denenmemis surum ($odd). 06 eski yontemle calisir."; exit 3; }
[ -n "$R" ] || mount -o remount,rw / || { say "HATA: / yazilabilir yapilamadi"; exit 1; }
son() { sync; [ -n "$R" ] || mount -o remount,ro / 2>/dev/null; }
die() { rm -f "$C/nacu19.conf"; rm -rf "${D:?}"; son; say "HATA: $*. Geri alindi, 06 eski yontemle calisir."; exit 1; }
mkdir -p "$D" "$C" || die "klasor olusturulamadi"
for f in nacu19-cpdec run.sh NOTICE.txt; do
    cp "$P/$f" "$D/$f.new" && cmp -s "$P/$f" "$D/$f.new" && mv -f "$D/$f.new" "$D/$f" || die "$f kopyalanamadi"
done
chmod 755 "$D" "$D/nacu19-cpdec" "$D/run.sh"; chmod 644 "$D/NOTICE.txt"
# Ayar en son: once dosyalar yerinde olsun
cp "$P/nacu19.conf" "$C/nacu19.conf.new" && mv -f "$C/nacu19.conf.new" "$C/nacu19.conf" || die "ayar yazilamadi"
chmod 644 "$C/nacu19.conf"
[ -n "$R" ] || systemctl daemon-reload 2>/dev/null
son
say "OK - kuruldu (yeniden baslatma sonrasi aktif olur)."
