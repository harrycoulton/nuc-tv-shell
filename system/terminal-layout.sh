#!/usr/bin/env bash
# terminal-layout.sh — T-008: spawns the 3-pane terminal layout on workspace 5.
#
# Per CLAUDE.md Workspace 5 (Terminal): left half AI terminal, right-top
# quarter, right-bottom quarter (user terminals; right-top shows a blinking
# eye animation when idle — that's Quickshell-side, T-018/BlinkingEye.qml,
# not this script's job).
#
# Layout mechanism: relies on dwindle's default split-along-longer-axis
# behaviour, not manual resize math. Workspace 5 fills the full 4K (3840x2160,
# wider than tall) screen, so the first split (term1 -> term1+term2) goes
# vertical (left/right halves). The right half (~1920x2160, taller than
# wide) then splits horizontally (top/bottom) when term3 opens while term2
# is focused. This matches the ticket's target sizing without needing
# explicit hyprctl resizeactive calls — verified on-hardware before shipping
# this; if dwindle's behaviour ever changes, add explicit resize/move
# dispatches here as the ticket's own fallback suggests.
#
# Idempotency: if all 3 terminals already exist, no-op. If some exist
# (e.g. user closed one), the simplest reliable fix is to close whatever's
# left and rebuild cleanly — not fine-grained gap-filling, which can't
# reliably target a specific quadrant through auto-tiling alone.

set -euo pipefail
log() { echo "[terminal-layout.sh] $*"; }

WS=5
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KITTY_CONF="$SCRIPT_DIR/kitty-tv.conf"

clients_on_ws5() {
    hyprctl clients -j | jq -r --argjson ws "$WS" '[.[] | select(.workspace.id == $ws)]'
}

count=$(clients_on_ws5 | jq 'length')

if [ "$count" -eq 3 ]; then
    log "3 terminals already on workspace $WS — nothing to do."
    exit 0
fi

if [ "$count" -gt 0 ]; then
    log "$count terminal(s) already on workspace $WS (expected 0 or 3) — closing and rebuilding cleanly."
    # NOTE: hl.dsp.window.close({address=...}) looked plausible but is a
    # dead end — confirmed on-hardware it silently only closes the
    # currently-FOCUSED window and ignores the address entirely when the
    # target isn't focused (returns "ok", does nothing). Killing by PID
    # (already available from hyprctl clients -j) is what actually works.
    for pid in $(clients_on_ws5 | jq -r '.[].pid'); do
        kill "$pid" 2>/dev/null || true
    done
    sleep 0.3
fi

log "Switching to workspace $WS..."
# NOTE: this Hyprland build's Lua config means `hyprctl dispatch` expects a
# Lua dispatcher expression (hl.dsp.*), NOT the classic
# `dispatch <name> <args>` string format — confirmed on-hardware, matches
# the pattern already used in hyprland/config/binds.lua.
hyprctl dispatch "hl.dsp.focus({workspace = $WS})" >/dev/null

log "Launching left pane (AI terminal)..."
kitty --config "$KITTY_CONF" >/dev/null 2>&1 &
sleep 0.4

log "Launching right pane (splits left/right via dwindle)..."
kitty --config "$KITTY_CONF" >/dev/null 2>&1 &
sleep 0.4

log "Launching bottom-right pane (splits the right pane top/bottom)..."
kitty --config "$KITTY_CONF" >/dev/null 2>&1 &
sleep 0.4

final_count=$(clients_on_ws5 | jq 'length')
if [ "$final_count" -eq 3 ]; then
    log "Done — 3 terminals on workspace $WS."
else
    log "WARNING: expected 3 terminals on workspace $WS, found $final_count. Check 'hyprctl clients -j' manually."
fi
