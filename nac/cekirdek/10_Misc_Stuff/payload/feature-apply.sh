#!/bin/sh
# ============================================================================
# NAC UNCHAINED - 10 Misc Stuff - feature-apply.sh (version 2, 23.12.2026)
# Small things that belong to no other feature, each with its own switch in
# ./config. (Version 1, by Legioner23 in pull request 58, had AA_TRACK_TEXT.)
# Idempotent. Run by install.sh and at every boot by nac-unchained.service.
#     sh feature-apply.sh            apply / undo according to ./config
#     sh feature-apply.sh --status   only report, change nothing
# A file named DISABLED next to this script undoes everything.
#
# Every one of them is ONE byte of a stock file (the table PLACES below):
#  CARPLAY_TEXT  /usr/bin/ExportController, "mov r5, #9" -> "#3": the number
#             under which the NAC tells the instrument cluster that the iPhone
#             plays. The texts of a CarPlay track go out as those of an iPod
#             (3), so the cluster, told 9, waited for texts that never came.
#             It names the source "iPod" - as before. By iharkh (feature 10 of
#             pull request 10; its three places in libMediaAppLogic.so are not
#             needed: the texts leave that library without them).
#  CARPLAY_COVER  /usr/bin/ExportProtocol, one "beq" goes elsewhere: a picture
#             file without an extension - the covers of an iPhone have none - is
#             converted for the cluster like every other one (stock: refused).
#             The cluster gets the data of the source that plays, so this needs
#             CARPLAY_TEXT. By iharkh (feature 12 of pull request 10).
#  COVER_FRESH  /usr/lib/libiap.so, "mov r9, #0" -> "#1": after a change of the
#             track the NAC is given the file with the cover of this track, not
#             0_artwork, which keeps the first cover since the phone was
#             connected. For the cluster and the Music screen. By iharkh (the
#             same feature 12).
#  AA_TRACK_TEXT  /usr/bin/ExportProtocol, the table of the source codes for
#             the cluster, Android Auto: 0x14 -> 0x06. An old instrument
#             cluster does not know 0x14 and shows the cover only; with 0x06
#             ("USB") also the title, album and artist. A new one knows both
#             codes and shows the track with either; only the name differs,
#             "USB" for "Android Auto" (0 gives it back).
#             By Legioner23 (issue 50, pull request 58), who saw it on a 508.
#
# A place is known by the size of its file and the md5 of the 32 bytes around
# it. Our byte is written only over exactly the stock ones and undone only from
# exactly ours; anything else there is someone else's change or another
# firmware: left alone and reported, and the other things are applied all the
# same. The byte is written into a copy next to the file, checked and swapped
# in (mv), same mode; the running program keeps the old file: takes effect at
# the next boot. Emergency copies of the three files, made once from what they
# were then: /opt/nac-unchained/backup/10-misc-stuff (an undo that gives back
# exactly such a copy also gives back its mode and time).
# Independence: no other feature changes these files. 06 looks at libiap.so and
# knows it with and without our byte (since its version 13).
# NACU_ROOT is only for tests on a PC (empty on the NAC).
# ============================================================================
R=${NACU_ROOT:-}
ID=10-misc-stuff
D=$R/opt/nac-unchained/features/$ID
BKP=$R/opt/nac-unchained/backup/$ID

