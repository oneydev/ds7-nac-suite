#!/bin/sh
# ============================================================================
# DS 7 Crossback (NAC Wave 4 / 44.07.33.32_NAC-r0) — Birlesik Kurulum Motoru v2.1
#
# Arac (NAC) uzerinde root olarak calistirin:
#   sh kur.sh [--phone=iphone|android|both] [--no-volume]
#             [--no-smooth] [--only=03,05,06,smooth,07,10,phonebtn,pinch,volume,aa] [--no-reboot]
#
# Not: Kamera modlari ve Siri/Nav ses modulu bu pakette KASITLI OLARAK YOKTUR.
# ============================================================================
set -u

export DBUS_SYSTEM_BUS_ADDRESS="${DBUS_SYSTEM_BUS_ADDRESS:-unix:path=/run/dbus/system_bus_socket}"

R=${NACU_ROOT:-}
HERE=$(cd "$(dirname "$0")" && pwd)
NU="$HERE/cekirdek"
DS7="$HERE/ds7-ozel"
MODS="$HERE/moduller"
OPT="$R/opt/nac-unchained"
FEAT="$OPT/features"
SYSD="$R/etc/systemd/system"

PHONE_MODE="iphone"
ASK_REBOOT=1
ONLY_LIST=""
ONLY=0
SMOOTH=1

# Varsayilan v2.1 DS 7 "Soft" profil
MOD_03=1        # 12" 1760x720 Tam Ekran
MOD_05=1        # 49 Hz + Hizli Dokunmatik + Harita Surukleme
MOD_06=1        # Elmas Kadran Haritasi (344x344) + Donus Karti
MOD_19=1        # Kadran haritasini video cipiyle cozme (06 ile birlikte gelir)
MOD_07=1        # Sistem Rahatlatma (Debloat, DLT_LEVELS=0)
MOD_10=1        # Kadran Medya & Album Kapagi
MOD_PHONEBTN=1  # Fiziksel Telefon Tusu -> CarPlay Ana Ekran
MOD_PINCH=1     # CarPlay Pinch-to-Zoom (DS 7 1760x720 portu)
MOD_VOLUME=1    # DS 7 v2 Ultra Ince Fume Cam & Elmas Ses Cubugu
MOD_AA=0        # Android Auto Otomatik Baslatma (telefon=android/both ise acilir)

for a in "$@"; do
    case "$a" in
        --phone=*) PHONE_MODE="${a#--phone=}" ;;
        --with-volume) MOD_VOLUME=1 ;;
        --no-volume) MOD_VOLUME=0 ;;
        --no-smooth) SMOOTH=0 ;;
        --no-reboot) ASK_REBOOT=0 ;;
        --only=*) ONLY=1; ONLY_LIST="${a#--only=}" ;;
        *) echo "[DS7-KUR] HATA: Bilinmeyen secenek: $a" >&2; exit 1 ;;
    esac
done

case "$PHONE_MODE" in
    android|both) MOD_AA=1 ;;
    iphone) ;;
    *) echo "[DS7-KUR] HATA: Gecersiz --phone degeri: $PHONE_MODE (iphone|android|both)" >&2; exit 1 ;;
esac

if [ "$ONLY" = 1 ]; then
    MOD_03=0; MOD_05=0; MOD_06=0; MOD_19=0; MOD_07=0; MOD_10=0
    MOD_PHONEBTN=0; MOD_PINCH=0; MOD_VOLUME=0; MOD_AA=0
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
            *) echo "[DS7-KUR] HATA: Bilinmeyen modul: $m" >&2; exit 1 ;;
        esac
    done
fi

[ "$SMOOTH" = 1 ] || MOD_19=0

say() { echo "[DS7-KUR] $*"; }
die() { echo "[DS7-KUR] HATA: $*" >&2; exit 1; }
# koy KAYNAK HEDEF IZIN: ya tam yazilir ya hic (disk doluysa eski dosya kalir)
koy() {
    cp "$1" "$2.new" && cmp -s "$1" "$2.new" && chmod "$3" "$2.new" && mv -f "$2.new" "$2" ||
        { rm -f "$2.new"; die "$2 yazilamadi (yer kalmamis olabilir)"; }
}

