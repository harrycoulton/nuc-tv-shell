#!/usr/bin/env bash
# Kodi launcher — selects between the Flatpak and the native Arch package.
#
# ============================================================================
# WHY THERE ARE TWO KODIS ON THIS MACHINE
# ============================================================================
#
# Arch builds `kodi 21.3` against `python 3.14`. Kodi 21 (Omega) targets Python
# 3.8-3.11, and 3.12+ changed the sub-interpreter / thread-state teardown rules
# that Kodi's Python invoker relies on. The result is a hard segfault, always
# with the same signature:
#
#     Thread: LanguageInvoker
#     #0  libpython3.14.so.1.0
#     #3  CPythonInvoker::onExecutionDone()
#     #4  CLanguageInvokerThread::OnExit()
#
# It fires when an addon script finishes, so it hits during ordinary use —
# loading the home screen, opening a listing, starting playback. On 2026-08-14
# it crashed NINE times, several within ~15s of launch with no user input.
#
# This is not fixable in configuration. `python` IS 3.14 on this system and
# kodi.bin is linked against it (`ldd /usr/lib/kodi/kodi.bin | grep python`).
# Rebuilding Kodi against AUR's python311/python312 is possible but also means
# rebuilding the Python modules addons need (pillow, pycryptodomex, simplejson)
# for that interpreter, a ~2-3h C++ build on this 4-thread i5, repeated on
# every Kodi or Python update.
#
# The Flatpak is that same idea already done and maintained: Kodi 21.3 on the
# org.freedesktop.Platform 24.08 runtime, i.e. Python 3.12, with pycryptodome
# and pillow built into the app by its manifest.
#
# HONEST CAVEAT: 3.12 is much closer to supported than 3.14, but upstream
# (xbmc/xbmc#27437) shows Kodi crashing the same way on 3.13 with no fix, and
# there are older reports of 3.12 segfaults. Expect a large improvement, not a
# guarantee. If the Flatpak still crashes, that is worth knowing rather than
# assuming — check `coredumpctl list` and compare the signature.
#
# ============================================================================
# HOW TO SWITCH
# ============================================================================
#
#   KODI_FLAVOUR=flatpak  ~/nuc-tv-shell/apps/launch-kodi.sh   # Flatpak
#   KODI_FLAVOUR=native   ~/nuc-tv-shell/apps/launch-kodi.sh   # Arch package
#
# Change DEFAULT_FLAVOUR below to move the tile/grid launch over permanently.
# The native package is deliberately still installed — nothing was removed,
# so switching back is instant.
#
# PROFILES ARE SEPARATE, ON PURPOSE:
#   native   ~/.kodi
#   flatpak  ~/.var/app/tv.kodi.Kodi/data        (see PROFILE NOTE below)
#            ⚠ NOT .../data/kodi — this line said that until 2026-08-21 and
#            there is nothing at that path. Verified by listing it.
# The Flatpak's profile was COPIED from ~/.kodi, not shared. Two Kodis writing
# one profile is the one reliable way to corrupt it. The cost is that they
# drift: watch history, addon settings and any Trakt authorisation done in one
# will not appear in the other.
#
# ============================================================================

set -uo pipefail

DEFAULT_FLAVOUR="flatpak"
FLAVOUR="${KODI_FLAVOUR:-$DEFAULT_FLAVOUR}"

# -fs            fullscreen. Load-bearing: fullscreen CANNOT be set from a
#                Hyprland window rule on this build (see windowrules.lua).
# --windowing=wayland  native Wayland rather than XWayland.
KODI_ARGS=(-fs --windowing=wayland)

case "$FLAVOUR" in
  flatpak)
    if ! flatpak info tv.kodi.Kodi >/dev/null 2>&1; then
        echo "launch-kodi: Flatpak Kodi not installed, falling back to native" >&2
        exec kodi "${KODI_ARGS[@]}" "$@"
    fi
    exec flatpak run tv.kodi.Kodi "${KODI_ARGS[@]}" "$@"
    ;;
  native)
    exec kodi "${KODI_ARGS[@]}" "$@"
    ;;
  *)
    echo "launch-kodi: unknown KODI_FLAVOUR '$FLAVOUR' (expected flatpak|native)" >&2
    exit 2
    ;;
esac
