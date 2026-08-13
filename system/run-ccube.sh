#!/usr/bin/env bash
# run-ccube.sh — launches ccube (rotating 3D terminal cube) fitted to terminal size

# Hide cursor
printf '\033[?25l'
trap "printf '\033[?25h'; exit 0" INT TERM EXIT

BIN="/home/camelandpigeon/Projects/ccube/build/draw_cube"
if [ ! -x "$BIN" ]; then
    BIN="$(which draw_cube 2>/dev/null || which ccube 2>/dev/null)"
fi

if [ ! -x "$BIN" ]; then
    echo "Error: draw_cube binary not found."
    exit 1
fi

# Determine terminal dimensions
lines=$(tput lines 2>/dev/null || echo 20)
cols=$(tput cols 2>/dev/null || echo 90)

# Calculate height and width fitting comfortably inside the pane
# Leave a small margin so terminal does not trigger vertical scrollbars
h=$(( lines > 2 ? lines - 2 : lines ))
w=$(( cols > 4 ? cols - 4 : cols ))

[ "$h" -lt 8 ] && h=8
[ "$w" -lt 16 ] && w=16

exec "$BIN" "$h" "$w"
