#!/usr/bin/env bash
# asciiquarium-loop.sh — keeps Asciiquarium running in workspace 5's
# top-right pane (terminal-layout.sh). Restarts automatically if it ever
# exits (accidental q/Ctrl-C, terminal resize hiccup, etc.) so the pane
# stays ambient/auto-running rather than dropping to a dead shell.
#
# Split out as its own script (rather than an inline `bash -c '...'` in
# terminal-layout.sh) because that command is passed through
# `hl.dsp.exec_cmd('...')` — a single-quoted Lua string — and this loop
# needs its own single quotes internally, which would otherwise close the
# Lua string early.
#
# Needs the `asciiquarium` package (Arch `extra` repo, pulls in
# perl-term-animation): sudo pacman -S asciiquarium

set -uo pipefail

while true; do
    asciiquarium
    sleep 1
done
