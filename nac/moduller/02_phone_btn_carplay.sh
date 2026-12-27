#!/bin/sh
# ============================================================================
# DS 7 Ekstra Modul 02 — Fiziksel Telefon Tusu -> CarPlay Ana Ekran (Dashboard)
# Kaynak: smeukinou/AugmentedNacWave4 (extended_carplay / sadece libPhoneHMILib 4-byte)
# Hedef : /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 (44.07.33.32_NAC-r0)
# DS 7 1760x720 ekran yamasina hic dokunmaz.
# BusyBox v1.21.1 uyumlu (octal printf + dd 1<>, garanti remount ro)
# Kullanim: sh 02_phone_btn_carplay.sh [apply|revert|status|check]
# ============================================================================
set -eu

R="${NACU_ROOT:-}"
OP="${1:-apply}"
BACKUP_DIR="$R/Data/mnt-wt/ds7_ekstra_backup"
LIB_PHONE="$R/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0"
EXPECTED_ORIG_SHA="414cd00aae1e177f056e219dcc5126bf91e9754926c4bbaacb1c85a927c066eb"
EXPECTED_PATCH_SHA="97d9ab1669c5a998755b7da526dedebc3f0ad0b3e55718bd0b4874b9e4ad9bc7"

ROOT_RW=0
WORK=""

say() { echo "[02-TEL-TUS] $*"; }
die() { echo "[02-TEL-TUS] HATA: $*" >&2; exit 1; }

sha_of() {
    if [ -x /usr/bin/sha256sum ]; then
        /usr/bin/sha256sum "$1" 2>/dev/null | awk '{print $1}'
    else
        shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
    fi
}

