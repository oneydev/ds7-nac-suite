# Araçta calistir: kalici ayari tamamen kaldirir (mod dosyalarina dokunmaz).
mount -o remount,rw /
systemctl stop nacu-ds7-tune.service 2>/dev/null
rm -f /etc/systemd/system/basic.target.wants/nacu-ds7-tune.service /etc/systemd/system/nacu-ds7-tune.service
rm -rf /opt/nac-unchained/ds7-tune
systemctl daemon-reload
sync; echo kaldirildi
