#!/usr/bin/env bash
# system/setup.sh — T-002: idempotent CachyOS -> ready-to-configure system.
#
# Safe to re-run: every step checks state before acting.
# Requires sudo (interactive password) and an internet connection.
#
# NOTE on paths vs. the original ticket text: T-002 says symlink
# ~/.config/hyprland -> repo's hyprland/ dir. On the real hardware, Hyprland
# 0.56.2 actually reads ~/.config/hypr/ (with hyprland.lua + config/*.lua
# modules), not ~/.config/hyprland/. This script follows the verified real
# path (~/.config/hypr) rather than the ticket's assumption. It also refuses
# to clobber a real (non-symlink) existing config — it backs it up first,
# since ~/.config/hypr on this machine currently holds live, working config,
# not a placeholder.
#
# Steps 6-7 (config symlinks, and the greetd autologin) swap out your LIVE
# desktop config and boot behaviour, so they are gated behind --with-configs
# and skipped by default. T-006/T-007 are long done and the repo's hyprland/
# is the real config now, so --with-configs is the normal way to run this on a
# NEW box; the gate remains because on an EXISTING one it replaces a working
# desktop. Step 7 changes what happens at boot — read its note first.
#
# ⚠ 2026-08-23: step 7 no longer writes a getty@tty1 override and there is no
# step 8. This box boots through greetd and the login shell is fish; the old
# steps configured a getty that never runs and a ~/.zprofile that does not
# exist. See step 7.
WITH_CONFIGS=0
for arg in "$@"; do
  [ "$arg" = "--with-configs" ] && WITH_CONFIGS=1
done

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES_FILE="$REPO_DIR/system/packages.txt"
log() { echo "[setup.sh] $*"; }

# --- 1. System update -------------------------------------------------
log "Updating system (pacman -Syu)..."
sudo pacman -Syu --noconfirm

# --- 2. Base dev tools --------------------------------------------------
log "Ensuring git + base-devel present..."
sudo pacman -S --needed --noconfirm git base-devel

# --- 3. AUR helper (yay) ------------------------------------------------
if ! command -v yay >/dev/null 2>&1; then
  log "Installing yay (AUR helper)..."
  tmpdir="$(mktemp -d)"
  git clone https://aur.archlinux.org/yay.git "$tmpdir/yay"
  (cd "$tmpdir/yay" && makepkg -si --noconfirm)
  rm -rf "$tmpdir"
else
  log "yay already installed, skipping."
fi

# --- 4. Packages from packages.txt --------------------------------------
log "Installing packages from $PACKAGES_FILE..."
#
# ⚠ packages.txt has THREE prefixes, not two. Until 2026-08-23 this loop knew
# only `aur:`, so `flatpak:tv.kodi.Kodi` fell through to the pacman list,
# pacman errored on an unknown target, and `set -euo pipefail` (above) killed
# the whole script right here. Kodi, PCSX2 and GeForce NOW are the three apps
# that are most of what this box does, and they are all flatpaks — so setup.sh
# aborted before installing any of them, every time.
official_pkgs=()
aur_pkgs=()
flatpak_pkgs=()
while IFS= read -r line; do
  line="${line%%#*}"                 # strip comments
  line="$(echo -n "$line" | xargs)"  # trim whitespace
  [ -z "$line" ] && continue
  if [[ "$line" == aur:* ]]; then
    aur_pkgs+=("${line#aur:}")
  elif [[ "$line" == flatpak:* ]]; then
    flatpak_pkgs+=("${line#flatpak:}")
  else
    official_pkgs+=("$line")
  fi
done < "$PACKAGES_FILE"

if [ "${#official_pkgs[@]}" -gt 0 ]; then
  log "Official repo packages: ${official_pkgs[*]}"
  sudo pacman -S --needed --noconfirm "${official_pkgs[@]}"
fi

if [ "${#aur_pkgs[@]}" -gt 0 ]; then
  log "AUR packages: ${aur_pkgs[*]}"
  yay -S --needed --noconfirm "${aur_pkgs[@]}"
fi

# --- 4b. Flatpaks ----------------------------------------------------------
# Installed --user, matching how they are installed on this box: `flatpak list`
# here reports them as user installs, and the Kodi profile the tile actually
# opens is ~/.var/app/tv.kodi.Kodi/data, which is the user-install location.
# A --system install would put the profile somewhere restore.sh does not write.
if [ "${#flatpak_pkgs[@]}" -gt 0 ]; then
  if ! command -v flatpak >/dev/null 2>&1; then
    log "Installing flatpak itself..."
    sudo pacman -S --needed --noconfirm flatpak
  fi
  log "Flatpaks: ${flatpak_pkgs[*]}"
  flatpak remote-add --user --if-not-exists flathub \
    https://dl.flathub.org/repo/flathub.flatpakrepo
  for app in "${flatpak_pkgs[@]}"; do
    if flatpak info "$app" >/dev/null 2>&1; then
      log "  $app already installed."
      continue
    fi
    # GeForce NOW is not on flathub — system/manifest/flatpak-apps.txt records
    # the origin of each, and NVIDIA ships its own remote.
    if ! flatpak install --user --noninteractive flathub "$app"; then
      log "  WARNING: $app is not on flathub — check system/manifest/flatpak-apps.txt"
      log "           for its origin and add that remote, then re-run."
    fi
  done
