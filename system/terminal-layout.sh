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

# Whichever workspace the user is actually looking at when this starts. The
# build below has to focus a pane mid-flight to steer dwindle's split, and
# focusing a window on ws5 drags the VIEW to ws5 with it. This script takes
# ~2s, so without restoring this at the end it hijacks the screen — either at
# boot (where autostart runs it while the user is on ws1) or seconds after a
# Down press, by which time they may have navigated somewhere else entirely.
START_WS="$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty')"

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

# ---- ws5 must be the VISIBLE workspace while we build ----
# Building it off-screen does not work. Observed 2026-08-15 running this from
# ws1: the panes came out mirrored (AI pane a top-left QUARTER, asciiquarium
# the full-height half) and tiled from y=11 with no bar reservation at all.
#
# Two reasons, both structural rather than racy:
#   - dwindle splits against the workspace's real displayed geometry, and the
#     bar's exclusiveZone is only applied to the workspace actually on screen,
#     so an off-screen ws5 is a different size than the one the split ratios in
#     misc.lua (split_width_multiplier) were tuned for.
#   - the focus steering below cannot order the splits on a workspace that is
#     not focused.
#
# So switch to it, build, and let the restore at the end put the view back.
# Guarded on actually needing to build (the idempotent no-op path above has
# already exited), and skipped when the user is on ws5 anyway — which is the
# Down path, and the reason this does not disturb normal use.
if [ -n "$START_WS" ] && [ "$START_WS" != "$WS" ]; then
    log "Temporarily switching to workspace $WS to build the layout (was on $START_WS)."
    hyprctl dispatch "hl.dsp.focus({workspace = $WS})" >/dev/null 2>&1 || true
    sleep 0.4
fi

log "Launching left pane (Claude Code, always)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-ai-terminal --hold -e $CLAUDE_BIN"
sleep 0.4

log "Launching top-right pane (splits left/right via dwindle; Asciiquarium, auto-running, restarts if it ever exits)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-1 --hold -e $SCRIPT_DIR/asciiquarium-loop.sh"
sleep 0.4

# Focus nuc-user-terminal-1 so dwindle splits the right pane rather than
# nuc-ai-terminal. With split_width_multiplier = 1.1 in hyprland/config/misc.lua,
# the right pane splits top/bottom rather than side-by-side on both 1440p and 4K.
hyprctl dispatch "hl.dsp.focus({ window = 'title:nuc-user-terminal-1' })" >/dev/null 2>&1 || true
sleep 0.1

log "Launching bottom-right pane (splits the right pane top/bottom; normal user terminal)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-2"
sleep 0.4

# ⚠ Do NOT focus the AI pane from here.
#
# There used to be a trailing `hl.dsp.focus({window='title:nuc-ai-terminal'})`
# on this line. It was redundant AND actively harmful:
#
#   Redundant — on the Down path NavigationController already dispatches that
#   exact focus itself (focusWindowTitleTimer, see handleSelectorKey's ws5
#   branch), so the pane gets focused either way.
#
#   Harmful — this script runs for ~2s. The dispatch therefore landed LONG
#   after the keypress that started it, and if the user had navigated away in
#   the meantime it yanked the whole view back to ws5. Observed 2026-08-15 as
#   "down-press on the ws7 icon redirects to ws5": Down on ws7 entered
#   app_running, then this stale dispatch dragged the screen to ws5, then the
#   shell's own ws7 focus pulled it back, and the resulting workspace change
#   re-synced the state machine to "selector" — so the user ended up at the
#   bar having flashed through another workspace.
#
# This is the same trap the header describes for the leading focus that was
# removed earlier. Anything focusing a window from this script is a
# fire-and-forget dispatch racing the user's own navigation.

# Put the view back where the user actually had it, if steering the split moved
# it. Skipped when they were already on ws5 (the Down path), so their focus is
# left exactly where the shell wants it.
if [ -n "$START_WS" ]; then
    now_ws="$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty')"
    if [ -n "$now_ws" ] && [ "$now_ws" != "$START_WS" ]; then
        log "Restoring the view to workspace $START_WS (build moved it to $now_ws)."
        hyprctl dispatch "hl.dsp.focus({workspace = $START_WS})" >/dev/null 2>&1 || true
    fi
fi

final_count=$(clients_on_ws5 | jq 'length')
if [ "$final_count" -eq 3 ]; then
    log "Done — 3 terminals on workspace $WS."
else
    log "WARNING: expected 3 terminals on workspace $WS, found $final_count. Check 'hyprctl clients -j' manually."
fi

