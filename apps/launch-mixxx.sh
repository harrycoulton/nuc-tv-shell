#!/usr/bin/env bash
# Mixxx DJ launcher.
#
# `--full-screen` is load-bearing: fullscreen CANNOT be set from a Hyprland
# window rule on this build (0.56.2, Lua config) — every spelling of the
# property is silently ignored. See hyprland/config/windowrules.lua's header.
# Mixxx's own flag also has the nice property of applying to the main window
# only, leaving Preferences and the first-run library dialog as normal
# floating windows.
exec mixxx --full-screen "$@"