fi

# --- 5. Enable services --------------------------------------------------
# NOTE: confirmed on hardware — pipewire/wireplumber/pipewire-pulse are USER
# services (systemctl --user), not system ones. `sudo systemctl enable` on
# them silently no-ops with "not-found". NetworkManager and nordvpnd are the
# real system-level services here.
log "Enabling user services (audio)..."
for svc in pipewire pipewire-pulse wireplumber; do
  if systemctl --user is-enabled "$svc" >/dev/null 2>&1; then
    log "  $svc (user) already enabled."
  else
    log "  enabling $svc (user)..."
    systemctl --user enable --now "$svc" || log "  WARNING: could not enable $svc (installed yet?)"
  fi
done

log "Enabling system services..."
for svc in NetworkManager nordvpnd; do
  if systemctl is-enabled "$svc" >/dev/null 2>&1; then
    log "  $svc already enabled."
  else
    log "  enabling $svc..."
    sudo systemctl enable --now "$svc" || log "  WARNING: could not enable $svc (installed yet?)"
  fi
done

if [ "$WITH_CONFIGS" -ne 1 ]; then
  log "Skipping config symlinks and the greetd autologin (pass --with-configs to run them)."
  log "Done. Re-run any time — every step is idempotent."
  exit 0
fi

# --- 6. Config symlinks ---------------------------------------------------
link_config() {
  local target="$1" source="$2"
  if [ -L "$target" ] && [ "$(readlink -f "$target")" = "$(readlink -f "$source")" ]; then
    log "  $target already symlinked correctly."
    return
  fi
  if [ -e "$target" ] || [ -L "$target" ]; then
    local backup="${target}.bak.$(date +%Y%m%d%H%M%S 2>/dev/null || echo backup)"
    log "  $target exists and isn't the right symlink — backing up to $backup"
    mv "$target" "$backup"
  fi
  mkdir -p "$(dirname "$target")"
  ln -s "$source" "$target"
  log "  linked $target -> $source"
}

log "Linking configs..."
link_config "$HOME/.config/hypr" "$REPO_DIR/hyprland"
link_config "$HOME/.config/quickshell" "$REPO_DIR/quickshell"

# --- 7. Autologin — greetd, NOT getty --------------------------------------
#
# ⚠ Steps 7 and 8 used to write a getty@tty1 autologin override and append an
# `exec Hyprland` block to ~/.zprofile. BOTH were wrong about this box, and
# T-028 (closed 2026-08-23) is what established that:
#
#   - the login prompt is GREETD, which is enabled and running. There was no
#     getty@tty1 override here at all, so the old step 7 was configuring a
#     mechanism that never ran.
#   - the login shell is FISH. There is no ~/.zprofile and nothing would ever
#     have read the block step 8 appended to it.
#   - greetd's own `initial_session` is the autologin, and it runs
#     /usr/bin/start-hyprland — which is the Exec= line in
#     /usr/share/wayland-sessions/hyprland.desktop, and Hyprland's real parent
#     in the live process tree.
#
# system/autologin.conf is left in the tree unused rather than deleted; it is
# the getty fragment the old step 7 wrote.
#
# The work now lives in system/t028-apply.sh, which preflights the session
# command before touching anything, backs the config up, keeps
# [default_session] intact so logout still reaches the greeter, and has
# --revert. Do not reimplement it here.
if [ -x "$REPO_DIR/system/t028-apply.sh" ]; then
  log "Autologin (greetd initial_session) — handing off to system/t028-apply.sh..."
  sudo "$REPO_DIR/system/t028-apply.sh"
  log "  Autologin applied. It takes effect on the next COLD BOOT — do not"
  log "  restart greetd to test it; that ends the session without exercising"
  log "  the boot path. Afterwards, run: ./system/t028-verify.sh"
else
  log "WARNING: system/t028-apply.sh missing — autologin NOT configured."
fi

# --- 8. Starting Hyprland --------------------------------------------------
# Nothing to do. greetd's initial_session runs /usr/bin/start-hyprland
# directly, and Hyprland's own autostart.lua brings up Quickshell. There is no
# shell profile in this path at all — see the note in step 7.

log "Done. Re-run any time — every step is idempotent."
