#!/usr/bin/env bash
# terminal-layout.sh — T-008: spawns the 3-pane terminal layout on workspace 5.
#
# Per CLAUDE.md Workspace 5 (Terminal): left half is ALWAYS Claude Code
# (not a plain shell — resolved 2026-08-13). Right-top quarter runs
# the ASCII Blinking Eye animation on a loop (system/blinking-eye/eye-loop.sh).
# Right-bottom quarter is a plain, blank user terminal.
#
# Each pane still gets a distinct --title (nuc-main-terminal /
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
# Diagnostics go to a FILE as well as stderr. This script runs from Hyprland's
# autostart through `hl.dsp.exec_cmd`, whose stdout is discarded — so
# check_layout's "WARNING: layout is MIRRORED" has been reporting into a void
# since it was written, and a wrong layout at boot left no trace anywhere.
# Found while working T-052: ws5 came up wrong and there was nothing to read.
# stderr rather than stdout because several helpers here capture stdout with
# command substitution.
LAYOUT_LOG="/tmp/terminal-layout.log"
log() {
    printf '[terminal-layout.sh] %s\n' "$*" >&2
    printf '%s [terminal-layout.sh] %s\n' "$(date '+%H:%M:%S')" "$*" >> "$LAYOUT_LOG" 2>/dev/null || true
}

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

# ── If you ever add a `-e <command>` to a pane here, use an ABSOLUTE PATH ────
# These panes are spawned through `hl.dsp.exec_cmd`, which runs with the
# COMPOSITOR's environment, and Hyprland's PATH here is the bare system one:
#   /usr/local/sbin:/usr/local/bin:/usr/bin:/usr/bin/site_perl:...
# with no `~/.local/bin`. The left pane used to run `-e claude` and this bit:
# the exec failed, kitty quietly fell back to a plain shell, and the pane
# LOOKED right while running nothing. Nothing errored, and `--hold` had nothing
# to hold, which is why it went unnoticed for so long. The same class of bug is
# handled in system/app-launcher.sh, which exports an extended PATH for Rofi.
#
# T-059 removed that `-e` entirely — the left pane is a plain terminal now, at
# the user's request, because Claude Code re-asked "do you trust the files in
# this folder?" on every single layout build.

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
# window-focus for nuc-main-terminal the moment Down is pressed on workspace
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
spawn_silent "kitty --config $KITTY_CONF --title nuc-main-terminal"
sleep 0.4

log "Launching top-right pane (splits left/right via dwindle; Blinking Eye ASCII, auto-running)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-1 --hold -e $SCRIPT_DIR/blinking-eye/eye-loop.sh"
sleep 0.4

# ---- Focus the right pane, and PROVE it landed ----
#
# dwindle splits the FOCUSED window's node, so this single dispatch is what
# decides the whole layout. It used to be fire-and-forget:
#
#     hyprctl dispatch "...focus..." >/dev/null 2>&1 || true
#     sleep 0.1
#
# — output discarded, failure swallowed by `|| true`, and 0.1s of blind hope
# that focus had landed before the next spawn. When it had not, term3 split the
# pane that was still focused (the AI one) and the layout came out MIRRORED:
# Claude squeezed into a top-left QUARTER and the decorative eye given the
# entire full-height right column, which is the exact opposite of this file's
# own header. That is the state ws5 was found in on 2026-08-16, and it had been
# blamed on building off-screen once already — the workspace switch above was
# added for it and did not fix it, because this was the real cause.
#
# The dispatch form itself is fine and was verified empirically (the autogen
# stub types it as `fun(...)` and documents nothing): a bogus title answers
# "warning: hl.focus: window not found", so the call parses and acts. It is the
# TIMING that was never checked.
#
# So: poll until the compositor agrees, and fail loudly rather than silently
# building the wrong layout.
focus_and_confirm() {
    local title="$1"
    local out
    out="$(hyprctl dispatch "hl.dsp.focus({ window = 'title:$title' })" 2>&1)"
    case "$out" in
        *"not found"*|*error*)
            log "WARNING: focus dispatch for $title said: $out" ;;
    esac

    for _ in $(seq 1 30); do
        if [ "$(hyprctl activewindow -j 2>/dev/null | jq -r '.title // empty')" = "$title" ]; then
            return 0
        fi
        sleep 0.1
    done

    log "WARNING: $title never took focus — the split order is not guaranteed"
    log "         and the layout may come out mirrored. See the note above."
    return 1
}

# Focus nuc-user-terminal-1 so dwindle splits the RIGHT pane rather than
# nuc-main-terminal. With split_width_multiplier = 1.1 in hyprland/config/misc.lua,
# the right pane splits top/bottom rather than side-by-side on both 1440p and 4K.
focus_and_confirm nuc-user-terminal-1 || true

