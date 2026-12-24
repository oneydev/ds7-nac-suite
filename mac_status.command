#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — Read-Only Health & Status Check by ONEY (macOS)
set -e
cd "$(dirname "$0")"

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4"

NAC_IP=""
for ip in 192.168.4.4 192.168.4.3 192.168.4.2 192.168.4.5 192.168.4.6 192.168.4.7 192.168.4.8 192.168.4.9 192.168.4.10; do
    if ssh $SSH_OPTS root@"$ip" "echo ok" >/dev/null 2>&1; then
        NAC_IP="$ip"
        break
    fi
done

if [ -z "$NAC_IP" ]; then
    echo "[ERROR] NAC unit not found (192.168.4.2..10). Check your OPEN-MY-NAC Wi-Fi connection."
    read -r -p "Press Enter to close..."
    exit 1
fi

ssh $SSH_OPTS root@"$NAC_IP" "sh -s" < "$PWD/nac/durum.sh"
echo ""
read -r -p "Press Enter to close..."
