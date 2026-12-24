# ============================================================================
# NAC UNCHAINED - which firmware this NAC runs, and the yes to install on it
# (version 2, 23.12.2026: + 44.07.05.22 and 44.02.16.52; version 1, 18.12.2026). Not a program: install-all.sh and every feature's
# install.sh read it in (". _framework/fw-detect.sh") before they write
# anything. It is not copied to the NAC's /opt.
#
#   fw_detect          FW_VERSION = the known version whose files this NAC has
#                      ("unknown" when none), FW_STATE = tested / untested
#                      (nothing when unknown), FW_NAME = VERSION_ID of
#                      /etc/os-release, FW_KNOWN = the known versions
#   fw_text            "firmware VERSION" / "this firmware (NOT recognised)"
#   fw_show            the lines that say what was found
#   fw_made DIR NN...  the line(s): which of the features NN (the folders
#                      DIR/NN_*) are made for it (FIRMWARE= in their about.txt)
#   fw_confirm WHAT DIR NN...
#                      all of the above, then the question:
#                      0 = install, 1 = no (or no answer), 2 = the version
#                      handed over in NACU_FW_OK is not this NAC's
#
# A version is known by its FILES, not by its name: every marker file of a
# version below must have that version's MD5. The markers are stock files that
# no feature writes or lays anything over: not the files 03 and 05 patch, not
# the theme module 09 covers with its wrapper at every boot, not the camera
# screen's QML of 08 (those mounts are seen from every shell). The name in
# /etc/os-release is only shown.
#
# The yes:
#   NACU_FW_OK=VERSION  (install-all.sh asked once for all and hands the version
#                       over): no question - but this NAC's files must say the
#                       same version, else nothing is installed
#   otherwise           the question, answered on the input: y = install;
#                       anything else, or no input at all = nothing installed
# NACU_ROOT is only for tests on a PC (empty on the NAC): there nothing is shown
# or asked (only NACU_FW_OK is checked) unless NACU_ASK_FW=1 - then all is as on
# the NAC.
# Plain BusyBox 1.21.1 ash (no "command"). Every variable here starts with fw_
# or FW_, so the installer's own variables are never touched.
# ============================================================================

# the known versions: "version VERSION STATE", then one "VERSION MD5 PATH" line per marker file
# (tested = the features are tried on a live NAC with it; untested = not yet)
fw_known() {
    cat <<'EOF'
version 44.07.33.32 tested
44.07.33.32 17660b0deb6e9508039bb94ce841ec92 /usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0
44.07.33.32 466f047bce460465b91eb0a34a732bd7 /usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0
44.07.33.32 d6975431a5e5b083155073e1118a7591 /usr/bin/conn_DigitalIPodOut
44.07.33.32 f944a481571ccb373f229974fb779cc0 /usr/lib/cinemo/libNmeCarPlay.so
version 44.07.05.22 untested
44.07.05.22 eca231ee98f55775a4e8aa3ad0a3449a /usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0
44.07.05.22 6e433de012e5cd72d688daf6f9015017 /usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0
44.07.05.22 c929341fdd76a33d475e71c73314ee20 /usr/bin/conn_DigitalIPodOut
44.07.05.22 f944a481571ccb373f229974fb779cc0 /usr/lib/cinemo/libNmeCarPlay.so
version 44.06.44.22 untested
44.06.44.22 05126425ceeee826524617b7554b2f73 /usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0
44.06.44.22 e940611bc8a16904625422ebfbdbeb7f /usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0
44.06.44.22 6b0b701fde62fcaa1dac4c864159ccf5 /usr/bin/conn_DigitalIPodOut
44.06.44.22 e57a4f9d929fcae6952f7523e10549dc /usr/lib/cinemo/libNmeCarPlay.so
version 44.02.16.52 untested
44.02.16.52 3bdc604a68f645c76fc54886d1dc96f3 /usr/lib/ovip/AppFwk/Domains/libAfwNavExport.so.1.0.0
44.02.16.52 c55156cc78c247c71dc22fb9ab1939a2 /usr/lib/ovip/Nav/libNavigationAppLogicLib.so.1.0.0
44.02.16.52 4324b7fdb0b9d615230b95c9af191a75 /usr/bin/conn_DigitalIPodOut
44.02.16.52 e57a4f9d929fcae6952f7523e10549dc /usr/lib/cinemo/libNmeCarPlay.so
EOF
}

fw_say() { echo "[NAC UNCHAINED] $*"; }
fw_md5() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }     # FILE -> its MD5 (nothing when it cannot be read)

fw_has() {     # PATH MD5 -> 0 when the marker PATH of this NAC has MD5 (FW_HAVE: one "PATH MD5" line per marker)
    [ -n "$2" ] || return 1
    case "
$FW_HAVE
" in
        *"
$1 $2
"*) return 0 ;;
    esac
    return 1
}

