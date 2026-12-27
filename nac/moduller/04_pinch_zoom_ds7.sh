#!/bin/sh
# ============================================================================
# DS 7 Ekstra Modul 04 — CarPlay Iki Parmakla Yakinlastirma (Pinch-to-Zoom)
# DS 7 Crossback 1760x720 Portu (CP_WIDTH = 1760 / 0x06E0, CP_HEIGHT = 720)
# Kaynak: miheenko-i/peugeot-508-nac-patches -> DS 7 1760px ozel port
# Hedef : /usr/bin/conn_DigitalIPodOut (44.07.33.32_NAC-r0)
#
# Guvenlik Kontrolleri:
#   - 03_True_Fullscreen DS 7 1760x720 (libCarPlayHMILib + libCarPlayAL) dogrular
#   - 05_Speed_And_Touch CARPLAY_MAP_DRAG=1 (libCarPlayAL @ 0x5e978 == 0x08) dogrular
#   - 06_AA_Proxy_Cluster_Map ile %0 cakisma (06 sadece libNmeCarPlay.so kancalar)
#   - BusyBox v1.21.1 uyumlu delta (conv=notrunc KULLANMAZ — dd 1<> ile yazar)
#   - Kalici SHA-256 yedek: /Data/mnt-wt/ds7_ekstra_backup/conn_DigitalIPodOut
#   - Yazim oncesi & sonrasi SHA-256 kilidi + garanti remount,ro /
#
# Kullanim: sh 04_pinch_zoom_ds7.sh [apply|revert|status|check]
# ============================================================================
set -eu

R="${NACU_ROOT:-}"
OP="${1:-apply}"
HERE=$(cd "$(dirname "$0")" && pwd)
DELTA="$HERE/../lib/gesture-ds7-1760.delta"

BACKUP_DIR="$R/Data/mnt-wt/ds7_ekstra_backup"
TARGET="$R/usr/bin/conn_DigitalIPodOut"
CPAL="$R/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0"
CPHL="$R/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0"

EXPECTED_ORIG_SHA="69d412d314ab87daff427d3762b5f2eee8dd79769ed720070b70b877e6a65b85"
EXPECTED_DS7_SHA="54499bec7e5f0a2aea81bb330811faeff3a2adf30a777a87899bd39c775eb9d5"
EXPECTED_508_SHA="876602814dac43fd24d1314fca6cbc00f429fc0b56c91144c738d775b1da86f9"
EXPECTED_DELTA_SHA="b20e58ce0fa7df273f421de6b7cab89f9b58f51f8028143c8a6da2a1a7a17afa"

# DS 7 1760x720 + CARPLAY_MAP_DRAG on kosul imzalari
DS7_CPHL_WIN_MD5="e7ea046fce43f2811d5979957d62e77b"   # libCarPlayHMILib @ 146200 (32 B): x=80, w=1760
DS7_CPAL_W1_MD5="9a23984b294b9b3432ef0198d9dbe9f7"    # libCarPlayAL @ 332948 (32 B): mov r0, #1760

ROOT_RW=0
WORK=""

say() { echo "[04-PINCH-DS7] $*"; }
die() { echo "[04-PINCH-DS7] HATA: $*" >&2; exit 1; }

sha_of() {
    if [ -x /usr/bin/sha256sum ]; then
        /usr/bin/sha256sum "$1" 2>/dev/null | awk '{print $1}'
    else
        shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
    fi
}

md5_win() {
    # md5_win FILE OFFSET COUNT
    if [ -x /usr/bin/md5sum ]; then
        dd if="$1" bs=1 skip="$2" count="$3" 2>/dev/null | /usr/bin/md5sum | awk '{print $1}'
    else
        dd if="$1" bs=1 skip="$2" count="$3" 2>/dev/null | md5 -q
    fi
}

byte_oct() {
    dd if="$1" bs=1 skip="$2" count=1 2>/dev/null | od -b | awk 'NR==1 {print $2}'
}

cleanup() {
    rc=$?
    [ -n "$WORK" ] && rm -f "$WORK" 2>/dev/null || true
    rm -f "${TARGET}.ds7new" "${TARGET}.ds7orig" 2>/dev/null || true
    if [ "$ROOT_RW" = 1 ] && [ -z "$R" ]; then
        sync 2>/dev/null || true
        mount -o remount,ro / 2>/dev/null || true
    fi
    exit "$rc"
}
trap cleanup EXIT HUP INT TERM

remount_rw() {
    if [ -z "$R" ] && [ "$ROOT_RW" = 0 ]; then
        mount -o remount,rw / || die "/ rw yapilamadi"
        ROOT_RW=1
    fi
}

