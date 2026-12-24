#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 06 AA Proxy Cluster Map - feature-apply.sh (version 14, 23.12:
# the navigation libraries, libiap.so and ipod-player of firmware 44.07.05.22 and
# 44.02.16.52 are known too;
# version 13, 23.12:
# libiap.so with COVER_FRESH of feature 10 - one byte, the current cover of an
# iPhone - is known too, so the iPhone's manoeuvres stay on with it; version 12,
# 22.12: our files in /etc whole or not at all on a full disk, a config edited on
# Windows; version 11, 22.12: --early - the words for our libraries in the first
# seconds of a start, by a unit of their own; version 10, 21.12:
# CARPLAY_TURNS and CARPLAY_TURNS_DELAY_MS of the config - the iPhone's
# manoeuvres on the cluster's own navigation widget, an iPhone on the cable;
# version 9, 20.12:
# CARPLAY_CLUSTER_WINDOW, CARPLAY_CLUSTER_TCP_KB and CARPLAY_CLUSTER_CATCHUP_MS
# of the config - how far the CarPlay map on the cluster may fall behind the
# iPhone (the window to the decoder, the room of the stream, the catch-up with
# a key picture); version 8, 18.12:
# the navigation libraries and the CarPlay receiver of firmware 44.06.44.22 are
# known too - the same functions for our libraries; version 7, 16.12:
# CARPLAY_CLUSTER_FPS and CARPLAY_MAIN_FPS of the config - the pictures a second
# of the cluster and of the main screen as the iPhone is told; version 6, 13.12:
# FULL_HEIGHT of the config in the --status report, nothing else; version 5, 04.12:
# CARPLAY in the config - the map of the iPhone on the cluster; version 4, 03.12:
# TURNS in the config - the phone's maneuvers on the cluster's own navigation
# widget; version 3, 23.11: CLUSTER_PICTURE=2 - decoded but not drawn;
# version 2, 23.11: CLUSTER_PICTURE=0 in the config - the link alone;
# version 1, 22.11)
# Idempotent. Run by install.sh and at every boot by nac-unchained.service.
#     sh feature-apply.sh            apply / undo
#     sh feature-apply.sh --status   only report, change nothing
#     sh feature-apply.sh --early    only the words for our libraries in /tmp (run
#                                    by nacu06-early.service at every start)
#  - normal:
#      in /tmp (RAM - written at every boot, before the Android Auto service
#      starts; our library reads them when a phone session begins):
#        nacu06-mode            "link cluster nofile": the link with the cluster
#                               display; no video kept in /tmp without a decoder;
#                               then "turns17" (TURNS=17 in the config, the
#                               default) or "turns" (TURNS=15): the phone's
#                               maneuvers go to the cluster's own widget
#        nacu06-cluster-video   PICTURE of the config: what the phone is told
#                               about the cluster display
#        nacu06-ca.crt, nacu06-ca.key, nacu06-leaf.key
#                               copies of our own keys (made by install.sh in
#                               this folder, keys/; nothing of the car's own
#                               certificate or key is read, copied or written)
#      preload/oip-pi-androidauto.service (in this folder): our part of the
#        shared LD_PRELOAD list - the Android Auto service loads libnacu06usb.so.
#        preload-order/oip-pi-androidauto.service: 10 - our library goes BEFORE
#        the transport of feature 02 ("06 02"), so that a phone over Wi-Fi gets
#        the link too. The framework's preload-sync.sh writes the one drop-in
#        (oip-pi-androidauto.service.d/zz-nacu-preload.conf).
#      /etc/systemd/system/nacu06-decoder.service, nacu06-clustermap.service
#        + their links in multi-user.target.wants
#      /etc/systemd/system/navapp.service.d/nacu06-nomap.conf
#        our own drop-in next to the stock ones (written here; its text is kept
#        in this folder as navapp-dropin.made): the NAC navigation loads
#        libnacu06nomap.so (no "Area not mapped" on the cluster while our
#        picture is there; HIDE_UNMAPPED=1 in the config) and libnacu06nav.so
#        (the phone's maneuvers on the cluster's own navigation widget; TURNS=15
#        or 17) - each only when its setting asks for it, and only when the two
#        navigation libraries are a known pair (md5, NAC 44.07.33.32,
#        44.07.05.22, 44.06.44.22 or 44.02.16.52);
#        with neither it is removed and the navigation stays stock.
#      CarPlay (CARPLAY=1 in the config, the default; only with
#      CLUSTER_PICTURE=1 and only when the CarPlay receiver is the known one -
#      md5 of /usr/lib/cinemo/libNmeCarPlay.so, NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52):
#        /tmp/nacu06-cpalt      "on WORDS fps=N mfps=M win=A tq=B key=C": what
#                               our library in the CarPlay service reads when
#                               that service starts (WORDS: CARPLAY_PICTURE of
#                               the config without fps; empty = the part of
#                               SRC_FULL; N: CARPLAY_CLUSTER_FPS, M:
#                               CARPLAY_MAIN_FPS - no mfps with
#                               CARPLAY_MAIN_FPS=0; A, B, C: CARPLAY_CLUSTER_
#                               WINDOW, _TCP_KB, _CATCHUP_MS, 0 = that part off)
#        preload/oip-pi-dipo.service (in this folder): our part of the shared
#          LD_PRELOAD list of the CarPlay service - it loads libnacu06cpalt.so
#          (no order: any place in the list will do). The framework's
#          preload-sync.sh writes the one drop-in
#          (oip-pi-dipo.service.d/zz-nacu-preload.conf).
#        /etc/systemd/system/nacu06-cpdecoder.service + its link in
#          multi-user.target.wants: the decoder of the iPhone's picture.
#      With CARPLAY=0 (or CLUSTER_PICTURE not 1, or another receiver) none of
#      the three is there: the CarPlay service stays stock.
#      CarPlay manoeuvres (version 10; CARPLAY_TURNS=1 in the config, the
#      default; only with CLUSTER_PICTURE=1, with or without CARPLAY; only when
#      libiap.so and ipod-player are the known ones - md5, NAC 44.07.33.32,
#      44.07.05.22, 44.06.44.22 or 44.02.16.52 - and the navigation libraries too, as for TURNS; libiap.so
#      as stock or with the one byte of COVER_FRESH of feature 10, version 13):
#        /tmp/nacu06-cpturns    "on=1 delay=N": what our library in ipod-player
#                               (the NAC's program for an iPhone on the cable)
#                               reads when an iPhone is plugged in (N:
#                               CARPLAY_TURNS_DELAY_MS); a mark
#                               /tmp/nacu06-cpturns.rejected (an iPhone did not
#                               take our component) is removed: asked again
#        preload/mms-device-monitor.service (in this folder): our part of the
#          shared LD_PRELOAD list of the service that starts ipod-player for an
#          iPhone on the cable - it loads libnacu06cpturns.so (no order: any
#          place in the list will do). The framework's preload-sync.sh writes
#          the one drop-in (mms-device-monitor.service.d/zz-nacu-preload.conf).
#        the drop-in for the navigation loads libnacu06nav.so (with TURNS=0
#          too): our library writes the iPhone's manoeuvres into
#          /tmp/nacu06-turns, the file the link writes the phone's into.
#      With CARPLAY_TURNS=0 (or CLUSTER_PICTURE not 1, or other libraries)
#      neither is there: ipod-player stays stock. CarPlay without a cable
#      (feature 02) gets no manoeuvres: there the iPhone has no iAP2 talk with
#      the NAC once its session has started.
#      Early in the start (version 11; there unless CLUSTER_PICTURE is 0):
#        /etc/systemd/system/nacu06-early.service + its link in
#          basic.target.wants: runs this script with --early at second 3 of a
#          start. It decides by the same config and the same checks as the whole
#          run and writes the same files in /tmp - nacu06-mode,
#          nacu06-cluster-video and the keys for Android Auto, nacu06-cpalt and
#          nacu06-cpturns for CarPlay - and nothing else (its own words:
#          /tmp/nacu06-early.log). The boot hook comes to this feature only after
#          the ones before it (second 23 on the bench).
#          CarPlay: with CarPlay last on the screen and the iPhone in its socket
#          the iPhone's session has begun by then (second 17-21), and the iPhone
#          asks about the screens only when a session begins (issue 46).
#          Android Auto: the link leaves a phone's node alone for good when
#          nacu06-mode is not there at its first bulk transfer, and the stock
#          start brings the Android Auto service forward when a phone is in the
#          socket (read in the code; not seen on the bench).
#  - CLUSTER_PICTURE=0 in the config: the link alone - nacu06-mode is "link" (the
#      phone is not told about a cluster display), the two units and the drop-in
#      for the navigation are stopped and removed; the library stays in the
#      Android Auto service. For the search for what makes the NAC restart
#      (bench 23.11: our decoder next to the service's own one).
#      No maneuvers either (TURNS counts only with CLUSTER_PICTURE=1).
#  - CLUSTER_PICTURE=2 in the config: the phone sends its cluster picture and our
#      decoder decodes it, but nothing is drawn: the display program and the
#      drop-in for the navigation are stopped and removed. It tells the second
#      user of the hardware decoder from the drawing on the cluster.
#  - DISABLED: a file named DISABLED in this folder -> stops the programs,
#              removes those files, our parts and the files in /tmp (without
#              nacu06-mode a library that is still loaded leaves the phone's
#              node completely alone - at once, before the reboot).
# Independence: no stock or other feature's file is changed; only files with
# our own names are added and removed; the shared drop-in is written only by
# the framework. Feature 04 is the one exception: 04 and 06 both draw on the
# cluster, so the installers refuse the second of them.
# Our library reaches the Android Auto service - and the hook the navigation,
# the CarPlay library the CarPlay service, the CarPlay manoeuvre library
# mms-device-monitor and the ipod-player it starts - when that service starts:
# a reboot.
# Exit code: 0 when everything asked for is done, 1 otherwise (lines with !!).
# NACU_ROOT / NACU_TMP are only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
T=${NACU_TMP:-/tmp}
ID=06-aa-cluster-map
D=$R/opt/nac-unchained/features/$ID
SYSD=$R/etc/systemd/system
AAUNIT=oip-pi-androidauto.service
SHARED=$SYSD/$AAUNIT.d/zz-nacu-preload.conf
PART=$D/preload/$AAUNIT
ORDER=$D/preload-order/$AAUNIT
ORDER_N=10                                 # before feature 02 (50 when not set): "06 02"
USBLIB=/opt/nac-unchained/features/$ID/libnacu06usb.so      # as the Android Auto service sees it
SYNC=$R/opt/nac-unchained/preload-sync.sh
UNITS="nacu06-decoder.service nacu06-clustermap.service"
CPUNIT=oip-pi-dipo.service                 # the stock CarPlay service
CPSHARED=$SYSD/$CPUNIT.d/zz-nacu-preload.conf
CPPART=$D/preload/$CPUNIT
CPLIB=/opt/nac-unchained/features/$ID/libnacu06cpalt.so     # as the CarPlay service sees it
CPDECUNIT=nacu06-cpdecoder.service
CP_RECV=$R/usr/lib/cinemo/libNmeCarPlay.so
# the receivers our library was made for: NAC 44.07.33.32 (made and tested there; the same
# file in 44.07.05.22) and 44.06.44.22 (the same file in 44.02.16.52; only
# 11 bytes of Cinemo's version texts differ: the 31 places and 3 texts library 7 checks are the same bytes
# at the same places - tools/build-06cp.sh compares both files)
MD5S_RECV="f944a481571ccb373f229974fb779cc0 e57a4f9d929fcae6952f7523e10549dc"
CP_OK=$D/carplay-verified                  # "ls -l" of the receiver when its md5 was right
CPSWITCH=$T/nacu06-cpalt                   # what our library in the CarPlay service reads at its start
CP_NAMES="w h pw ph sx sy sw sh fps"          # fps: taken, but not used since version 7 (CARPLAY_CLUSTER_FPS)
# version 10: the CarPlay manoeuvres - our library in ipod-player (the NAC's iAP2 talk with an iPhone on the cable),
# which the stock service mms-device-monitor starts when an iPhone is plugged into the NAC's socket
CPTUNIT=mms-device-monitor.service
CPTSHARED=$SYSD/$CPTUNIT.d/zz-nacu-preload.conf
CPTPART=$D/preload/$CPTUNIT
CPTLIB=/opt/nac-unchained/features/$ID/libnacu06cpturns.so  # as ipod-player sees it
IAP_LIB=$R/usr/lib/libiap.so
IAP_PLAYER=$R/usr/bin/ipod-player
# the pairs "libiap:ipod-player" our library was made for: NAC 44.07.33.32 (made and tested there), 44.06.44.22,
# 44.07.05.22 and 44.02.16.52
# (libiap: the same bytes at every place the library steps in - its self test in tools/build-06cpt.sh compares them;
# ipod-player: the same code, only its build time and a checksum differ)
# version 13: and the same pairs with COVER_FRESH=1 of feature 10 - one byte of libiap.so, 0x8694 (the current cover of
# an iPhone), at none of the places our library reads or steps in: tests/cpturns-fresh-test.sh compares those files too
IAP_MD5S="c3030c073c98c469413db80498e0ca38:b68c01571dcec7276be595602099341c e3cd8b90f4524439bc3ccaf924275fd2:4ca7fe2a3eb764ceeefadf3fce0172de b3870005c4dcb9afabd06f0f1a6e8ef4:b68c01571dcec7276be595602099341c 2d43fbad0b33d01a09ad3538fac517b7:4ca7fe2a3eb764ceeefadf3fce0172de 346c6fb60266216ecba234af661b187c:b68c01571dcec7276be595602099341c 2c66f86999b6e14c10c47570c1b4aafe:1a11a5870574817fa14ed84f52ea93bb e18e3227fd6788da1f293241752f423b:b68c01571dcec7276be595602099341c abac3ae32f9d22cf0276c2b8871de7b9:1a11a5870574817fa14ed84f52ea93bb"
IAP_OK=$D/cpturns-verified                 # "ls -l" of the two when their md5 was right
CPTSWITCH=$T/nacu06-cpturns                # what our library in ipod-player reads when an iPhone is plugged in
CPTREJ=$T/nacu06-cpturns.rejected          # written by that library when the iPhone did not take our component
EARLYUNIT=nacu06-early.service             # version 11: this script with --early in the first seconds of a start
EARLYDIR=$SYSD/basic.target.wants          # its link (the framework's own is there too)
EARLYLOG=$T/nacu06-early.log               # what it said (the unit writes it)
UPTIME=$R/proc/uptime
[ -r "$UPTIME" ] || UPTIME=/proc/uptime
EARLY=0; [ "$1" = "--early" ] && EARLY=1
NEW=.new; [ "$EARLY" = 1 ] && NEW=.early   # half-written files: the boot hook may run at the same time
WANTSDIR=$SYSD/multi-user.target.wants
MADE_WANTS=$D/made-wants-dir               # we made multi-user.target.wants (the stock NAC has it)
NAVDROPDIR=$SYSD/navapp.service.d
NAVDROP=$NAVDROPDIR/nacu06-nomap.conf
MADE_NAVDIR=$D/made-navdropin-dir          # ... and navapp.service.d (the stock NAC has it)
NAV_AFW=$R/usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0
NAV_LOGIC=$R/usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0
# the pairs "libAfwNavExport:libNavigationAppLogicLib" the hooks were made for: NAC 44.07.33.32 (made and
# tested there), 44.06.44.22 (other numbers of the signals - libnacu06nomap.so has both - the same logic),
# 44.07.05.22 (the numbers of 44.07.33.32) and 44.02.16.52 (those of 44.06.44.22)
NAV_MD5S="17660b0deb6e9508039bb94ce841ec92:466f047bce460465b91eb0a34a732bd7 05126425ceeee826524617b7554b2f73:e940611bc8a16904625422ebfbdbeb7f eca231ee98f55775a4e8aa3ad0a3449a:6e433de012e5cd72d688daf6f9015017 3bdc604a68f645c76fc54886d1dc96f3:c55156cc78c247c71dc22fb9ab1939a2"
NAV_OK=$D/nomap-verified                   # "ls -l" of the two libraries when their md5 was right
NAVMADE=$D/navapp-dropin.made              # the text of our drop-in for the navigation, as written last
NOMAPLIB=/opt/nac-unchained/features/$ID/libnacu06nomap.so   # as the navigation sees them
NAVLIB=/opt/nac-unchained/features/$ID/libnacu06nav.so
TURNSFILE=$T/nacu06-turns                  # the link's command file for libnacu06nav.so (written by the link)
MODE=$T/nacu06-mode
MODE_WORDS="link cluster nofile"
VIDEO=$T/nacu06-cluster-video
VIDEO_NAMES="width_margin height_margin density theme inset_top inset_bottom inset_left inset_right ui stable_top stable_bottom stable_left stable_right"
KEYS="nacu06-ca.crt nacu06-ca.key nacu06-leaf.key"
FLAG=$T/nacu06-nomap
changed=0; FAILS=0

