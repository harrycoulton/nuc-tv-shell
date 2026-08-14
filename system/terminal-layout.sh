#!/usr/bin/env bash
# terminal-layout.sh — T-008: spawns the 3-pane terminal layout on workspace 5.
#
# Per CLAUDE.md Workspace 5 (Terminal): left half is ALWAYS Claude Code
# (not a plain shell — resolved 2026-08-13). Right-top quarter runs
# Asciiquarium on a loop (decided 2026-08-13 — this is a real terminal
# program auto-running in its own pane, NOT a revival of the QML
# blinking-eye idea that was tried and removed earlier the same day; that
# was UI-layer ambient decoration, this is just another terminal command).
# Right-bottom quarter is a plain, blank user terminal.
#
# Asciiquarium needs the `asciiquarium` package (Arch `extra` repo, pulls
# in perl-term-animation) — install with the user's own sudo, this script
# never touches package management: `sudo pacman -S asciiquarium`
#
# Each pane still gets a distinct --title (nuc-ai-terminal /
# nuc-user-terminal-1 / nuc-user-terminal-2) for clarity in `hyprctl
# clients`, though nothing currently reads these titles programmatically.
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

# Absolute path, NOT the bare name. These panes are spawned through
# `hl.dsp.exec_cmd`, which runs with the COMPOSITOR's environment — and
# Hyprland's PATH here is the bare system one:
#   /usr/local/sbin:/usr/local/bin:/usr/bin:/usr/bin/site_perl:...
# with no ~/.local/bin, which is where claude lives. `-e claude` therefore
# failed to exec and kitty quietly fell back to a plain shell, so the left pane
# looked fine but was NOT running Claude Code. Nothing errored and --hold had
# nothing to hold, which is why it went unnoticed.
#
# Falls back to the bare name so the script still works anywhere claude IS on
# PATH. Same class of bug is already handled in system/app-launcher.sh, which
# exports an extended PATH for Rofi.
CLAUDE_BIN="$HOME/.local/bin/claude"
[ -x "$CLAUDE_BIN" ] || CLAUDE_BIN="claude"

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

# NOTE: this Hyprland build's Lua config means `hyprctl dispatch` expects a
# Lua dispatcher expression (hl.dsp.*), NOT the classic
# `dispatch <name> <args>` string format — confirmed on-hardware, matches
# the pattern already used in hyprland/config/binds.lua.
#
# Deliberately NOT switching focus to workspace 5 before spawning (fixed
# 2026-08-13) — this script takes ~1.5-2s (the sleeps below are load-
# bearing, see the dwindle split-order comment above), and if the user had
# already navigated elsewhere (e.g. to workspace 6) by the time an explicit
# `hl.dsp.focus({workspace=5})` fired mid-script, it yanked their view back
# to workspace 5 out from under them — this was the real cause of a whole
# session's worth of "workspace 6 taskbar clicks do nothing" confusion,
# traced via Quickshell's own activeWorkspace logging. `hl.dsp.exec_cmd`
# supports the same `[workspace N silent]` placement modifier as classic
# Hyprland's `exec-once` — confirmed on-hardware on a disposable test
# window on an empty workspace — which places each terminal on workspace 5
# without ever touching whichever workspace the user is actually looking
# at. Quickshell's own NavigationController already dispatches a
# window-focus for nuc-ai-terminal the moment Down is pressed on workspace
# 5 (see handleSelectorKey), so no trailing focus call is needed here
# either — that was the same class of disruptive dispatch, just at the end
# instead of the start.
spawn_silent() {
    hyprctl dispatch "hl.dsp.exec_cmd('[workspace $WS silent] $1')" >/dev/null
}

log "Launching left pane (Claude Code, always)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-ai-terminal --hold -e $CLAUDE_BIN"
sleep 0.4

log "Launching top-right pane (splits left/right via dwindle; Asciiquarium, auto-running, restarts if it ever exits)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-1 --hold -e $SCRIPT_DIR/asciiquarium-loop.sh"
sleep 0.4

# Focus nuc-user-terminal-1 so dwindle splits the right pane rather than
# nuc-ai-terminal. With split_width_multiplier = 0.85 in hyprland/config/misc.lua,
# the right pane splits top/bottom rather than side-by-side on both 1440p and 4K.
hyprctl dispatch "hl.dsp.focus({ window = 'title:nuc-user-terminal-1' })" >/dev/null 2>&1 || true
sleep 0.1

log "Launching bottom-right pane (splits the right pane top/bottom; normal user terminal)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-2"
sleep 0.4

# Refocus leftmost pane (Claude Code)
hyprctl dispatch "hl.dsp.focus({ window = 'title:nuc-ai-terminal' })" >/dev/null 2>&1 || true

final_count=$(clients_on_ws5 | jq 'length')
if [ "$final_count" -eq 3 ]; then
    log "Done — 3 terminals on workspace $WS."
else
    log "WARNING: expected 3 terminals on workspace $WS, found $final_count. Check 'hyprctl clients -j' manually."
fi

