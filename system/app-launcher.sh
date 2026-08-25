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
# ---- Which rofi, and why this is not just `exec rofi` (T-075) ----
#
# There are two on this box:
#
#   /usr/bin/rofi          the packaged one, `rofi 2.0.0-1.1`
#   ~/.local/bin/rofi      a from-source build, same upstream version
#
# BOTH report `Version: 2.0.0-dirty`. That suffix is an upstream build-string
# quirk, NOT a sign the local one was built from a working tree — this comment
# claimed it was until the packaged binary was installed and said the same
# thing. Do not use `-dirty` to tell them apart; use the path.
#
# The local build came first (2026-08-14) and this script used to force it by
# putting ~/.local/bin at the FRONT of PATH. That made the launcher depend on
# an unreproducible binary: there is no source tree left on the box, and it
# links a libstartup-notification hand-copied into ~/.local/lib whose owning
# package is not even installed — so `~/.local/bin/rofi -version` fails
# outright without the LD_LIBRARY_PATH shim below.
#
# The repos now carry the SAME upstream version, so the local build buys
# nothing. Prefer the packaged one; fall back to the local build so this keeps
# working on a box where the package is not installed yet.
#
# ⚠ If the launcher ever misbehaves after a rofi update, this is the first
# thing to check: `ROFI_BIN=$HOME/.local/bin/rofi app-launcher.sh` pins it back
# to the old build to rule the package in or out.
if [ -n "${ROFI_BIN:-}" ] && [ -x "$ROFI_BIN" ]; then
    :
elif [ -x /usr/bin/rofi ]; then
    ROFI_BIN=/usr/bin/rofi
elif [ -x "$HOME/.local/bin/rofi" ]; then
    ROFI_BIN="$HOME/.local/bin/rofi"
    # ONLY for the local build. It is the reason this shim exists, and putting
    # ~/.local/lib on the path for the packaged rofi would let a stale
    # hand-copied library shadow a packaged one.
    export LD_LIBRARY_PATH="$HOME/.local/lib:${LD_LIBRARY_PATH:-}"
else
    ROFI_BIN=""
fi

MODE="${1:-drun}"
THEME="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/rofi-dune.rasi"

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

# Ensure we are focused on the PC workspace so any spawned app lands there.
hyprctl dispatch "hl.dsp.focus({ workspace = $(pc_workspace) })" >/dev/null 2>&1 || true

# ---- Scale the theme to the screen (T-060) ----
#
# rofi-dune.rasi authors every size at 4K, exactly as the QML does, and this is
# its `Theme.s()`: read the focused monitor's height and pass the scaled values
# back in. Before this, the launcher was the only surface in the shell sized in
# raw screen pixels — hand-tuned at 1080p, so a display-mode change (T-066 did
# exactly that) would have left it alone at the old size while every other
# surface followed.
#
# The fallback is 1080, the mode this TV actually runs, so a missing hyprctl or
# jq degrades to the right size for this box rather than to a 4K-scaled slab
# covering the screen.
mon_height() {
    local h
    h="$(hyprctl monitors -j 2>/dev/null \
         | jq -r 'first(.[] | select(.focused == true) | .height) // empty')"
    case "$h" in ''|*[!0-9]*) echo 1080 ;; *) echo "$h" ;; esac
}

MON_H="$(mon_height)"

# ---- The launcher's text size is a util-menu setting (T-060) ----
#
# Util > Typography > "Launcher Text" writes `fonts.launcherSize` into
# quickshell/config.json, in AUTHORED (4K) px like every other size in this
# shell. rofi cannot read that file itself, so this pulls it out with jq —
# the same trick `pc_workspace()` above uses — and it goes through S() below
# like everything else.
#
# ⚠ Only the TEXT is a setting. The row pitch is driven by `element-icon`
# (icon + 2*element-padding-v + 2*border), not by the font, which is why the
# window height stays correct across the whole ladder. That holds only while
# the font's line box stays under the icon size; the ladder tops out at 52
# against a 108 icon, so it does.
launcher_font() {
    local v
    v="$(jq -r '.fonts.launcherSize // empty' \
         /home/camelandpigeon/nuc-tv-shell/quickshell/config.json 2>/dev/null)"
    case "$v" in ''|*[!0-9]*) echo 44 ;; *) echo "$v" ;; esac
}

FONT_A="$(launcher_font)"
# The "APPS" prompt is deliberately a step under the list text rather than a
# second setting — it is a label on the input, not something you read down.
PROMPT_A=$(( FONT_A - 4 ))

# Authored (4K) value -> this screen, rounded. Mirrors Theme.s()'s Math.round.
S() { awk -v v="$1" -v h="$MON_H" 'BEGIN { printf "%d", (v * h / 2160) + 0.5 }'; }

# Every size-bearing property in the rasi. Keep this list in step with that
# file: a value authored there but not overridden here stays at 4K scale.
THEME_STR="
window {
    width: $(S 1640)px;
    height: $(S 1260)px;
    padding: $(S 52)px;
    border-radius: $(S 60)px;
}
mainbox { spacing: $(S 36)px; }
inputbar {
    spacing: $(S 32)px;
    padding: $(S 36)px $(S 52)px;
    border-radius: $(S 44)px;
}
prompt { font: \"IBM Plex Mono Bold $(S "$PROMPT_A")\"; }
entry  { font: \"Space Grotesk $(S "$FONT_A")\"; }
listview {
    spacing: $(S 20)px;
    padding: $(S 8)px 0px;
}
element {
    spacing: $(S 44)px;
    padding: $(S 28)px $(S 40)px;
    border-radius: $(S 36)px;
}
element-icon { size: $(S 108)px; }
element-text { font: \"Space Grotesk Medium $(S "$FONT_A")\"; }
"

if [ -n "$ROFI_BIN" ]; then
    exec "$ROFI_BIN" -show "$MODE" -theme "$THEME" \
              -theme-str "$THEME_STR" \
              -font "Space Grotesk $(S "$FONT_A")"
elif command -v wofi >/dev/null 2>&1; then
    exec wofi --show drun
else
    echo "No app launcher (rofi/wofi) found." >&2
    exit 1
fi
