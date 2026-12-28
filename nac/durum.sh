#!/bin/sh
# ============================================================================
# DS 7 Crossback (NAC Wave 4) — Tek Tik Saglik & Bakim Kontrolu (durum.sh)
# Salt-okunur calisir; hicbir dosyayi degistirmez.
# ============================================================================
R=${NACU_ROOT:-}
FEAT="$R/opt/nac-unchained/features"
BAK="$R/Data/mnt-wt/ds7_ekstra_backup"

sha_of() {
    if [ -x /usr/bin/sha256sum ]; then
        /usr/bin/sha256sum "$1" 2>/dev/null | awk '{print $1}'
    else
        echo "?"
    fi
}

# --kod: installed modules, machine-readable "MOD <kaldir.sh code> <0|1>". A partial/broken install counts as 1.
if [ "${1:-}" = "--kod" ]; then
    say_kod() { k=$1; shift; if "$@" >/dev/null 2>&1; then echo "MOD $k 1"; else echo "MOD $k 0"; fi; }
    # 06 is not installed if its folder only holds the library shared with 10
    k06() {
        [ -d "$FEAT/19-smooth-map" ] || [ -d "$R/opt/nac-unchained/ds7-tune" ] ||
        [ -e "$R/etc/systemd/system/nacu-ds7-tune.service" ] ||
        [ -e "$R/etc/systemd/system/nacu06-cpdecoder.service.d/nacu19.conf" ] ||
        ls -A "$FEAT/06-aa-cluster-map" 2>/dev/null | grep -qv '^libnacu06cpturns\.so$'
    }
    # Patched file, or a non-stock file whose backup is still there
    yama() {
        s=$(sha_of "$1")
        [ "$s" = "$3" ] || { [ -f "$R/Data/mnt-wt/ds7_ekstra_backup/${1##*/}" ] && [ "$s" != "$2" ]; }
    }
    ses() { [ -d "$FEAT/21-volume-popup" ] || grep -q AUDIO_0008SkinLogic "$R/proc/mounts"; }
    say_kod 03 test -d "$FEAT/03-fullscreen"
    say_kod 05 test -d "$FEAT/05-speed-touch"
    say_kod 06 k06
    say_kod 07 test -d "$FEAT/07-debloat"
    say_kod 10 test -d "$FEAT/10-misc-stuff"
    say_kod phonebtn yama "$R/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0" 414cd00aae1e177f056e219dcc5126bf91e9754926c4bbaacb1c85a927c066eb 97d9ab1669c5a998755b7da526dedebc3f0ad0b3e55718bd0b4874b9e4ad9bc7
    say_kod pinch yama "$R/usr/bin/conn_DigitalIPodOut" 69d412d314ab87daff427d3762b5f2eee8dd79769ed720070b70b877e6a65b85 54499bec7e5f0a2aea81bb330811faeff3a2adf30a777a87899bd39c775eb9d5
    say_kod volume ses
    say_kod aa test -d "$FEAT/01-aa-autostart"
    exit 0
fi

echo "================================================================"
echo "  DS 7 CROSSBACK (NAC Wave 4) — SAGLIK & DURUM RAPORU (v2.1)"
echo "================================================================"
echo "Tarih / Calisma : $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || true) | $(uptime 2>/dev/null || true)"

# 1. Dosya sistemi guvenlik kontrolu (ro/rw)
root_m=$(mount 2>/dev/null | grep ' on / ' | head -n 1 || true)
mmc_m=$(mount 2>/dev/null | grep ' on /mnt/mmc_ovip ' | head -n 1 || true)
case "$root_m" in
    *"(ro,"*|*"(ro)"*) echo "Kok (/) Durumu  : OK — Salt-okunur (ro)" ;;
    *)                 echo "Kok (/) Durumu  : UYARI — Salt-okunur degil! ($root_m)" ;;
esac
case "$mmc_m" in
    *"(ro,"*|*"(ro)"*) echo "Medya (mmc)     : OK — Salt-okunur (ro)" ;;
    *)                 echo "Medya (mmc)     : UYARI ($mmc_m)" ;;
esac

# 2. Disk ve Bellek
echo ""
echo "--- Disk & Bellek ---"
df -h / /opt /Data/mnt-wt /mnt/mmc_ovip 2>/dev/null | awk 'NR==1 || NR>1 { printf "  %-18s Boyut: %-6s Dolu: %-6s Bos: %-6s (%s)\n", $NF, $2, $3, $4, $5 }'
free_mb=$(awk '/MemAvailable:|MemFree:/ { sum=$2 } END { printf "%d", sum/1024 }' /proc/meminfo 2>/dev/null || echo "?")
echo "  Bos Bellek      : ~${free_mb} MB"