say() { echo "$ID: $*"; }
fail() { echo "$ID: !! $*"; FAILS=$((FAILS + 1)); }
rw() { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }
uptime_s() { up_s=0; read -r up_s up_r < "$UPTIME" 2>/dev/null; echo "$up_s"; }      # seconds since the NAC started
present() { if [ -e "$1" ] || [ -L "$1" ]; then echo present; else echo absent; fi; }
put() {   # put <source> <target> <mode>: whole or not at all - a new file next to it, compared, then swapped in
    cmp -s "$1" "$2" 2>/dev/null && return 0
    rw; pu_n=$2.nacu06-new
    if cp "$1" "$pu_n" 2>/dev/null && cmp -s "$1" "$pu_n" && chmod "$3" "$pu_n" && mv -f "$pu_n" "$2"; then say "installed $2"
    else rm -f "$pu_n"; fail "cannot install $2"; fi
}
video_ok() {    # WORDS: every word "name=number" with a name the library knows (the library checks the numbers)
    set -f      # no file names from a "*"
    vo=0
    for vw in $1; do
        vn=${vw%%=*}; vv=${vw#*=}
        if [ "$vn" = "$vw" ]; then vo=1; break; fi
        case " $VIDEO_NAMES " in *" $vn "*) ;; *) vo=1; break ;; esac
        case "$vv" in ''|*[!0-9]*) vo=1; break ;; esac
    done
    set +f
    [ "$vo" = 0 ]
}
tmp_put() {     # tmp_put <text> <file>: a small file in /tmp the service's user can read; written only when it differs
    [ -f "$2" ] && [ "$(cat "$2" 2>/dev/null)" = "$1" ] && return 0
    if echo "$1" > "$2$NEW" && chmod 644 "$2$NEW" && mv -f "$2$NEW" "$2"; then return 0; fi
    rm -f "$2$NEW"
    fail "cannot write $2"
    return 1
}
runtime_on() {  # what our library reads when a phone session begins
    tmp_put "$MODE_WORDS" "$MODE"
    if [ -z "$PICTURE" ]; then
        rm -f "$VIDEO"                                  # no words: the whole 800x480 frame
    elif video_ok "$PICTURE"; then
        tmp_put "$PICTURE" "$VIDEO"
    else
        rm -f "$VIDEO"
        fail "PICTURE in $D/config is not words name=number with the names: $VIDEO_NAMES - the phone draws the whole 800x480 frame"
    fi
    for k in $KEYS; do
        if [ ! -s "$D/keys/$k" ]; then fail "$D/keys/$k is missing - run install.sh again (without our keys Android Auto works as stock, with no cluster picture)"; continue; fi
        cmp -s "$D/keys/$k" "$T/$k" 2>/dev/null && continue
        if cp "$D/keys/$k" "$T/$k$NEW" 2>/dev/null && chmod 644 "$T/$k$NEW" && mv -f "$T/$k$NEW" "$T/$k"; then :
        else rm -f "${T:?}/$k$NEW"; fail "cannot write $T/$k"; fi
    done
}
runtime_off() {
    rm -f "$MODE" "$VIDEO" "$FLAG" "$TURNSFILE" "$CPSWITCH" "$CPTSWITCH" "$CPTREJ" "$TURNSFILE.cpt"
    for k in $KEYS; do rm -f "$T/$k"; done
}
nav_known() {  # are the navigation libraries the ones the hook was made for?
    [ -f "$NAV_AFW" ] && [ -f "$NAV_LOGIC" ] || return 1
    sig=$(ls -l "$NAV_AFW" "$NAV_LOGIC" 2>/dev/null)
    # checked before and neither size nor time changed since: no md5 of 13 MB at every boot
    [ -f "$NAV_OK" ] && [ "$(cat "$NAV_OK" 2>/dev/null)" = "$sig" ] && return 0
    case " $NAV_MD5S " in
        *" $(md5sum "$NAV_AFW" 2>/dev/null | cut -c1-32):$(md5sum "$NAV_LOGIC" 2>/dev/null | cut -c1-32) "*) ;;
        *) return 1 ;;
    esac
    [ "$EARLY" = 1 ] || echo "$sig" > "$NAV_OK" 2>/dev/null       # --early writes only in /tmp
    return 0
}
cp_known() {   # is the CarPlay receiver the one our library was made for (and is there a CarPlay service)?
    [ -f "$CP_RECV" ] || return 1
    [ -f "$SYSD/$CPUNIT" ] || [ -f "$R/lib/systemd/system/$CPUNIT" ] || return 1
    cp_sig=$(ls -l "$CP_RECV" 2>/dev/null)
    # checked before and neither size nor time changed since: no md5 at every boot
    [ -f "$CP_OK" ] && [ "$(cat "$CP_OK" 2>/dev/null)" = "$cp_sig" ] && return 0
    case " $MD5S_RECV " in
        *" $(md5sum "$CP_RECV" 2>/dev/null | cut -c1-32) "*) ;;
        *) return 1 ;;
    esac
    [ "$EARLY" = 1 ] || echo "$cp_sig" > "$CP_OK" 2>/dev/null
    return 0
}
iap_known() {  # version 10: are libiap.so and ipod-player the ones our manoeuvre library was made for (and is there their service)?
    [ -f "$IAP_LIB" ] && [ -f "$IAP_PLAYER" ] || return 1
    [ -f "$SYSD/$CPTUNIT" ] || [ -f "$R/lib/systemd/system/$CPTUNIT" ] || return 1
    ik_sig=$(ls -l "$IAP_LIB" "$IAP_PLAYER" 2>/dev/null)
    # checked before and neither size nor time changed since: no md5 at every boot
    [ -f "$IAP_OK" ] && [ "$(cat "$IAP_OK" 2>/dev/null)" = "$ik_sig" ] && return 0
    case " $IAP_MD5S " in
        *" $(md5sum "$IAP_LIB" 2>/dev/null | cut -c1-32):$(md5sum "$IAP_PLAYER" 2>/dev/null | cut -c1-32) "*) ;;
        *) return 1 ;;
    esac
    [ "$EARLY" = 1 ] || echo "$ik_sig" > "$IAP_OK" 2>/dev/null
    return 0
}
cp_words_ok() { # WORDS: every word "name=number" with a name our CarPlay library knows (the library checks the numbers)
    set -f      # no file names from a "*"
    cw=0
    for cw_w in $1; do
        cw_n=${cw_w%%=*}; cw_v=${cw_w#*=}
        if [ "$cw_n" = "$cw_w" ]; then cw=1; break; fi
        case " $CP_NAMES " in *" $cw_n "*) ;; *) cw=1; break ;; esac
        case "$cw_v" in ''|*[!0-9]*) cw=1; break ;; esac
    done
    set +f
    [ "$cw" = 0 ]
}
cp_nofps() {    # cp_nofps WORDS: CP_WORDS = WORDS without fps=N - the cluster's pictures a second are
                # CARPLAY_CLUSTER_FPS since version 7; CP_FPSWORD=1 when there was such a word
    set -f      # no file names from a "*"
    CP_WORDS=""; CP_FPSWORD=0
    for cn_w in $1; do
        case "$cn_w" in fps=*) CP_FPSWORD=1 ;; *) CP_WORDS="$CP_WORDS${CP_WORDS:+ }$cn_w" ;; esac
    done
    set +f
}
# CARPLAY_CLUSTER_FPS and CARPLAY_MAIN_FPS of the config: pictures a second 1...60 - at most two digits,
# no zero in front (CARPLAY_MAIN_FPS=0 is checked before)
fps_ok() {
    case "$1" in ''|0*|*[!0-9]*|???*) return 1 ;; esac
    [ "$1" -le 60 ]
}
# version 9: CARPLAY_CLUSTER_WINDOW, CARPLAY_CLUSTER_TCP_KB and CARPLAY_CLUSTER_CATCHUP_MS - 0 (that part
# off) or a number MIN...MAX: at most five digits, no zero in front
lag_ok() {      # lag_ok VALUE MIN MAX
    case "$1" in 0) return 0 ;; ''|0*|*[!0-9]*|??????*) return 1 ;; esac
    [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]
}
lag_word() {    # lag_word VALUE MIN MAX DEFAULT: LW = VALUE when it is right, else DEFAULT and LW_BAD=1
    LW_BAD=0; LW=$1
    lag_ok "$1" "$2" "$3" || { LW=$4; LW_BAD=1; }
}
lag_status() {  # lag_status NAME VALUE MIN MAX DEFAULT: what --status says of one of them
    lag_word "$2" "$3" "$4" "$5"
    if [ "$LW_BAD" = 1 ]; then ls_t="\"$2\" (not 0 or a number $3...$4: $5 is used)"
    elif [ "$LW" = 0 ]; then ls_t="0 (off)"
    else ls_t=$LW; fi
    grep -q "^$1=" "$D/config" 2>/dev/null || ls_t="$ls_t (the line is not in the config: the default)"
    printf '%s=%s' "$1" "$ls_t"
}
cp_src() {      # "X,Y,WIDTH,HEIGHT" (SRC_FULL) -> the words for the seen part; nothing when it is not four numbers
    case "$1" in ''|*[!0-9,]*) return 1 ;; esac
    cs_ifs=$IFS; IFS=,
    # shellcheck disable=SC2086
    set -- $1
    IFS=$cs_ifs
    [ $# = 4 ] && [ -n "$1" ] && [ -n "$2" ] && [ -n "$3" ] && [ -n "$4" ] || return 1
    echo "sx=$1 sy=$2 sw=$3 sh=$4"
}
cppart_on() {  # our part of the shared LD_PRELOAD list of the CarPlay service (no order of its own)
    if [ ! -f "$CPPART" ] || [ "$(cat "$CPPART")" != "$CPLIB" ]; then
        if mkdir -p "$D/preload" && echo "$CPLIB" > "$CPPART"; then say "our part of the shared LD_PRELOAD list of the CarPlay service: $CPPART"
        else fail "cannot write $CPPART"; fi
    fi
}
cppart_off() {
    if [ -e "$CPPART" ]; then
        rm -f "$CPPART"
        if [ -e "$CPPART" ]; then fail "cannot remove $CPPART"; else say "our part of the shared LD_PRELOAD list of the CarPlay service removed"; fi
    fi
    rmdir "$D/preload" 2>/dev/null
    return 0
}
cptpart_on() { # version 10: our part of the shared LD_PRELOAD list of mms-device-monitor (no order of its own)
    if [ ! -f "$CPTPART" ] || [ "$(cat "$CPTPART")" != "$CPTLIB" ]; then
        if mkdir -p "$D/preload" && echo "$CPTLIB" > "$CPTPART"; then say "our part of the shared LD_PRELOAD list of mms-device-monitor (the CarPlay manoeuvres): $CPTPART"
        else fail "cannot write $CPTPART"; fi
    fi
}
cptpart_off() {
    if [ -e "$CPTPART" ]; then
        rm -f "$CPTPART"
        if [ -e "$CPTPART" ]; then fail "cannot remove $CPTPART"; else say "our part of the shared LD_PRELOAD list of mms-device-monitor removed"; fi
    fi
    rmdir "$D/preload" 2>/dev/null
    return 0
}
drop_dir() {   # drop_dir <folder> <marker>: only a folder this feature made, and only when empty
    [ -e "$2" ] || return 0
    if [ ! -d "$1" ]; then
        rm -f "$2"
    elif [ -z "$(ls -A "$1" 2>/dev/null)" ]; then
        rw
        if rmdir "$1"; then rm -f "$2"; say "removed $1 (made by this feature, now empty)"
        else fail "cannot remove $1 (made by this feature, now empty)"; fi
    fi
}
nomap_off() {  # our drop-in for the navigation away, and the flag (without it the hook changes nothing)
    if [ -e "$NAVDROP" ] || [ -L "$NAVDROP" ]; then
        rw; rm -f "$NAVDROP"
        if [ -e "$NAVDROP" ] || [ -L "$NAVDROP" ]; then fail "cannot remove $NAVDROP"
        else say "removed $NAVDROP (the navigation is stock again after a reboot)"; fi
    fi
    drop_dir "$NAVDROPDIR" "$MADE_NAVDIR"
    rm -f "$FLAG" "$NAVMADE"
}
navdrop_on() {  # navdrop_on <libraries, as the navigation sees them>: our drop-in for the navigation with exactly these
    nd_text="# NAC UNCHAINED - 06 AA Proxy Cluster Map (feature 06-aa-cluster-map)
# A drop-in of our own for navapp.service (the NAC navigation), next to the
# stock navapp-patch.conf and restrict.conf (which stay untouched). Written by
# feature-apply.sh of this feature from its config:
#   libnacu06nomap.so (HIDE_UNMAPPED=1)  no \"Area not mapped\" on the cluster
#                                        while our picture is drawn there
#   libnacu06nav.so   (TURNS=15 or 17,   the phone's maneuvers on the cluster's
#                     CARPLAY_TURNS=1)   own navigation widget (the iPhone's too)
# Only for the navigation libraries of NAC 44.07.33.32, 44.07.05.22,
# 44.06.44.22 and 44.02.16.52. Removed again by
# uninstall.sh / DISABLED / the settings. Takes effect when the navigation
# starts (reboot). A library that is missing is only skipped by the loader.
[Service]
Environment=\"LD_PRELOAD=$1\""
    if [ ! -f "$NAVMADE" ] || [ "$(cat "$NAVMADE" 2>/dev/null)" != "$nd_text" ]; then
        if echo "$nd_text" > "$NAVMADE.new" && mv -f "$NAVMADE.new" "$NAVMADE"; then :
        else rm -f "$NAVMADE.new"; fail "cannot write $NAVMADE"; return 1; fi
    fi
    if [ ! -d "$NAVDROPDIR" ]; then
        rw; touch "$MADE_NAVDIR" && mkdir -p "$NAVDROPDIR" || { rm -f "$MADE_NAVDIR"; fail "cannot make $NAVDROPDIR"; }
    fi
    [ -d "$NAVDROPDIR" ] && put "$NAVMADE" "$NAVDROP" 644
}
part_on() {    # our part of the shared LD_PRELOAD list of the Android Auto service, and its place in it
    if [ ! -f "$PART" ] || [ "$(cat "$PART")" != "$USBLIB" ]; then
        if mkdir -p "$D/preload" && echo "$USBLIB" > "$PART"; then say "our part of the shared LD_PRELOAD list: $PART"
        else fail "cannot write $PART"; fi
    fi
    if [ ! -f "$ORDER" ] || [ "$(cat "$ORDER")" != "$ORDER_N" ]; then
        if mkdir -p "$D/preload-order" && echo "$ORDER_N" > "$ORDER"; then say "its order in the list: $ORDER_N (before feature 02)"
        else fail "cannot write $ORDER"; fi
    fi
}
part_off() {
    if [ -e "$PART" ]; then
        rm -f "$PART"
        if [ -e "$PART" ]; then fail "cannot remove $PART"; else say "our part of the shared LD_PRELOAD list removed"; fi
    fi
    rm -f "$ORDER"
    rmdir "$D/preload" "$D/preload-order" 2>/dev/null
    return 0
}
sync_list() {  # the framework writes the shared drop-in from the parts of all features
    if [ -f "$SYNC" ]; then
        sh "$SYNC" || fail "the shared LD_PRELOAD list could not be written (the lines with !! above)"
    elif [ -e "$D/DISABLED" ] && ! grep -qF "$USBLIB" "$SHARED" 2>/dev/null && ! grep -qF "$CPLIB" "$CPSHARED" 2>/dev/null &&
         ! grep -qF "$CPTLIB" "$CPTSHARED" 2>/dev/null; then
        :   # switching off with no framework there (an uninstall when nothing is installed): no list names our libraries
    else
        fail "the framework's $SYNC is missing - run install.sh of this feature again"
    fi
}
units_off() {  # units_off <why> <unit>...: stopped (the cluster goes back to the NAC map now), units and links away
    uo_why=$1; shift
    for u in "$@"; do
        if [ -e "$SYSD/$u" ] || [ -L "$WANTSDIR/$u" ] || [ -e "$WANTSDIR/$u" ]; then
            systemctl stop "$u" 2>/dev/null
        fi
        for f in "$WANTSDIR/$u" "$EARLYDIR/$u" "$SYSD/$u"; do     # EARLYDIR: only EARLYUNIT has its link there
            [ -e "$f" ] || [ -L "$f" ] || continue
            rw; rm -f "$f"
            if [ -e "$f" ] || [ -L "$f" ]; then fail "cannot remove $f"; else say "$uo_why - removed $f"; fi
        done
    done
}
mode_decide() { # what the link is told when a phone's session begins: MODE_WORDS, and TURNS_ON (the phone's maneuvers)
    [ "$CLUSTER_PICTURE" = 0 ] && MODE_WORDS="link"     # the link alone: the phone is not told about a cluster display
    # ---- the phone's maneuvers on the cluster's own navigation widget (TURNS): the link gets its word only when the
    # hook that draws them can be loaded into the navigation - otherwise the phone would be told of a widget nobody fills
    TURNS_ON=0
    case "$TURNS" in
        0) ;;
        15|17)
            if [ "$CLUSTER_PICTURE" != 1 ]; then :      # the link alone / decoded but not drawn: no maneuvers either
            elif [ ! -f "$D/libnacu06nav.so" ]; then fail "$D/libnacu06nav.so is missing - run install.sh again (no maneuvers on the cluster until then)"
            elif nav_known; then TURNS_ON=$TURNS
            else fail "the navigation libraries are not known ones (NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52) - no maneuvers on the cluster (TURNS=0 in the config ends this message)"
            fi ;;
        *) fail "TURNS in $D/config must be 0, 15 or 17 (it is \"$TURNS\") - no maneuvers on the cluster" ;;
    esac
    [ "$TURNS_ON" = 15 ] && MODE_WORDS="$MODE_WORDS turns"
    [ "$TURNS_ON" = 17 ] && MODE_WORDS="$MODE_WORDS turns17"
    return 0
}
cp_decide() {   # the map of the iPhone on the cluster (CARPLAY): CP_ON, and CP_TEXT = the words for our library
    # Our library goes into the CarPlay service only when everything that shows its pictures is there and the
    # receiver is the known one - otherwise the iPhone would be told of a screen nobody shows (or a receiver we
    # do not know would be touched)
    CP_ON=0
    case "$CARPLAY" in
        0) ;;
        1)
            if [ "$CLUSTER_PICTURE" != 1 ]; then :      # the link alone / decoded but not drawn: no CarPlay map either
            elif [ ! -f "$D/libnacu06cpalt.so" ] || [ ! -f "$D/nacu06-cpdec" ] || [ ! -f "$D/$CPDECUNIT" ]; then
                fail "$D/libnacu06cpalt.so, nacu06-cpdec or $CPDECUNIT is missing - run install.sh again (no CarPlay map on the cluster until then)"
            elif cp_known; then CP_ON=1
            else fail "the CarPlay receiver is not a known one (NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52) - no CarPlay map on the cluster, the CarPlay service stays stock (CARPLAY=0 in the config ends this message)"
            fi ;;
        *) fail "CARPLAY in $D/config must be 0 or 1 (it is \"$CARPLAY\") - no CarPlay map on the cluster" ;;
    esac
    if [ "$CP_ON" = 1 ]; then
        CP_WORDS=""
        if [ -n "$CARPLAY_PICTURE" ]; then
            if cp_words_ok "$CARPLAY_PICTURE"; then
                cp_nofps "$CARPLAY_PICTURE"
                [ "$CP_FPSWORD" = 1 ] && say "fps in CARPLAY_PICTURE is not used (since version 7 of feature-apply.sh) - the cluster's pictures a second are CARPLAY_CLUSTER_FPS"
            else fail "CARPLAY_PICTURE in $D/config is not words name=number with the names: $CP_NAMES - the part of SRC_FULL is used"; fi
        fi
        [ -n "$CP_WORDS" ] || CP_WORDS=$(cp_src "$SRC_FULL")
        # the pictures a second as the iPhone is told: the cluster's always, the main screen's unless it is 0
        if fps_ok "$CARPLAY_CLUSTER_FPS"; then CP_CF=$CARPLAY_CLUSTER_FPS
        else CP_CF=15; fail "CARPLAY_CLUSTER_FPS in $D/config must be a number 1...60 (it is \"$CARPLAY_CLUSTER_FPS\") - 15 is used"; fi
        CP_MF=""
        if [ "$CARPLAY_MAIN_FPS" = 0 ]; then :          # the main screen as the receiver tells it (30)
        elif fps_ok "$CARPLAY_MAIN_FPS"; then CP_MF=$CARPLAY_MAIN_FPS
        else CP_MF=25; fail "CARPLAY_MAIN_FPS in $D/config must be 0 or a number 1...60 (it is \"$CARPLAY_MAIN_FPS\") - 25 is used"; fi
        # how far the map on the cluster may fall behind the iPhone (version 9): A - the window to the decoder and
        # the room of the stream, B - the catch-up with a key picture; 0 = that part off
        lag_word "$CARPLAY_CLUSTER_WINDOW" 1 32 2; CP_WIN=$LW
        [ "$LW_BAD" = 1 ] && fail "CARPLAY_CLUSTER_WINDOW in $D/config must be 0 or a number 1...32 (it is \"$CARPLAY_CLUSTER_WINDOW\") - 2 is used"
        lag_word "$CARPLAY_CLUSTER_TCP_KB" 16 4096 32; CP_TQ=$LW
        [ "$LW_BAD" = 1 ] && fail "CARPLAY_CLUSTER_TCP_KB in $D/config must be 0 or a number 16...4096 (it is \"$CARPLAY_CLUSTER_TCP_KB\") - 32 is used"
        lag_word "$CARPLAY_CLUSTER_CATCHUP_MS" 200 10000 700; CP_KEY=$LW
        [ "$LW_BAD" = 1 ] && fail "CARPLAY_CLUSTER_CATCHUP_MS in $D/config must be 0 or a number 200...10000 (it is \"$CARPLAY_CLUSTER_CATCHUP_MS\") - 700 is used"
        CP_TEXT="on${CP_WORDS:+ $CP_WORDS} fps=$CP_CF${CP_MF:+ mfps=$CP_MF} win=$CP_WIN tq=$CP_TQ key=$CP_KEY"
    fi
}
cpt_decide() {  # version 10: the iPhone's manoeuvres on the cluster's own navigation widget (CARPLAY_TURNS): CPT_ON, CPT_TEXT
    # Our library goes into ipod-player (through mms-device-monitor) only when the hook that draws them can be
    # loaded into the navigation and libiap.so and ipod-player are the known ones - otherwise the iPhone would be
    # asked for a route nobody shows (or a library we do not know would be touched). With or without CARPLAY (the map).
    CPT_ON=0
    case "$CARPLAY_TURNS" in
        0) ;;
        1)
            if [ "$CLUSTER_PICTURE" != 1 ]; then :      # the link alone / decoded but not drawn: no manoeuvres either
            elif [ ! -f "$D/libnacu06cpturns.so" ] || [ ! -f "$D/libnacu06nav.so" ]; then
                fail "$D/libnacu06cpturns.so or libnacu06nav.so is missing - run install.sh again (no CarPlay manoeuvres on the cluster until then)"
            elif ! nav_known; then
                fail "the navigation libraries are not known ones (NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52) - no CarPlay manoeuvres on the cluster (CARPLAY_TURNS=0 in the config ends this message)"
            elif iap_known; then CPT_ON=1
            else fail "libiap.so or ipod-player is not a known one (NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52), or there is no $CPTUNIT - no CarPlay manoeuvres on the cluster, ipod-player stays stock (CARPLAY_TURNS=0 in the config ends this message)"
            fi ;;
        *) fail "CARPLAY_TURNS in $D/config must be 0 or 1 (it is \"$CARPLAY_TURNS\") - no CarPlay manoeuvres on the cluster" ;;
    esac
    if [ "$CPT_ON" = 1 ]; then
        lag_word "$CARPLAY_TURNS_DELAY_MS" 1 30000 8000; CPT_DELAY=$LW
        [ "$LW_BAD" = 1 ] && fail "CARPLAY_TURNS_DELAY_MS in $D/config must be a number 0...30000 (it is \"$CARPLAY_TURNS_DELAY_MS\") - 8000 is used"
        CPT_TEXT="on=1 delay=$CPT_DELAY"
    fi
}
first_lib() { sed -n 's/^Environment="LD_PRELOAD=\([^ "]*\).*$/\1/p' "$SHARED" 2>/dev/null; }
# FULL_HEIGHT of the config: an even number 16...480 - at most three digits,
# no zero in front (the shells do not agree on what such a number is).
# The same lines are in cluster-run.sh, which hands the number to the display program.
full_height_ok() {
    case "$1" in ''|0*|*[!0-9]*|????*) return 1 ;; esac
    case "$1" in *[02468]) ;; *) return 1 ;; esac
    [ "$1" -ge 16 ] && [ "$1" -le 480 ]
}

