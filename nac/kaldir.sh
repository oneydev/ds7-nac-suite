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
ONLY=0

MOD_AA=1; MOD_03=1; MOD_05=1; MOD_06=1; MOD_19=1; MOD_07=1; MOD_10=1
MOD_PHONEBTN=1; MOD_PINCH=1; MOD_VOLUME=1; MOD_STANDBY=1

for a in "$@"; do
    case "$a" in
        --no-reboot) ASK_REBOOT=0 ;;
        --only=*) ONLY=1; ONLY_LIST="${a#--only=}" ;;
        *) echo "[DS7-KALDIR] HATA: Bilinmeyen secenek: $a" >&2; exit 1 ;;
    esac
done

if [ "$ONLY" = 1 ]; then
    # Bos liste "hepsi" demek degildir
    case "$ONLY_LIST" in *[a-z0-9]*) ;; *) echo "[DS7-KALDIR] HATA: --only= bos. Hicbir sey kaldirilmadi." >&2; exit 1 ;; esac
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
    # Iki parmakla yakinlastirma 03'un genisligine ve 05'in harita suruklemesine dayanir: once o kalkar
    if [ "$MOD_03" = 1 ] || [ "$MOD_05" = 1 ]; then MOD_PINCH=1; fi
fi

say() { echo "[DS7-KALDIR] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "root olarak calistirin" >&2; exit 1; }

KALAN=""
# kos AD KOMUT...: hata olsa da digerlerine devam eder, kalani sonda bildirir
kos() { k_ad=$1; shift; "$@" < /dev/null || { say "HATA: $k_ad tam kaldirilamadi."; KALAN="$KALAN $k_ad"; }; }

# 1. Once DS 7 ekstra modulleri kaldir (Pinch-to-Zoom once stoga donmeli ki fw_detect sorunsuz calissin)
[ "$MOD_PINCH" = 1 ]    && { say "-> Pinch-to-Zoom kaldiriliyor..."; kos pinch sh "$MODS/04_pinch_zoom_ds7.sh" revert; }
[ "$MOD_PHONEBTN" = 1 ] && { say "-> Telefon Tusu yamasi kaldiriliyor..."; kos phonebtn sh "$MODS/02_phone_btn_carplay.sh" revert; }
[ "$MOD_VOLUME" = 1 ]   && { say "-> DS 7 Ses Cubugu kaldiriliyor..."; kos volume sh "$MODS/21_Volume_Popup/uninstall.sh"; }
# Bekleme saati (22) v2.0.4'te paketten cikti; eski surumden kaldiysa aractaki kendi dosyalariyla kaldirilir
SB="$OPT/features/22-standby-clock"
if [ "$MOD_STANDBY" = 1 ] && [ -d "$SB" ]; then
    say "-> Eski bekleme saati kaldiriliyor..."
    touch "$SB/DISABLED"
    if sh "$SB/feature-apply.sh"; then rm -rf "${SB:?}"; else say "Bekleme saati tam kaldirilamadi, kapali birakildi."; KALAN="$KALAN standby"; fi
fi

# 19, 06'nin servisine baglidir: once o kalkar
[ "$MOD_19" = 1 ]       && { say "-> Akici kadran haritasi kaldiriliyor..."; kos smooth sh "$MODS/19_Smooth_Map/uninstall.sh"; }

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
[ "$MOD_10" = 1 ] && kos 10 sh "$NU/10_Misc_Stuff/uninstall.sh" --no-reboot
[ "$MOD_07" = 1 ] && kos 07 sh "$NU/07_Debloating/uninstall.sh" --no-reboot
[ "$MOD_06" = 1 ] && kos 06 sh "$NU/06_AA_Proxy_Cluster_Map/uninstall.sh" --no-reboot
[ "$MOD_05" = 1 ] && kos 05 sh "$NU/05_Speed_And_Touch/uninstall.sh" --no-reboot
[ "$MOD_03" = 1 ] && kos 03 sh "$NU/03_True_Fullscreen/uninstall.sh" --no-reboot
[ "$MOD_AA" = 1 ] && kos 01 sh "$NU/01_AA_AutoStart/uninstall.sh" --no-reboot

# libnacu06cpturns.so 06 ile 10'un ortak dosyasidir, 06'nin klasorunde durur
F06="$OPT/features/06-aa-cluster-map"
if [ ! -x "$F06/feature-apply.sh" ]; then
    mount -o remount,rw / 2>/dev/null || true
    if [ -x "$OPT/features/10-misc-stuff/feature-apply.sh" ]; then
        # 10 kaliyor: 06 klasoruyle silinen kutuphaneyi geri koy
        if [ ! -f "$F06/libnacu06cpturns.so" ]; then
            mkdir -p "$F06" && cp "$HERE/ds7-ozel/libnacu06cpturns.so" "$F06/libnacu06cpturns.so.new" &&
                chmod 755 "$F06/libnacu06cpturns.so.new" && mv -f "$F06/libnacu06cpturns.so.new" "$F06/libnacu06cpturns.so" ||
                { rm -f "$F06/libnacu06cpturns.so.new" "$SYSD/mms-device-monitor.service.d/nacu06-cpturns.conf"; say "HATA: 10'un medya koprusu geri konamadi."; KALAN="$KALAN 10-koprusu"; }
        fi
    else
        rm -f "$SYSD/mms-device-monitor.service.d/nacu06-cpturns.conf" "$R/run/systemd/system/mms-device-monitor.service.d/nacu06-cpturns.conf"
        rmdir "$SYSD/mms-device-monitor.service.d" 2>/dev/null
        rm -f "$F06/libnacu06cpturns.so"
        rmdir "$F06" 2>/dev/null
    fi
fi
# Son modul de gittiyse ortak cekirdek kalksin (modul kaldiysa kendisi durur)
[ ! -f "$OPT/boot-apply.sh" ] || kos cekirdek sh "$NU/_framework/uninstall-framework.sh"

[ -z "$R" ] && systemctl daemon-reload 2>/dev/null || true
sync
[ -z "$R" ] && mount -o remount,ro / 2>/dev/null || true

if [ -n "$KALAN" ]; then
    say "HATA: Kaldirma TAMAMLANAMADI. Kalanlar:$KALAN. Yeniden baslatip tekrar deneyin; surerse yazinin tamamini gonderin."
    exit 1
fi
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
