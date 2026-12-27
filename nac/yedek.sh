#!/bin/sh
# ============================================================================
# DS 7 NAC — Salt-okunur sistem yedegi. Arsivi (tar.gz) stdout'a, mesajlari stderr'e yazar.
#   ssh root@NAC 'sh -s' < nac/yedek.sh > yedek.tar.gz
#   ssh root@NAC 'sh -s durum' < nac/yedek.sh      -> yalniz "TEMIZ" ya da "MODLU" yazar
# Cikis: 0 tamam | 3 zorunlu dosya eksik | 9 bu cihaz bir NAC degil | digeri: tar hatasi
# Sifre, anahtar, rehber ve konum verisi ALINMAZ.
# ============================================================================
R=${NACU_ROOT:-}
cd "$R/" || exit 2
[ -f usr/bin/conn_DigitalIPodOut ] || { echo "Bu cihaz bir NAC degil." >&2; exit 9; }

DURUM=TEMIZ
if [ -d opt/nac-unchained/features ] || [ -d Data/mnt-wt/ds7_ekstra_backup ]; then DURUM=MODLU; fi
[ "${1:-}" = durum ] && { echo "$DURUM"; exit 0; }

ZORUNLU="usr/bin/conn_DigitalIPodOut usr/bin/conn_AndroidAutoProjection.out usr/bin/ExportController
usr/bin/ExportProtocol usr/lib/libiap.so usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0
usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0"
eksik=0
for f in $ZORUNLU; do [ -s "$f" ] || { echo "EKSIK: $f" >&2; eksik=1; }; done
[ "$eksik" = 0 ] || exit 3

UI=mnt/mmc_ovip/media/datastore/ui
LOGO=mnt/mmc_ovip/media/datastore/radio/stationLogos
RAPOR=tmp/ds7-yedek-raporu.txt
{
    echo "DURUM: $DURUM"; date
    echo "=== SURUM ==="; cat etc/os-release
    echo "=== DISK ==="; mount; df -h
    echo "=== SHA256 ==="; /usr/bin/sha256sum $ZORUNLU usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 usr/lib/libprodControllerCfg.so.1.0.0
    echo "=== MODULLER ==="; ls opt/nac-unchained/features
    echo "=== DOSYA LISTESI ==="; find bin etc lib sbin usr -maxdepth 4 | sort
} > "$RAPOR" 2>/dev/null

# BusyBox 1.21.1: tar -T ve find'in ayrintili secenekleri olmayabilir; liste arguman olarak verilir (adlarda bosluk olabilir)
NL='
'
set -f; IFS=$NL
set -- "$RAPOR" $(
    { find etc -type f; find etc -type l; } 2>/dev/null | grep -vE 'shadow|passwd|wpa_supplicant|\.key$|_key$|/id_rsa'
    find "$UI" -type f 2>/dev/null | grep -E '\.(qml|js|ini|json)$'
    # modullerin dokundugu ya da surum icin baktigi dosyalar; eklenti klasoru anahtarsiz ve logsuz
    find opt/nac-unchained Data/mnt-wt/ds7_ekstra_backup -type f 2>/dev/null | grep -vE '/keys/|\.key$|\.log$'
    for d in usr/share/ovip usr/lib/ovip/Conn usr/lib/ovip/Audio usr/lib/ovip/Media usr/lib/ovip/Vehicle \
             usr/lib/ovip/AAuto usr/lib/ovip/Android usr/lib/ovip/Radio "$LOGO/TUR"; do [ -d "$d" ] && echo "$d"; done
    for f in usr/bin/conn_DigitalIPodOut usr/bin/conn_AndroidAutoProjection.out usr/bin/ExportController usr/bin/ExportProtocol \
             usr/bin/ipod-player usr/bin/ovip-sys-framerate-reduction.sh usr/lib/libiap.so usr/lib/libprodControllerCfg.so.1.0.0 \
             usr/lib/cinemo/libNmeCarPlay.so usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0 \
             usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0 "$LOGO/PI_Code_List.csv"; do [ -f "$f" ] && echo "$f"; done
)
echo "Yedekleniyor ($DURUM): $# girdi" >&2
[ "$#" -gt 300 ] || { echo "EKSIK: dosya listesi cok kisa ($#)" >&2; rm -f "$RAPOR"; exit 3; }
tar -czf - "$@"; rc=$?
rm -f "$RAPOR"
[ "$rc" = 0 ] && echo "DS7-YEDEK-TAMAM" >&2
exit "$rc"
