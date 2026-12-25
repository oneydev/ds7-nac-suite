#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — Full Factory Restore by ONEY (macOS)
set -e
cd "$(dirname "$0")"

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4"

echo "================================================================"
echo "  DS 7 CROSSBACK (NAC Wave 4) — FACTORY RESTORE by ONEY (macOS)"
echo "================================================================"
read -r -p "Remove ALL DS 7 mods and restore 100% factory state? [y/N]: " ans
case "$ans" in
    [yY]*) ;;
    *) echo "Cancelled."; exit 0 ;;
esac

NAC_IP=""
for ip in $(printf '192.168.4.%s ' 4 3 2 5 6 7 8 9 10 11 12 13 14 15); do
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

COPYFILE_DISABLE=1 tar -czf - -C "$PWD" nac | ssh $SSH_OPTS root@"$NAC_IP" "rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2 && tar -xzf - -C /tmp/ds7v2"
ssh -t $SSH_OPTS root@"$NAC_IP" "sh /tmp/ds7v2/nac/kaldir.sh"

echo ""
read -r -p "Factory restore complete. Press Enter to close..."
