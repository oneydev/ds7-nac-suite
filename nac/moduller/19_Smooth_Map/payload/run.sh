#!/bin/sh
# DS 7 (kaynak: nac_unchained #77, PolyForm Noncommercial; bkz. NOTICE.txt). Farklar: DS 7 344x344 yamali
# nacu06-clustermap ve paketimizdeki cluster-run.sh taninir; kare hizi 15/25 olarak kalir (nacu19-rate cikarildi).
# 19 Smoother cluster map. nacu06-cpdecoder.service starts this instead of cluster-run.sh cpdecoder of 06.
#   run.sh           the video chip's decoder, or the original one of 06
#   run.sh --check   only report whether this NAC has the parts the video chip's decoder was tested with
# The original runs until the NAC starts again (the reason is in /tmp/nacu19.off) when the video chip's decoder
# gave up or crashed, when the image hardware or the display program failed, or when a part is another version.
# NACU_ROOT, NACU_TMP, NACU_PROC and NACU_PAUSE are only for tests.
D=$(cd "$(dirname "$0")" && pwd)
R=${NACU_ROOT:-}
T=${NACU_TMP:-/tmp}
P=${NACU_PROC:-/proc}
S=$R/opt/nac-unchained/features/06-aa-cluster-map
OFF=$T/nacu19.off
RUN=$T/nacu19.run
parts="/usr/lib/libvpu.so.4 72f52a239cde99ff064ff8afe1ca9e6d
/opt/nac-unchained/features/06-aa-cluster-map/nacu06-cpdec e279a05e03ee5c84d7a327c39b7d0449
/opt/nac-unchained/features/06-aa-cluster-map/nacu06-clustermap e191d19c0466f0969ca6191ae09ccd4b
/opt/nac-unchained/features/06-aa-cluster-map/libnacu06cpalt.so 10dc3437d7d0cf6f61dcfc61a6f041f0
/opt/nac-unchained/features/06-aa-cluster-map/cluster-run.sh e484eb85755bc1377438540f51d2bd2e"
other() {      # prints the parts that are not the tested version
    echo "$parts" | while read -r file sum; do
        [ "$({ md5sum < "$R$file"; } 2>/dev/null | cut -c1-32)" = "$sum" ] || echo "${file##*/}"
    done
}
if [ "${1:-}" = --check ]; then
    odd=$(other)
    [ -z "$odd" ] || { echo "Another version than tested:" $odd; exit 1; }
    exit 0
fi
original() {
    exec /bin/sh "$S/cluster-run.sh" cpdecoder
}
[ -e "$S/DISABLED" ] && exit 0
[ -e "$D/DISABLED" ] && original
if [ -e "$RUN" ]; then
    [ -e "$OFF" ] || echo 'it ended without closing' > "$OFF"
    rm -f "$RUN"
fi
[ -e "$OFF" ] && original
odd=$(other)
if [ -n "$odd" ]; then echo "another version than tested:" $odd > "$OFF"; original; fi
[ -x "$D/nacu19-cpdec" ] && : > "$RUN" || original

faults() { grep -cE 'IPU task failed|the IPU refuses|refused\).*!!|not the decoder.s registered' "$T/nacu06-clustermap.log" 2>/dev/null; }
stop_ours() { echo "$1" > "$OFF"; kill -TERM "$$"; exit 0; }
# Beside the decoder, for as long as it runs. It ends with the service.
watch() {
    map=
    before=$(faults)
    while kill -0 "$$" 2>/dev/null; do
        sleep "${NACU_PAUSE:-10}"
        kill -0 "$$" 2>/dev/null || exit 0      # it ended meanwhile
        if [ -z "$map" ]; then map=$(pidof nacu06-clustermap)
        elif [ ! -d "$P/$map" ]; then stop_ours 'the display program was started anew'; fi
        now=$(faults)
        [ "${now:-0}" -le "${before:-0}" ] || stop_ours 'the image hardware did not draw'
        before=$now
    done
}
watch > /dev/null 2>&1 < /dev/null &
# As cluster-run.sh does: the log of the run before stays once.
[ -f "$T/nacu06-cpdec.log" ] && mv -f "$T/nacu06-cpdec.log" "$T/nacu06-cpdec.log.1"
NACU06_VPU_DRAW=1 NACU06_VPU_OFF=$OFF NACU06_VPU_RUN=$RUN
export NACU06_VPU_DRAW NACU06_VPU_OFF NACU06_VPU_RUN
exec "$D/nacu19-cpdec" --listen "$T/nacu06-cp.sock" --frame "$T/nacu06-cluster-frame" > "$T/nacu06-cpdec.log" 2>&1
