#!/usr/bin/env bash
# app-launcher.sh — launches normal Rofi on Workspace 5 with bone cream styling.

export LD_LIBRARY_PATH="/home/camelandpigeon/.local/lib:${LD_LIBRARY_PATH}"
export PATH="/home/camelandpigeon/.local/bin:${PATH}"

# Ensure we are focused on Workspace 5 so any spawned app lands on WS5
hyprctl dispatch "hl.dsp.focus({ workspace = 5 })" >/dev/null 2>&1 || true

if command -v rofi >/dev/null 2>&1; then
    rofi -show drun -theme /home/camelandpigeon/nuc-tv-shell/system/rofi-dune.rasi
elif command -v wofi >/dev/null 2>&1; then
    wofi --show drun
else
    echo "No app launcher (rofi/wofi) found." >&2
    exit 1
fi
