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
# Steps 6-8 (config symlinks, autologin, Hyprland-on-tty1) swap out your
# LIVE desktop config/boot behaviour. They're gated behind --with-configs
# and skipped by default, because until T-006/T-007 build out the real
# hyprland/ Lua modules, the repo's copy is just a placeholder — symlinking
# it in now would blank your working config (recoverably, via backup, but
# still disruptive). Run with --with-configs once T-006/T-007 are done.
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
official_pkgs=()
aur_pkgs=()
while IFS= read -r line; do
  line="${line%%#*}"                 # strip comments
  line="$(echo -n "$line" | xargs)"  # trim whitespace
  [ -z "$line" ] && continue
  if [[ "$line" == aur:* ]]; then
    aur_pkgs+=("${line#aur:}")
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
  log "Skipping config symlinks / autologin / Hyprland-on-tty1 (pass --with-configs to run them, once T-006/T-007 are done)."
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

# --- 7. Autologin on tty1 --------------------------------------------------
AUTOLOGIN_DIR="/etc/systemd/system/getty@tty1.service.d"
AUTOLOGIN_CONF="$AUTOLOGIN_DIR/autologin.conf"
if [ -f "$AUTOLOGIN_CONF" ] && grep -q "autologin $USER" "$AUTOLOGIN_CONF" 2>/dev/null; then
  log "Autologin already configured for $USER."
else
  log "Configuring autologin for $USER on tty1..."
  sudo mkdir -p "$AUTOLOGIN_DIR"
  sed "s/__USER__/$USER/" "$REPO_DIR/system/autologin.conf" | sudo tee "$AUTOLOGIN_CONF" >/dev/null
  sudo systemctl daemon-reload
fi

# --- 8. Launch Hyprland on tty1 login --------------------------------------
ZPROFILE="$HOME/.zprofile"
touch "$ZPROFILE"
if grep -q "exec Hyprland" "$ZPROFILE" 2>/dev/null; then
  log ".zprofile already launches Hyprland."
else
  log "Adding Hyprland autostart to $ZPROFILE..."
  cat >> "$ZPROFILE" <<'EOF'

# Launch Hyprland automatically on tty1 login (nuc-tv-shell)
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
  exec Hyprland
fi
EOF
fi

log "Done. Re-run any time — every step is idempotent."
