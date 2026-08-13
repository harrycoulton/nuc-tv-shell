#!/usr/bin/env bash
# nord-monitor.sh — placeholder, implemented in T-004
#
# Per CLAUDE.md: systemd service that runs every 30s, measures latency
# through the NordVPN tunnel, and if latency > 150ms avg or packet loss > 5%
# over 3 checks: `nordvpn disconnect && nordvpn connect uk`.
# Writes status to /tmp/vpn-status.json for Quickshell to read.

set -euo pipefail
echo "nord-monitor.sh: not yet implemented (T-004)"