# switch, file, its size (= which build), where the byte is, where the 32 bytes begin, the stock and our byte (octal),
# the md5 of the 32 bytes: stock and ours. Firmwares 44.07.33.32, 44.07.05.22, 44.06.44.22 and 44.02.16.52.
PLACES="CARPLAY_TEXT /usr/bin/ExportController 179028 101352 101340 011 003 98181394ebd05cfb379fe88d7b6ce405 4a4136a2ff051b5b6d712b47e00d7ebe
CARPLAY_TEXT /usr/bin/ExportController 179036 101356 101344 011 003 98181394ebd05cfb379fe88d7b6ce405 4a4136a2ff051b5b6d712b47e00d7ebe
CARPLAY_COVER /usr/bin/ExportProtocol 49512 18736 18724 174 056 93016e48168fb5859eae7e64bc94077d 0d573adf1deeb4ef0726f66ffff66d51
CARPLAY_COVER /usr/bin/ExportProtocol 48872 18736 18724 174 056 93016e48168fb5859eae7e64bc94077d 0d573adf1deeb4ef0726f66ffff66d51
CARPLAY_COVER /usr/bin/ExportProtocol 48528 22216 22204 174 056 1943a5628ee637124e0eaf508a6dc643 da4427401d098768eb119d0f5009ebc9
COVER_FRESH /usr/lib/libiap.so 110312 34452 34432 000 001 d1b2be185b3ae56be4847ae3aa7d9a47 88d0c68dfadab470348f64d23ba9bfbd
AA_TRACK_TEXT /usr/bin/ExportProtocol 49512 36682 36672 024 006 9d714aa1707024ab4bdcea46e1950a4b 78c29f4c88cd13d8c2952e01272d5257
AA_TRACK_TEXT /usr/bin/ExportProtocol 48872 36138 36128 024 006 9d714aa1707024ab4bdcea46e1950a4b 78c29f4c88cd13d8c2952e01272d5257
AA_TRACK_TEXT /usr/bin/ExportProtocol 48528 35350 35340 024 006 27a41e269a0683e20adc2a654b498ee8 8174d1eb9d323cc01e5a08b0a17ecfc6"
SWITCHES="CARPLAY_TEXT CARPLAY_COVER COVER_FRESH AA_TRACK_TEXT"

CARPLAY_TEXT=1; CARPLAY_COVER=1; COVER_FRESH=1; AA_TRACK_TEXT=1
[ -r "$D/config" ] && eval "$(tr -d '\r' < "$D/config")"     # it may have been edited on Windows
CFG="CARPLAY_TEXT=$CARPLAY_TEXT CARPLAY_COVER=$CARPLAY_COVER COVER_FRESH=$COVER_FRESH AA_TRACK_TEXT=$AA_TRACK_TEXT"
DIS=no
if [ -e "$D/DISABLED" ]; then CARPLAY_TEXT=0; CARPLAY_COVER=0; COVER_FRESH=0; AA_TRACK_TEXT=0; DIS=yes; fi

say() { echo "$ID: $*"; }
fail() { echo "$ID: !! $*"; FAILS=$((FAILS + 1)); }
changed=0; FAILS=0
rw() { [ "$changed" = 1 ] || mount -o remount,rw / 2>/dev/null; changed=1; }
fsize() { wc -c < "$1" 2>/dev/null | tr -d ' '; }
win_md5() { dd if="$1" bs=1 skip="$2" count=32 2>/dev/null | md5sum | cut -d' ' -f1; }
free_kb() { df -k "$(dirname "$1")" 2>/dev/null | tail -n 1 | awk '{ print $(NF-2) }'; }
mode_of() {   # the permission bits as 3 octal digits, from ls -l (the NAC has no stat)
    ls -ld "$1" 2>/dev/null | awk '{ s = ""
        for (k = 0; k < 3; k++) { d = 0
            for (i = 0; i < 3; i++) { d = d * 2; if (substr($1, 2 + k * 3 + i, 1) != "-") d = d + 1 }
            s = s d }
        print s }'
}
backup() {   # backup <stock file>: its emergency copy as first seen, whole or none; non-zero: it could not be saved
             # (sync here and before the changed file is swapped in: the copy is in /opt, another partition than the
             # file - without it a power loss could leave the file changed and its copy empty)
    b="$BKP/$(basename "$1")"
    [ -f "$b" ] && return 0
    mkdir -p "$BKP" && cp -p "$1" "$b.part" 2>/dev/null && cmp -s "$1" "$b.part" && sync && mv -f "$b.part" "$b" && return 0
    rm -f "$b.part"; rmdir "$BKP" 2>/dev/null
    return 1
}
place() {   # place <switch> -> F: its file; ST: stock | ours | other | missing; for a known build also its line of the
            # table: OFF WIN B_STOCK B_OURS M_STOCK M_OURS
    F=""; ST=other
    while read -r p_s p_f p_n p_o p_w p_b p_c p_m p_k; do
        [ "$p_s" = "$1" ] || continue
        if [ -z "$F" ]; then
            F=$R$p_f
            if [ ! -f "$F" ]; then ST=missing; break; fi
            p_z=$(fsize "$F")
        fi
        [ "$p_z" = "$p_n" ] || continue
        OFF=$p_o; WIN=$p_w; B_STOCK=$p_b; B_OURS=$p_c; M_STOCK=$p_m; M_OURS=$p_k
        case "$(win_md5 "$F" "$WIN")" in
            "$M_STOCK") ST=stock ;;
            "$M_OURS") ST=ours ;;
        esac
        break
    done <<EOF