[ -n "$R" ] || [ "$(id -u)" = 0 ] || die "root olarak calistirin"
[ -f "$NU/_framework/fw-detect.sh" ] || die "cekirdek/_framework/fw-detect.sh bulunamadi"
[ -f "$DS7/libnacu06cpturns.so" ] || die "ds7-ozel/libnacu06cpturns.so bulunamadi"

# Akilli koruma: conn_DigitalIPodOut daha once DS7 Pinch yamasiyla yamaliysa fw_detect oncesi gecici stoga al
PINCH_WAS_ACTIVE=0
# Her cikista: gecici kaldirilan Pinch geri konur, / salt-okunur birakilir
bitis() {
    rc=$?
    trap - EXIT
    if [ "$PINCH_WAS_ACTIVE" = 1 ]; then
        say "Onceden kurulu Pinch-to-Zoom geri konuyor..."
        sh "$MODS/04_pinch_zoom_ds7.sh" apply || { say "HATA: Pinch-to-Zoom geri konamadi; CarPlay fabrika dokunmasiyla calisir."; rc=1; }
    fi
    if [ -z "$R" ]; then sync; mount -o remount,ro / 2>/dev/null; fi
    exit "$rc"
}
trap bitis EXIT
trap 'exit 1' HUP INT TERM
if [ -f "$R/usr/bin/conn_DigitalIPodOut" ] && [ -x /usr/bin/sha256sum ]; then
    cur_dipo=$(/usr/bin/sha256sum "$R/usr/bin/conn_DigitalIPodOut" 2>/dev/null | awk '{print $1}')
    if [ "$cur_dipo" = "54499bec7e5f0a2aea81bb330811faeff3a2adf30a777a87899bd39c775eb9d5" ]; then
        say "Mevcut Pinch-to-Zoom yamasi cekirdek fw_detect uyumu icin gecici stoga aliniyor..."
        if sh "$MODS/04_pinch_zoom_ds7.sh" revert; then
            PINCH_WAS_ACTIVE=1
        else
            die "Mevcut Pinch-to-Zoom gecici kaldirilamadi. Kurulum baslatilmadi."
        fi
    fi
fi

. "$NU/_framework/fw-detect.sh"
fw_detect
fw_show
case "$FW_VERSION" in
    44.07.33.32)
        say "Surum dogrulandi: 44.07.33.32_NAC-r0 (Temel + Ek tum ozellikler kurulabilir)."
        ;;
    44.06.44.22|44.07.05.22|44.02.16.52)
        say "Surum dogrulandi: ${FW_VERSION} — Temel Ozellikler (Tam Ekran, 49 Hz, Kadran Haritasi, Medya, Debloat) kurulacak."
        say "Bilgi: Ek ozellikler (Telefon tusu, Pinch-to-Zoom, Yeni Ses Cubugu) yalnizca 44.07.33.32_NAC-r0 icin oldugundan otomatik atlandi."
        MOD_PHONEBTN=0; MOD_PINCH=0; MOD_VOLUME=0
        ;;
    *)
        die "Desteklenmeyen firmware surumu (${FW_NAME:-unknown}). 42.x surumleri desteklenmez; once 44.07.33.32_NAC-r0 surumune gecin. Hicbir dosya degistirilmedi!"
        ;;
esac

case "$MOD_03$MOD_05$MOD_06$MOD_19$MOD_07$MOD_10$MOD_AA$MOD_PHONEBTN$MOD_PINCH$MOD_VOLUME" in
    *1*) ;;
    *) die "Secilen modullerin hicbiri bu surumde (${FW_VERSION}) kurulamaz. Hicbir dosya degistirilmedi!" ;;
esac

NACU_FW_OK="$FW_VERSION"
export NACU_FW_OK

# 1. Cekirdek moduller
if [ "$MOD_AA" = 1 ]; then
    say "-> Android Auto Otomatik Baslatma (01_AA_AutoStart) kuruluyor..."
    sh "$NU/01_AA_AutoStart/install.sh" --no-reboot < /dev/null || die "01 kurulumu basarisiz"
