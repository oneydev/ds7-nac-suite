#!/bin/sh
# ============================================================================
# DS 7 Crossback (NAC Wave 4 / 44.07.33.32_NAC-r0) — Birlesik Kaldirma Motoru v2.0
# Secili modulleri veya tum paketi %100 fabrika haline dondurur.
# Kullanim:
#   sh kaldir.sh [--only=03,05,06,smooth,07,10,phonebtn,pinch,volume,standby,aa] [--no-reboot]
# ============================================================================
set -u

export DBUS_SYSTEM_BUS_ADDRESS="${DBUS_SYSTEM_BUS_ADDRESS:-unix:path=/run/dbus/system_bus_socket}"

R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
NU="$HERE/cekirdek"
MODS="$HERE/moduller"
OPT="$R/opt/nac-unchained"
SYSD="$R/etc/systemd/system"

ASK_REBOOT=1
ONLY_LIST=""

MOD_AA=1; MOD_03=1; MOD_05=1; MOD_06=1; MOD_19=1; MOD_07=1; MOD_10=1
MOD_PHONEBTN=1; MOD_PINCH=1; MOD_VOLUME=1; MOD_STANDBY=1

for a in "$@"; do
    case "$a" in
        --no-reboot) ASK_REBOOT=0 ;;
        --only=*) ONLY_LIST="${a#--only=}" ;;
    esac
done

if [ -n "$ONLY_LIST" ]; then
    MOD_AA=0; MOD_03=0; MOD_05=0; MOD_06=0; MOD_19=0; MOD_07=0; MOD_10=0
    MOD_PHONEBTN=0; MOD_PINCH=0; MOD_VOLUME=0; MOD_STANDBY=0
    for m in $(echo "$ONLY_LIST" | tr ',' ' '); do
        case "$m" in
            01|aa) MOD_AA=1 ;;
            03|fullscreen) MOD_03=1 ;;
            05|speed) MOD_05=1 ;;
            06|cluster) MOD_06=1; MOD_19=1 ;;
            19|smooth) MOD_19=1 ;;
            07|debloat) MOD_07=1 ;;
            10|media) MOD_10=1 ;;
            phonebtn|phone|02) MOD_PHONEBTN=1 ;;
            pinch|zoom|04) MOD_PINCH=1 ;;
            volume|ses|21) MOD_VOLUME=1 ;;
            standby|saat|22) MOD_STANDBY=1 ;;
            *) echo "[DS7-KALDIR] HATA: Bilinmeyen modul: $m" >&2; exit 1 ;;
        esac
    done
fi

