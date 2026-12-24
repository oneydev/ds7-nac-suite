#!/bin/sh
# DS7 kalici ayar (nacu-ds7-tune.service).
# 1) kadran cozucusunu erken baslatir (acilista harita gelmeme yarisini onler)
# 2) CarPlay kadran gorunumunu temiz harita (maps:/car/instrumentcluster/map) ve
#    tam cerceveye (sx=184 sy=0 sw=432 sh=480) cevirir; degisirse CarPlay servisini yeniler.
SW=/tmp/nacu06-cpalt
LOG=/tmp/ds7-tune.log
log() { echo "$(date +%T) $*" >> "$LOG"; }
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket
i=0
while [ ! -s "$SW" ] && [ "$i" -lt 600 ]; do usleep 200000; i=$((i + 1)); done
[ -s "$SW" ] || { log "anahtar dosyasi yok, cikiyorum"; exit 0; }
systemctl --no-block start nacu06-cpdecoder.service
log "cozucu baslatildi"
cur=$(cat "$SW")
case "$cur" in "on"*) ;; *) log "beklenmeyen icerik, dokunmadim: $cur"; exit 0 ;; esac
new=$(echo "$cur" | sed -e "s/ url=[^ ]*//" -e "s/ sx=[0-9]* sy=[0-9]* sw=[0-9]* sh=[0-9]*/ sx=184 sy=0 sw=432 sh=480/")
new="$new url=maps:/car/instrumentcluster/map"
if [ "$new" = "$cur" ]; then log "zaten ayarli"; exit 0; fi
echo "$new" > "$SW.new" && mv -f "$SW.new" "$SW" || { log "yazilamadi"; exit 0; }
log "anahtar: $new"
systemctl restart oip-pi-dipo.service
log "CarPlay servisi yenilendi rc=$?"
exit 0
