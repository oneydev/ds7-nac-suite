#!/bin/bash
# ============================================================================
# DS 7 Crossback — Read-Only NAC Multimedia & QML Full Backup by ONEY (macOS)
# 100% READ-ONLY — Modifies zero files on the vehicle and NEVER extracts
# personal data (contacts, GPS history, Wi-Fi/BT passwords).
# Size: ~16-18 MB | Duration: ~30-45 seconds
# Output: ~/Desktop/DS7-Multimedia-Backup.zip (auto-revealed in Finder)
# ============================================================================
set -e

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4"

echo "================================================================"
echo "  DS 7 — NAC Multimedia Backup Tool by ONEY (~35s, Read-Only)"
echo "================================================================"
echo "Note: Make sure your Mac is connected to OPEN-MY-NAC (openmynac) Wi-Fi."
echo ""

NAC_IP=""
for ip in 192.168.4.4 192.168.4.3 192.168.4.2 192.168.4.5 192.168.4.6 192.168.4.7 192.168.4.8 192.168.4.9 192.168.4.10; do
    if ssh $SSH_OPTS root@"$ip" "echo ok" >/dev/null 2>&1; then
        NAC_IP="$ip"
        break
    fi
done

if [ -z "$NAC_IP" ]; then
    echo "[ERROR] Unable to reach vehicle (192.168.4.2..10). Check your OPEN-MY-NAC Wi-Fi connection."
    read -r -p "Press Enter to close..."
    exit 1
fi
echo "[OK] Connected to vehicle: $NAC_IP"

WORK=$(mktemp -d /tmp/ds7_backup_XXXXXX)
OUT_DIR="$WORK/DS7-Multimedia-Backup"
mkdir -p "$OUT_DIR/02_critical_files"

echo "[1/5] Collecting system info and MD5/SHA-256 checksums..."
ssh $SSH_OPTS root@"$NAC_IP" 'sh -s' > "$OUT_DIR/01_system_info_and_hashes.txt" <<'EOF'
echo "=== OS-RELEASE ==="
cat /etc/os-release 2>/dev/null || true
echo "=== MOUNTS ==="
mount 2>/dev/null || true
echo "=== DF ==="
df -h / /opt /Data/mnt-wt /mnt/mmc_ovip 2>/dev/null || true
echo "=== MD5SUM ==="
for f in \
  /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 \
  /usr/bin/conn_DigitalIPodOut \
  /usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 \
  /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 \
  /usr/lib/cinemo/libNmeCarPlay.so \
  /mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml \
  /mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml; do
    [ -f "$f" ] && md5sum "$f" || echo "MISSING: $f"
done
echo "=== SHA256SUM ==="
for f in \
  /usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 \
  /usr/bin/conn_DigitalIPodOut \
  /usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 \
  /usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0; do
    [ -f "$f" ] && /usr/bin/sha256sum "$f" || echo "MISSING: $f"
done
EOF

echo "[2/5] Copying 6 critical binaries & QML files..."
scp $SSH_OPTS \
    root@"$NAC_IP":/usr/lib/ovip/Conn/libPhoneHMILib.so.1.0.0 \
    root@"$NAC_IP":/usr/bin/conn_DigitalIPodOut \
    root@"$NAC_IP":/usr/lib/ovip/Conn/libCarPlayAL.so.1.0.0 \
    root@"$NAC_IP":/usr/share/ovip/CarPlayHMILib/libCarPlayHMILib.so.1.0.0 \
    root@"$NAC_IP":/mnt/mmc_ovip/media/datastore/ui/HMIApplications/Audio/qml/AudioHMILib/AUDIO_0008SkinLogic.qml \
    root@"$NAC_IP":/mnt/mmc_ovip/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StandByPanel/HMI_StandByPanel_DS.qml \
    "$OUT_DIR/02_critical_files/"

echo "[3/5] Archiving UI QML/JS/INI files and radio logos (~2 MB)..."
ssh $SSH_OPTS root@"$NAC_IP" 'sh -s' > "$OUT_DIR/03_mmc_qml_and_radio.tar.gz" <<'EOF'
{
  find /mnt/mmc_ovip/media/datastore/ui -type f \( -name '*.qml' -o -name '*.js' -o -name '*.ini' -o -name '*.json' \) 2>/dev/null
  find /mnt/mmc_ovip/media/datastore/radio/stationLogos/PI_Code_List.csv /mnt/mmc_ovip/media/datastore/radio/stationLogos/TUR -type f 2>/dev/null
} | tar -czf - -T - 2>/dev/null
EOF

echo "[4/5] Archiving /etc (excluding secrets) and core OVIP libraries (~13 MB, 20-30s)..."
ssh $SSH_OPTS root@"$NAC_IP" 'sh -s' > "$OUT_DIR/04_etc_and_ovip_libs.tar.gz" <<'EOF'
{
  find /etc -type f ! -name 'shadow*' ! -name 'wpa_supplicant*' 2>/dev/null
  find /usr/share/ovip /usr/lib/ovip/Conn /usr/lib/ovip/Audio /usr/lib/ovip/Radio /usr/lib/ovip/Media /usr/lib/ovip/Vehicle /usr/lib/ovip/AAuto /usr/lib/ovip/Android -type f 2>/dev/null
  for f in /usr/lib/cinemo/libNmeCarPlay.so /usr/bin/conn_DigitalIPodOut /usr/bin/conn_AndroidAutoProjection.out /usr/bin/ExportController /usr/bin/ExportProtocol /usr/lib/libiap.so; do
    [ -f "$f" ] && echo "$f"
  done
} | tar -czf - -T - 2>/dev/null || true
EOF

echo "[5/5] Capturing rootfs file listing and building ZIP..."
ssh $SSH_OPTS root@"$NAC_IP" 'find /bin /etc /lib /sbin /usr -maxdepth 4 2>/dev/null | sort' > "$OUT_DIR/05_rootfs_file_list.txt"

OUT_ZIP="$HOME/Desktop/DS7-Multimedia-Backup.zip"
rm -f "$OUT_ZIP"
( cd "$WORK" && zip -qr "$OUT_ZIP" "DS7-Multimedia-Backup" )
rm -rf "$WORK"

SIZE_MB=$(du -m "$OUT_ZIP" | awk '{print $1}')
echo ""
echo "[DONE] Backup saved to Desktop: $OUT_ZIP (~${SIZE_MB} MB)"
open -R "$OUT_ZIP" 2>/dev/null || true
read -r -p "Press Enter to close..."
