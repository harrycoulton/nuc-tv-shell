#!/usr/bin/env bash
# window-manager.sh — robust window management for nuc-tv-shell.
# Commands:
#   list [ws|all|minimized]   — output JSON list of windows (default: the PC workspace)
#   focus <address>           — focus window by address
#   close <address> [pid]     — close window gracefully via Hyprland + SIGTERM fallback
#   minimize <address>        — park the window on the shelf (workspace 99)
#   restore <address> [ws]    — bring a minimized window back (default: active workspace)
#   toggle <address>          — toggle the window's floating state
#
# ── Why minimize/restore look the way they do ────────────────────────────────
# Three hardware-verified facts about this Hyprland build shape all of this
# (2026-08-14). Do not "simplify" any of it without re-testing them.
#
# 1. ⚠ CORRECTED 2026-08-20. This used to read: "`hl.dsp.window.move` has no
#    window/address argument at all ... so moving a *specific* window means
#    focus-it-then-move-it." **That is not true on Hyprland 0.56.2.**
#    `hl.dsp.window.move({ workspace = N, window = 'address:0x...' })` honours
#    the selector. Verified by control test, not by reading docs: a window that
#    was neither focused nor on a visible workspace moved on command while
#    `hyprctl activewindow` stayed on an unrelated terminal throughout.
#
#    The focus-then-move dance built on the old belief is what BROKE RESTORE
#    (T-053): it focused the window first, and a window parked on the invisible
#    shelf cannot be focused, so `hl.get_active_window()` never matched and
#    every restore refused itself. Minimize survived only because the window
#    happened to be on a visible workspace at the time.
#
#    `hl.dsp.window.close` is a DIFFERENT dispatcher and genuinely does ignore
#    its address — see the `close` action, which kills by PID for that reason.
#    Do not generalise from one to the other in either direction.
#
# 2. DO NOT PARK WINDOWS ON A SPECIAL WORKSPACE. A window on `special:*` cannot
#    be focused again: `hl.dsp.focus({window = 'address:...'})` silently refuses
#    it (focus history is unchanged), `hl.dsp.workspace.toggle_special` ignores
#    every table argument and only ever toggles `special:special` (it takes a
#    POSITIONAL name, `toggle_special('minimized')`), and
#    `hl.dsp.workspace.change_id` refuses with "cannot change id of workspace
#    with a managed id". The only way back is `hl.dsp.focus({last = true})`,
#    which works only while it happens to be the previously-focused window.
#    An earlier version of this script parked windows on `special:minimized` and
#    ate a live terminal session. We park on a normal workspace (99) instead,
#    which stays addressable.
#
# 3. The ate-a-terminal bug (UX-004) came from focus and move being two
#    separate dispatches: focus snapped back between them and the WRONG window
#    moved. Addressing the move directly removes that race at the source —
#    there is no window-identity window to lose when the address travels with
#    the dispatch — so the guarded focus-then-check helper is gone.
#
# `silent = true` keeps the TV from following the window, so no trailing focus
# dispatch is needed to put the view back either.
#
# Every move is still CONFIRMED by re-reading `hyprctl clients`, never by the
# dispatcher's "ok" — CLAUDE.md rule 3.

ACTION="${1:-list}"
TARGET="${2:-}"
EXTRA="${3:-}"

# The shelf. A normal (addressable) workspace far outside the 1-6 range the
# selector bar uses, so nothing else in the shell ever navigates to it.
MINIMIZED_WS="99"

# The PC workspace id, read from the shell's own config rather than written
# here. This has now been wrong twice across two reorders (6 -> 4 -> 5) because
# it was a literal in a file nobody thinks of as holding a workspace id. The
# fallback is the current value, for the case where jq or the config is missing.
# Asks by ROLE, falling back to the key (T-080). `role == "desktop"` is what
# the workspace DOES; `key == "pc"` is what it is called, and a rename in the
# settings page would silently send every launched app to the wrong workspace.
# `first(...)` because jq would otherwise print every match on its own line and
# the numeric guard below would reject the multi-line result outright.
pc_workspace() {
    local id
    id="$(jq -r 'first(.workspaces[] | select(.role == "desktop") | .id)
                 // first(.workspaces[] | select(.key == "pc") | .id)
                 // empty' \
          /home/camelandpigeon/nuc-tv-shell/quickshell/config.json 2>/dev/null)"
    case "$id" in ''|*[!0-9]*) echo 5 ;; *) echo "$id" ;; esac
}

