#!/usr/bin/env bash
# GeForce NOW (NVIDIA cloud game streaming) launcher — official client.
#
# This is NVIDIA's own Linux build, not a browser wrapper: installed as a
# Flatpak from NVIDIA's own repo (`com.nvidia.geforcenow`, added via
# `flatpak remote-add --user GeForceNOW
# https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo`,
# per NVIDIA's own Linux install instructions), not Flathub. Same install
# shape as PCSX2 (apps/launch-pcsx2.sh) otherwise — user-scope Flatpak, no
# sudo needed. Under the hood it's still a CEF (Chromium Embedded Framework)
# app, same as it always was; the difference from the earlier chromium
# `--app=play.geforcenow.com` version is that this is NVIDIA's own packaging
# with its own window/updater/controller handling, not a hand-rolled kiosk.
#
# --env=LD_PRELOAD=libgamemodeauto.so: same GameMode-inside-the-sandbox
# trick as launch-pcsx2.sh, for the same reason — `gamemoderun` itself
# doesn't cross the Flatpak sandbox boundary the way a plain LD_PRELOAD does.
#
# freeze-background.sh pauses Chrome + blinking-eye (SIGSTOP, not kill) for
# the duration, same as launch-pcsx2.sh/launch-dolphin.sh — see that file.
# Foreground (not exec'd) for the same reason as those two: something has to
# stay alive to thaw on exit.
#
# UNVERIFIED on hardware: not yet run live, so the window class it reports to
# Hyprland (used by windowrules.lua to route it to workspace 3) is a guess,
# not a confirmed value — see the comment there. Launch it once and check
# `hyprctl clients` before trusting the routing.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/freeze-background.sh"
source "$(dirname "${BASH_SOURCE[0]}")/../vpn/vpn-exception.sh"

cleanup() {
    thaw_gaming_hogs
    vpn_exception_end
}
trap cleanup EXIT

freeze_gaming_hogs
# GeForce NOW is latency-sensitive cloud streaming — run VPN-free (see
# vpn/vpn-exception.sh). Falls back to launching over the tunnel if Kodi is
# mid-stream elsewhere; vpn_exception_start already warns on stderr for that.
vpn_exception_start || true
# --force-device-scale-factor: the client UI was unreadable from the couch even
# after T-066 dropped the display to 1080p. This app is CEF (Chromium Embedded
# Framework) under the hood — `files/cef/` in the flatpak — so it takes
# Chromium's own switches, and args after the app id are passed through to it
# rather than eaten by flatpak.
#
# ⚠ UNVERIFIED that the NVIDIA host forwards this to CEF rather than filtering
# its argv. If the UI does not change size, that is the first thing to suspect,
# and the fallback is `--env=GDK_SCALE`-style env inside the sandbox. Test it
# from the TILE, not from a terminal — the tile is the only path that runs the
# VPN exception around it.
#
# TUNING: same knob as system/chrome-flags.conf. Raise together so the two
# surfaces the user named do not drift apart.
flatpak run --env=LD_PRELOAD=/usr/lib/libgamemodeauto.so com.nvidia.geforcenow \
    --force-device-scale-factor=1.5 "$@"
