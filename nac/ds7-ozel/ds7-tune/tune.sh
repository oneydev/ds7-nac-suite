#!/bin/sh
# DS7 kalici ayar (nacu-ds7-tune.service).
# 1) nacu06-early.service sonrasinda, oip-pi-dipo.service (CarPlay) baslamadan once calisir.
# 2) CarPlay kadran gorunumunu temiz harita (maps:/car/instrumentcluster/map) ve
#    tam cerceveye (sx=184 sy=0 sw=432 sh=480) cevirir.
# 3) CarPlay servisi henuz baslamadiysa restart atmaz (ilk acilista kopma olmaz).
# 4) nac-unchained.service (~23. sn) dosyayi ezerse arka planda sessizce geri yazar.
SW=/tmp/nacu06-cpalt
LOG=/tmp/ds7-tune.log
log() { echo "$(date +%T) $*" >> "$LOG"; }
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket

[ -e /opt/nac-unchained/features/06-aa-cluster-map/DISABLED ] && { log "06 kapali, cikiyorum"; exit 0; }

uygula() {
    [ -s "$SW" ] || return 1
    cur=$(cat "$SW" 2>/dev/null) || return 1
    case "$cur" in "on"*) ;; *) return 2 ;; esac
    new=$(echo "$cur" | sed -e "s/ url=[^ ]*//" -e "s/ sx=[0-9]* sy=[0-9]* sw=[0-9]* sh=[0-9]*/ sx=184 sy=0 sw=432 sh=480/")
    new="$new url=maps:/car/instrumentcluster/map"
    [ "$new" = "$cur" ] && return 0
    echo "$new" > "$SW.new" && mv -f "$SW.new" "$SW" || return 3
    log "anahtar: $new"
    return 10
}

i=0
while [ ! -s "$SW" ] && [ "$i" -lt 75 ]; do usleep 200000; i=$((i + 1)); done
[ -s "$SW" ] || { log "anahtar dosyasi yok, cikiyorum"; exit 0; }

systemctl --no-block start nacu06-cpdecoder.service 2>/dev/null
log "cozucu baslatildi"

uygula; rc=$?
if [ "$rc" = 10 ]; then
    if pidof conn_DigitalIPodOut >/dev/null 2>&1; then
        systemctl restart oip-pi-dipo.service
        log "CarPlay servisi zaten acikti, yenilendi rc=$?"
    else
        log "CarPlay servisi henuz baslamadi, restart gerekmedi (kopmasiz acilis)"
    fi
elif [ "$rc" = 0 ]; then
    log "zaten ayarli"
else
    log "uygula rc=$rc"
fi

# nac-unchained.service gec calisip /tmp/nacu06-cpalt dosyasini ezerse sessizce geri yaz (restart yok)
(
    trap '' HUP
    n=0
    while [ "$n" -lt 50 ]; do
        sleep 1
        uygula >/dev/null 2>&1
        n=$((n + 1))
    done
) </dev/null >/dev/null 2>&1 &

exit 0
