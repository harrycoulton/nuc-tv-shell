#!/usr/bin/env bash
# eye-loop.sh — keeps blinking eye running in workspace 5's top-right pane.
# Restarts automatically if it ever exits so the pane stays ambient.
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
VENV="$DIR/.venv"

if [ ! -d "$VENV" ] || [ ! -x "$VENV/bin/python3" ]; then
    bash "$DIR/run.sh" || {
        python3 -m venv "$VENV"
        "$VENV/bin/pip" install --quiet numpy Pillow
    }
fi

while true; do
    "$VENV/bin/python3" "$DIR/eye.py"
    sleep 1
done
