#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — Read-Only Health & Status Check by ONEY (macOS)
set -eo pipefail
cd "$(dirname "$0")"

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4 -o BatchMode=yes"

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

ssh $SSH_OPTS root@"$NAC_IP" "sh -s" < "$PWD/nac/durum.sh"
echo ""
read -r -p "Press Enter to close..."
