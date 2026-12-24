#!/bin/sh
# ============================================================================
# DS 7 Crossback (NAC Wave 4 / 44.07.33.32) — 23_Radio_Logos_TR (uninstall.sh)
# Kalici yedekten stok PI_Code_List.csv ve stok TUR/ klasorunu birebir geri yukler.
# ============================================================================
set -eu

R=${NACU_ROOT:-}
MMC="$R/mnt/mmc_ovip"
RADIO="$MMC/media/datastore/radio"
TUR_DIR="$RADIO/stationLogos/TUR"
CSV="$RADIO/stationLogos/PI_Code_List.csv"
BAK="$R/Data/mnt-wt/ds7_ekstra_backup/radio"

MMC_RW=0
say() { echo "[23-RADYO-TR] $*"; }
die() { echo "[23-RADYO-TR] HATA: $*" >&2; exit 1; }

cleanup() {
    rc=$?
    if [ "$MMC_RW" = 1 ] && [ -z "$R" ]; then
        sync 2>/dev/null || true
        mount -o remount,ro "$MMC" 2>/dev/null || true
    fi
    exit "$rc"
}
trap cleanup EXIT HUP INT TERM

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "root olarak calistirin"
[ -f "$BAK/PI_Code_List.csv" ] && [ -d "$BAK/TUR" ] || { say "Yedek yok (muhtemelen zaten stok durumda)."; exit 0; }

if [ -z "$R" ]; then
    mount -o remount,rw "$MMC" || die "$MMC rw yapilamadi"
    MMC_RW=1
fi

rm -f "$TUR_DIR"/*.png "$TUR_DIR"/*.tga 2>/dev/null || true
cp -p "$BAK/TUR"/* "$TUR_DIR/"
cp -p "$BAK/PI_Code_List.csv" "$CSV.ds7orig"
chmod 644 "$CSV.ds7orig"
sync
mv -f "$CSV.ds7orig" "$CSV"

if [ -z "$R" ] && [ "$MMC_RW" = 1 ]; then
    sync
    mount -o remount,ro "$MMC" || true
    MMC_RW=0
fi

say "OK — Radyo logolari ve PI_Code_List.csv fabrika haline geri yuklendi."
