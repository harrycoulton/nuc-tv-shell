#!/usr/bin/env bash
# Freeze/thaw known background CPU hogs around a game launch.
#
# SIGSTOP, not kill: a stopped process uses ~0% CPU but keeps its state
# (Chrome's open tabs), and resuming it is a plain SIGCONT — nothing to
# relaunch, nothing to lose. Measured on 2026-08-17: on this i5-7260U's 2
# cores / 4 threads, Chrome and the blinking-eye idle loop were together
# costing PCSX2 ~25-30% of the CPU budget it doesn't have to spare.
#
# Only chrome is ever touched now, by design:
#   - chrome        (/opt/google/chrome/chrome and its helper processes)
#
# blinking-eye was the OTHER half of that measurement and is no longer here.
# It ran in workspace 5's top-right pane; T-064 removed that workspace, so
# there is nothing left to freeze — it is not merely "not running today". The
# script under system/blinking-eye/ is kept in the tree (the user asked to
# drop the workspace "for now"), so if that workspace ever comes back, put
# `blinking-eye` back in FREEZE_PATTERNS with it.
#
# Deliberately NOT touched, per CLAUDE.md's hard rules: quickshell,
# quickshell-watchdog.sh, Hyprland, kitty, nordvpnd/nord-monitor.sh,
# pipewire/wireplumber, bluetoothd.
#   - Rule #2: a live Claude Code session may be running in one of these
#     kitty panes right now. Freezing kitty/Hyprland/Quickshell risks
#     killing it.
#   - Rule #4: Quickshell grabs the keyboard system-wide in SELECTOR/GRID
#     state; freezing it mid-grab is how the physical TV gets stuck.
#   - pipewire/bluetoothd: audio and (potentially) a wireless controller —
#     both needed *by the game itself*, not background cost to shed.
#   - nordvpnd/nord-monitor.sh: cheap (<1% CPU measured), and freezing a VPN
#     mid-connection is a worse failure mode than the CPU it costs.
#
# Sourced by launch-pcsx2.sh / launch-dolphin.sh / launch-geforcenow.sh,
# not meant to run alone.
# Usage: freeze_gaming_hogs   ...run the game, foreground, not exec'd...
#        thaw_gaming_hogs

FREEZE_PATTERNS=(/opt/google/chrome/chrome)

# `pgrep -f` matches full command lines, not just real Chrome
# processes — anything whose argv happens to *contain* one of these pattern
# strings as free text matches too (a debug echo, a grep, a log line passed
# as an argument). Caught this for real on 2026-08-17: a test command whose
# own text mentioned the Chrome binary path matched itself and froze the
# shell running it, deadlocking mid-script since nothing was left to run the
# thaw. The fix here isn't pattern-perfect matching (still text-based, still
# theoretically matchable by a bystander) — it's a hard backstop that no pid
# in this process's own ancestry ($$  up through init) can ever be frozen,
# so the freeze can never take out the very thing meant to undo it.
freeze_gaming_hogs() {
    FROZEN_PIDS=()
    local pat pid walk
    local -A protected=()
    walk=$$
    while [[ -n "$walk" && "$walk" != "0" && "$walk" != "1" ]]; do
        protected[$walk]=1
        walk="$(ps -o ppid= -p "$walk" 2>/dev/null | tr -d ' ')"
    done
    for pat in "${FREEZE_PATTERNS[@]}"; do
        while IFS= read -r pid; do
            [[ -n "$pid" ]] || continue
            [[ -n "${protected[$pid]:-}" ]] && continue
            kill -STOP "$pid" 2>/dev/null && FROZEN_PIDS+=("$pid")
        done < <(pgrep -f "$pat")
    done
    if [[ ${#FROZEN_PIDS[@]} -gt 0 ]]; then
        echo "freeze-background: paused ${#FROZEN_PIDS[@]} process(es): ${FROZEN_PIDS[*]}" >&2
    fi
}

thaw_gaming_hogs() {
    local pid
    for pid in "${FROZEN_PIDS[@]:-}"; do
        [[ -n "$pid" ]] && kill -CONT "$pid" 2>/dev/null
    done
}