fw_detect() {
    FW_VERSION=unknown; FW_STATE=""; FW_KNOWN=""
    FW_NAME=$(sed -n 's/^VERSION_ID=//p' "${NACU_ROOT:-}/etc/os-release" 2>/dev/null | head -n 1 | sed 's/"//g; s/[^!-~]//g')
    fw_tab=$(fw_known)
    # every marker file is read once
    FW_HAVE=""
    for fw_p in $(printf '%s\n' "$fw_tab" | sed -n 's/^[0-9][^ ]* [0-9a-f]* \(\/[^ ]*\)$/\1/p' | sort -u); do
        FW_HAVE="$FW_HAVE
$fw_p $(fw_md5 "${NACU_ROOT:-}$fw_p")"
    done
    # the first known version all of whose markers match
    for fw_v in $(printf '%s\n' "$fw_tab" | sed -n 's/^version \([^ ]*\) .*$/\1/p'); do
        FW_KNOWN="$FW_KNOWN $fw_v"
        fw_n=0; fw_ok=1; fw_s=""
        while read -r fw_a fw_b fw_c; do
            if [ "$fw_a" = version ]; then
                if [ "$fw_b" = "$fw_v" ]; then fw_s=$fw_c; fi
                continue
            fi
            [ "$fw_a" = "$fw_v" ] || continue
            fw_n=$((fw_n + 1))
            fw_has "$fw_c" "$fw_b" || fw_ok=0
        done <<EOF
$fw_tab
EOF
        if [ "$FW_VERSION" = unknown ] && [ "$fw_ok" = 1 ] && [ "$fw_n" -gt 0 ]; then
            FW_VERSION=$fw_v; FW_STATE=$fw_s
        fi
    done
    FW_KNOWN=${FW_KNOWN# }
    return 0
}

fw_text() {    # -> how the firmware is named in a question
    if [ "$FW_VERSION" = unknown ]; then echo "this firmware (NOT recognised)"; else echo "firmware $FW_VERSION"; fi
}

fw_show() {
    fw_say "firmware of this NAC: ${FW_NAME:-(no VERSION_ID in /etc/os-release)}"
    case "$FW_STATE" in
        tested)   fw_say "recognised by its files: $FW_VERSION (the features are tried with it)" ;;
        untested) fw_say "recognised by its files: $FW_VERSION - NOT yet tried on a live NAC" ;;
        *)        fw_say "!! NOT recognised by its files - the known versions: $FW_KNOWN" ;;
    esac
    if [ "$FW_VERSION" != unknown ]; then
        case "$FW_NAME" in
            *"$FW_VERSION"*) ;;
            *) fw_say "!! /etc/os-release does not name $FW_VERSION - the files decide" ;;
        esac
    fi
    return 0
}

fw_made() {    # DIR NN... -> which of the features NN (folders DIR/NN_*) are made for FW_VERSION (FIRMWARE= of their about.txt)
    fw_dir=$1; shift
    fw_yes=""; fw_no=""
    for fw_id in "$@"; do
        fw_l=""
        case "$fw_id" in
            [0-9][0-9])
                fw_d=$(ls -d "$fw_dir/$fw_id"_*/ 2>/dev/null | head -n 1)
                [ -n "$fw_d" ] && fw_l=$(sed -n 's/^FIRMWARE=//p' "${fw_d}about.txt" 2>/dev/null | head -n 1 | sed 's/[^ -~]//g') ;;
        esac
        case " $fw_l " in
            *" $FW_VERSION "*) fw_yes="$fw_yes $fw_id" ;;
            *) fw_no="$fw_no $fw_id" ;;
        esac
    done
    [ -n "$fw_yes" ] && fw_say "made for $(fw_text):$fw_yes"
    [ -n "$fw_no" ] && fw_say "!! NOT made for $(fw_text):$fw_no - not known to work on it"
    return 0
}

fw_confirm() {     # WHAT DIR NN... -> 0 = install; 1 = no (or no answer); 2 = NACU_FW_OK is not this NAC's version
    fw_w=$1; shift
    fw_detect
    if [ -n "${NACU_FW_OK:-}" ]; then
        [ "$NACU_FW_OK" = "$FW_VERSION" ] && return 0
        fw_show
        fw_say "!! the yes was for firmware $NACU_FW_OK, but the files of this NAC say $FW_VERSION - nothing installed"
        return 2
    fi
    if [ -n "${NACU_ROOT:-}" ] && [ "${NACU_ASK_FW:-0}" != 1 ]; then return 0; fi
    fw_show
    fw_made "$@"
    printf '[NAC UNCHAINED] Install %s on %s? [y/N] ' "$fw_w" "$(fw_text)"
    fw_ans=""
    if read -r fw_ans || [ -n "$fw_ans" ]; then :; else echo; fi
    # over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
    case "$fw_ans" in [yY]*) return 0 ;; esac
    fw_say "nothing installed"
    return 1
}