PICTURE=""; SRC_FULL=0,62,800,354; SRC_WINDOW=120,80,560,342; ONLY_OFF_SCREEN=0; HIDE_UNMAPPED=1; EXTRA=""; CLUSTER_PICTURE=1; TURNS=17
CARPLAY=1; CARPLAY_PICTURE=""; FULL_HEIGHT=354
CARPLAY_CLUSTER_FPS=15; CARPLAY_MAIN_FPS=25       # version 7; a config of an older package has no such lines
CARPLAY_CLUSTER_WINDOW=2; CARPLAY_CLUSTER_TCP_KB=32; CARPLAY_CLUSTER_CATCHUP_MS=700   # version 9, as those
CARPLAY_TURNS=1; CARPLAY_TURNS_DELAY_MS=8000      # version 10, as those
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows

if [ "$1" = "--status" ]; then
    say "state: $([ -e "$D/DISABLED" ] && echo "DISABLED (switched off)" || echo "on")$([ "$CLUSTER_PICTURE" = 0 ] && echo "; CLUSTER_PICTURE=0 - the link alone: no decoder, no display program, no navigation hook")$([ "$CLUSTER_PICTURE" = 2 ] && echo "; CLUSTER_PICTURE=2 - decoded but not drawn: no display program, no navigation hook")"
    say "  config: PICTURE=\"$PICTURE\" SRC_FULL=$SRC_FULL FULL_HEIGHT=$FULL_HEIGHT SRC_WINDOW=$SRC_WINDOW ONLY_OFF_SCREEN=$ONLY_OFF_SCREEN HIDE_UNMAPPED=$HIDE_UNMAPPED TURNS=$TURNS EXTRA=\"$EXTRA\" ($D/config)"
    if full_height_ok "$FULL_HEIGHT"; then
        [ "$FULL_HEIGHT" -eq 354 ] || say "  full view: FULL_HEIGHT=$FULL_HEIGHT - the picture takes $FULL_HEIGHT rows of the cluster's frame (354 without the setting)"
    else say "  full view: FULL_HEIGHT=$FULL_HEIGHT is not an even number 16...480 - taken as 354"; fi
    case "$TURNS" in
        0)  say "  maneuvers: TURNS=0 - the phone's maneuvers are not shown on the cluster's navigation widget" ;;
        15) say "  maneuvers: TURNS=15 - on the cluster's navigation widget, the phone is asked as the NAC's library asks (protocol 1.5: the arrow, the distance, the road)" ;;
        17) say "  maneuvers: TURNS=17 - on the cluster's navigation widget, the phone is told protocol 1.7 (also lanes and the arrival line with Google Maps)" ;;
        *)  say "  maneuvers: TURNS=$TURNS is not 0, 15 or 17 - taken as 0" ;;
    esac
    if [ -f "$SHARED" ] && grep -qF "$USBLIB" "$SHARED"; then
        if [ "$(first_lib)" = "$USBLIB" ]; then sh_t="in it, first"; else sh_t="in it, but NOT first (sh $D/feature-apply.sh puts it right)"; fi
    else sh_t="NOT in it"; fi
    say "  link library: our part $PART: $(present "$PART"), order $(cat "$ORDER" 2>/dev/null || echo "not set"); the shared drop-in $SHARED: $(present "$SHARED"), our library $sh_t"
    say "  in $T for the next phone session: mode \"$(cat "$MODE" 2>/dev/null)\"; picture \"$(cat "$VIDEO" 2>/dev/null)\"; our keys: $(for k in $KEYS; do [ -s "$T/$k" ] && printf 'yes ' || printf 'NO '; done)(kept in $D/keys: $(for k in $KEYS; do [ -s "$D/keys/$k" ] && printf 'yes ' || printf 'NO '; done))"
    for u in $UNITS; do
        say "  unit $SYSD/$u: $(present "$SYSD/$u"), enabled: $(present "$WANTSDIR/$u")"
    done
    say "  program files: $(present "$D/libnacu06usb.so") / $(present "$D/libnacu06dec.so") / $(present "$D/nacu06-clustermap") / $(present "$D/libnacu06nomap.so") / $(present "$D/libnacu06nav.so")"
    if [ "$HIDE_UNMAPPED" = 1 ] || [ "$TURNS" = 15 ] || [ "$TURNS" = 17 ] || [ "$CARPLAY_TURNS" = 1 ] || [ -e "$NAVDROP" ]; then
        say "  navigation drop-in (no \"Area not mapped\" over our picture; the maneuvers)  $NAVDROP: $(present "$NAVDROP")$([ -f "$NAVDROP" ] && echo ", it loads: $(sed -n 's/^Environment="LD_PRELOAD=\(.*\)"$/\1/p' "$NAVDROP" | sed "s|/opt/nac-unchained/features/$ID/||g")")"
    else
        say "  navigation hooks: switched off in the config (HIDE_UNMAPPED=$HIDE_UNMAPPED, TURNS=$TURNS, CARPLAY_TURNS=$CARPLAY_TURNS), the drop-in is not there"
    fi
    case "$CARPLAY" in
        0) say "  CarPlay: CARPLAY=0 - the CarPlay service stays stock, no map of the iPhone on the cluster" ;;
        1) if [ "$CLUSTER_PICTURE" = 1 ]; then say "  CarPlay: CARPLAY=1 - the map of the iPhone on the cluster (CARPLAY_PICTURE=\"$CARPLAY_PICTURE\"$([ -z "$CARPLAY_PICTURE" ] && echo ": the seen part is SRC_FULL"))"
           else say "  CarPlay: CARPLAY=1, but CLUSTER_PICTURE=$CLUSTER_PICTURE - nothing is drawn on the cluster, the CarPlay service stays stock"; fi ;;
        *) say "  CarPlay: CARPLAY=$CARPLAY is not 0 or 1 - taken as 0" ;;
    esac
    if [ "$CARPLAY" = 1 ] && [ "$CLUSTER_PICTURE" = 1 ]; then
        if fps_ok "$CARPLAY_CLUSTER_FPS"; then st_c=$CARPLAY_CLUSTER_FPS; else st_c="\"$CARPLAY_CLUSTER_FPS\" (not a number 1...60: 15 is used)"; fi
        grep -q '^CARPLAY_CLUSTER_FPS=' "$D/config" 2>/dev/null || st_c="$st_c (the line is not in the config: the default)"
        if [ "$CARPLAY_MAIN_FPS" = 0 ]; then st_m="0 (as the receiver tells it: 30)"
        elif fps_ok "$CARPLAY_MAIN_FPS"; then st_m=$CARPLAY_MAIN_FPS
        else st_m="\"$CARPLAY_MAIN_FPS\" (not 0 or a number 1...60: 25 is used)"; fi
        grep -q '^CARPLAY_MAIN_FPS=' "$D/config" 2>/dev/null || st_m="$st_m (the line is not in the config: the default)"
        say "  CarPlay pictures a second at most, as the iPhone is told: the cluster CARPLAY_CLUSTER_FPS=$st_c, the main screen CARPLAY_MAIN_FPS=$st_m"
        say "  CarPlay map on the cluster kept close to the iPhone - A (the window to the decoder, the room of the stream): $(lag_status CARPLAY_CLUSTER_WINDOW "$CARPLAY_CLUSTER_WINDOW" 1 32 2), $(lag_status CARPLAY_CLUSTER_TCP_KB "$CARPLAY_CLUSTER_TCP_KB" 16 4096 32); B (the catch-up): $(lag_status CARPLAY_CLUSTER_CATCHUP_MS "$CARPLAY_CLUSTER_CATCHUP_MS" 200 10000 700)"
    fi
    if [ -f "$CPSHARED" ] && grep -qF "$CPLIB" "$CPSHARED"; then cp_t="in it"; else cp_t="NOT in it"; fi
    say "  CarPlay library: our part $CPPART: $(present "$CPPART"); the shared drop-in $CPSHARED: $(present "$CPSHARED"), our library $cp_t; in $T for the CarPlay service: \"$(cat "$CPSWITCH" 2>/dev/null)\""
    say "  CarPlay decoder: unit $SYSD/$CPDECUNIT: $(present "$SYSD/$CPDECUNIT"), enabled: $(present "$WANTSDIR/$CPDECUNIT"); files: $(present "$D/libnacu06cpalt.so") / $(present "$D/nacu06-cpdec")"
    # version 10: the CarPlay manoeuvres
    case "$CARPLAY_TURNS" in
        0) say "  CarPlay manoeuvres: CARPLAY_TURNS=0 - ipod-player stays stock, no manoeuvres of the iPhone on the cluster's navigation widget" ;;
        1) if [ "$CLUSTER_PICTURE" = 1 ]; then
               grep -q '^CARPLAY_TURNS=' "$D/config" 2>/dev/null && st_t="" || st_t=" (the line is not in the config: the default)"
               lag_word "$CARPLAY_TURNS_DELAY_MS" 1 30000 8000
               if [ "$LW_BAD" = 1 ]; then st_d="\"$CARPLAY_TURNS_DELAY_MS\" (not a number 0...30000: 8000 is used)"; else st_d=$LW; fi
               grep -q '^CARPLAY_TURNS_DELAY_MS=' "$D/config" 2>/dev/null || st_d="$st_d (the line is not in the config: the default)"
               say "  CarPlay manoeuvres: CARPLAY_TURNS=1$st_t - an iPhone on the cable: its manoeuvres on the cluster's navigation widget; the route is asked for CARPLAY_TURNS_DELAY_MS=$st_d ms after the iPhone accepted the NAC"
           else say "  CarPlay manoeuvres: CARPLAY_TURNS=1, but CLUSTER_PICTURE=$CLUSTER_PICTURE - no manoeuvres on the cluster, ipod-player stays stock"; fi ;;
        *) say "  CarPlay manoeuvres: CARPLAY_TURNS=$CARPLAY_TURNS is not 0 or 1 - taken as 0" ;;
    esac
    if [ -f "$CPTSHARED" ] && grep -qF "$CPTLIB" "$CPTSHARED"; then cpt_t="in it"; else cpt_t="NOT in it"; fi
    say "  CarPlay manoeuvre library: our part $CPTPART: $(present "$CPTPART"); the shared drop-in $CPTSHARED: $(present "$CPTSHARED"), our library $cpt_t; file $(present "$D/libnacu06cpturns.so"); in $T for ipod-player: \"$(cat "$CPTSWITCH" 2>/dev/null)\""
    say "  early in the start (the words for our libraries): unit $SYSD/$EARLYUNIT: $(present "$SYSD/$EARLYUNIT"), enabled: $(present "$EARLYDIR/$EARLYUNIT"); in this start: $(if [ -s "$EARLYLOG" ]; then tail -n 1 "$EARLYLOG" | sed "s/^$ID: //"; else echo "it has not run"; fi) ($EARLYLOG)"
    if [ -e "$CPTREJ" ]; then
        say "  CarPlay manoeuvres: $CPTREJ is there - the iPhone did not take our component: no manoeuvres until sh $D/feature-apply.sh (or a reboot) and the iPhone plugged in again"
    fi
    if [ -z "$R" ]; then
        cp_p=""; cpt_m=""; cpt_i=""
        for cp_d in /proc/[0-9]*; do
            cp_c=""; { read -r cp_c < "$cp_d/comm"; } 2>/dev/null
            case "$cp_c" in
                conn_DigitalIPo) cp_p=${cp_d##*/} ;;
                mms-device-moni) cpt_m=${cp_d##*/} ;;                       # version 10: the service of ipod-player ...
                ipod-player) cpt_i="$cpt_i${cpt_i:+ }${cp_d##*/}" ;;      # ... and every ipod-player (never its command line)
            esac
        done
        if [ -z "$cp_p" ]; then cp_t="the CarPlay service does not run"
        elif grep -q libnacu06cpalt "/proc/$cp_p/maps" 2>/dev/null; then cp_t="loaded in the CarPlay service"
        else cp_t="NOT loaded in the CarPlay service (it gets it when the service starts - reboot)"; fi
        say "  running now: CarPlay library $cp_t; CarPlay decoder $(systemctl is-active $CPDECUNIT 2>&1)"
        if [ -z "$cpt_m" ]; then cpt_t="mms-device-monitor does not run"
        elif grep -q libnacu06cpturns "/proc/$cpt_m/maps" 2>/dev/null; then cpt_t="loaded in mms-device-monitor"
        else cpt_t="NOT loaded in mms-device-monitor (it gets it when the service starts - reboot)"; fi
        cpt_c="no ipod-player of an iPhone on the cable runs now"
        for cpt_p in $cpt_i; do
            # the one on the cable: started by mms-device-monitor (the one of Bluetooth is started by mms)
            [ -n "$cpt_m" ] && [ "$(sed -n 's/^PPid:[^0-9]*//p' "/proc/$cpt_p/status" 2>/dev/null)" = "$cpt_m" ] || continue
            if grep -q libnacu06cpturns "/proc/$cpt_p/maps" 2>/dev/null; then cpt_c="loaded in ipod-player of the iPhone on the cable"
            else cpt_c="NOT loaded in ipod-player of the iPhone on the cable"; fi
        done
        say "  running now: CarPlay manoeuvre library $cpt_t; $cpt_c"
        [ -f "$T/nacu06-cpturns.log" ] && grep -E "identification ACCEPTED|identification REJECTED|nothing done|ready: the identification" "$T/nacu06-cpturns.log" | tail -n 1 | cut -c1-220 | sed "s/^/$ID:   the CarPlay manoeuvre library's last words: /"
        [ -f "$T/nacu06-cpturns.log" ] && grep -E ": route guidance from the iPhone " "$T/nacu06-cpturns.log" | tail -n 1 | cut -c1-220 | sed "s/^/$ID:   the CarPlay manoeuvres so far: /"
        [ -f "$T/nacu06-cpalt.log" ] && grep -E "the receiver is|words not understood|could not put" "$T/nacu06-cpalt.log" | tail -n 1 | sed "s/^/$ID:   the CarPlay library's last words: /"
        [ -f "$T/nacu06-cpalt.log" ] && grep -E "since the last line|in all: the most behind" "$T/nacu06-cpalt.log" | tail -n 1 | sed "s/^/$ID:   the CarPlay map's last measure: /"
        p=$(pidof conn_AndroidAutoProjection.out 2>/dev/null | cut -d' ' -f1)
        if [ -z "$p" ]; then t="the Android Auto service does not run"
        elif grep -q libnacu06usb "/proc/$p/maps" 2>/dev/null; then t="loaded in the Android Auto service"
        else t="NOT loaded in the Android Auto service (it gets it when the service starts - reboot)"; fi
        say "  running now: link library $t"
        say "  running now: decoder $(systemctl is-active nacu06-decoder.service 2>&1), display program $(pidof nacu06-clustermap >/dev/null 2>&1 && echo running || echo "not running"); frame file $T/nacu06-cluster-frame $(present "$T/nacu06-cluster-frame")"
        n=$(pidof NavigationApp 2>/dev/null | cut -d' ' -f1)
        if [ -z "$n" ]; then h="the navigation does not run"
        elif grep -q libnacu06nomap "/proc/$n/maps" 2>/dev/null; then h="loaded in the navigation"
        else h="NOT loaded in the navigation (it gets it when the navigation starts - reboot)"; fi
        say "  running now: navigation hook $h; flag $FLAG: $(cat "$FLAG" 2>/dev/null || echo "none (our picture is not on the cluster)")"
        if [ -z "$n" ]; then h="the navigation does not run"
        elif grep -q libnacu06nav "/proc/$n/maps" 2>/dev/null; then h="loaded in the navigation"
        else h="NOT loaded in the navigation (it gets it when the navigation starts - reboot)"; fi
        say "  running now: maneuver hook $h; the link's command file $TURNSFILE: $(present "$TURNSFILE")"
        [ -f "$T/nacu06-usb.log" ] && grep -E "the cluster's picture|picture settings are refused|certificate authority and the key|cannot be read" "$T/nacu06-usb.log" | tail -n 2 | sed "s/^/$ID:   the link's last words: /"
    fi
    exit 0
