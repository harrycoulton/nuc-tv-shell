#!/usr/bin/env bash
# PCSX2 (PlayStation 2 emulator) launcher.
#
# Installed as a Flatpak (`net.pcsx2.PCSX2`, user scope, flathub) — there is
# no Arch/AUR package for it. Same install shape as Kodi
# (apps/launch-kodi.sh's KODI_FLAVOUR=flatpak): `flatpak install --user`, no
# sudo needed.
#
# -bigpicture: PCSX2's own couch/controller-only big-screen UI — the PS2
#              equivalent of Steam's `-bigpicture`, and arguably a better fit
#              for arrow-key-only nav than PCSX2's normal library view.
# -fullscreen: belt and braces alongside -bigpicture, since (like
#              Kodi/Mixxx/Steam) fullscreen cannot be set from a Hyprland
#              window rule on this build — see windowrules.lua's header.
exec flatpak run net.pcsx2.PCSX2 -bigpicture -fullscreen "$@"
