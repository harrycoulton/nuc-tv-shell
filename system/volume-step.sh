#!/usr/bin/env bash
# system/volume-step.sh — adaptive volume adjuster (T-058)
#
# Behavior:
# - Single isolated click: 1% step
# - Rapid consecutive click (< 350ms) / double click: 5% step
# - Continuous hold: smooth repeat ramping (~2% per tick at repeat rate)

set -euo pipefail

DIR="${1:-up}"

if [ "$DIR" = "mute" ]; then
    wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
    exit 0
fi

STATE_FILE="/tmp/volume-step-state"
NOW_MS=$(date +%s%3N)

LAST_TIME=0
LAST_DIR=""
STREAK=0

if [ -f "$STATE_FILE" ]; then
    read -r LAST_TIME LAST_DIR STREAK < "$STATE_FILE" 2>/dev/null || true
fi

DELTA=$(( NOW_MS - LAST_TIME ))

if [ "$DIR" = "$LAST_DIR" ] && [ "$DELTA" -lt 350 ]; then
    STREAK=$(( STREAK + 1 ))
else
    STREAK=1
fi

echo "$NOW_MS $DIR $STREAK" > "$STATE_FILE"

# Step sizing:
# 1st press (single click) -> 1%
# 2nd press (rapid 2 clicks) -> 5%
# 3rd+ press (rapid / continuous hold) -> 2% per tick
if [ "$STREAK" -eq 1 ]; then
    STEP="1%"
elif [ "$STREAK" -eq 2 ]; then
    STEP="5%"
else
    STEP="2%"
fi

if [ "$DIR" = "up" ]; then
    wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ "${STEP}+"
elif [ "$DIR" = "down" ]; then
    wpctl set-volume @DEFAULT_AUDIO_SINK@ "${STEP}-"
fi
