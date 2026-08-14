#!/usr/bin/env bash
# app-launcher.sh — launches Rofi (or Wofi fallback) with Dune/Liquid-Glass styling.

export LD_LIBRARY_PATH="/home/camelandpigeon/.local/lib:${LD_LIBRARY_PATH}"
export PATH="/home/camelandpigeon/.local/bin:${PATH}"

if command -v rofi >/dev/null 2>&1; then
    rofi -show drun -theme /home/camelandpigeon/nuc-tv-shell/system/rofi-dune.rasi
elif command -v wofi >/dev/null 2>&1; then
    wofi --show drun
else
    echo "No app launcher (rofi/wofi) found." >&2
    exit 1
fi
