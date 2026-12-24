#!/bin/sh
# ============================================================================
# NAC UNCHAINED - remove several features in one go (version 2, 22.11: a dialog)
#     sh uninstall-all.sh          shows every installed feature - its name, what
#                                  it does, whether it is switched off - and asks
#                                  which to remove
#     sh uninstall-all.sh 03       removes these without asking (any combination,
#                                  any order; also one that is not installed -
#                                  its uninstaller then cleans up what it finds)
# Each feature is removed by its own uninstall.sh, exactly as when it is run
# alone; the others keep working. The shared framework goes with the last one.
# The uninstallers are told not to ask for a reboot and get no input at all, so
# none of them can stop the next one; ONE reboot question comes at the end.
# The names come from about.txt in the feature folders next to this script.
# Exit code: 0 when every uninstaller that ran succeeded (also when nothing was
# chosen), 1 otherwise.
# NACU_ROOT is only for tests on a PC (empty on the NAC); there the reboot
# question is asked only with NACU_ASK_REBOOT=1.
# ============================================================================
HERE=$(cd "$(dirname "$0")" && pwd)
R=${NACU_ROOT:-}
BASE=$R/opt/nac-unchained
say() { echo "[NAC UNCHAINED] $*"; }
[ -n "$R" ] || [ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }

has() {        # WORD LIST -> is WORD one of the words of LIST
    [ -n "$1" ] || return 1
    case " $2 " in *" $1 "*) return 0 ;; esac
    return 1
}
folder_of() { ls -d "$HERE/$1"_*/ 2>/dev/null | head -n 1; }     # NN -> its folder here, with the / at the end
about() {      # NN KEY -> the value from about.txt of that folder (nothing when there is none)
    ab_d=$(folder_of "$1")
    [ -n "$ab_d" ] && [ -f "${ab_d}about.txt" ] || return 0
    sed -n "s/^$2=//p" "${ab_d}about.txt" | head -n 1 | sed 's/[^ -~]//g'
}
installed_id() { ls "$BASE/features" 2>/dev/null | grep "^$1-" | head -n 1; }   # NN -> NN-name when installed
name_of() {    # NN -> the feature's name (from about.txt, the folder's name, or the name it is installed under)
    nm_v=$(about "$1" NAME)
    if [ -z "$nm_v" ]; then
        nm_d=$(folder_of "$1")
        if [ -n "$nm_d" ]; then nm_v=$(basename "$nm_d" | cut -c4- | tr '_' ' '); else nm_v=$(installed_id "$1" | cut -c4-); fi
    fi
    echo "$nm_v"
}
ask() {        # PROMPT -> ANSWER (only its printable characters: telnet may add a carriage return); 1 at the end of the input
    printf '%s' "$1"
    ANSWER=""
    if read -r ANSWER || [ -n "$ANSWER" ]; then
        ANSWER=$(printf '%s\n' "$ANSWER" | sed 's/[^ -~]//g')
        return 0
    fi
    echo
    return 1
}

