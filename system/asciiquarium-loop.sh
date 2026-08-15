#!/usr/bin/env bash
# asciiquarium-loop.sh — replaced by blinking eye animation.
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
exec "$DIR/blinking-eye/eye-loop.sh"
