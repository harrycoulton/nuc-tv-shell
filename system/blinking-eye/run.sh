#!/usr/bin/env bash
# Launch the blinking eye terminal animation.
# Auto-creates a venv and installs deps on first run.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
VENV="$DIR/.venv"

if [ ! -d "$VENV" ]; then
    python3 -m venv "$VENV"
    "$VENV/bin/pip" install --quiet numpy Pillow
fi

exec "$VENV/bin/python3" "$DIR/eye.py"
