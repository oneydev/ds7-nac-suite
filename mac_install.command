#!/bin/bash
# DS 7 Crossback (NAC Wave 4) — macOS One-Click Terminal Installer (v2.0) by ONEY
set -e
cd "$(dirname "$0")"

SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=4"

echo "================================================================"
echo "  DS 7 CROSSBACK (NAC Wave 4) — INSTALLER v2.0 by ONEY (macOS)"
echo "================================================================"
echo "Note: Shift to P, open the Radio screen, and connect to OPEN-MY-NAC Wi-Fi."
echo ""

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
echo "[OK] Connected to NAC: $NAC_IP"
echo ""

echo "1) Which phone do you use?"
echo "   [1] iPhone (Apple CarPlay)  [Default]"
echo "   [2] Android (Android Auto)"
echo "   [3] Both (CarPlay + Android Auto)"
read -r -p "Choice [1]: " p_ans
case "$p_ans" in
    2) PHONE_ARG="--phone=android" ;;
    3) PHONE_ARG="--phone=both" ;;
    *) PHONE_ARG="--phone=iphone" ;;
esac

read -r -p "2) Install DS 7 B.R.M. Night Standby Clock (Dark mode)? [Y/n]: " sb_ans
case "$sb_ans" in
    [nN]*) SB_ARG="--no-standby" ;;
    *)     SB_ARG="--with-standby" ;;
esac

read -r -p "3) Install optional Turkey FM Radio extra logos? [y/N]: " rd_ans
case "$rd_ans" in
    [yY]*) RD_ARG="--with-radio" ;;
    *)     RD_ARG="--no-radio" ;;
esac

echo ""
echo "[1/2] Uploading package to NAC..."
COPYFILE_DISABLE=1 tar -czf - -C "$PWD" nac | ssh $SSH_OPTS root@"$NAC_IP" "rm -rf /tmp/ds7v2 && mkdir -p /tmp/ds7v2 && tar -xzf - -C /tmp/ds7v2"

echo "[2/2] Running installer..."
ssh -t $SSH_OPTS root@"$NAC_IP" "sh /tmp/ds7v2/nac/kur.sh $PHONE_ARG $SB_ARG $RD_ARG"

echo ""
read -r -p "Done. Press Enter to close..."
