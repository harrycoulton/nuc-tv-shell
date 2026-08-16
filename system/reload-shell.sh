#!/usr/bin/env bash
# reload-shell.sh — restart Quickshell, from inside Quickshell.
#
# ---- Why this is not a one-liner ----
# The caller is usually the shell itself (the util menu's "Reload shell" row,
# and T-046's top action row), so `pkill -x quickshell` kills the process that
# is running this script. Anything after the pkill would never execute and the
# TV would be left with no shell at all — worse than the dead `touch` this
# replaced.
#
# So the work is handed to a DETACHED grandchild: `setsid` puts it in its own
# session with no controlling terminal, so it is not in the process group that
# dies with Quickshell, and it does the kill/wait/start from outside.
#
# ---- Why a restart and not a hot reload ----
# `touch shell.qml` does nothing — Quickshell logs "Ignoring file change with
# unchanged content". And even a real content reload does not re-apply
# layer-surface CREATION properties (`WlrLayershell.namespace`,
# `exclusionMode`), which are read once when the surface is made. A restart is
# the only thing that re-establishes those, and it is what "reload the shell"
# means to someone on the couch.
#
# ---- What this deliberately does not touch ----
# The terminals. Only `terminal-layout.sh` and a Hyprland restart do that, so a
# live Claude session on workspace 5 survives this (CLAUDE.md hard rule 2).
#
# ---- Interaction with the watchdog ----
# `quickshell-watchdog.sh` restarts the shell when the bar surface is missing
# for two consecutive 20s polls. This gap is ~1.5s, so it cannot trip it. Do
# not lengthen the sleep past ~20s without checking that again.

set -uo pipefail

setsid --fork bash -c '
    pkill -x quickshell
    # Long enough for the compositor to tear down four layer surfaces. The
    # watchdog uses the same 1.5s for the same reason.
    sleep 1.5
    setsid quickshell >/dev/null 2>&1 </dev/null &
' >/dev/null 2>&1 </dev/null &

# The caller (settings.sh do system reload-shell) prints the section state
# after this returns, and it needs to return promptly — the restart happens
# independently of whether anyone is still listening.
exit 0