normalize_addr() {
    local a="$1"
    [[ "$a" != 0x* ]] && a="0x$a"
    printf '%s' "$a"
}

# Move one specific window to a workspace, by address.
#   move_window_addressed <address> <target-ws> [workspace-to-leave-the-view-on]
# Prints nothing on success; exits non-zero if the window did not actually move.
#
# ⚠ `silent = true` does NOT keep the view put when the window being moved is
# the focused one — measured 2026-08-20: minimizing the only window on the PC
# workspace took the TV to the shelf (ws99) with the user's page gone. Pass
# view_ws to park the view, and keep it in the SAME dispatch so nothing can
# land between the move and the re-focus.
move_window_addressed() {
    local addr="$1" target_ws="$2" view_ws="$3"
    local out
    if [ -n "$view_ws" ]; then
        out=$(hyprctl dispatch "(function()
            hl.dispatch(hl.dsp.window.move({ workspace = $target_ws, window = 'address:$addr', silent = true }))
            return hl.dsp.focus({ workspace = $view_ws })
        end)()" 2>&1)
    else
        out=$(hyprctl dispatch "hl.dsp.window.move({ workspace = $target_ws, window = 'address:$addr', silent = true })" 2>&1)
    fi
    case "$out" in
        *error*) echo "window-manager: dispatch failed: $out" >&2; return 1 ;;
    esac
    # Confirm by external effect, not by the dispatcher's "ok".
    python3 -c "
import json, subprocess, sys, time
addr, ws = sys.argv[1].lower(), sys.argv[2]
for _ in range(12):
    try:
        clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j']))
    except Exception:
        clients = []
    for c in clients:
        if c.get('address', '').lower() == addr:
            if str(c.get('workspace', {}).get('id')) == ws:
                sys.exit(0)
    time.sleep(0.05)
sys.exit(1)
" "$addr" "$target_ws"
}

current_ws() {
    # jq, not python3 — see the `list` action's note. Same reason, smaller stake.
    hyprctl activeworkspace -j | jq -r '.id'
}