fi
if [ "$MOD_03" = 1 ]; then
    say "-> DS 7 12\" 1760x720 Tam Ekran (03_True_Fullscreen) kuruluyor..."
    sh "$NU/03_True_Fullscreen/install.sh" --no-reboot < /dev/null || die "03 kurulumu basarisiz"
fi
if [ "$MOD_05" = 1 ]; then
    say "-> 49 Hz Akici Arayuz + Hizli Dokunmatik + Harita Surukleme (05_Speed_And_Touch) kuruluyor..."
    sh "$NU/05_Speed_And_Touch/install.sh" --no-reboot < /dev/null || die "05 kurulumu basarisiz"
fi
if [ "$MOD_06" = 1 ]; then
    say "-> Elmas Kadran Haritasi (06_AA_Proxy_Cluster_Map) kuruluyor..."
    NACU_FEATURE_ANSWER=1 sh "$NU/06_AA_Proxy_Cluster_Map/install.sh" base=cirocco --no-reboot < /dev/null || die "06 kurulumu basarisiz"
fi
if [ "$MOD_07" = 1 ]; then
    say "-> Sistem Rahatlatma (07_Debloating) kuruluyor..."
    sh "$NU/07_Debloating/install.sh" --no-reboot < /dev/null || die "07 kurulumu basarisiz"
fi
if [ "$MOD_10" = 1 ]; then
    say "-> Kadran Medya & Album Kapagi (10_Misc_Stuff) kuruluyor..."
    sh "$NU/10_Misc_Stuff/install.sh" --no-reboot < /dev/null || die "10 kurulumu basarisiz"
    if [ -f "$FEAT/10-misc-stuff/config" ]; then
        if [ "$PHONE_MODE" = "android" ] || [ "$PHONE_MODE" = "both" ]; then
            sed -i 's/^AA_TRACK_TEXT=0/AA_TRACK_TEXT=1/' "$FEAT/10-misc-stuff/config" || die "10 ayari yazilamadi"
        else
            sed -i 's/^AA_TRACK_TEXT=1/AA_TRACK_TEXT=0/' "$FEAT/10-misc-stuff/config" || die "10 ayari yazilamadi"
        fi
        sh "$FEAT/10-misc-stuff/feature-apply.sh" || die "10 config uygulamasi basarisiz"
    fi
fi

# 2. DS 7 Ozel Elmas Kadran (344x344) + Kablosuz Dongle Donus/Medya Koprusu
if [ "$MOD_06" = 1 ]; then
    say "-> DS 7 elmas kadran ayarlari (344x344 + A+B gecikme korumasi) uygulaniyor..."
    [ -f "$FEAT/06-aa-cluster-map/config.before-ds7" ] || koy "$FEAT/06-aa-cluster-map/config" "$FEAT/06-aa-cluster-map/config.before-ds7" 644
    koy "$DS7/06-config-ds7" "$FEAT/06-aa-cluster-map/config" 644
    sh "$FEAT/06-aa-cluster-map/feature-apply.sh" || die "06 DS 7 config uygulamasi basarisiz"
    sh "$DS7/nacu06-clustermap-patch.sh" "$FEAT/06-aa-cluster-map/nacu06-clustermap" || die "344x344 yamasi basarisiz"
fi

