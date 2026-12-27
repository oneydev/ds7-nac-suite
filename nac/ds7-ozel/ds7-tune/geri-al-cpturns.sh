#!/bin/sh
# CarPlay donus karti (libnacu06cpturns.so) ve Ozel kadran DS Harita yamasini geri alir.
set -e
D=/opt/nac-unchained/features/06-aa-cluster-map
export DBUS_SYSTEM_BUS_ADDRESS="${DBUS_SYSTEM_BUS_ADDRESS:-unix:path=/run/dbus/system_bus_socket}"
trap 'sync; mount -o remount,ro / 2>/dev/null' EXIT
mount -o remount,rw /
rm -f /etc/systemd/system/mms-device-monitor.service.d/nacu06-cpturns.conf
rm -f /run/systemd/system/mms-device-monitor.service.d/nacu06-cpturns.conf
if [ -f "$D/nacu06-clustermap.orig" ]; then
    cp -a "$D/nacu06-clustermap.orig" "$D/nacu06-clustermap"
    chmod 755 "$D/nacu06-clustermap"
fi
systemctl daemon-reload
echo "cpturns ve clustermap geri alindi (yeniden baslatma onerilir)"
