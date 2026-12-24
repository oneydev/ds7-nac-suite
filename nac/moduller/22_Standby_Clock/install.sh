#!/bin/sh
# 22 Standby Clock (DS 7 B.R.M. Clous de Paris Gece Bekleme Ekrani) - install.sh
# Root olarak NAC uzerinde calisir. Diskteki stok HMI_StandByPanel_DS.qml'ye dokunmaz (mount --bind + guard).
R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd); P=$HERE/payload
BASE=$R/opt/nac-unchained; D=$BASE/features/22-standby-clock; ST=$D/state
Q=$R/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml
STOCK=99b1882dced64a373447a47b4fbda4bd
say() { echo "[22-BEKLEME-SAAT] $*"; }
die() { say "HATA: $*"; exit 1; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "root olarak calistirin"
[ -f "$BASE/boot-apply.sh" ] || die "nac-unchained cekirdegi kurulu degil. Hicbir degisiklik yapilmadi."
[ -d "$R/etc/systemd/system/oip-cpi-mandatory.target.wants" ] || die "oip-cpi-mandatory.target.wants bulunamadi."

if [ -z "$R" ] && grep -q HMI_StandByPanel_DS /proc/mounts 2>/dev/null; then
    [ -f "$D/standby-boot.sh" ] && sh "$D/standby-boot.sh" off 2>/dev/null || umount -l "$Q" 2>/dev/null || true
fi

have=$(md5sum "$Q" 2>/dev/null | cut -c1-32)
[ "$have" = "$STOCK" ] || { [ -n "$have" ] && [ "$have" = "$(cat "$ST/ours.md5" 2>/dev/null)" ]; } ||
    die "Stok HMI_StandByPanel_DS.qml 44.07.33.32 ile eslesmiyor ($have). Hicbir degisiklik yapilmadi."

( cd "$P" && while read -r s f; do [ -z "$s" ] && continue; [ "$(md5sum "$f" 2>/dev/null | cut -c1-32)" = "$s" ] || exit 1; done < payload.md5 ) ||
    die "Paket dosya butunlugu (payload.md5) hatali!"

mkdir -p "$ST" || die "$D olusturulamadi"
for f in "$P"/*; do
    n=${f##*/}
    cp "$f" "$D/$n.new" && sync && mv -f "$D/$n.new" "$D/$n" || die "$n kopyalanamadi"
done
chmod 755 "$D" "$D"/*.sh
chmod 644 "$D"/*.qml "$D"/*.png "$D"/*.service "$D/payload.md5"
md5sum "$D/HMI_StandByPanel_DS.qml" | cut -c1-32 > "$ST/ours.md5"
echo 0 > "$ST/pending"
for f in "$D/DISABLED" "$ST/tripped"; do [ -e "$f" ] && rm -f "${f:?}"; done

sh "$D/feature-apply.sh"; rc=$?
sh "$D/feature-apply.sh" --status
[ "$rc" = 0 ] || die "Bazi birimler yerlestirilemedi."
say "OK — DS 7 B.R.M. Bekleme Ekrani kuruldu (yeniden baslatma sonrasi aktif olur)."