if [ "$MOD_06" = 1 ] || [ "$MOD_10" = 1 ]; then
    say "-> DS 7 CarPlay donus/medya koprusu (libnacu06cpturns.so) kuruluyor..."
    [ -n "$R" ] || mount -o remount,rw / || die "/ rw yapilamadi"
    mkdir -p "$FEAT/06-aa-cluster-map" || die "06 klasoru olusturulamadi"
    L="$FEAT/06-aa-cluster-map/libnacu06cpturns.so.new"
    cp "$DS7/libnacu06cpturns.so" "$L" && cmp -s "$DS7/libnacu06cpturns.so" "$L" && chmod 755 "$L" || { rm -f "$L"; die "libnacu06cpturns.so yazilamadi"; }
    if [ -z "$R" ]; then
        LD_PRELOAD="$FEAT/06-aa-cluster-map/libnacu06cpturns.so.new" /bin/true || {
            rm -f "$FEAT/06-aa-cluster-map/libnacu06cpturns.so.new"
            die "libnacu06cpturns.so LD_PRELOAD dogrulamasi basarisiz"
        }
    fi
    mv -f "$L" "$FEAT/06-aa-cluster-map/libnacu06cpturns.so" || die "libnacu06cpturns.so yerine konamadi"

    mkdir -p "$SYSD/mms-device-monitor.service.d" || die "mms-device-monitor.service.d olusturulamadi"
    koy "$DS7/systemd/nacu06-cpturns.conf" "$SYSD/mms-device-monitor.service.d/nacu06-cpturns.conf" 644

    if [ "$MOD_06" = 1 ]; then
        mkdir -p "$OPT/ds7-tune" "$SYSD/basic.target.wants" || die "ds7-tune klasoru olusturulamadi"
        for f in tune.sh geri-al.sh geri-al-cpturns.sh; do koy "$DS7/ds7-tune/$f" "$OPT/ds7-tune/$f" 755; done
        koy "$DS7/systemd/nacu-ds7-tune.service" "$SYSD/nacu-ds7-tune.service" 644
        ln -sf ../nacu-ds7-tune.service "$SYSD/basic.target.wants/nacu-ds7-tune.service" || die "nacu-ds7-tune etkinlestirilemedi"
    fi
    [ -z "$R" ] && systemctl daemon-reload 2>/dev/null || true
    sync
    mount -o remount,ro / 2>/dev/null || true
fi

# 19 kurulamazsa kurulum durmaz: 06 kendi cozucusuyle calisir
if [ "$MOD_19" = 1 ]; then
    say "-> Akici kadran haritasi (video cipi) kuruluyor..."
    sh "$MODS/19_Smooth_Map/install.sh" || say "Bilgi: Akici harita kurulmadi, kadran haritasi eski yontemle calisir."
fi

# 3. DS 7 Ekstra Moduller (Telefon tusu, Pinch-to-Zoom, Ses cubugu v2)
if [ "$MOD_PHONEBTN" = 1 ]; then
    say "-> Fiziksel Telefon Tusu -> CarPlay Ana Ekran kuruluyor..."
    sh "$MODS/02_phone_btn_carplay.sh" apply || die "Telefon tusu modulu basarisiz"
fi

if [ "$MOD_PINCH" = 1 ] || [ "$PINCH_WAS_ACTIVE" = 1 ]; then
    say "-> CarPlay Pinch-to-Zoom (DS 7 1760x720) kuruluyor..."
    PINCH_WAS_ACTIVE=0
    sh "$MODS/04_pinch_zoom_ds7.sh" apply || die "Pinch-to-Zoom modulu basarisiz"
fi

if [ "$MOD_VOLUME" = 1 ]; then
    say "-> DS 7 v2 Ultra Ince Fume Cam & Elmas Ses Cubugu kuruluyor..."
    # Tek basina secildiyse ortak cekirdek henuz yoktur
    [ -f "$OPT/boot-apply.sh" ] || sh "$NU/_framework/install-framework.sh" || die "ortak cekirdek kurulamadi"
    sh "$MODS/21_Volume_Popup/install.sh" || die "Ses cubugu modulu basarisiz"
fi

# Son guvenlik: / kesinlikle salt-okunur (ro) kalsin
if [ -z "$R" ]; then
    sync
    mount -o remount,ro / 2>/dev/null || true
fi

say ""
sh "$HERE/durum.sh" || true
say ""
say "Kurulum tamamlandi! Degisikliklerin tam aktif olmasi icin NAC yeniden baslatilmalidir."

[ "$ASK_REBOOT" = 1 ] || exit 0
printf "[DS7-KUR] NAC simdi yeniden baslatilsin mi? [y/N] "
read -r rb
case "$rb" in
    [yY]*)
        say "Yeniden baslatiliyor..."
        sync
        /sbin/reboot
        ;;
esac
exit 0
