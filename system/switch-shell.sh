#!/usr/bin/env bash
# switch-shell.sh — flip between Quickshell configs without breaking anything.
#
#   ./switch-shell.sh tv          our TV shell (~/nuc-tv-shell/quickshell)
#   ./switch-shell.sh octashell   octashell preview (~/shells/octashell)
#   ./switch-shell.sh none        no shell at all (bare Hyprland)
#   ./switch-shell.sh status      what's running right now
#
# WHY THIS EXISTS RATHER THAN JUST RUNNING `quickshell -p ...`:
#
# system/quickshell-watchdog.sh restarts Quickshell whenever the process is
# alive but the `nuc-tv-shell-bar` layer is missing. Any OTHER shell trivially
# satisfies that condition, so the watchdog would kill it within ~40s and put
# the TV shell back. This script stops the watchdog first and only restarts it
# for the TV shell.
#
# Apps you launched are NOT affected — tiles launch detached (setsid), so
# whatever is playing keeps playing across a shell switch.

set -uo pipefail

TV_SHELL="$HOME/nuc-tv-shell/quickshell"
OCTASHELL="$HOME/shells/octashell"
WATCHDOG="$HOME/nuc-tv-shell/system/quickshell-watchdog.sh"
LOGDIR="$HOME/.cache/nuc-shells"
mkdir -p "$LOGDIR"

stop_watchdog() {
    # Bracket trick: stops the pattern matching this script's own command line.
    pgrep -af "[q]uickshell-watchdog" | awk '{print $1}' | xargs -r kill 2>/dev/null
}

stop_shell() {
    pkill -x quickshell 2>/dev/null
    sleep 1.5
}

start_shell() {
    local path="$1" name="$2"
    setsid quickshell -p "$path" > "$LOGDIR/$name.log" 2>&1 </dev/null &
    sleep 4
    if pgrep -x quickshell >/dev/null; then
        echo "started: $name"
    else
        echo "FAILED to start $name — last lines:"
        tail -6 "$LOGDIR/$name.log"
        return 1
    fi
}

case "${1:-status}" in
  tv)
    stop_watchdog; stop_shell
    start_shell "$TV_SHELL" tv || exit 1
    setsid "$WATCHDOG" > "$LOGDIR/watchdog.log" 2>&1 </dev/null &
    echo "watchdog: on"
    ;;
  octashell)
    stop_watchdog; stop_shell
    echo "watchdog: off (it would restart the TV shell over this one)"
    start_shell "$OCTASHELL" octashell
    ;;
  none)
    stop_watchdog; stop_shell
    echo "no shell running — bare Hyprland. Super+Return still opens a terminal."
    ;;
  status)
    if pgrep -x quickshell >/dev/null; then
        echo "quickshell: running (pid $(pgrep -x quickshell | head -1))"
        hyprctl layers 2>/dev/null | grep -oE "namespace: [a-zA-Z0-9-]+" | sort -u | sed 's/^/  /'
    else
        echo "quickshell: not running"
    fi
    pgrep -af "[q]uickshell-watchdog" >/dev/null \
        && echo "watchdog:   running" || echo "watchdog:   stopped"
    ;;
  *)
    echo "usage: $0 {tv|octashell|none|status}"; exit 2
    ;;
esac
