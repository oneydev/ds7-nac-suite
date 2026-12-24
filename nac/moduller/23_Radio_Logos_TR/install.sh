#!/bin/sh
# ============================================================================
# DS 7 Crossback (NAC Wave 4 / 44.07.33.32) — 23_Radio_Logos_TR (install.sh)
# - Stoktaki 23 orijinal TUR marka logosunu %100 KORUR (asla ezmez).
# - Yalnizca eksik dogrulanmis ulusal TR istasyonlarini (PNG + 196.652 B TGA) ekler.
# - PI_Code_List.csv'ye dogru artan satir no + CRLF + BOM'suz satir ekler.
# - Kalici yedek: /Data/mnt-wt/ds7_ekstra_backup/radio/
# ============================================================================
set -eu

R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
PAY="$HERE/payload"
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
[ -f "$CSV" ] || die "PI_Code_List.csv bulunamadi: $CSV"
[ -d "$TUR_DIR" ] || die "TUR logo klasoru bulunamadi: $TUR_DIR"
[ -f "$PAY/extra_tr_rows.txt" ] || die "extra_tr_rows.txt eksik"

# 1. Kalici stok yedegi (yalnizca daha once alinmamissa)
mkdir -p "$BAK"
if [ ! -f "$BAK/PI_Code_List.csv" ]; then
    cp -p "$CSV" "$BAK/PI_Code_List.csv.tmp" && sync && mv -f "$BAK/PI_Code_List.csv.tmp" "$BAK/PI_Code_List.csv"
    say "Stok PI_Code_List.csv yedeklendi."
fi
if [ ! -d "$BAK/TUR" ]; then
    mkdir -p "$BAK/TUR"
    cp -p "$TUR_DIR"/* "$BAK/TUR/" 2>/dev/null || true
    sync
    say "Stok TUR klasoru yedeklendi."
fi

if [ -z "$R" ]; then
    mount -o remount,rw "$MMC" || die "$MMC rw yapilamadi"
    MMC_RW=1
fi

# 2. Yalnizca eksik PNG ve TGA dosyalarini ekle (stok orijinalleri ASLA ezme)
added_files=0
for f in "$PAY/TUR"/*.png "$PAY/TUR"/*.tga; do
    [ -f "$f" ] || continue
    bn=${f##*/}
    if [ ! -f "$TUR_DIR/$bn" ]; then
        cp "$f" "$TUR_DIR/$bn.tmp"
        chmod 644 "$TUR_DIR/$bn.tmp"
        mv -f "$TUR_DIR/$bn.tmp" "$TUR_DIR/$bn"
        added_files=$((added_files + 1))
    fi
done

# 3. PI_Code_List.csv'ye eksik TR satirlarini dogru satir no + CRLF ile ekle
WORK="/tmp/PI_Code_List.ds7.$$"
cp "$CSV" "$WORK"
last_id=$(awk -F, '/^[0-9]+,/ { id=$1 } END { print id+0 }' "$WORK")
added_rows=0

while IFS=, read -r cc pi key; do
    [ -n "$pi" ] || continue
    if ! grep -qi ",$cc,$pi," "$WORK"; then
        last_id=$((last_id + 1))
        printf '%s,%s,%s,%s,\r\n' "$last_id" "$cc" "$pi" "$key" >> "$WORK"
        added_rows=$((added_rows + 1))
    fi
done < "$PAY/extra_tr_rows.txt"

if [ "$added_rows" -gt 0 ]; then
    cp "$WORK" "$CSV.ds7new"
    chmod 644 "$CSV.ds7new"
    sync
    mv -f "$CSV.ds7new" "$CSV"
fi
rm -f "$WORK"

if [ -z "$R" ] && [ "$MMC_RW" = 1 ]; then
    sync
    mount -o remount,ro "$MMC" || true
    MMC_RW=0
fi

say "OK — $added_files yeni logo dosyasi ve $added_rows CSV satiri eklendi (23 stok orijinal logo korundu)."
