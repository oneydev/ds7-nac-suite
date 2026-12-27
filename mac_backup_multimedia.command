#!/bin/bash
# ============================================================================
# DS 7 Crossback — Read-Only NAC Multimedia Backup by ONEY (macOS)
# Changes no system files; never collects contacts, locations, passwords or keys.
# Output: ~/Desktop/DS7-Backup-<state>-<date>.tar.gz (1-2 minutes)
#
# mac_install.command calls this without prompts: --label 1 (before install) | --label 2 (after)
# ============================================================================
cd "$(dirname "$0")" || exit 1
SSH_OPTS="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedKeyTypes=+ssh-rsa -o StrictHostKeyChecking=accept-new -o ConnectTimeout=5 -o BatchMode=yes -o ServerAliveInterval=5"
STAGE=""; [ "${1:-}" = --label ] && STAGE="$2"
finish() { [ -n "$STAGE" ] || read -r -p "Press Enter to close..."; exit "$1"; }

echo "Connecting to the vehicle over SSH..."
STATE=""
for n in 4 3 2 5 6 7 8 9 10 11 12 13 14 15; do
    ip="192.168.4.$n"
    d=$(ssh $SSH_OPTS root@"$ip" "sh -s durum" < nac/yedek.sh 2>/dev/null)
    case "$d" in TEMIZ|MODLU) NAC_IP="$ip"; STATE="$d"; break ;; esac
done
[ -n "$STATE" ] || { echo "[ERROR] Could not log in over SSH. Check your OPEN-MY-NAC Wi-Fi connection."; finish 1; }

case "$STAGE:$STATE" in
    1:TEMIZ) NAME=1-CLEAN ;;
    1:*)     NAME=1-ALREADY-MODDED ;;
    2:*)     NAME=2-MODDED ;;
    *:TEMIZ) NAME=CLEAN ;;
    *)       NAME=MODDED ;;
esac
OUT="$HOME/Desktop/DS7-Backup-$NAME-$(date +%Y%m%d-%H%M%S).tar.gz"
echo "[OK] $NAC_IP — taking the backup, this takes 1-2 minutes..."
if ssh $SSH_OPTS root@"$NAC_IP" "sh -s" < nac/yedek.sh > "$OUT.part" && tar -tzf "$OUT.part" >/dev/null; then
    mv "$OUT.part" "$OUT" || { echo "[ERROR] Could not rename the backup; the file is here: $OUT.part"; finish 1; }
    echo "[DONE] $OUT ($(du -m "$OUT" | cut -f1) MB)"
    [ -n "$STAGE" ] || open -R "$OUT" 2>/dev/null
    finish 0
fi
rm -f "$OUT.part"
echo "[ERROR] Backup failed."
finish 1