say() { echo "[DS7-KALDIR] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "root olarak calistirin" >&2; exit 1; }

# 1. Once DS 7 ekstra modulleri kaldir (Pinch-to-Zoom once stoga donmeli ki fw_detect sorunsuz calissin)
[ "$MOD_PINCH" = 1 ]    && { say "-> Pinch-to-Zoom kaldiriliyor..."; sh "$MODS/04_pinch_zoom_ds7.sh" revert || true; }
[ "$MOD_PHONEBTN" = 1 ] && { say "-> Telefon Tusu yamasi kaldiriliyor..."; sh "$MODS/02_phone_btn_carplay.sh" revert || true; }
[ "$MOD_VOLUME" = 1 ]   && { say "-> DS 7 Ses Cubugu kaldiriliyor..."; sh "$MODS/21_Volume_Popup/uninstall.sh" || true; }
# Bekleme saati (22) v2.0.4'te paketten cikti; eski surumden kaldiysa aractaki kendi dosyalariyla kaldirilir
SB="$OPT/features/22-standby-clock"
if [ "$MOD_STANDBY" = 1 ] && [ -d "$SB" ]; then
    say "-> Eski bekleme saati kaldiriliyor..."
    touch "$SB/DISABLED"
    if sh "$SB/feature-apply.sh"; then rm -rf "${SB:?}"; else say "Bekleme saati tam kaldirilamadi, kapali birakildi."; fi
fi

# 19, 06'nin servisine baglidir: once o kalkar
[ "$MOD_19" = 1 ]       && { say "-> Akici kadran haritasi kaldiriliyor..."; sh "$MODS/19_Smooth_Map/uninstall.sh" || true; }

# 2. DS 7 06 ozel servis ve 344x344 yamasi
if [ "$MOD_06" = 1 ]; then
    say "-> DS 7 kadran servisleri ve 344x344 yamasi kaldiriliyor..."
    mount -o remount,rw / 2>/dev/null || true
    [ -z "$R" ] && systemctl stop nacu-ds7-tune.service 2>/dev/null || true
    rm -f "$SYSD/basic.target.wants/nacu-ds7-tune.service" "$SYSD/nacu-ds7-tune.service"
    rm -rf "$OPT/ds7-tune"
    if [ -f "$OPT/features/06-aa-cluster-map/nacu06-clustermap.orig" ]; then
        cp "$OPT/features/06-aa-cluster-map/nacu06-clustermap.orig" "$OPT/features/06-aa-cluster-map/nacu06-clustermap"
        chmod 755 "$OPT/features/06-aa-cluster-map/nacu06-clustermap"
    fi
fi

# 3. Cekirdek moduller
[ "$MOD_10" = 1 ] && [ -f "$NU/10_Misc_Stuff/uninstall.sh" ]         && sh "$NU/10_Misc_Stuff/uninstall.sh" --no-reboot < /dev/null || true
[ "$MOD_07" = 1 ] && [ -f "$NU/07_Debloating/uninstall.sh" ]         && sh "$NU/07_Debloating/uninstall.sh" --no-reboot < /dev/null || true
[ "$MOD_06" = 1 ] && [ -f "$NU/06_AA_Proxy_Cluster_Map/uninstall.sh" ] && sh "$NU/06_AA_Proxy_Cluster_Map/uninstall.sh" --no-reboot < /dev/null || true
[ "$MOD_05" = 1 ] && [ -f "$NU/05_Speed_And_Touch/uninstall.sh" ]    && sh "$NU/05_Speed_And_Touch/uninstall.sh" --no-reboot < /dev/null || true
[ "$MOD_03" = 1 ] && [ -f "$NU/03_True_Fullscreen/uninstall.sh" ]    && sh "$NU/03_True_Fullscreen/uninstall.sh" --no-reboot < /dev/null || true
[ "$MOD_AA" = 1 ] && [ -f "$NU/01_AA_AutoStart/uninstall.sh" ]       && sh "$NU/01_AA_AutoStart/uninstall.sh" --no-reboot < /dev/null || true

# Hem 06 hem 10 kurulu degilse libnacu06cpturns.so temizlensin
if [ ! -x "$OPT/features/06-aa-cluster-map/feature-apply.sh" ] && [ ! -x "$OPT/features/10-misc-stuff/feature-apply.sh" ]; then
    mount -o remount,rw / 2>/dev/null || true
    rm -f "$SYSD/mms-device-monitor.service.d/nacu06-cpturns.conf"
    rm -f /run/systemd/system/mms-device-monitor.service.d/nacu06-cpturns.conf 2>/dev/null || true
    rm -f "$OPT/features/06-aa-cluster-map/libnacu06cpturns.so"
fi

[ -z "$R" ] && systemctl daemon-reload 2>/dev/null || true
sync
[ -z "$R" ] && mount -o remount,ro / 2>/dev/null || true

say "Secilen kaldirma islemi tamamlandi. Degisiklikler yeniden baslatma sonrasi tam aktif olur."

[ "$ASK_REBOOT" = 1 ] || exit 0
printf "[DS7-KALDIR] NAC simdi yeniden baslatilsin mi? [y/N] "
read -r rb
case "$rb" in
    [yY]*)
        say "Yeniden baslatiliyor..."
        sync
        /sbin/reboot
        ;;
esac
exit 0