$PLACES
EOF
}
set_byte() {   # set_byte <octal byte> <md5 of the 32 bytes expected after>: in a copy of F, checked, swapped in, same mode
    tmp=$F.nacu10-tmp
    mode=$(mode_of "$F")
    case "$mode" in [0-7][0-7][0-7]) ;; *) mode=555 ;; esac
    if cp -p "$F" "$tmp" 2>/dev/null && cmp -s "$F" "$tmp" && chmod u+w "$tmp"; then
        # the NAC's BusyBox dd has no conv=notrunc: dd writes to its stdout, the copy
        # opened read-write (1<>, never truncated), after seeking to the byte
        printf "\\$1" | dd bs=1 seek="$OFF" 1<>"$tmp" 2>/dev/null
        if [ "$(win_md5 "$tmp" "$WIN")" = "$2" ] && [ "$(fsize "$tmp")" = "$(fsize "$F")" ]; then
            chmod "$mode" "$tmp" && sync && mv -f "$tmp" "$F" && return 0
        fi
    fi
    rm -f "$tmp"
    return 1
}
part() {   # part <switch>: on or off, as its variable says
    eval "want=\$$1"
    place "$1"
    [ -e "$F.nacu10-tmp" ] && { rw; rm -f "$F.nacu10-tmp"; }      # left by a power loss in the middle of a change
    if [ "$want" = 1 ]; then
        case "$ST" in
            ours) ;;
            stock)
                if ! [ "$(free_kb "$F")" -gt 1024 ] 2>/dev/null; then
                    fail "$1: less than 1 MB free next to $F - it stays off"
                else
                    rw
                    if ! backup "$F"; then fail "$1: cannot save a copy of $F in $BKP (no room in /opt?) - it stays off"
                    elif set_byte "$B_OURS" "$M_OURS"; then say "$1: on (after a reboot) - $F"
                    else fail "$1: cannot change $F - it stays off"; fi
                fi ;;
            missing) fail "$1: $F not found - it stays off" ;;
            other) fail "$1: $F: not the known stock bytes at that place (another firmware, or someone else's change?) - left as it is" ;;
        esac
    elif [ "$ST" = ours ]; then
        rw
        if set_byte "$B_STOCK" "$M_STOCK"; then
            say "$1: off, the stock byte is back (after a reboot) - $F"
            # byte for byte the emergency copy (made with cp -p): also its mode and time, as stock
            b="$BKP/$(basename "$F")"
            if cmp -s "$b" "$F"; then
                chmod "$(mode_of "$b")" "$F" 2>/dev/null
                touch -r "$b" "$F" 2>/dev/null
            fi
        else fail "$1: cannot change $F back"; fi
    fi
}

if [ "$1" = "--status" ]; then
    say "state: $([ "$DIS" = yes ] && echo "DISABLED (switched off)" || echo on); config: $CFG"
    for s in $SWITCHES; do
        place "$s"
        case "$ST" in ours) t="on (our byte)" ;; stock) t="off (the stock byte)" ;; missing) t="no such file" ;; *) t="neither the stock nor our byte" ;; esac
        say "  $s: $t - $F"
    done
    exit 0
fi

for s in $SWITCHES; do part "$s"; done
[ "$changed" = 1 ] && sync
[ "$FAILS" = 0 ]
