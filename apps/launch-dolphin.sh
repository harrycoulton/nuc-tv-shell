#!/usr/bin/env bash
# Dolphin (GameCube/Wii emulator) launcher.
#
# NOTE: there are two completely different programs called "dolphin" on this
# box — KDE's Dolphin *file manager* (`/usr/bin/dolphin`) and the GameCube/Wii
# *emulator* (`/usr/bin/dolphin-emu`, package `dolphin-emu`). This launches
# the emulator. Do not "fix" this to `dolphin`.
#
# `-C Dolphin.Display.Fullscreen=True` is a best-effort port of the same
# fullscreen-can't-come-from-a-window-rule constraint documented in
# hyprland/config/windowrules.lua's header (Kodi/Mixxx/Steam all set
# fullscreen from their own launch flag, not a rule). UNVERIFIED — Dolphin has
# no dedicated `--fullscreen` CLI flag, only the generic `-C` config
# override, and its effect on the *render* window only shows up once a game
# is actually booted. If a game doesn't come up fullscreen, check this key
# name against Dolphin's own docs/`Dolphin.ini` before assuming it's wrong.
#
# freeze-background.sh pauses Chrome + blinking-eye (SIGSTOP, not kill) for
# the duration — see that file for why those two and nothing else. This is
# why this no longer `exec`s: something has to stay alive to thaw them once
# Dolphin exits, so Dolphin runs in the foreground and this script exits
# with its status instead of being replaced by it.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/freeze-background.sh"
trap thaw_gaming_hogs EXIT

freeze_gaming_hogs
gamemoderun dolphin-emu -C Dolphin.Display.Fullscreen=True "$@"
