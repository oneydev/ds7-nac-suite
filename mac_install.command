#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — macOS One-Click Terminal Installer (v2.1) by ONEY
set -eo pipefail
cd "$(dirname "$0")"

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4 -o BatchMode=yes"

echo "================================================================"
echo "  DS 7 CROSSBACK (NAC Wave 4) — INSTALLER v2.1 by ONEY (macOS)"
echo "================================================================"
echo "Note: Shift to P, open the Radio screen, and connect to OPEN-MY-NAC Wi-Fi."
echo ""

NAC_IP=""
for n in 4 3 2 5 6 7 8 9 10 11 12 13 14 15; do
    ip="192.168.4.$n"
    if ssh $SSH_OPTS root@"$ip" "test -f /usr/bin/conn_DigitalIPodOut" </dev/null >/dev/null 2>&1; then
        NAC_IP="$ip"
        break
    fi
done

if [ -z "$NAC_IP" ]; then
    echo "[ERROR] NAC unit not found (192.168.4.2..15). Check your OPEN-MY-NAC Wi-Fi connection."
    read -r -p "Press Enter to close..."
    exit 1
fi
echo "[OK] Connected to NAC: $NAC_IP"
echo ""

echo "Which phone do you use?"
echo "   [1] iPhone (Apple CarPlay)  [Default]"
echo "   [2] Android (Android Auto)"
echo "   [3] Both (CarPlay + Android Auto)"
read -r -p "Choice [1]: " p_ans
case "$p_ans" in
    2) PHONE_ARG="--phone=android" ;;
    3) PHONE_ARG="--phone=both" ;;
    *) PHONE_ARG="--phone=iphone" ;;
esac

echo ""
echo "[1/4] Mandatory pre-install backup..."
bash ./mac_backup_multimedia.command --label 1 || {
    echo "[ERROR] Backup failed, so installation was not started. Nothing was changed on the vehicle."
    read -r -p "Press Enter to close..."
    exit 1
}

echo "[2/4] Uploading package to NAC..."
COPYFILE_DISABLE=1 tar -czf - -C "$PWD" nac | ssh $SSH_OPTS root@"$NAC_IP" "rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2 && tar -xzf - -C /tmp/ds7v2" ||
    { echo "[ERROR] Could not upload the package. Installation was not started."; read -r -p "Press Enter to close..."; exit 1; }

echo "[3/4] Running installer..."
if ! ssh $SSH_OPTS root@"$NAC_IP" "sh /tmp/ds7v2/nac/kur.sh $PHONE_ARG --no-reboot" </dev/null; then
    echo "[ERROR] Installation did not finish. Do not reboot; send the complete text above."
    read -r -p "Press Enter to close..."
    exit 1
fi

echo "[4/4] Post-install backup..."
bash ./mac_backup_multimedia.command --label 2 || echo "[WARNING] Post-install backup failed; retry with mac_backup_multimedia.command."

echo ""
echo "[5/5] Restarting the NAC automatically..."
ssh $SSH_OPTS -o ServerAliveInterval=5 root@"$NAC_IP" "sync; export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket; /sbin/reboot" </dev/null >/dev/null 2>&1 &
restarted=0
for i in $(seq 1 30); do
    sleep 2
    if ! ssh $SSH_OPTS root@"$NAC_IP" true </dev/null >/dev/null 2>&1; then restarted=1; break; fi
done
if [ "$restarted" = 1 ]; then
    echo "[OK] The NAC restarted. When the screen is back, unplug the ESP32 board and connect your phone."
else
    echo "[WARNING] The NAC did not restart. Hold the car's phone button for 10 seconds."
fi
read -r -p "Press Enter to close..."