fi

if [ "$EARLY" = 1 ]; then       # nacu06-early.service: the words for our libraries, before a phone in the socket begins its session
    say "early in the start, second $(uptime_s): the words for our libraries"
    if [ -e "$D/DISABLED" ]; then
        say "  none - the feature is switched off (DISABLED)"
    else
        cp_decide; cpt_decide; mode_decide
        [ "$CP_ON" = 1 ] && tmp_put "$CP_TEXT" "$CPSWITCH" && say "  CarPlay, the map (our library in the CarPlay service), $CPSWITCH: \"$CP_TEXT\""
        [ "$CPT_ON" = 1 ] && tmp_put "$CPT_TEXT" "$CPTSWITCH" && say "  CarPlay, the manoeuvres (our library in ipod-player), $CPTSWITCH: \"$CPT_TEXT\""
        [ "$CP_ON" = 0 ] && [ "$CPT_ON" = 0 ] && say "  CarPlay: none - CARPLAY=$CARPLAY, CARPLAY_TURNS=$CARPLAY_TURNS, CLUSTER_PICTURE=$CLUSTER_PICTURE"
        runtime_on
        ek=0; for k in $KEYS; do [ -s "$T/$k" ] && ek=$((ek + 1)); done
        say "  Android Auto (our link in its service), $MODE: \"$(cat "$MODE" 2>/dev/null)\"; $VIDEO: \"$(cat "$VIDEO" 2>/dev/null)\"; our keys: $ek of 3"
    fi
    say "done, second $(uptime_s)"
    [ "$FAILS" = 0 ]; exit