remount_ro() {
    if [ -z "$R" ] && [ "$ROOT_RW" = 1 ]; then
        sync
        mount -o remount,ro / 2>/dev/null || true
        ROOT_RW=0
    fi
}

# BusyBox v1.21.1 kanitli slice kopyalama (conv=notrunc KULLANMAZ!)
copy_slice() {
    src="$1"
    s_off="$2"
    dst="$3"
    d_off="$4"
    cnt="$5"
    dd if="$src" bs=1 skip="$s_off" count="$cnt" 2>/dev/null | dd bs=1 seek="$d_off" 1<>"$dst" 2>/dev/null
}

apply_ds7_delta() {
    src_orig="$1"
    dst_work="$2"
    copy_slice "$DELTA"    0    "$dst_work" 32     4
    copy_slice "$DELTA"    4    "$dst_work" 48     2
    copy_slice "$DELTA"    6    "$dst_work" 164    8
    copy_slice "$DELTA"    14   "$dst_work" 200    4
    copy_slice "$DELTA"    18   "$dst_work" 154780 8
    copy_slice "$DELTA"    26   "$dst_work" 573392 12
    copy_slice "$DELTA"    38   "$dst_work" 573424 20
    copy_slice "$DELTA"    58   "$dst_work" 608348 1948
    copy_slice "$src_orig" 689952 "$dst_work" 690264 310
    copy_slice "$DELTA"    2006 "$dst_work" 690574 38
    copy_slice "$src_orig" 690264 "$dst_work" 690612 1320
    copy_slice "$DELTA"    2044 "$dst_work" 691908 8
    copy_slice "$DELTA"    2052 "$dst_work" 691932 120
}

check_ds7_prereqs() {
    # Test ortaminda (NACU_ROOT set ve CPHL/CPAL kopyalanmamissa) skip opsiyonu
    if [ -n "$R" ] && [ "${DS7_SKIP_PREREQ:-0}" = "1" ]; then
        return 0
    fi
    [ -f "$CPHL" ] || die "libCarPlayHMILib bulunamadi ($CPHL)"
    [ -f "$CPAL" ] || die "libCarPlayAL bulunamadi ($CPAL)"

    h_md5=$(md5_win "$CPHL" 146200 32)
    [ "$h_md5" = "$DS7_CPHL_WIN_MD5" ] || die "03_True_Fullscreen DS 7 1760x720 yamasi bulunamadi (CPHL=$h_md5). 1760px pinch yalnizca DS 7 1760x720 uzerinde kurulur!"

    a_md5=$(md5_win "$CPAL" 332948 32)
    [ "$a_md5" = "$DS7_CPAL_W1_MD5" ] || die "libCarPlayAL 1760px yamasi bulunamadi (CPAL=$a_md5)."

    drag_b=$(byte_oct "$CPAL" 387448)
    [ "$drag_b" = "010" ] || die "05_Speed_And_Touch CARPLAY_MAP_DRAG=1 aktif degil (0x5e978=oct:$drag_b, beklenen 010/0x08). Once 05 v4 kurulu olmalidir!"
}