log "Launching bottom-right pane (splits the right pane top/bottom; normal user terminal)..."
spawn_silent "kitty --config $KITTY_CONF --title nuc-user-terminal-2"
sleep 0.4

# ---- Assert the right pane stacked, instead of hoping dwindle chose to ----
#
# This is the fix that finally made ws5 deterministic (2026-08-16), and the
# important part is what it REPLACES: three rounds of tuning
# `dwindle.split_width_multiplier` (0.85 -> 1.0 -> 1.1), each justified by a
# different reading of when dwindle splits side-by-side.
#
# That lever does not control this split. Measured on hardware the same day:
# rebuilding ws5 at 1.1 and at 0.75 produced the IDENTICAL wrong result, three
# columns of 1246 / 604 / 616. No two aspect-ratio models even agree on which
# value should have worked, and `preserve_split = true` is a strong candidate
# for why — the right half inherits its parent's orientation regardless of the
# multiplier. So the multiplier was left at 1.1 and the geometry is now
# asserted directly rather than predicted.
#
# `hl.dsp.layout('togglesplit')` flips the FOCUSED window's parent split. Form
# verified empirically — `hl.dsp.layout('dwindle','togglesplit')` answers
# "Unknown dwindle layoutmsg: dwindle", so the message is the first and only
# argument.
#
# ⚠ Focus has to be REAL for this to hit the right node. `hyprctl activewindow`
# reports the last-focused window even while Quickshell holds the exclusive
# keyboard grab in its selector state, so it will happily report success
# against a window on another workspace — that is exactly how the first
# attempts at this silently toggled the split of the dev terminal on ws7. Hence
# focus_and_confirm, and hence the geometry re-check afterwards, which is the
# only thing that actually proves it worked.
if [ "$(clients_on_ws5 | jq 'length')" -eq 3 ]; then
    same_row=$(clients_on_ws5 | jq -r '
        [ .[] | select(.title | startswith("nuc-user-terminal")) | .at[1] ]
        | if length == 2 and .[0] == .[1] then "yes" else "no" end')

    if [ "$same_row" = "yes" ]; then
        log "Right pane came out side-by-side — flipping it to stacked."
        if focus_and_confirm nuc-user-terminal-2; then
            hyprctl dispatch "hl.dsp.layout('togglesplit')" >/dev/null 2>&1 || true
            sleep 0.4
        else
            log "WARNING: could not focus nuc-user-terminal-2, leaving the split as it is."
        fi
    fi
fi

# ⚠ Do NOT focus the AI pane from here.
#
# There used to be a trailing `hl.dsp.focus({window='title:nuc-main-terminal'})`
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

# ---- Check the SHAPE, not just the count ----
#
# Three terminals in the wrong places counted as success for months. The
# mirrored build this script was found producing had all three panes present
# and passed the count check below cleanly, so nothing ever said the layout was
# wrong — it just looked wrong on the TV, which is a bad way to find out.
#
# The contract from this file's header: the AI pane is the FULL-HEIGHT LEFT
# half, the other two are stacked on the right. So the AI pane must be the
# tallest, and must start left of both others.
check_layout() {
    local js; js="$(clients_on_ws5)"
    local ai_h ai_x other_max_h other_min_x
    ai_h=$(echo "$js" | jq -r '[.[] | select(.title=="nuc-main-terminal") | .size[1]] | first // 0')
    ai_x=$(echo "$js" | jq -r '[.[] | select(.title=="nuc-main-terminal") | .at[0]] | first // 99999')
    other_max_h=$(echo "$js" | jq -r '[.[] | select(.title!="nuc-main-terminal") | .size[1]] | max // 0')
    other_min_x=$(echo "$js" | jq -r '[.[] | select(.title!="nuc-main-terminal") | .at[0]] | min // 0')

    if [ "$ai_h" -le "$other_max_h" ] || [ "$ai_x" -ge "$other_min_x" ]; then
        log "WARNING: layout is MIRRORED or otherwise wrong."
        log "         nuc-main-terminal is ${ai_h}px tall at x=${ai_x};"
        log "         the tallest other pane is ${other_max_h}px and the leftmost is at x=${other_min_x}."
        log "         Expected the AI pane to be the tallest AND the leftmost —"
        log "         see the focus_and_confirm note above."
        return 1
    fi
    log "Layout OK — AI pane is the full-height left half (${ai_h}px at x=${ai_x})."
    return 0
}

final_count=$(clients_on_ws5 | jq 'length')
if [ "$final_count" -eq 3 ]; then
    log "Done — 3 terminals on workspace $WS."
    check_layout || true
else
    log "WARNING: expected 3 terminals on workspace $WS, found $final_count. Check 'hyprctl clients -j' manually."
fi

