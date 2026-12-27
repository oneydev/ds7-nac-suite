#!/bin/sh
# Araçta calistir: kalici ayari tamamen kaldirir (mod dosyalarina dokunmaz).
export DBUS_SYSTEM_BUS_ADDRESS="${DBUS_SYSTEM_BUS_ADDRESS:-unix:path=/run/dbus/system_bus_socket}"
trap 'sync; mount -o remount,ro / 2>/dev/null' EXIT
mount -o remount,rw / || exit 1
systemctl stop nacu-ds7-tune.service 2>/dev/null
rm -f /etc/systemd/system/basic.target.wants/nacu-ds7-tune.service /etc/systemd/system/nacu-ds7-tune.service
rm -rf /opt/nac-unchained/ds7-tune
systemctl daemon-reload
echo kaldirildi
