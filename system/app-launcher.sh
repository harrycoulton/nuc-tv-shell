#!/usr/bin/env bash
# app-launcher.sh — opens Rofi on the PC workspace.
#
#   app-launcher.sh [mode]
#
# `mode` is any mode enabled in system/rofi-dune.rasi — drun (default), run,
# window, filebrowser, combi, keys. Rofi is a general launcher, not just an app
# menu; this script used to hardcode `-show drun`, which is the only reason it
# looked like one. Shift+Left / Shift+Right cycle modes from inside Rofi too.
#
# PATH/LD_LIBRARY_PATH are exported because rofi here is a user-local build in
# ~/.local/bin against libs in ~/.local/lib, and this script is spawned by
# Quickshell with the compositor's environment, which has neither.

export LD_LIBRARY_PATH="/home/camelandpigeon/.local/lib:${LD_LIBRARY_PATH}"
export PATH="/home/camelandpigeon/.local/bin:${PATH}"

MODE="${1:-drun}"
THEME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/rofi-dune.rasi"

# The PC workspace id, read from the shell's own config rather than written
# here. This has now been wrong twice across two reorders (6 -> 4 -> 5) because
# it was a literal in a file nobody thinks of as holding a workspace id. The
# fallback is the current value, for the case where jq or the config is missing.
pc_workspace() {
    local id
    id="$(jq -r '.workspaces[] | select(.key == "pc") | .id' \
          /home/camelandpigeon/nuc-tv-shell/quickshell/config.json 2>/dev/null)"
    case "$id" in ''|*[!0-9]*) echo 5 ;; *) echo "$id" ;; esac
}

# Ensure we are focused on the PC workspace so any spawned app lands there.
hyprctl dispatch "hl.dsp.focus({ workspace = $(pc_workspace) })" >/dev/null 2>&1 || true

if command -v rofi >/dev/null 2>&1; then
    exec rofi -show "$MODE" -theme "$THEME"
elif command -v wofi >/dev/null 2>&1; then
    exec wofi --show drun
else
    echo "No app launcher (rofi/wofi) found." >&2
    exit 1
fi