cleanup() {
    rc=$?
    [ -n "$WORK" ] && rm -f "$WORK" 2>/dev/null || true
    rm -f "${LIB_PHONE}.ds7new" "${LIB_PHONE}.ds7orig" 2>/dev/null || true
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

patch_octal() {
    file="$1"
    offset="$2"
    octal_payload="$3"
    printf "$octal_payload" | dd bs=1 seek="$offset" 1<>"$file" 2>/dev/null
}

case "$OP" in
    status|check)
        [ -f "$LIB_PHONE" ] || { say "DOSYA YOK: $LIB_PHONE"; exit 1; }
        cur=$(sha_of "$LIB_PHONE")
        if [ "$cur" = "$EXPECTED_PATCH_SHA" ]; then
            say "AKTIF (Fiziksel Telefon tusu -> CarPlay Ana Ekran)"
            exit 0
        elif [ "$cur" = "$EXPECTED_ORIG_SHA" ]; then
            say "STOK (kuruluma hazir — 44.07.33.32 dogrulandi)"
            exit 0
        else
            say "BILINMEYEN SHA-256: $cur"
            [ "$OP" = "check" ] && exit 2
            exit 0
        fi
        ;;
    apply)
        [ -f "$LIB_PHONE" ] || die "$LIB_PHONE bulunamadi"
        cur=$(sha_of "$LIB_PHONE")
        if [ "$cur" = "$EXPECTED_PATCH_SHA" ]; then
            say "Zaten kurulu ve dogrulanmis."
            exit 0
        fi
        if [ "$cur" != "$EXPECTED_ORIG_SHA" ]; then
            die "Beklenmeyen SHA-256 ($cur). Hicbir dosya degistirilmedi."
        fi

        if [ -z "$R" ]; then
            free_kb=$(df -k / 2>/dev/null | tail -n 1 | awk '{print $(NF-2)}')
            [ "${free_kb:-0}" -gt 4096 ] 2>/dev/null || die "/ uzerinde 4 MB'dan az bos alan var (${free_kb:-?} KB)"
        fi

        mkdir -p "$BACKUP_DIR"
        if [ ! -f "$BACKUP_DIR/libPhoneHMILib.so.1.0.0" ]; then
            cp -p "$LIB_PHONE" "$BACKUP_DIR/libPhoneHMILib.so.1.0.0.tmp"
            sync
            mv -f "$BACKUP_DIR/libPhoneHMILib.so.1.0.0.tmp" "$BACKUP_DIR/libPhoneHMILib.so.1.0.0"
            [ "$(sha_of "$BACKUP_DIR/libPhoneHMILib.so.1.0.0")" = "$EXPECTED_ORIG_SHA" ] || die "Yedek dogrulamasi basarisiz!"
            say "Fabrika yedegi alindi: $BACKUP_DIR/libPhoneHMILib.so.1.0.0"
        else
            [ "$(sha_of "$BACKUP_DIR/libPhoneHMILib.so.1.0.0")" = "$EXPECTED_ORIG_SHA" ] || die "Mevcut yedek SHA-256 bozuk!"
        fi

        WORK="${TMPDIR:-/tmp}/libPhoneHMILib.so.1.0.0.patch.$$"
        cp -p "$LIB_PHONE" "$WORK"
        chmod u+w "$WORK" 2>/dev/null || true

        # HMIAdaptor::sltShowCarPlayMainScreen: vtable +0x34 (Phone) -> +0x30 (MainScreen)
        # 0x057b20 = 359200, 0x30 0x60 0x96 0x05 = \060\140\226\005
        patch_octal "$WORK" 359200 '\060\140\226\005'

        wsha=$(sha_of "$WORK")
        if [ "$wsha" != "$EXPECTED_PATCH_SHA" ]; then
            die "Yama on-dogrulama SHA-256 hatasi: $wsha (sistem dosyasina dokunulmadi)"
        fi

        remount_rw
        cp "$WORK" "${LIB_PHONE}.ds7new"
        chmod 755 "${LIB_PHONE}.ds7new" 2>/dev/null || true
        sync
        mv -f "${LIB_PHONE}.ds7new" "$LIB_PHONE"
        remount_ro

        [ "$(sha_of "$LIB_PHONE")" = "$EXPECTED_PATCH_SHA" ] || die "Yazim sonrasi SHA-256 uyusmazligi!"
        say "OK — Fiziksel Telefon tusu artik CarPlay Ana Ekranini acar."
        ;;
    revert)
        [ -f "$LIB_PHONE" ] || die "$LIB_PHONE bulunamadi"
        cur=$(sha_of "$LIB_PHONE")
        if [ "$cur" = "$EXPECTED_ORIG_SHA" ]; then
            say "Zaten stok durumda."
            exit 0
        fi
        bak="$BACKUP_DIR/libPhoneHMILib.so.1.0.0"
        # Taninmayan dosyanin ustune yazma: arac yazilimi guncellenmis, eski yedek kalmis olabilir
        if [ "$cur" != "$EXPECTED_PATCH_SHA" ]; then
            [ -f "$bak" ] && die "Dosya ne fabrika ne bizim yamamiz ($cur). Dokunulmadi; yedek: $bak"
            say "Kurulu degil (bu surumun dosyasi farkli)."
            exit 0
        fi
        [ -f "$bak" ] || die "Yedek bulunamadi: $bak"
        [ "$(sha_of "$bak")" = "$EXPECTED_ORIG_SHA" ] || die "Yedek SHA-256 bozuk!"

        remount_rw
        cp "$bak" "${LIB_PHONE}.ds7orig"
        chmod 755 "${LIB_PHONE}.ds7orig" 2>/dev/null || true
        sync
        mv -f "${LIB_PHONE}.ds7orig" "$LIB_PHONE"
        remount_ro

        [ "$(sha_of "$LIB_PHONE")" = "$EXPECTED_ORIG_SHA" ] || die "Geri yukleme dogrulamasi basarisiz!"
        say "OK — Fiziksel Telefon tusu fabrika haline dondu."
        ;;
    *)
        die "Kullanim: sh $0 [apply|revert|status|check]"
        ;;
esac
