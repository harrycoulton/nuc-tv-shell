#!/usr/bin/env bash
# vpn/setup-nordvpn.sh — T-003: NordVPN setup & configuration.
#
# Installs nordvpn-bin (if not already done via system/setup.sh), enables the
# daemon, adds the user to the nordvpn group, and applies the always-on UK +
# kill-switch config. `nordvpn login` is interactive (opens a browser OAuth
# flow) and CANNOT be scripted unattended — this script does everything up
# to that point, tells you to log in, then finishes the config after.
#
# Safe to re-run.

set -euo pipefail
log() { echo "[setup-nordvpn.sh] $*"; }

if ! command -v nordvpn >/dev/null 2>&1; then
  log "Installing nordvpn-bin..."
  yay -S --needed --noconfirm nordvpn-bin
else
  log "nordvpn-bin already installed."
fi

log "Enabling nordvpnd..."
sudo systemctl enable --now nordvpnd

if ! groups "$USER" | grep -qw nordvpn; then
  log "Adding $USER to nordvpn group..."
  sudo usermod -aG nordvpn "$USER"
  log "NOTE: group membership won't take effect in this shell — log out/in (or reboot) before running nordvpn commands as this user."
else
  log "$USER already in nordvpn group."
fi

if nordvpn account >/dev/null 2>&1; then
  log "Already logged in."
else
  cat <<'EOF'

  ================================================================
  MANUAL STEP REQUIRED: NordVPN login is interactive (browser OAuth).
  This cannot be scripted. Run this yourself, in a real terminal,
  once you're in the nordvpn group (may need a fresh login/reboot):

      nordvpn login

  It'll print a URL — open it, log in, come back to the terminal.
  Then re-run this script to finish the config:

      bash vpn/setup-nordvpn.sh
  ================================================================

EOF
  exit 0
fi

log "Applying config (technology, autoconnect, killswitch, dns)..."
nordvpn set technology nordlynx
nordvpn set autoconnect on uk
nordvpn set killswitch on
nordvpn set dns 103.86.96.100

log "Current settings:"
nordvpn settings

log "Done. Verify with: nordvpn status"