case "$ACTION" in
    list)
        # 4 == PC. This was 6, which meant PC before the 2026-08-15 reorder
        # and means UTIL after it. Every in-shell caller passes an explicit
        # workspace, so this is the CLI fallback only — but a stale default
        # that silently lists the wrong workspace is exactly the hazard
        # STATE.md's "Ticket-number hazard" section warns about for numbers.
        WS="${TARGET:-4}"
        # ---- jq, not python3 — this is the shell's hot path (T-069) ----
        #
        # Measured on this box: the python version of this action took 52-57ms
        # per call, of which `hyprctl clients -j` itself was 6ms. The other ~48
        # were the interpreter starting up. That cost is not academic — the
        # terminal workspace's reveal cannot start until these rects arrive
        # (TerminalWorkspace holds the cover fully closed rather than guessing
        # geometry, deliberately, see T-052), so every arrival paid it as a
        # visible stall before anything moved. The jq version is ~15ms.
        #
        # The two implementations were diffed field-for-field before the swap,
        # against the live compositor AND against synthetic input covering an
        # address with no `0x`, an empty title falling back to class, an empty
        # title AND class falling back to "App", a floating window, a parked
        # window, a window on another workspace, and two windows sharing an x
        # so the sort tiebreaks on y. Identical output in every case.
        #
        # The move/close actions further down still use python3. They poll with
        # sleeps and nothing waits on them mid-animation, so the startup cost
        # is not worth the risk of rewriting them.
        active_addr="$(hyprctl activewindow -j | jq -r '(.address // "") | ascii_downcase')"
        hyprctl clients -j | jq -c \
            --arg ws "$WS" --arg minws "$MINIMIZED_WS" --arg active "$active_addr" '
          [ .[]
            | (.workspace.id // "" | tostring) as $wsid
            | ($wsid == $minws) as $ismin
            | select(
                if   $ws == "minimized" then $ismin
                elif $ws == "all"       then true
                # A parked window is not "on" any normal workspace any more.
                else ($ismin | not) and $wsid == $ws
                end
              )
            | (if (.address // "") | startswith("0x")
               then .address else "0x" + (.address // "") end) as $addr
            | {
                address:  $addr,
                title:    (if   (.title // "") != "" then .title
                           elif (.class // "") != "" then .class
                           else "App" end),
                appClass: (.class // ""),
                pid:      (.pid // 0),
                tileX:    (.at[0] // 999999),
                # Real screen geometry. The shell'"'"'s terminal reveal has to line
                # its droplets up with the panes exactly, and computing that
                # from gaps and a bar height is how it ended up 171px out —
                # Hyprland already knows, so pass it through. (Quickshell'"'"'s own
                # toplevel model is no use for this: lastIpcObject is not
                # refreshed when the COMPOSITOR resizes a window, so it reports
                # the pre-bar geometry.)
                x:        (.at[0] // 0),
                y:        (.at[1] // 0),
                w:        (.size[0] // 0),
                h:        (.size[1] // 0),
                floating: (.floating // false),
                minimized: $ismin,
                isFocused: (($addr | ascii_downcase) == $active and ($ismin | not))
              }
          ]
          | sort_by(.x, .y)
        ' 2>/dev/null || echo "[]"
        ;;

    focus)
        if [ -n "$TARGET" ]; then
            ADDR="$(normalize_addr "$TARGET")"
            hyprctl dispatch "hl.dsp.focus({ window = 'address:$ADDR' })" >/dev/null 2>&1 || true
        fi
        ;;

    close)
        if [ -n "$TARGET" ]; then
            ADDR="$(normalize_addr "$TARGET")"
            # DO NOT call hl.dsp.window.close({address = ...}) here. It ignores
            # the address and closes the FOCUSED window — clicking ✕ on a pill
            # for a window that isn't focused would close whatever *is*. Closing
            # by PID targets the exact instance, which is the whole point of a
            # per-pill close button.
            #
            # SIGTERM, never SIGKILL: Kodi saves state on it and Chromium exits
            # cleanly instead of offering crash recovery next launch.
            if [ -n "$EXTRA" ] && [ "$EXTRA" -gt 0 ] 2>/dev/null; then
                kill -15 "$EXTRA" 2>/dev/null || true
            fi
            # Look the PID up ourselves if the caller didn't pass one.
            python3 -c "
import json, subprocess, os, signal, sys
target_addr = sys.argv[1].lower()
try:
    clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j']))
    for c in clients:
        addr = c.get('address', '').lower()
        if addr == target_addr or ('0x' + addr) == target_addr:
            pid = c.get('pid', 0)
            if pid > 0:
                os.kill(pid, signal.SIGTERM)
except Exception:
    pass
" "$ADDR" >/dev/null 2>&1 || true
        fi
        ;;

    minimize)
        if [ -n "$TARGET" ]; then
            ADDR="$(normalize_addr "$TARGET")"
            HERE="$(current_ws)"
            # Leave the view exactly where it is — minimizing must not navigate.
            if ! move_window_addressed "$ADDR" "$MINIMIZED_WS" "$HERE"; then
                echo "minimize: refused — could not confirm $ADDR moved to the shelf" >&2
                exit 1
            fi
        fi
        ;;

    restore)
        if [ -n "$TARGET" ]; then
            ADDR="$(normalize_addr "$TARGET")"
            WS="$EXTRA"
            [ -z "$WS" ] && WS="$(current_ws)"
            # Never restore onto the shelf itself, or onto a special workspace.
            # Falls back to the PC workspace, which is where the dock that owns
            # minimize/restore lives.
            case "$WS" in
                "$MINIMIZED_WS"|-*|special*|"") WS="$(pc_workspace)" ;;
            esac
            # Restore lands the view ON the target — that IS where the user
            # asked to go, unlike minimize.
            if ! move_window_addressed "$ADDR" "$WS" "$WS"; then
                echo "restore: refused — could not confirm $ADDR moved to workspace $WS" >&2
                exit 1
            fi
            # Land focus on the restored window so it is obvious where it went.
            hyprctl dispatch "hl.dsp.focus({ window = 'address:$ADDR' })" >/dev/null 2>&1 || true
        fi
        ;;

    toggle)
        if [ -n "$TARGET" ]; then
            ADDR="$(normalize_addr "$TARGET")"
            # Same one-call pattern: toggle_floating also acts on the focused
            # window regardless of the address argument it accepts.
            hyprctl dispatch "(function()
                hl.dispatch(hl.dsp.focus({ window = 'address:$ADDR' }))
                local w = hl.get_active_window()
                if not (w and w.address == '$ADDR') then return hl.dsp.no_op() end
                return hl.dsp.window.toggle_floating({})
            end)()" >/dev/null 2>&1 || true
        fi
        ;;

    *)
        echo "Usage: window-manager.sh [list|focus|close|minimize|restore|toggle] [target] [extra]"
        ;;
esac
