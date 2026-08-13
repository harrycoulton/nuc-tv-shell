#!/usr/bin/env bash
# system/setup-hyprpm.sh — install Hyprland compositor plugins via hyprpm.
#
# hyprglass and hyprfx are NOT AUR packages (confirmed: `yay -Ss hyprglass`
# and `yay -Ss hyprfx` both return empty). They're Hyprland plugins, built
# and loaded via Hyprland's own plugin manager, hyprpm.
#
# `hyprpm list` on this machine fails on first run with:
#   [ERR] ensureStateStoreExists: Failed to run a superuser cmd
# — hyprpm needs to create its state store the first time, which needs a
# privileged op. Run this with a real sudo prompt available.

set -euo pipefail
log() { echo "[setup-hyprpm.sh] $*"; }

log "Ensuring hyprpm state store exists (may prompt for sudo)..."
hyprpm list >/dev/null 2>&1 || hyprpm update || true

log "Adding hyprglass..."
hyprpm add https://github.com/hyprnux/hyprglass || log "  WARNING: hyprglass add failed — check the repo still exists/builds against this Hyprland version (0.56.2)"

log "Adding hyprfx..."
hyprpm add https://github.com/xhos/hyprfx || log "  WARNING: hyprfx add failed — check the repo still exists/builds against this Hyprland version (0.56.2)"

log "Enabling both plugins..."
hyprpm enable hyprglass || true
hyprpm enable hyprfx || true

log "hyprpm reload to load enabled plugins..."
hyprpm reload || true

log "Current plugin state:"
hyprpm list

log "Done. If either plugin failed to build, that's real signal the plugin stack in CLAUDE.md needs revisiting for Hyprland 0.56.2 — don't silently drop the visual requirement, flag it."