fi

if [ -e "$D/DISABLED" ]; then
    units_off DISABLED $UNITS $CPDECUNIT $EARLYUNIT
    part_off
    cppart_off
    cptpart_off
    sync_list
    drop_dir "$WANTSDIR" "$MADE_WANTS"
    nomap_off
    runtime_off
else
    mode_decide                             # what the link is told, and the phone's maneuvers (TURNS)
    runtime_on                              # first: before the Android Auto service can start
    if [ -f "$D/libnacu06usb.so" ]; then part_on; else fail "$D/libnacu06usb.so is missing - run install.sh again"; fi
    cp_decide                               # the map of the iPhone on the cluster (CARPLAY)
    if [ "$CP_ON" = 1 ]; then
        tmp_put "$CP_TEXT" "$CPSWITCH"      # there since second 3 of the start when this is the boot hook's run (--early)
        cppart_on
    else
        rm -f "$CPSWITCH"
        cppart_off
    fi
    cpt_decide                              # its manoeuvres on the cluster's navigation widget (CARPLAY_TURNS)
    if [ "$CPT_ON" = 1 ]; then
        # an iPhone that did not take our component is asked again when this script is run by hand - not by the boot
        # hook's run (the first two minutes): a mark that is there by then was made in this very start, after --early
        cpt_up=$(uptime_s)
        [ "${cpt_up%%.*}" -lt 120 ] || rm -f "$CPTREJ"
        tmp_put "$CPT_TEXT" "$CPTSWITCH"
        cptpart_on
    else
        rm -f "$CPTSWITCH" "$CPTREJ"
        cptpart_off
    fi
    # the command file of the navigation hook: only when neither the link nor our CarPlay library writes it
    [ "$TURNS_ON" = 0 ] && [ "$CPT_ON" = 0 ] && rm -f "$TURNSFILE" "$TURNSFILE.cpt"
    sync_list
    # the framework of version 1 knows no order and would put feature 02 in front of us
    case "$(sed -n 's/^Environment="LD_PRELOAD=\(.*\)"$/\1/p' "$SHARED" 2>/dev/null)" in
        *02-wireless-aa*"$USBLIB"*)
            fail "in $SHARED the library of feature 02 stands before ours - a phone over Wi-Fi gets no link (and no cluster picture); is the framework older than its version 2? Copy the whole current NAC_UNCHAINED folder and run install.sh again" ;;
    esac
    ON_UNITS="$UNITS $EARLYUNIT"; DRAWN=1
    if [ "$CLUSTER_PICTURE" = 2 ]; then
        units_off "CLUSTER_PICTURE=2" nacu06-clustermap.service
        ON_UNITS="nacu06-decoder.service $EARLYUNIT"; DRAWN=0
    fi
    if [ "$CP_ON" = 1 ]; then ON_UNITS="$ON_UNITS $CPDECUNIT"
    else units_off "no CarPlay map" $CPDECUNIT; fi
    if [ "$CLUSTER_PICTURE" = 0 ]; then
        units_off "CLUSTER_PICTURE=0" $UNITS $EARLYUNIT
        drop_dir "$WANTSDIR" "$MADE_WANTS"
        nomap_off
    else
    for u in $ON_UNITS; do
        [ -f "$D/$u" ] || { fail "$D/$u is missing - run install.sh again"; continue; }
        put "$D/$u" "$SYSD/$u" 644
        UDIR=$WANTSDIR; [ "$u" = "$EARLYUNIT" ] && UDIR=$EARLYDIR
        if [ ! -L "$UDIR/$u" ] && [ ! -e "$UDIR/$u" ]; then
            rw
            [ -d "$WANTSDIR" ] || { touch "$MADE_WANTS" && mkdir -p "$WANTSDIR"; } || rm -f "$MADE_WANTS"   # (the mark first: the undo must know it is ours)
            if ln -s "../$u" "$UDIR/$u" 2>/dev/null; then say "enabled $u"
            else fail "cannot enable $u ($UDIR/$u)"; fi
        fi
    done
    # ---- our drop-in for the navigation: no "Area not mapped" on the cluster while our picture is there
    # (libnacu06nomap.so), and the maneuvers (libnacu06nav.so) - each only when asked for ----
    NAVLIBS=""
    if [ "$DRAWN" = 1 ] && [ "$HIDE_UNMAPPED" = 1 ] && [ -f "$D/libnacu06nomap.so" ]; then
        if nav_known; then NAVLIBS=$NOMAPLIB
        else fail "the navigation libraries are not known ones (NAC 44.07.33.32, 44.07.05.22, 44.06.44.22 or 44.02.16.52) - \"Area not mapped\" stays as stock (HIDE_UNMAPPED=0 in the config ends this message)"
        fi
    fi
    # the maneuver hook: for the phone's maneuvers (TURNS) and for the iPhone's (CARPLAY_TURNS, version 10)
    if [ "$TURNS_ON" != 0 ] || [ "$CPT_ON" = 1 ]; then NAVLIBS="$NAVLIBS${NAVLIBS:+ }$NAVLIB"; fi
    if [ -n "$NAVLIBS" ]; then navdrop_on "$NAVLIBS"; else nomap_off; fi
    [ "$DRAWN" = 1 ] && [ "$HIDE_UNMAPPED" = 1 ] || rm -f "$FLAG"
    fi
fi

if [ "$changed" = 1 ]; then
    sync
    systemctl daemon-reload 2>/dev/null
fi
[ "$FAILS" = 0 ]
