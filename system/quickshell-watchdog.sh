#!/usr/bin/env bash
# quickshell-watchdog.sh — recover the shell from the "alive but surfaceless" state.
#
# WHY THIS EXISTS
# ---------------
# Quickshell can survive a monitor hotplug as a *live process with no layer
# surfaces*. Observed for real on 2026-08-14 after the HDMI cable was moved
# between TV inputs. Its own log shows the failure:
#
#   Received event: "monitorremoved>>FALLBACK"
#   Got removal for monitor "FALLBACK" which was not previously tracked.
#   There are no outputs - creating placeholder screen
#
# Once Quickshell falls back to that placeholder screen it never re-binds to
# the real output when it returns. The process keeps running, keeps handling
# Hyprland IPC events, and looks perfectly healthy to `pgrep` — but no bar and
# no grid are ever mapped again, so the TV shows nothing but whatever app is
# underneath (or a black screen if there isn't one). The only recovery is a
# restart, which is not something the user can easily do from the couch.
#
# HOW IT DETECTS BREAKAGE
# -----------------------
# `nuc-tv-shell-bar` is mapped unconditionally by shell.qml — it is the one
# surface that exists in every nav state, on every workspace. So "quickshell
# process is alive AND that namespace is absent from `hyprctl layers`" is an
# unambiguous signal that the shell is in the broken state. The grid surface
# is deliberately NOT checked: it legitimately unmaps in app_running and on
# terminal-layout workspaces.
#
# Requires two consecutive misses before acting, so a restart in progress or a
# momentary remap during a workspace switch can't trigger a spurious kill.
#
# DELIBERATELY DOES NOT start Quickshell when it isn't running at all.
# `pkill quickshell` is a documented, deliberate recovery action in this
# project (it releases the exclusive keyboard grab), and a watchdog that
# fought the user on that would be worse than the bug.

set -uo pipefail

INTERVAL="${QS_WATCHDOG_INTERVAL:-20}"
# Overridable so the recovery path can be exercised for real without having to
# reproduce a monitor hotplug: point it at a namespace that will never exist
# and the watchdog will treat a healthy shell as broken and restart it.
BAR_NAMESPACE="${QS_WATCHDOG_NAMESPACE:-nuc-tv-shell-bar}"
misses=0

log() { printf '%s quickshell-watchdog: %s\n' "$(date -Is)" "$*"; }

log "started (interval ${INTERVAL}s, watching for '${BAR_NAMESPACE}')"

while true; do
    sleep "$INTERVAL"

    # Not running at all — user's call, stay out of it.
    if ! pgrep -x quickshell >/dev/null 2>&1; then
        misses=0
        continue
    fi

    if hyprctl layers 2>/dev/null | grep -q "namespace: ${BAR_NAMESPACE}"; then
        misses=0
        continue
    fi

    misses=$((misses + 1))
    log "bar surface missing while quickshell is alive (${misses}/2)"

    if [ "$misses" -ge 2 ]; then
        log "restarting quickshell to re-bind its layer surfaces"
        pkill -x quickshell
        sleep 1.5
        setsid quickshell >/dev/null 2>&1 </dev/null &
        misses=0
    fi
done