show_list() {
    echo
    say "Installed on this NAC:"
    echo
    for sl_n in $ALL; do
        if [ -e "$BASE/features/$(installed_id "$sl_n")/DISABLED" ]; then sl_s="installed, switched off"; else sl_s="installed"; fi
        printf '  %s  %s  [%s]\n' "$sl_n" "$(name_of "$sl_n")" "$sl_s"
        sl_i=$(about "$sl_n" INFO)
        [ -n "$sl_i" ] && printf '      %s\n' "$sl_i"
        sl_d=$(folder_of "$sl_n")
        if [ -z "$sl_d" ] || [ ! -f "${sl_d}uninstall.sh" ]; then
            printf '      !! no uninstall.sh for it in this copy of the project\n'
        fi
    done
    echo
}
choose() {     # asks for the numbers -> SEL (in the order of the list); 1 = nothing chosen
    while :; do
        ask 'Remove which? Numbers with spaces (like: 2 5), "all", or just Enter to quit: ' || return 1
        [ -n "$ANSWER" ] || return 1
        ch_sel=""; ch_bad=""
        # everything that is not a letter or a digit separates the numbers (so no * reaches the shell)
        for ch_t in $(printf '%s\n' "$ANSWER" | sed 's/[^A-Za-z0-9]/ /g'); do
            case "$ch_t" in
                all|ALL|All) ch_sel=$ALL; continue ;;
                [0-9]) ch_t=0$ch_t ;;
            esac
            if has "$ch_t" "$ALL"; then
                has "$ch_t" "$ch_sel" || ch_sel="$ch_sel $ch_t"
            else
                ch_bad="$ch_bad $ch_t"
            fi
        done
        if [ -n "$ch_bad" ]; then
            say "not a number of the list above:$ch_bad"
            continue
        fi
        SEL=$(for ch_n in $ALL; do if has "$ch_n" "$ch_sel"; then printf '%s ' "$ch_n"; fi; done)
        [ -n "$SEL" ] && return 0
    done
}

# the numbers of the installed features, in order
ALL=$(ls "$BASE/features" 2>/dev/null | grep '^[0-9][0-9]-' | cut -c1-2 | sort -u | tr '\n' ' ')

if [ $# -eq 0 ]; then
    if [ -z "$ALL" ]; then
        say "no NAC UNCHAINED feature is installed (nothing in $BASE/features)."
        say "To clean up after a damaged installation name the numbers: sh uninstall-all.sh 01 02 ..."
        exit 0
    fi
    show_list
    choose || { say "nothing chosen - nothing removed"; exit 0; }
    echo
    say "To remove:"
    for n in $SEL; do printf '  %s  %s\n' "$n" "$(name_of "$n")"; done
    ask "[NAC UNCHAINED] Remove these? [y/N] "
    case "$ANSWER" in [yY]*) ;; *) say "nothing removed"; exit 0 ;; esac
    set -- $SEL
else
    # numbers on the command line: no questions. "1" means "01"
    args=""
    for n in "$@"; do
        case "$n" in [0-9]) n=0$n ;; esac
        args="$args $n"
    done
    set -f; set -- $args; set +f
fi

rc=0; DONE=""; FAILED=""; CHECKS=""
for n in "$@"; do
    d=$(folder_of "$n")
    if [ -z "$d" ] || [ ! -f "${d}uninstall.sh" ]; then
        say "feature $n: no uninstall.sh in this copy"; rc=1; continue
    fi
    b=$(basename "$d")
    echo
    say "===== removing $b"
    # no input for the uninstaller: whatever it would ask cannot stop it or eat the answers meant for us
    if sh "${d}uninstall.sh" --no-reboot < /dev/null; then
        DONE="$DONE $n"
        [ -f "${d}check-clean.sh" ] && CHECKS="$CHECKS $b/check-clean.sh"
    else
        say "!! $b failed"; FAILED="$FAILED $n"; rc=1
    fi
done
echo
[ -n "$DONE" ] && say "removed:$DONE"
[ -n "$FAILED" ] && say "!! FAILED:$FAILED - see the lines with !! above; running this again finishes the job"
if [ -n "$CHECKS" ]; then
    say "after the reboot, to see that nothing is left (these only read):"
    for c in $CHECKS; do say "   sh $c"; done
fi
say "done (rc=$rc). A reboot completes the removal."
if [ -n "$R" ] && [ "${NACU_ASK_REBOOT:-0}" != 1 ]; then exit $rc; fi
[ -n "$DONE" ] || exit $rc          # nothing was removed: no reboot to offer
ask "[NAC UNCHAINED] Reboot the NAC now? [y/N] "
# over telnet the answer may arrive as "y" + carriage return: anything that starts with y counts
case "$ANSWER" in [yY]*) sync; reboot ;; esac
exit $rc