# 3. Moduller Ozeti
echo ""
echo "--- Kurulu Moduller ---"
check_feat() {
    id="$1"; label="$2"
    if [ -e "$FEAT/$id/DISABLED" ]; then
        printf "  %-34s : KAPALI (DISABLED)\n" "$label"
    elif [ -e "$FEAT/$id/state/tripped" ]; then
        printf "  %-34s : GUARD KAPATTI (%s)\n" "$label" "$(cat "$FEAT/$id/state/tripped" 2>/dev/null)"
    elif [ -x "$FEAT/$id/feature-apply.sh" ]; then
        printf "  %-34s : AKTIF\n" "$label"
    else
        printf "  %-34s : Kurulu degil\n" "$label"
    fi
}

check_feat "03-fullscreen"     "03 Tam Ekran (DS 7 1760x720)"
check_feat "05-speed-touch"    "05 49 Hz + Hizli Dokunmatik"
check_feat "06-aa-cluster-map" "06 Elmas Kadran Haritasi (344x344)"
if pidof nacu19-cpdec >/dev/null 2>&1; then st="AKTIF (video cipi)"
elif [ -e /tmp/nacu19.off ]; then st="ESKI YONTEME DONDU ($(cat /tmp/nacu19.off 2>/dev/null))"
elif [ -x "$FEAT/19-smooth-map/run.sh" ]; then st="Kurulu (reboot bekliyor)"
else st="Kurulu degil"; fi
printf "  %-34s : %s\n" "19 Akici Kadran Haritasi" "$st"
check_feat "07-debloat"        "07 Sistem Rahatlatma (Debloat)"
check_feat "10-misc-stuff"     "10 Kadran Medya & Album Kapagi"
check_feat "01-aa-autostart"   "01 Android Auto Oto-Baslatma"

# Telefon tusu
p_sha=$(sha_of "$R/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0")
case "$p_sha" in
    97d9ab1669c5a998755b7da526dedebc3f0ad0b3e55718bd0b4874b9e4ad9bc7) st="AKTIF (CarPlay Ana Ekran)" ;;
    414cd00aae1e177f056e219dcc5126bf91e9754926c4bbaacb1c85a927c066eb) st="Stok" ;;
    *) st="Bilinmeyen ($p_sha)" ;;
esac
printf "  %-34s : %s\n" "Tel Fiziksel Telefon Tusu" "$st"

# Pinch-to-Zoom
z_sha=$(sha_of "$R/usr/bin/conn_DigitalIPodOut")
case "$z_sha" in
    54499bec7e5f0a2aea81bb330811faeff3a2adf30a777a87899bd39c775eb9d5) st="AKTIF (DS 7 1760x720)" ;;
    69d412d314ab87daff427d3762b5f2eee8dd79769ed720070b70b877e6a65b85) st="Stok" ;;
    *) st="Bilinmeyen ($z_sha)" ;;
esac
printf "  %-34s : %s\n" "Pinch CarPlay 2 Parmak Zoom" "$st"

# Ses cubugu v2 (bind-mount kontrolu ile)
if grep -q AUDIO_0008SkinLogic "$R/proc/mounts" 2>/dev/null; then
    printf "  %-34s : AKTIF (bind-mount canli)\n" "21 DS 7 Ses Cubugu (v2)"
elif [ -x "$FEAT/21-volume-popup/feature-apply.sh" ]; then
    printf "  %-34s : Kurulu (reboot bekliyor / kapali)\n" "21 DS 7 Ses Cubugu (v2)"
else
    printf "  %-34s : Stok\n" "21 DS 7 Ses Cubugu (v2)"
fi

# Bekleme saati artik pakette yok; eski surumden kaldiysa bildir
[ ! -d "$FEAT/22-standby-clock" ] || printf "  %-34s : Eski surumden kurulu (kaldir.sh --only=standby)\n" "22 Bekleme Saati"

# Siri/Nav ses (stok kontrolu — kaldirildigini dogrulamak icin)
s_sha=$(sha_of "$R/usr/lib/libprodControllerCfg.so.1.0.0")
case "$s_sha" in
    80274c19bb57453d2e9b091df926f8ccb01ab22dcefc6be7fc41dbf63bec0923) st="STOK (fabrika sesi)" ;;
    8e460d9d4db5e6d133f4dd05b51bac80f63b1853aae64fdeef7ee7699352c6d3) st="ESKI SIRI MODULU AKTIF (kaldirilabilir)" ;;
    *) st="Farkli ($s_sha)" ;;
esac
printf "  %-34s : %s\n" "Ses Kutuphanesi (Siri/Nav)" "$st"

# 4. Kalici Yedek Sagligi
echo ""
echo "--- Kalici Yedekler ($BAK) ---"
if [ -d "$BAK" ]; then
    ls -lh "$BAK" 2>/dev/null | sed 's/^/  /'
else
    echo "  Henuz yedek klasoru olusmamis."
fi
echo "================================================================"