case "$OP" in
    status|check)
        [ -f "$TARGET" ] || { say "DOSYA YOK: $TARGET"; exit 1; }
        cur=$(sha_of "$TARGET")
        if [ "$cur" = "$EXPECTED_DS7_SHA" ]; then
            say "AKTIF (CarPlay Pinch-to-Zoom — DS 7 1760x720 portu)"
            exit 0
        elif [ "$cur" = "$EXPECTED_508_SHA" ]; then
            say "UYARI: Peugeot 508 (1920px) yamasi kurulu! DS 7'de dokunma kayar — once stok yedege donun."
            [ "$OP" = "check" ] && exit 2
            exit 0
        elif [ "$cur" = "$EXPECTED_ORIG_SHA" ]; then
            if [ "$OP" = "check" ]; then
                [ -f "$DELTA" ] || die "Delta dosyasi eksik: $DELTA"
                [ "$(sha_of "$DELTA")" = "$EXPECTED_DELTA_SHA" ] || die "Delta SHA-256 hatasi!"
                check_ds7_prereqs
                say "HAZIR (conn_DigitalIPodOut stok + DS 7 1760x720 + CARPLAY_MAP_DRAG=1 dogrulandi)"
            else
                say "STOK (Pinch-to-Zoom kurulu degil)"
            fi
            exit 0
        else
            say "BILINMEYEN SHA-256: $cur"
            [ "$OP" = "check" ] && exit 2
            exit 0
        fi
        ;;
    apply)
        [ -f "$TARGET" ] || die "$TARGET bulunamadi"
        [ -f "$DELTA" ] || die "Delta dosyasi bulunamadi: $DELTA"
        [ "$(sha_of "$DELTA")" = "$EXPECTED_DELTA_SHA" ] || die "gesture-ds7-1760.delta SHA-256 bozuk!"

        cur=$(sha_of "$TARGET")
        if [ "$cur" = "$EXPECTED_DS7_SHA" ]; then
            say "Zaten kurulu ve dogrulanmis (DS 7 1760x720)."
            exit 0
        fi
        if [ "$cur" != "$EXPECTED_ORIG_SHA" ]; then
            die "Beklenmeyen conn_DigitalIPodOut SHA-256 ($cur). Hicbir dosya degistirilmedi."
        fi

        check_ds7_prereqs

        if [ -z "$R" ]; then
            free_kb=$(df -k / 2>/dev/null | tail -n 1 | awk '{print $(NF-2)}')
            [ "${free_kb:-0}" -gt 4096 ] 2>/dev/null || die "/ uzerinde 4 MB'dan az bos alan var (${free_kb:-?} KB)"
        fi

        mkdir -p "$BACKUP_DIR"
        if [ ! -f "$BACKUP_DIR/conn_DigitalIPodOut" ]; then
            cp -p "$TARGET" "$BACKUP_DIR/conn_DigitalIPodOut.tmp"
            sync
            mv -f "$BACKUP_DIR/conn_DigitalIPodOut.tmp" "$BACKUP_DIR/conn_DigitalIPodOut"
            [ "$(sha_of "$BACKUP_DIR/conn_DigitalIPodOut")" = "$EXPECTED_ORIG_SHA" ] || die "Yedek dogrulamasi basarisiz!"
            say "Fabrika yedegi alindi: $BACKUP_DIR/conn_DigitalIPodOut"
        else
            [ "$(sha_of "$BACKUP_DIR/conn_DigitalIPodOut")" = "$EXPECTED_ORIG_SHA" ] || die "Mevcut yedek SHA-256 bozuk!"
        fi

        WORK="${TMPDIR:-/tmp}/conn_DigitalIPodOut.ds7patch.$$"
        cp -p "$TARGET" "$WORK"
        chmod u+w "$WORK" 2>/dev/null || true

        apply_ds7_delta "$TARGET" "$WORK"

        wsha=$(sha_of "$WORK")
        wsize=$(wc -c < "$WORK" | tr -d ' ')
        if [ "$wsha" != "$EXPECTED_DS7_SHA" ] || [ "$wsize" != "692052" ]; then
            die "Yama on-dogrulama hatasi (size=$wsize sha=$wsha). Sistem dosyasina dokunulmadi!"
        fi

        remount_rw
        cp "$WORK" "${TARGET}.ds7new"
        chmod 755 "${TARGET}.ds7new"
        sync
        mv -f "${TARGET}.ds7new" "$TARGET"
        remount_ro

        [ "$(sha_of "$TARGET")" = "$EXPECTED_DS7_SHA" ] || die "Yazim sonrasi SHA-256 uyusmazligi!"
        say "OK — CarPlay Pinch-to-Zoom (DS 7 1760x720) uygulandi."
        ;;
    revert)
        [ -f "$TARGET" ] || die "$TARGET bulunamadi"
        cur=$(sha_of "$TARGET")
        if [ "$cur" = "$EXPECTED_ORIG_SHA" ]; then
            say "Zaten stok durumda."
            exit 0
        fi
        bak="$BACKUP_DIR/conn_DigitalIPodOut"
        # Taninmayan dosyanin ustune yazma: arac yazilimi guncellenmis, eski yedek kalmis olabilir
        if [ "$cur" != "$EXPECTED_DS7_SHA" ] && [ "$cur" != "$EXPECTED_508_SHA" ]; then
            [ -f "$bak" ] && die "Dosya ne fabrika ne bizim yamamiz ($cur). Dokunulmadi; yedek: $bak"
            say "Kurulu degil (bu surumun dosyasi farkli)."
            exit 0
        fi
        [ -f "$bak" ] || die "Yedek bulunamadi: $bak"
        [ "$(sha_of "$bak")" = "$EXPECTED_ORIG_SHA" ] || die "Yedek SHA-256 bozuk!"

        remount_rw
        cp "$bak" "${TARGET}.ds7orig"
        chmod 755 "${TARGET}.ds7orig"
        sync
        mv -f "${TARGET}.ds7orig" "$TARGET"
        remount_ro

        [ "$(sha_of "$TARGET")" = "$EXPECTED_ORIG_SHA" ] || die "Geri yukleme dogrulamasi basarisiz!"
        say "OK — conn_DigitalIPodOut fabrika haline geri dondu."
        ;;
    *)
        die "Kullanim: sh $0 [apply|revert|status|check]"
        ;;
esac
