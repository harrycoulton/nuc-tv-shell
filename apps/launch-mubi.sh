#!/usr/bin/env bash
# MUBI TV launcher with Intel VA-API hardware acceleration & H.264 forcing
#
# Not exec'd (unlike the old version) despite the name suggesting otherwise:
# Mubi runs VPN-free (see vpn/vpn-exception.sh, and launch-geforcenow.sh for
# the same pattern) — something has to stay alive after chromium exits to put
# the VPN back, so the shell process sticks around in the foreground instead
# of being replaced by exec.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../vpn/vpn-exception.sh"
trap vpn_exception_end EXIT

vpn_exception_start || true
chromium \
  --user-data-dir="$HOME/.config/chromium-mubi" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  --force-device-scale-factor=2 \
  --enable-features=VaapiVideoDecoder,VaapiVideoEncoder,VaapiIgnoreDriverChecks,CanvasOopRasterization \
  --ignore-gpu-blocklist \
  --enable-gpu-rasterization \
  --enable-zero-copy \
  --load-extension="/home/camelandpigeon/nuc-tv-shell/extensions/force-h264" \
  --autoplay-policy=no-user-gesture-required \
  --kiosk --app=https://mubi.com "$@"
